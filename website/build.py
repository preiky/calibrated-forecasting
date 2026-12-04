"""Build the guide website from README.md and the two Markdown guides."""

import argparse
import html
import json
import os
import posixpath
import re
import shutil
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit, urlunsplit
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
GUIDES = {
    "docs/Calibrated_forecast_ProprietaryModel.md": ("proprietary.html", "Proprietary models"),
    "docs/Calibrated_forecast_OpenModel.md": ("open.html", "Open models"),
}
REPOSITORY = os.getenv("GITHUB_REPOSITORY", "preiky/calibrated-forecasting")
GITHUB = f"https://github.com/{REPOSITORY}"


def render_markdown(source):
    headers = {"Accept": "application/vnd.github+json", "Content-Type": "application/json"}
    token = os.getenv("GH_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    payload = json.dumps({
        "text": (ROOT / source).read_text(encoding="utf-8"),
        "mode": "gfm",
        "context": REPOSITORY,
    }).encode()
    request = Request("https://api.github.com/markdown", data=payload, headers=headers)
    with urlopen(request, timeout=30) as response:
        return response.read().decode()


def fix_links(markup, source):
    def rewrite(match):
        attr, value = match.groups()
        url = urlsplit(html.unescape(value))
        if not url.path or url.scheme or url.netloc:
            return match.group()
        path = posixpath.normpath(posixpath.join(posixpath.dirname(source), url.path))
        if path in GUIDES:
            target = GUIDES[path][0]
        elif path == "README.md":
            target = "index.html"
        elif path.startswith("docs/assets/"):
            target = path.removeprefix("docs/")
        else:
            target = f"{GITHUB}/blob/main/{path}"
        target_url = urlsplit(target)
        updated = urlunsplit(target_url._replace(query=url.query, fragment=url.fragment))
        return f'{attr}="{html.escape(updated, quote=True)}"'

    return re.sub(r'(href|src)="([^"]+)"', rewrite, markup)


def page(title, current, body):
    brand = '<a class="brand" href="index.html">Calibrated forecasting</a>'
    if current == 'index.html':
        brand = f'<h1 class="site-title">{brand}</h1>'
    navigation = [
        f'<a href="{href}"' + (' aria-current="page"' if href == current else "") + f">{label}</a>"
        for href, label in GUIDES.values()
    ]
    navigation.append(f'<a href="{GITHUB}">GitHub ↗</a>')
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(title)}</title>
  <link rel="stylesheet" href="style.css">
  <script defer src="guide.js"></script>
</head>
<body>
  <header class="header"><div class="wrap bar">
    {brand}
    <nav class="nav" aria-label="Main">{"".join(navigation)}</nav>
  </div></header>
  {body}
  <footer class="footer"><div class="wrap">
    <a href="{GITHUB}">Source code and guides on GitHub</a>
  </div></footer>
</body>
</html>
"""


def homepage():
    raw = fix_links(render_markdown("README.md"), "README.md")
    raw = re.sub(r"<h1(?: [^>]*)?>Calibrated forecasting</h1>\s*", "", raw, count=1)
    download = (
        f'<p class="download"><a href="{GITHUB}/archive/refs/heads/main.zip">'
        "Download the repository ZIP</a></p>"
    )
    raw, added = re.subn(r"(?=<h2(?: [^>]*)?>Citation</h2>)", lambda _: download, raw, count=1)
    if not added:
        raw += download
    return page("Calibrated forecasting", "index.html", f'<main class="wrap home">{raw}</main>')


def guide(source, current, title):
    raw = render_markdown(source)
    raw = re.sub(
        r"<p[^>]*><strong>In this guide</strong></p>\s*<ul[^>]*>.*?</ul>\s*",
        "",
        raw,
        count=1,
        flags=re.S,
    )
    raw = re.sub(r'<p dir="auto"><a href="\.\./README\.md">Both guides</a></p>\s*$', "", raw)
    raw = fix_links(raw, source)
    toc = []
    identifiers = set()

    def heading(match):
        level, content = match.groups()
        label = html.unescape(re.sub(r"<[^>]+>", "", content))
        base = re.sub(r"[^\w -]", "", label.lower()).replace(" ", "-")
        ident = base
        suffix = 1
        while ident in identifiers:
            ident = f"{base}-{suffix}"
            suffix += 1
        identifiers.add(ident)
        css_class = ' class="indent"' if level == "3" else ""
        toc.append(f'<li{css_class}><a href="#{ident}">{html.escape(label)}</a></li>')
        return f'<h{level} id="{ident}">{content}</h{level}>'

    raw = re.sub(r"<h([23])(?: [^>]*)?>(.*?)</h\1>", heading, raw, flags=re.S)
    sidebar = (
        '<aside class="toc"><nav aria-label="On this page"><strong>On this page</strong>'
        f'<ul>{"".join(toc)}</ul></nav></aside>'
    )
    return page(
        f"{title} | Calibrated forecasting",
        current,
        f'<main class="wrap layout">{sidebar}<article class="article">{raw}</article></main>',
    )


class PageLinks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.urls = []

    def handle_starttag(self, tag, attrs):
        for name, value in attrs:
            if name == "id":
                self.ids.add(value)
            elif name in {"href", "src"} and value:
                self.urls.append(value)


def verify_links(output, pages):
    for filename, markup in pages.items():
        parsed = PageLinks()
        parsed.feed(markup)
        for target in parsed.urls:
            url = urlsplit(target)
            if url.scheme or url.netloc:
                continue
            if url.path and not (output / unquote(url.path)).is_file():
                raise ValueError(f"{filename} links to missing file {target}")
            if not url.path and url.fragment and unquote(url.fragment) not in parsed.ids:
                raise ValueError(f"{filename} links to missing heading {target}")
        print(f"Checked {len(parsed.urls)} links in {filename}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    output = parser.parse_args().output
    output.mkdir(parents=True, exist_ok=True)
    for name in ("style.css", "guide.js"):
        shutil.copyfile(ROOT / "website" / name, output / name)
    shutil.copytree(ROOT / "docs" / "assets", output / "assets", dirs_exist_ok=True)
    pages = {"index.html": homepage()}
    for source, (filename, title) in GUIDES.items():
        pages[filename] = guide(source, filename, title)
    for filename, markup in pages.items():
        (output / filename).write_text(markup, encoding="utf-8")
    verify_links(output, pages)


if __name__ == "__main__":
    main()
