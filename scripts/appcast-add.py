#!/usr/bin/env python3
"""Дописывает запись о релизе в Sparkle appcast (site/appcast.xml). Только stdlib.

Использование:
  python3 scripts/appcast-add.py 0.2.0 site/Zwitch-0.2.0.dmg
  python3 scripts/appcast-add.py 0.2.0 site/Zwitch-0.2.0.dmg --ed-signature SIG --length N

Без --ed-signature зовёт sign_update (ключ берётся из login keychain, аккаунт
com.okulov.zwitch, переопределяется --account или env SPARKLE_ACCOUNT).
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
LANGS = ("en", "ru")
DOWNLOAD_BASE = "https://getzwitch.app"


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


def sign(dmg, account):
    bin_dir = os.environ.get("SPARKLE_BIN") or str(ROOT / "app/.build/artifacts/sparkle/Sparkle/bin")
    tool = Path(bin_dir) / "sign_update"
    if not tool.is_file():
        die(f"нет {tool} (сначала swift build в app/ или задай SPARKLE_BIN)")
    res = subprocess.run([str(tool), "--account", account, str(dmg)], capture_output=True, text=True)
    if res.returncode != 0:
        # stdout не печатаем: вдруг там что-то лишнее
        die(f"sign_update завершился с кодом {res.returncode}: {res.stderr.strip()}")
    sig = re.search(r'sparkle:edSignature="([^"]+)"', res.stdout)
    length = re.search(r'length="(\d+)"', res.stdout)
    if not sig or not length:
        die("не удалось разобрать вывод sign_update (ждали sparkle:edSignature=... length=...)")
    return sig.group(1), length.group(1)


def existing_versions(text, appcast):
    try:
        root = ET.fromstring(text)
    except ET.ParseError as e:
        die(f"{appcast} не парсится как XML: {e}")
    tag = f"{{{SPARKLE_NS}}}version"
    return {(e.text or "").strip() for e in root.iter(tag)}


def main():
    p = argparse.ArgumentParser(description="Добавить релиз в Sparkle appcast")
    p.add_argument("version")
    p.add_argument("dmg")
    p.add_argument("--appcast", default=str(ROOT / "site/appcast.xml"))
    p.add_argument("--ed-signature")
    p.add_argument("--length")
    p.add_argument("--account", default=os.environ.get("SPARKLE_ACCOUNT", "com.okulov.zwitch"))
    a = p.parse_args()

    ver = a.version
    if not re.fullmatch(r"\d+\.\d+\.\d+", ver):
        die("версия должна быть semver X.Y.Z")
    if bool(a.ed_signature) != bool(a.length):
        die("--ed-signature и --length задаются вместе")

    # заметки читаем до подписи: упасть дёшево, пока ничего не сделано
    descs = {lang: notes_html(ROOT / "release-notes" / f"{ver}.{lang}.md") for lang in LANGS}

    appcast = Path(a.appcast)
    if appcast.exists():
        text = appcast.read_text(encoding="utf-8")
        if ver in existing_versions(text, appcast):
            die(f"версия {ver} уже есть в {appcast}")
    else:
        text = (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            f'<rss version="2.0" xmlns:sparkle="{SPARKLE_NS}">\n'
            "  <channel>\n    <title>Zwitch</title>\n  </channel>\n</rss>\n"
        )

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
      <enclosure url="{DOWNLOAD_BASE}/Zwitch-{ver}.dmg" type="application/octet-stream" sparkle:edSignature="{html.escape(sig)}" length="{html.escape(length)}"/>
    </item>
"""
    # новая запись первой: перед первым <item>, иначе перед </channel>
    m = re.search(r"^[ \t]*<item>", text, re.M)
    pos = m.start() if m else re.search(r"^[ \t]*</channel>", text, re.M).start()
    new = text[:pos] + item + text[pos:]
    ET.fromstring(new)  # самопроверка
    appcast.parent.mkdir(parents=True, exist_ok=True)
    appcast.write_text(new, encoding="utf-8")
    print(f"✔ {appcast}: добавлена версия {ver}")


if __name__ == "__main__":
    main()
