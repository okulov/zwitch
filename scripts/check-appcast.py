#!/usr/bin/env python3
"""Проверка site/ перед деплоем (её зовёт deploy-site.sh, можно и руками). Только stdlib.

Лента (site/appcast.xml) лежит в git, а DMG (site/*.dmg) - только на диске мейнтейнера.
`wrangler pages deploy site` выкладывает снимок site/ целиком, поэтому деплой из чекаута без
DMG опубликовал бы ленту, у которой последняя версия отдаёт 404: у всех установленных копий
бейдж «обновление», установка падает, а на сайте всё выглядит нормально. Деплой запрещён, если:
  - нет site/Zwitch.dmg (кнопка Download на лендинге);
  - site/appcast.xml есть, но не подписан или изменён после подписи (длина в блоке подписи
    sign_update не совпадает с содержимым). Саму криптографию здесь не проверяем:
    `sign_update --verify` берёт ключ только из keychain (или файла приватного ключа);
  - DMG самой новой записи (имя файла из URL enclosure) нет в site/ или его размер != length;
  - URL самой новой записи не на https://getzwitch.app/ (тестовая лента с --download-base).

Использование: python3 scripts/check-appcast.py [--site DIR]
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path, PurePosixPath
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent.parent
SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
SIG_BLOCK_PREFIX = b"<!-- sparkle-signatures:\n"
RELEASE_BASE = "https://getzwitch.app/"


def semver(v):
    return tuple(int(x) for x in v.split(".")) if re.fullmatch(r"\d+\.\d+\.\d+", v) else None


def check(site):
    problems = []
    if not (site / "Zwitch.dmg").is_file():
        problems.append(f"нет {site / 'Zwitch.dmg'} (кнопка Download на сайте отдаст 404)")

    appcast = site / "appcast.xml"
    if not appcast.exists():
        return problems, "ленты нет"

    data = appcast.read_bytes()
    # Формат подписи - как читает его Sparkle (SPUExtractAppcastContent): последний блок,
    # всё до него - подписанное содержимое.
    i = data.rfind(SIG_BLOCK_PREFIX)
    if i < 0:
        problems.append(f"{appcast} не подписан: Zwitch с SURequireSignedFeed его отвергнет "
                        "(перезапусти scripts/appcast-add.py или sign_update --account com.okulov.zwitch)")
    else:
        m = re.search(rb"^length:\s*(\d+)\s*$", data[i:], re.M)
        if not m or int(m.group(1)) != i:
            problems.append(f"{appcast} изменён после подписи (длина не совпадает): пере-подпиши ленту")

    try:
        root = ET.fromstring(data)
    except ET.ParseError as e:
        problems.append(f"{appcast} не парсится как XML: {e}")
        return problems, None

    items = []
    for it in root.iter("item"):
        ver = (it.findtext(f"{{{SPARKLE_NS}}}version") or "").strip()
        if semver(ver) is None:
            problems.append(f"{appcast}: запись с версией не semver: {ver!r}")
            continue
        items.append((semver(ver), ver, it))
    if not items:
        problems.append(f"{appcast}: нет ни одной записи")
        return problems, None

    _, ver, item = max(items, key=lambda t: t[0])
    enc = item.find("enclosure")
    url = enc.get("url", "") if enc is not None else ""
    length = enc.get("length", "") if enc is not None else ""
    if not url.startswith(RELEASE_BASE):
        problems.append(f"{ver}: DMG качается не с {RELEASE_BASE}: {url!r} (тестовая лента?)")
    name = PurePosixPath(urlparse(url).path).name
    dmg = site / name if name else None
    if dmg is None or not dmg.is_file():
        problems.append(f"{ver}: нет {dmg or site / '<?>'} - установленные копии получат 404 на обновлении. "
                        "Версионные DMG не в git: верни файл из бэкапа (ассеты GitHub-релиза)")
    elif not length.isdigit() or dmg.stat().st_size != int(length):
        problems.append(f"{ver}: размер {dmg} = {dmg.stat().st_size}, в ленте length={length!r} - это не тот DMG")
    return problems, f"последняя версия {ver}, {name} на месте"


def main():
    p = argparse.ArgumentParser(description="Проверить site/ перед деплоем: лента подписана, DMG на месте")
    p.add_argument("--site", default=str(ROOT / "site"))
    site = Path(p.parse_args().site)
    problems, summary = check(site)
    if problems:
        print("✘ site/ нельзя деплоить:", file=sys.stderr)
        for pr in problems:
            print(f"  - {pr}", file=sys.stderr)
        sys.exit(1)
    print(f"✔ site/ готов к деплою: {summary}")


if __name__ == "__main__":
    main()
