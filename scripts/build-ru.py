#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Generates indexable Russian versions of the pages with an EN/RU switcher:
  site/index.html   → site/ru/index.html   (/ru/)
  site/install.html → site/ru/install.html (/ru/install)

Why this and not a JS swap: the sources keep the Russian text in data-ru attributes and
replace it on the fly with a script. Search engines (especially Yandex) index the rendered
DOM = English, and do not rank text from attributes. Also the language was picked by
localStorage/navigator.language - "randomly" between visits. For RU queries to find the
site and for the language to be deterministic, separate static pages on their own URLs are needed, with
lang=ru, RU meta and mutual hreflang. This script is the single source: edit the EN source
(including data-ru), regenerate - EN and RU do not drift apart.

Run: python3 scripts/build-ru.py   (needs lxml: pip install lxml / uv pip install lxml)
Wired into scripts/deploy-site.sh - regenerated before every deploy.
"""
import json
import re
import sys
from pathlib import Path

try:
    from lxml import html
except ImportError:
    sys.exit("lxml is required: `pip install lxml` or `uv pip install lxml`")

ROOT = Path(__file__).resolve().parent.parent

# --- JSON-LD for the home page (RU) ---
RU_SOFTWARE = {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    "name": "Zwitch",
    "applicationCategory": "UtilitiesApplication",
    "operatingSystem": "macOS 14 and later",
    "softwareVersion": (ROOT / "VERSION").read_text().strip(),
    "url": "https://getzwitch.app/ru/",
    "downloadUrl": "https://getzwitch.app/Zwitch.dmg",
    "screenshot": "https://getzwitch.app/og.jpg",
    "inLanguage": "ru",
    "description": ("Мгновенное переключение раскладки на Mac. Нажми одну клавишу — "
                    "и активная раскладка меняется примерно за 14 мс: без дебаунса "
                    "Caps Lock, без копания в меню."),
    "featureList": [
        "Мгновенное переключение раскладки примерно за 14 мс",
        "Клавиша-триггер на выбор: Fn / Globe, Caps Lock или правый Command",
        "Перебирает раскладки, уже добавленные в macOS",
        "Приложение в меню-баре, без логирования текста, раз в сутки проверяет обновления (можно выключить)",
    ],
    "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
    "author": {"@type": "Organization", "name": "Zwitch", "url": "https://getzwitch.app/"},
}

RU_FAQ_QA = [
    ("Насколько быстро Zwitch переключает раскладку?",
     "Нажми одну клавишу — и активная раскладка меняется примерно за 14 мс: "
     "без дебаунса Caps Lock и без копания в меню."),
    ("Какую клавишу можно назначить триггером?",
     "Fn / Globe, Caps Lock или правый Command — какую привык использовать."),
    ("Какие разрешения нужны Zwitch?",
     "Одно системное разрешение — Универсальный доступ (Accessibility), выдаётся "
     "один раз, чтобы Zwitch видел нажатие клавиши-триггера. Он не логирует и не "
     "отправляет то, что ты печатаешь — только какая клавиша и когда. Раз в сутки "
     "проверяет обновления на getzwitch.app, это можно выключить в настройках."),
    ("Почему он просит поставить для клавиши Globe/Fn «Действие не требуется»?",
     "Если выбрал клавишу Fn / Globe, один раз поставь для Globe/Fn «Действие не требуется» в "
     "Системных настройках, чтобы Zwitch занял клавишу. Он откроет нужную панель и "
     "покажет, что именно переключить."),
    ("Как Zwitch решает, какие языки перебирать?",
     "Берёт раскладки, уже добавленные в macOS, в их порядке. Меняешь языки в "
     "Системных настройках — Zwitch подхватывает."),
]
RU_FAQ = {"@context": "https://schema.org", "@type": "FAQPage", "inLanguage": "ru",
          "mainEntity": [{"@type": "Question", "name": q,
                          "acceptedAnswer": {"@type": "Answer", "text": a}}
                         for q, a in RU_FAQ_QA]}

# --- pages to generate ---
PAGES = [
    {
        "src": "site/index.html", "out": "site/ru/index.html",
        "canonical": "https://getzwitch.app/ru/",
        "title": "Zwitch — мгновенное переключение раскладки на Mac",
        "desc": ("Нажми одну клавишу — и активная раскладка меняется примерно за 14 мс: "
                 "без задержки Caps Lock и без копания в меню. Точный бесплатный "
                 "переключатель раскладки для macOS."),
        "og_desc": ("Нажми одну клавишу — и активная раскладка меняется примерно за 14 мс: "
                    "без дебаунса Caps Lock, без строки меню."),
        "ld": [RU_SOFTWARE, RU_FAQ],
    },
    {
        "src": "site/install.html", "out": "site/ru/install.html",
        "canonical": "https://getzwitch.app/ru/install",
        "title": "Установка Zwitch — гайд по настройке на Mac",
        "desc": ("По шагам: скачать, перетащить в Applications, открыть и выдать "
                 "Универсальный доступ. Настройка Zwitch на macOS примерно за минуту."),
        "og_desc": "Настройка Zwitch на macOS примерно за минуту.",
        "ld": None,
    },
]

# links to the RU versions (on RU pages), except the language switcher buttons (.langbtn)
RU_LINK_MAP = {
    "/": "/ru/", "/index.html": "/ru/",
    "/install": "/ru/install", "/install.html": "/ru/install",
    "/karabiner-alternative": "/ru/karabiner-alternative",
    "/switch-layout-caps-lock": "/ru/switch-layout-caps-lock",
    "/switch-layout-globe-key": "/ru/switch-layout-globe-key",
    "/caps-lock-uppercase-switch": "/ru/caps-lock-uppercase-switch",
    "/slow-layout-switch-mac": "/ru/slow-layout-switch-mac",
}


def set_inner_html(el, fragment):
    """Replace the element's content with an HTML fragment parsed from data-ru."""
    wrapper = html.fragment_fromstring(fragment, create_parent="div")
    el.text = wrapper.text
    for child in list(el):
        el.remove(child)
    for child in wrapper:
        el.append(child)


