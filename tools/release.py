#!/usr/bin/env python3
"""Builds a release: bumps VERSION and writes the changelog from the commit messages.

  python tools/release.py --bump minor|major|keep [--notes-file tools/state/notes.md]

Version scheme: v<content>.<update>  (v1.1, v1.2 ... new content: v2.1)
Changelog = the commit messages since the last tag, one line each.
Write them as "English || Deutsch" -> "- English / Deutsch".
GitHub's default texts ("Add files via upload", "Update X.lua", ...) and the bot's own
commits are skipped. Pet data changes get their own section.
If nothing is left, the line is "Small improvements and fixes".
- CHANGELOG.md      full history (newest on top)
- RELEASE_NOTES.md  only this release - this is what CurseForge shows
Writes version=vX.Y to GITHUB_OUTPUT.
"""
import argparse
import datetime
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FALLBACK = "- Small improvements and fixes / Kleine Verbesserungen und Fehlerbehebungen"

# GitHub's default commit texts and the workflows' own commits are not changelog lines
SKIP = re.compile(
    r"^(Add files via upload|Update \S+|Create \S+|Delete \S+|Rename .*|Merge .*|Revert .*|"
    r"Initial commit|Release .*|Pet data .*|Location submission.*|v?\d+(\.\d+)+( .*)?)$",
    re.I,
)


def read(name, default=""):
    p = os.path.join(ROOT, name)
    return open(p, encoding="utf-8").read() if os.path.exists(p) else default


def write(name, text):
    with open(os.path.join(ROOT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()


def commit_notes():
    """Commit messages since the last tag -> changelog lines."""
    last = git("describe", "--tags", "--abbrev=0")
    lines, seen = [], set()
    for msg in git("log", "--reverse", "--no-merges", "--format=%s", f"{last}..HEAD" if last else "HEAD").splitlines():
        msg = msg.strip()
        if not msg or SKIP.match(msg) or msg.lower() in seen:
            continue
        seen.add(msg.lower())
        en, _, de = msg.partition("||")
        en, de = en.strip(), de.strip()
        lines.append(f"- {en} / {de}" if de else f"- {en}")
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bump", choices=["minor", "major", "keep"], default="minor")
    ap.add_argument("--notes-file")
    a = ap.parse_args()

    major, minor = (int(x) for x in read("VERSION", "1.0").strip().split("."))
    first = "\n## v" not in read("CHANGELOG.md")
    if first:
        pass  # the very first release always uses VERSION as is (v1.0)
    elif a.bump == "major":
        major, minor = major + 1, 1
    elif a.bump == "minor":
        minor += 1
    version = f"v{major}.{minor}"

    manual = commit_notes()
    data = read(os.path.relpath(a.notes_file, ROOT)).strip() if a.notes_file and os.path.exists(a.notes_file) else ""
    if not manual and not data:
        manual = FALLBACK

    parts = []
    if manual:
        parts.append(manual)
    if data:
        parts.append("### Pet data / Haustierdaten\n" + data)
    section = f"## {version} ({datetime.date.today().isoformat()})\n\n" + "\n\n".join(parts) + "\n"

    old = read("CHANGELOG.md", "# PetCompass Changelog\n")
    head, _, rest = old.partition("\n")
    write("CHANGELOG.md", head + "\n\n" + section + ("\n" + rest.lstrip("\n") if rest.strip() else ""))
    write("RELEASE_NOTES.md", f"# PetCompass {version}\n\n" + section.split("\n", 2)[2])
    write("VERSION", f"{major}.{minor}\n")
    if a.notes_file and os.path.exists(a.notes_file):
        os.remove(a.notes_file)

    print(section)
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a") as f:
            f.write(f"version={version}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
