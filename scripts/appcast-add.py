#!/usr/bin/env python3
"""Дописывает запись о релизе в Sparkle appcast (site/appcast.xml) и подписывает ленту. Только stdlib.

Использование:
  python3 scripts/appcast-add.py 0.2.0 site/Zwitch-0.2.0.dmg
  python3 scripts/appcast-add.py 0.2.0 <dir>/Zwitch-0.2.0.dmg --appcast <dir>/appcast.xml \\
      --download-base http://127.0.0.1:8000          # локальная тестовая лента (docs/RELEASE.md)
  python3 scripts/appcast-add.py 0.2.0 x.dmg --ed-signature SIG --length N --no-sign-feed   # фикстура

Без --ed-signature зовёт sign_update для DMG (ключ берётся из login keychain, аккаунт
com.okulov.zwitch, переопределяется --account или env SPARKLE_ACCOUNT; путь к инструментам -
env SPARKLE_BIN). Затем подписывает саму ленту: `sign_update --account <acct> <appcast>`
встраивает подпись в конец файла. Zwitch собран с SURequireSignedFeed: неподписанную ленту
или ленту, правленную после подписи, он отвергает. --no-sign-feed оставляет ленту
неподписанной - только для фикстур без keychain; deploy-site.sh такую не выложит.
Заметки берутся из release-notes/<ver>.en.md и <ver>.ru.md.
"""
import argparse
import html
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from email.utils import formatdate
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
XML_NS = "http://www.w3.org/XML/1998/namespace"
LANGS = ("en", "ru")
DEFAULT_DOWNLOAD_BASE = "https://getzwitch.app"
# Блок подписи ленты, который дописывает sign_update (Sparkle common_cli/Signing.swift).
SIG_BLOCK_PREFIX = "<!-- sparkle-signatures:\n"


def die(msg):
    print(f"Ошибка: {msg}", file=sys.stderr)
    sys.exit(1)


def notes_html(path):
    """`- ` -> <li> внутри <ul>, прочие непустые строки -> <p>."""
    if not path.is_file():
        die(f"нет файла заметок {path}")
    out, in_list = [], False
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("- "):
            if not in_list:
                out.append("<ul>")
                in_list = True
            out.append(f"<li>{html.escape(line[2:].strip(), quote=False)}</li>")
        else:
            if in_list:
                out.append("</ul>")
                in_list = False
            out.append(f"<p>{html.escape(line, quote=False)}</p>")
    if in_list:
        out.append("</ul>")
    if not out:
        die(f"файл заметок пуст: {path}")
    return "\n".join(out)


def sign_update_tool():
    bin_dir = os.environ.get("SPARKLE_BIN") or str(ROOT / "app/.build/artifacts/sparkle/Sparkle/bin")
    tool = Path(bin_dir) / "sign_update"
    if not tool.is_file():
        die(f"нет {tool} (сначала swift build в app/ или задай SPARKLE_BIN)")
    return tool


def sign(dmg, account):
    res = subprocess.run([str(sign_update_tool()), "--account", account, str(dmg)], capture_output=True, text=True)
    if res.returncode != 0:
        # stdout не печатаем: вдруг там что-то лишнее
        die(f"sign_update завершился с кодом {res.returncode}: {res.stderr.strip()}")
    sig = re.search(r'sparkle:edSignature="([^"]+)"', res.stdout)
    length = re.search(r'length="(\d+)"', res.stdout)
    if not sig or not length:
        die("не удалось разобрать вывод sign_update (ждали sparkle:edSignature=... length=...)")
    return sig.group(1), length.group(1)


def sign_feed(path, account):
    """sign_update на .xml встраивает подпись в сам файл (на stdout - только служебный комментарий)."""
    res = subprocess.run([str(sign_update_tool()), "--account", account, str(path)], capture_output=True, text=True)
    if res.returncode != 0:
        # ошибки sign_update печатает в stdout; ключ туда не попадает (режим keychain)
        out = (res.stdout.strip() + " " + res.stderr.strip()).strip()
        die(f"подпись ленты: sign_update завершился с кодом {res.returncode}: {out}")


def strip_feed_signature(text):
    """Как SPUExtractAppcastContent в Sparkle: всё начиная с последнего блока подписи отрезается.
    Новая запись всё равно делает старую подпись недействительной, свежую поставит sign_update."""
    i = text.rfind(SIG_BLOCK_PREFIX)
    return text if i < 0 else text[:i]


def existing_versions(text, appcast):
    try:
        root = ET.fromstring(text)
    except ET.ParseError as e:
        die(f"{appcast} не парсится как XML: {e}")
    tag = f"{{{SPARKLE_NS}}}version"
    return {(e.text or "").strip() for e in root.iter(tag)}