def fix_relative_links(doc):
    """The page lives in /ru/, so relative links (Zwitch.dmg, install.html)
    must be made root-absolute, otherwise they resolve to /ru/Zwitch.dmg → 404."""
    for el in doc.iter():
        for attr in ("href", "src"):
            v = el.get(attr)
            if v and not re.match(r"^(https?:|/|#|mailto:|tel:|data:)", v):
                el.set(attr, "/" + v)
        oc = el.get("onclick")
        if oc and "install.html" in oc:
            el.set("onclick", oc.replace("'install.html", "'/install.html"))


def localize_ru_links(doc):
    """On an RU page, internal links point to their RU versions. The language switcher
    buttons (.langbtn) are left alone - their EN link must point to the EN version."""
    for a in doc.xpath("//a[@href]"):
        if "langbtn" in (a.get("class") or ""):
            continue
        if a.get("href") in RU_LINK_MAP:
            a.set("href", RU_LINK_MAP[a.get("href")])
    # redirect the download → RU install guide
    for el in doc.xpath("//*[@onclick]"):
        oc = el.get("onclick")
        if "'/install.html" in oc:
            el.set("onclick", oc.replace("'/install.html", "'/ru/install.html"))


def first(doc, xp):
    r = doc.xpath(xp)
    return r[0] if r else None


def build(cfg):
    doc = html.fromstring((ROOT / cfg["src"]).read_text(encoding="utf-8"))

    # 1) data-ru → innerHTML, remove the attribute
    for el in doc.xpath("//*[@data-ru]"):
        set_inner_html(el, el.get("data-ru"))
        del el.attrib["data-ru"]

    # 1b) data-ru-<attr> → <attr> (e.g. data-ru-aria-label), remove the data-ru-* attribute
    for el in doc.iter():
        for k in [k for k in el.attrib if k.startswith("data-ru-")]:
            el.set(k[len("data-ru-"):], el.attrib.pop(k))

    # 2) lang
    doc.set("lang", "ru")

    # 3) head: title / description / og / twitter / canonical / og:url / locale
    t = first(doc, "//title")
    if t is not None:
        t.text = cfg["title"]
    for xp, val in [
        ('//meta[@name="description"]', cfg["desc"]),
        ('//meta[@property="og:title"]', cfg["title"]),
        ('//meta[@name="twitter:title"]', cfg["title"]),
        ('//meta[@property="og:description"]', cfg["og_desc"]),
        ('//meta[@name="twitter:description"]', cfg["og_desc"]),
        ('//meta[@property="og:locale"]', "ru_RU"),
        ('//meta[@property="og:locale:alternate"]', "en_US"),
    ]:
        el = first(doc, xp)
        if el is not None:
            el.set("content", val)
    for xp, attr in [('//link[@rel="canonical"]', "href"),
                     ('//meta[@property="og:url"]', "content")]:
        el = first(doc, xp)
        if el is not None:
            el.set(attr, cfg["canonical"])

    # 4) JSON-LD → RU (only where present)
    if cfg["ld"]:
        ld = doc.xpath('//script[@type="application/ld+json"]')
        for el, data in zip(ld, cfg["ld"]):
            el.text = json.dumps(data, ensure_ascii=False, separators=(",", ":"))

    # 5) switcher: the RU button is active
    for a in doc.xpath('//a[contains(@class,"langbtn")]'):
        cls = (a.get("class") or "").replace("on", "").split()
        if (a.get("href") or "").startswith("/ru"):
            cls.append("on")
        a.set("class", " ".join(cls).strip())

    # 6) links → root-absolute, then → RU versions
    fix_relative_links(doc)
    localize_ru_links(doc)

    out = ROOT / cfg["out"]
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(html.tostring(doc, encoding="unicode", doctype="<!doctype html>"),
                   encoding="utf-8")
    print(f"✔ {cfg['out']} ← {cfg['src']}")


def main():
    for cfg in PAGES:
        build(cfg)


if __name__ == "__main__":
    main()
