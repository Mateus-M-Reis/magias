#!/usr/bin/env python3
"""Split Defold's single-file llms-full.txt documentation into browsable Markdown.

Source: https://defold.com/llms-full.txt
Output:
  docs/defold/manuals/<slug>.md
  docs/defold/api/<slug>.md
  docs/defold/examples/<slug>.md
  docs/defold/INDEX.md  (generated index)

Run from the repository root:
  python3 tools/split_defold_docs.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs" / "defold" / "source" / "llms-full.txt"
OUT = ROOT / "docs" / "defold"

SECTION_RE = re.compile(r"^# (.+?) \{#(manuals|apis|examples):([^}]+)\}\s*$")
GROUP_DIR = {"manuals": "manuals", "apis": "api", "examples": "examples"}
GROUP_LABEL = {"manuals": "Manuals", "apis": "API reference", "examples": "Examples"}


def slug_to_filename(slug: str) -> str:
    slug = slug.strip().lower()
    slug = slug.replace("/", "-").replace(":", "-")
    slug = re.sub(r"[^a-z0-9._-]+", "-", slug)
    return slug.strip("-") + ".md"


def main() -> int:
    if not SOURCE.exists():
        print(f"error: missing {SOURCE}", file=sys.stderr)
        return 1

    lines = SOURCE.read_text(encoding="utf-8").splitlines(keepends=True)

    sections = []  # (group, slug, title, start_index)
    for i, line in enumerate(lines):
        m = SECTION_RE.match(line.rstrip("\n"))
        if m:
            sections.append((m.group(2), m.group(3), m.group(1).strip(), i))

    if not sections:
        print("error: no anchored sections found", file=sys.stderr)
        return 1

    for group in GROUP_DIR:
        (OUT / GROUP_DIR[group]).mkdir(parents=True, exist_ok=True)

    index = []
    seen = set()
    for n, (group, slug, title, start) in enumerate(sections):
        end = sections[n + 1][3] if n + 1 < len(sections) else len(lines)
        body = "".join(lines[start:end]).rstrip() + "\n"
        filename = slug_to_filename(slug)
        key = (group, filename)
        if key in seen:  # extremely unlikely; keep docs intact by suffixing
            filename = filename[:-3] + f"-{n}.md"
        seen.add(key)
        path = OUT / GROUP_DIR[group] / filename
        path.write_text(body, encoding="utf-8")
        index.append((group, title, filename, slug))

    with (OUT / "INDEX.md").open("w", encoding="utf-8") as f:
        f.write("# Defold documentation (offline copy)\n\n")
        f.write(
            "This directory is a local, searchable copy of the official Defold "
            "documentation, generated from [defold.com/llms-full.txt]"
            "(https://defold.com/llms-full.txt).\n\n"
            "```\n"
            "docs/defold/\n"
            "  source/llms-full.txt   # original single-file download\n"
            "  source/llms.txt        # official doc index/links\n"
            "  manuals/               # engine manuals\n"
            "  api/                   # Lua/C++ API reference, one file per module\n"
            "  examples/              # official examples\n"
            "```\n\n"
            "Regenerate with `python3 tools/split_defold_docs.py`.\n\n"
        )
        for group in ("manuals", "apis", "examples"):
            f.write(f"## {GROUP_LABEL[group]}\n\n")
            for g, title, filename, slug in index:
                if g != group:
                    continue
                f.write(f"- [{title}]({GROUP_DIR[group]}/{filename}) (`{slug}`)\n")
            f.write("\n")

    print(f"Split {len(sections)} sections into {OUT}")
    for group in ("manuals", "apis", "examples"):
        count = sum(1 for g, *_ in index if g == group)
        print(f"  {group}: {count}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
