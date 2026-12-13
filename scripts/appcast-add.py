#!/usr/bin/env python3
"""Appends a release entry to the Sparkle appcast (site/appcast.xml) and signs the feed. stdlib only.

Usage:
  python3 scripts/appcast-add.py 0.2.0 site/Zwitch-0.2.0.dmg
  python3 scripts/appcast-add.py 0.2.0 <dir>/Zwitch-0.2.0.dmg --appcast <dir>/appcast.xml \\
      --download-base http://127.0.0.1:8000          # local test feed
  python3 scripts/appcast-add.py 0.2.0 x.dmg --ed-signature SIG --length N --no-sign-feed   # fixture

Without --ed-signature it calls sign_update for the DMG (the key comes from the login keychain, account
com.okulov.zwitch, overridable with --account or env SPARKLE_ACCOUNT; path to the tools -
env SPARKLE_BIN). Then it signs the feed itself: `sign_update --account <acct> <appcast>`
embeds the signature at the end of the file. Zwitch is built with SURequireSignedFeed: it rejects an unsigned feed
or a feed edited after signing. --no-sign-feed leaves the feed
unsigned - only for fixtures without a keychain; deploy-site.sh will not publish such a feed.
Notes are taken from release-notes/<ver>.en.md and <ver>.ru.md.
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
# Feed signature block that sign_update appends (Sparkle common_cli/Signing.swift).
SIG_BLOCK_PREFIX = "<!-- sparkle-signatures:\n"


def die(msg):
    print(f"Error: {msg}", file=sys.stderr)
    sys.exit(1)


def notes_html(path):
    """`- ` -> <li> inside <ul>, other non-empty lines -> <p>."""
    if not path.is_file():
        die(f"no notes file {path}")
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
        die(f"notes file is empty: {path}")
    return "\n".join(out)


def sign_update_tool():
    bin_dir = os.environ.get("SPARKLE_BIN") or str(ROOT / "app/.build/artifacts/sparkle/Sparkle/bin")
    tool = Path(bin_dir) / "sign_update"
    if not tool.is_file():
        die(f"no {tool} (run swift build in app/ first or set SPARKLE_BIN)")
    return tool


def sign(dmg, account):
    res = subprocess.run([str(sign_update_tool()), "--account", account, str(dmg)], capture_output=True, text=True)
    if res.returncode != 0:
        # do not print stdout: it may contain something extra
        die(f"sign_update exited with code {res.returncode}: {res.stderr.strip()}")
    sig = re.search(r'sparkle:edSignature="([^"]+)"', res.stdout)
    length = re.search(r'length="(\d+)"', res.stdout)
    if not sig or not length:
        die("could not parse sign_update output (expected sparkle:edSignature=... length=...)")
    return sig.group(1), length.group(1)


def sign_feed(path, account):
    """sign_update on an .xml embeds the signature into the file itself (stdout only has a service comment)."""
    res = subprocess.run([str(sign_update_tool()), "--account", account, str(path)], capture_output=True, text=True)
    if res.returncode != 0:
        # sign_update prints errors to stdout; the key does not leak there (keychain mode)
        out = (res.stdout.strip() + " " + res.stderr.strip()).strip()
        die(f"feed signature: sign_update exited with code {res.returncode}: {out}")


def strip_feed_signature(text):
    """Like SPUExtractAppcastContent in Sparkle: everything from the last signature block on is cut off.
    A new entry invalidates the old signature anyway; sign_update will put a fresh one."""
    i = text.rfind(SIG_BLOCK_PREFIX)
    return text if i < 0 else text[:i]


def existing_versions(text, appcast):
    try:
        root = ET.fromstring(text)
    except ET.ParseError as e:
        die(f"{appcast} does not parse as XML: {e}")
    tag = f"{{{SPARKLE_NS}}}version"
    return {(e.text or "").strip() for e in root.iter(tag)}


def check_signed_feed(path, versions, ver, url, sig, length):
    """sign_update reserializes the XML (adds a warning comment): we check
    that the signature is in place and the entries are intact before replacing the feed."""
    data = path.read_bytes()
    i = data.rfind(SIG_BLOCK_PREFIX.encode())
    if i < 0:
        die("sign_update did not embed a signature into the feed")
    m = re.search(rb"^length:\s*(\d+)\s*$", data[i:], re.M)
    if not m or int(m.group(1)) != i:
        die("length in the feed signature does not match the content")
    try:
        root = ET.fromstring(data)
    except ET.ParseError as e:
        die(f"signed feed does not parse as XML: {e}")
    got = sorted((e.text or "").strip() for e in root.iter(f"{{{SPARKLE_NS}}}version"))
    if got != sorted(versions):
        die(f"after signing the feed has different versions: {got}, expected {sorted(versions)}")
    item = next(it for it in root.iter("item") if (it.findtext(f"{{{SPARKLE_NS}}}version") or "").strip() == ver)
    enc = item.find("enclosure")
    if enc is None or enc.get("url") != url or enc.get(f"{{{SPARKLE_NS}}}edSignature") != sig or enc.get("length") != length:
        die("after signing the version entry is damaged (enclosure)")
    langs = {d.get(f"{{{XML_NS}}}lang") for d in item.findall("description") if (d.text or "").strip()}
    if langs != set(LANGS):
        die(f"after signing the entry has the wrong descriptions: {sorted(langs)}")


def main():
    p = argparse.ArgumentParser(description="Add a release to the Sparkle appcast and sign the feed")
    p.add_argument("version")
    p.add_argument("dmg")
    p.add_argument("--appcast", default=str(ROOT / "site/appcast.xml"))
    p.add_argument("--download-base", default=DEFAULT_DOWNLOAD_BASE,
                   help="where to download the DMG from: <base>/Zwitch-<ver>.dmg (default %(default)s)")
    p.add_argument("--ed-signature")
    p.add_argument("--length")
    p.add_argument("--no-sign-feed", action="store_true",
                   help="do not sign the feed (fixtures without a keychain); Zwitch will reject such a feed")
    p.add_argument("--account", default=os.environ.get("SPARKLE_ACCOUNT", "com.okulov.zwitch"))
    a = p.parse_args()

    ver = a.version
    if not re.fullmatch(r"\d+\.\d+\.\d+", ver):
        die("version must be semver X.Y.Z")
    if bool(a.ed_signature) != bool(a.length):
        die("--ed-signature and --length are given together")
    base = a.download_base.rstrip("/")
    if not re.fullmatch(r"https?://[A-Za-z0-9.\-:\[\]/_~%]+", base):
        die(f"--download-base must be http(s)://host[:port][/path], got: {a.download_base}")
    url = f"{base}/Zwitch-{ver}.dmg"

    # read the notes before signing: failing is cheap while nothing has been done yet
    descs = {lang: notes_html(ROOT / "release-notes" / f"{ver}.{lang}.md") for lang in LANGS}

    appcast = Path(a.appcast)
    if appcast.exists():
        text = strip_feed_signature(appcast.read_text(encoding="utf-8"))
        versions = existing_versions(text, appcast)
        if ver in versions:
            die(f"version {ver} is already in {appcast}")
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
            die(f"no DMG: {dmg}")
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
    # new entry first: before the first <item>, otherwise before </channel>
    m = re.search(r"^[ \t]*<item>", text, re.M)
    pos = m.start() if m else re.search(r"^[ \t]*</channel>", text, re.M).start()
    new = text[:pos] + item + text[pos:]
    ET.fromstring(new)  # self-check
    appcast.parent.mkdir(parents=True, exist_ok=True)

    # Write to a temporary .xml next to it (sign_update recognizes the feed by extension) and swap
    # the feed only after a successful signing and check: a failure does not leave a half-written feed.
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
        print(f"✔ {appcast}: version {ver} added", flush=True)
        print("⚠ FEED IS NOT SIGNED (--no-sign-feed): Zwitch (SURequireSignedFeed) will reject it, "
              "deploy-site.sh will not publish it. Fixtures only.", file=sys.stderr)
    else:
        print(f"✔ {appcast}: version {ver} added, feed signed (account {a.account})")
        print("  Do not edit the feed by hand anymore: any edit breaks the signature.")
    if base != DEFAULT_DOWNLOAD_BASE:
        print(f"⚠ DMG is downloaded from {base}, not from {DEFAULT_DOWNLOAD_BASE}: such a feed is for testing only")


if __name__ == "__main__":
    main()
