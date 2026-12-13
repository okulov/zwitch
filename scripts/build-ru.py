#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Генерирует индексируемые русские версии страниц с переключателем EN/RU:
  site/index.html   → site/ru/index.html   (/ru/)
  site/install.html → site/ru/install.html (/ru/install)

Почему так, а не JS-своп: исходники держат русский текст в атрибутах data-ru и
подменяют его на лету скриптом. Поисковики (особенно Яндекс) индексируют отрендеренный
DOM = английский, а текст из атрибутов не ранжируют. Плюс язык выбирался по
localStorage/navigator.language — «рандомно» между визитами. Чтобы RU-запросы могли найти
сайт и язык был детерминирован, нужны отдельные статические страницы на своих URL с
lang=ru, RU-мета и взаимным hreflang. Этот скрипт — единый источник: правишь EN-исходник
(включая data-ru), перегенерируешь — EN и RU не разъезжаются.

Запуск: python3 scripts/build-ru.py   (нужен lxml: pip install lxml / uv pip install lxml)
Встроен в scripts/deploy-site.sh — регенерация перед каждым деплоем.
"""
import json
import re
import sys
from pathlib import Path

try:
    from lxml import html
except ImportError:
    sys.exit("Нужен lxml: `pip install lxml` или `uv pip install lxml`")

ROOT = Path(__file__).resolve().parent.parent

# --- JSON-LD для главной (RU) ---
RU_SOFTWARE = {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    "name": "Zwitch",
    "applicationCategory": "UtilitiesApplication",
    "operatingSystem": "macOS 14 and later",
    "softwareVersion": "0.1",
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

# --- страницы для генерации ---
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

# ссылки на RU-версии (на RU-страницах), кроме кнопок переключателя языка (.langbtn)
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
    """Заменить содержимое элемента распарсенным HTML-фрагментом из data-ru."""
    wrapper = html.fragment_fromstring(fragment, create_parent="div")
    el.text = wrapper.text
    for child in list(el):
        el.remove(child)
    for child in wrapper:
        el.append(child)


def fix_relative_links(doc):
    """Страница лежит в /ru/, поэтому относительные ссылки (Zwitch.dmg, install.html)
    надо сделать root-absolute, иначе резолвятся в /ru/Zwitch.dmg → 404."""
    for el in doc.iter():
        for attr in ("href", "src"):
            v = el.get(attr)
            if v and not re.match(r"^(https?:|/|#|mailto:|tel:|data:)", v):
                el.set(attr, "/" + v)
        oc = el.get("onclick")
        if oc and "install.html" in oc:
            el.set("onclick", oc.replace("'install.html", "'/install.html"))


def localize_ru_links(doc):
    """На RU-странице внутренние ссылки ведём на их RU-версии. Кнопки переключателя
    языка (.langbtn) не трогаем — их EN-ссылка должна указывать на EN-версию."""
    for a in doc.xpath("//a[@href]"):
        if "langbtn" in (a.get("class") or ""):
            continue
        if a.get("href") in RU_LINK_MAP:
            a.set("href", RU_LINK_MAP[a.get("href")])
    # редирект скачивания → RU-гайд установки
    for el in doc.xpath("//*[@onclick]"):
        oc = el.get("onclick")
        if "'/install.html" in oc:
            el.set("onclick", oc.replace("'/install.html", "'/ru/install.html"))


def first(doc, xp):
    r = doc.xpath(xp)
    return r[0] if r else None


def build(cfg):
    doc = html.fromstring((ROOT / cfg["src"]).read_text(encoding="utf-8"))

    # 1) data-ru → innerHTML, убрать атрибут
    for el in doc.xpath("//*[@data-ru]"):
        set_inner_html(el, el.get("data-ru"))
        del el.attrib["data-ru"]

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

    # 4) JSON-LD → RU (только где есть)
    if cfg["ld"]:
        ld = doc.xpath('//script[@type="application/ld+json"]')
        for el, data in zip(ld, cfg["ld"]):
            el.text = json.dumps(data, ensure_ascii=False, separators=(",", ":"))

    # 5) переключатель: активна кнопка RU
    for a in doc.xpath('//a[contains(@class,"langbtn")]'):
        cls = (a.get("class") or "").replace("on", "").split()
        if (a.get("href") or "").startswith("/ru"):
            cls.append("on")
        a.set("class", " ".join(cls).strip())

    # 6) ссылки → root-absolute, затем → RU-версии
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
