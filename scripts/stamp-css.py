#!/usr/bin/env python3
"""Cache-bust site/page.css: every HTML page that links it must use
/page.css?v=<first 8 hex chars of sha256 of site/page.css>.

Cloudflare serves page.css with max-age=14400, so without the hash returning
visitors get new HTML with stale CSS for up to 4 hours.

  python3 scripts/stamp-css.py          check; exit 1 and list offenders
  python3 scripts/stamp-css.py --write  rewrite the links

Stdlib only. The link form (relative or absolute) is kept as written.
"""
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
# href="<prefix>page.css" or href="<prefix>page.css?v=<anything>"
LINK = re.compile(r'(href=")([^"]*?page\.css)(?:\?v=[^"]*)?(")')


def main():
    write = "--write" in sys.argv[1:]
    digest = hashlib.sha256((SITE / "page.css").read_bytes()).hexdigest()[:8]
    bad = []
    for path in sorted(SITE.rglob("*.html")):
        text = path.read_text(encoding="utf-8")
        new = LINK.sub(lambda m: f"{m[1]}{m[2]}?v={digest}{m[3]}", text)
        if new != text:
            bad.append(path.relative_to(ROOT))
            if write:
                path.write_text(new, encoding="utf-8")
    if bad and not write:
        print(f"stale page.css links (expected ?v={digest}); run python3 scripts/stamp-css.py --write:")
        for p in bad:
            print(f"  {p}")
        return 1
    if bad:
        print(f"stamped ?v={digest} in {len(bad)} file(s)")
    else:
        print(f"page.css links are current (?v={digest})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