def check_signed_feed(path, versions, ver, url, sig, length):
    """sign_update пересериализует XML (добавляет комментарий-предупреждение): проверяем,
    что подпись на месте и записи целы, прежде чем заменить ленту."""
    data = path.read_bytes()
    i = data.rfind(SIG_BLOCK_PREFIX.encode())
    if i < 0:
        die("sign_update не встроил подпись в ленту")
    m = re.search(rb"^length:\s*(\d+)\s*$", data[i:], re.M)
    if not m or int(m.group(1)) != i:
        die("длина в подписи ленты не совпадает с содержимым")
    try:
        root = ET.fromstring(data)
    except ET.ParseError as e:
        die(f"подписанная лента не парсится как XML: {e}")
    got = sorted((e.text or "").strip() for e in root.iter(f"{{{SPARKLE_NS}}}version"))
    if got != sorted(versions):
        die(f"после подписи в ленте другие версии: {got}, ждали {sorted(versions)}")
    item = next(it for it in root.iter("item") if (it.findtext(f"{{{SPARKLE_NS}}}version") or "").strip() == ver)
    enc = item.find("enclosure")
    if enc is None or enc.get("url") != url or enc.get(f"{{{SPARKLE_NS}}}edSignature") != sig or enc.get("length") != length:
        die("после подписи запись о версии повреждена (enclosure)")
    langs = {d.get(f"{{{XML_NS}}}lang") for d in item.findall("description") if (d.text or "").strip()}
    if langs != set(LANGS):
        die(f"после подписи в записи не те описания: {sorted(langs)}")


def main():
    p = argparse.ArgumentParser(description="Добавить релиз в Sparkle appcast и подписать ленту")
    p.add_argument("version")
    p.add_argument("dmg")
    p.add_argument("--appcast", default=str(ROOT / "site/appcast.xml"))
    p.add_argument("--download-base", default=DEFAULT_DOWNLOAD_BASE,
                   help="откуда качать DMG: <base>/Zwitch-<ver>.dmg (по умолчанию %(default)s)")
    p.add_argument("--ed-signature")
    p.add_argument("--length")
    p.add_argument("--no-sign-feed", action="store_true",
                   help="не подписывать ленту (фикстуры без keychain); Zwitch такую ленту отвергнет")
    p.add_argument("--account", default=os.environ.get("SPARKLE_ACCOUNT", "com.okulov.zwitch"))
    a = p.parse_args()

    ver = a.version
    if not re.fullmatch(r"\d+\.\d+\.\d+", ver):
        die("версия должна быть semver X.Y.Z")
    if bool(a.ed_signature) != bool(a.length):
        die("--ed-signature и --length задаются вместе")
    base = a.download_base.rstrip("/")
    if not re.fullmatch(r"https?://[A-Za-z0-9.\-:\[\]/_~%]+", base):
        die(f"--download-base должен быть http(s)://хост[:порт][/путь], получено: {a.download_base}")
    url = f"{base}/Zwitch-{ver}.dmg"

    # заметки читаем до подписи: упасть дёшево, пока ничего не сделано
    descs = {lang: notes_html(ROOT / "release-notes" / f"{ver}.{lang}.md") for lang in LANGS}

    appcast = Path(a.appcast)
    if appcast.exists():
        text = strip_feed_signature(appcast.read_text(encoding="utf-8"))
        versions = existing_versions(text, appcast)
        if ver in versions:
            die(f"версия {ver} уже есть в {appcast}")
    else:
        text = (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            f'<rss version="2.0" xmlns:sparkle="{SPARKLE_NS}">\n'
            "  <channel>\n    <title>Zwitch</title>\n  </channel>\n</rss>\n"
        )
        versions = set()

    dmg = Path(a.dmg)
    if a.ed_signature:
        sig, length = a.ed_signature, a.length
    else:
        if not dmg.is_file():
            die(f"нет DMG: {dmg}")
        sig, length = sign(dmg, a.account)

    desc_xml = "\n".join(
        f'      <description xml:lang="{lang}"><![CDATA[\n{descs[lang]}\n]]></description>' for lang in LANGS
    )
    item = f"""    <item>
      <title>Version {ver}</title>
      <pubDate>{formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{ver}</sparkle:version>
      <sparkle:shortVersionString>{ver}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
{desc_xml}
      <enclosure url="{html.escape(url)}" type="application/octet-stream" sparkle:edSignature="{html.escape(sig)}" length="{html.escape(length)}"/>
    </item>
"""
    # новая запись первой: перед первым <item>, иначе перед </channel>
    m = re.search(r"^[ \t]*<item>", text, re.M)
    pos = m.start() if m else re.search(r"^[ \t]*</channel>", text, re.M).start()
    new = text[:pos] + item + text[pos:]
    ET.fromstring(new)  # самопроверка
    appcast.parent.mkdir(parents=True, exist_ok=True)

    # Пишем во временный .xml рядом (sign_update узнаёт ленту по расширению) и подменяем
    # ленту только после успешной подписи и проверки: сбой не оставляет полузаписанную ленту.
    tmp = appcast.with_name(f".{appcast.stem}-{os.getpid()}.xml")
    try:
        tmp.write_text(new, encoding="utf-8")
        if not a.no_sign_feed:
            sign_feed(tmp, a.account)
            check_signed_feed(tmp, versions | {ver}, ver, url, sig, length)
        os.replace(tmp, appcast)
    finally:
        tmp.unlink(missing_ok=True)

    if a.no_sign_feed:
        print(f"✔ {appcast}: добавлена версия {ver}", flush=True)
        print("⚠ ЛЕНТА НЕ ПОДПИСАНА (--no-sign-feed): Zwitch (SURequireSignedFeed) её отвергнет, "
              "deploy-site.sh её не выложит. Только для фикстур.", file=sys.stderr)
    else:
        print(f"✔ {appcast}: добавлена версия {ver}, лента подписана (аккаунт {a.account})")
        print("  Руками ленту больше не править: любая правка ломает подпись.")
    if base != DEFAULT_DOWNLOAD_BASE:
        print(f"⚠ DMG качается с {base}, не с {DEFAULT_DOWNLOAD_BASE}: такая лента только для теста")


if __name__ == "__main__":
    main()
