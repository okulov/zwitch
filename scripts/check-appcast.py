#!/usr/bin/env python3
"""Checks site/ before deploy (called by deploy-site.sh, can also be run by hand). stdlib only.

The feed (site/appcast.xml) is in git, while the DMGs (site/*.dmg) exist only on the maintainer's disk.
`wrangler pages deploy site` publishes a snapshot of the whole site/, so deploying from a checkout without
the DMG would publish a feed whose latest version returns 404: every installed copy
gets an "update" badge, the install fails, and the site itself looks fine. Deploy is refused if:
  - site/Zwitch.dmg is missing (the Download button on the landing page);
  - site/appcast.xml exists but is unsigned or modified after signing (the length in the signature block
    of sign_update does not match the content). We do not check the cryptography here:
    `sign_update --verify` takes the key only from the keychain (or a private key file);
  - the DMG of the newest entry (file name from the enclosure URL) is not in site/ or its size != length;
  - the URL of the newest entry is not under https://getzwitch.app/ (a test feed with --download-base).

Usage: python3 scripts/check-appcast.py [--site DIR]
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
        problems.append(f"no {site / 'Zwitch.dmg'} (the Download button on the site would return 404)")

    appcast = site / "appcast.xml"
    if not appcast.exists():
        return problems, "no feed"

    data = appcast.read_bytes()
    # Signature format - as Sparkle reads it (SPUExtractAppcastContent): the last block,
    # everything before it is the signed content.
    i = data.rfind(SIG_BLOCK_PREFIX)
    if i < 0:
        problems.append(f"{appcast} is not signed: Zwitch with SURequireSignedFeed will reject it "
                        "(rerun scripts/appcast-add.py or sign_update --account com.okulov.zwitch)")
    else:
        m = re.search(rb"^length:\s*(\d+)\s*$", data[i:], re.M)
        if not m or int(m.group(1)) != i:
            problems.append(f"{appcast} was modified after signing (length mismatch): re-sign the feed")

    try:
        root = ET.fromstring(data)
    except ET.ParseError as e:
        problems.append(f"{appcast} does not parse as XML: {e}")
        return problems, None

    items = []
    for it in root.iter("item"):
        ver = (it.findtext(f"{{{SPARKLE_NS}}}version") or "").strip()
        if semver(ver) is None:
            problems.append(f"{appcast}: entry with a non-semver version: {ver!r}")
            continue
        items.append((semver(ver), ver, it))
    if not items:
        problems.append(f"{appcast}: no entries")
        return problems, None

    _, ver, item = max(items, key=lambda t: t[0])
    enc = item.find("enclosure")
    url = enc.get("url", "") if enc is not None else ""
    length = enc.get("length", "") if enc is not None else ""
    if not url.startswith(RELEASE_BASE):
        problems.append(f"{ver}: DMG is downloaded not from {RELEASE_BASE}: {url!r} (test feed?)")
    name = PurePosixPath(urlparse(url).path).name
    dmg = site / name if name else None
    if dmg is None or not dmg.is_file():
        problems.append(f"{ver}: no {dmg or site / '<?>'} - installed copies will get a 404 on update. "
                        "Versioned DMGs are not in git: restore the file from the backup (GitHub release assets)")
    elif not length.isdigit() or dmg.stat().st_size != int(length):
        problems.append(f"{ver}: size of {dmg} = {dmg.stat().st_size}, the feed has length={length!r} - this is not the right DMG")
    return problems, f"latest version {ver}, {name} in place"


def main():
    p = argparse.ArgumentParser(description="Check site/ before deploy: feed is signed, DMG is in place")
    p.add_argument("--site", default=str(ROOT / "site"))
    site = Path(p.parse_args().site)
    problems, summary = check(site)
    if problems:
        print("✘ site/ cannot be deployed:", file=sys.stderr)
        for pr in problems:
            print(f"  - {pr}", file=sys.stderr)
        sys.exit(1)
    print(f"✔ site/ is ready to deploy: {summary}")


if __name__ == "__main__":
    main()
