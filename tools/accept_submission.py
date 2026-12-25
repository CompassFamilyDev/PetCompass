#!/usr/bin/env python3
"""Validates the export string of a submission issue and stores it.

PC3 exports and their compressed form PC4 (installID:exportNo:checksum) are checked automatically: format,
checksum (detects typos / truncated pastes / hand edits), plausibility limits
and duplicates. Legacy PC1/PC2 strings are only taken when MANUAL=1 (a
maintainer added the label "approved").

Env: ISSUE_NUMBER, ISSUE_BODY (passed via env, never inlined into the shell),
MANUAL (optional). Exit code 0 = stored, 1 = rejected; the reason is printed
and written to tools/state/reject_reason.txt for the bot reply.
"""
import base64
import glob
import json
import os
import re
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SUB = os.path.join(ROOT, "tools", "submissions")
MAX_CHARS = 500_000
MAX_POINT_ENTRIES = 3000   # map:species groups per export
MAX_VENDORS = 500


def checksum(s):
    h = 7
    for b in s.encode("utf-8"):
        h = (h * 31 + b) % 1000000007
    return h


def reject(msg):
    print(msg)
    os.makedirs(os.path.join(ROOT, "tools", "state"), exist_ok=True)
    with open(os.path.join(ROOT, "tools", "state", "reject_reason.txt"), "w", encoding="utf-8") as f:
        f.write(msg + "\n")
    sys.exit(1)


def species_ids():
    path = os.path.join(ROOT, "tools", "state", "species.json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return set(json.load(f).keys())
    return None


body = os.environ.get("ISSUE_BODY", "")
number = int(os.environ.get("ISSUE_NUMBER", "0") or 0)
manual = os.environ.get("MANUAL") == "1"
if not number:
    reject("No issue number.")

def unpack(data):
    """PC4 payload: base64url(raw deflate). Returns "points|V|vendors" or None."""
    try:
        d = zlib.decompressobj(-15)
        out = d.decompress(base64.urlsafe_b64decode(data + "=" * (-len(data) % 4)), MAX_CHARS)
        if not d.eof:
            return None
        return out.decode("ascii")
    except (ValueError, zlib.error):
        return None


m3 = re.search(r"PC3\|(\d+):(\d+):(\d+)\|([\d:,;]*)\|V\|([\d:,;]*)", body)
m4 = re.search(r"PC4\|(\d+):(\d+):(\d+)\|([A-Za-z0-9_-]+)", body)
if m3 or m4:
    if m4:
        inst, seq, check, data = m4.groups()
        text4 = unpack(data) if len(data) <= MAX_CHARS else None
        parts = re.fullmatch(r"([\d:,;]*)\|V\|([\d:,;]*)", text4 or "")
        if not parts:
            reject("The text was changed or cut off while copying. / Der Text wurde beim Kopieren ver\u00e4ndert oder abgeschnitten.")
        pts, vend = parts.groups()
    else:
        inst, seq, check, pts, vend = m3.groups()
        if len(m3.group(0)) > MAX_CHARS:
            reject("Export too large.")
    payload = f"{pts}|V|{vend}"
    if str(checksum(payload)) != check:
        reject("Checksum mismatch: the string was changed or cut off while copying. / Prüfsumme falsch: Der String wurde beim Kopieren verändert oder abgeschnitten.")
    groups = [g for g in pts.split(";") if g]
    vendors = [v for v in vend.split(";") if v]
    if len(groups) > MAX_POINT_ENTRIES or len(vendors) > MAX_VENDORS:
        reject("Export exceeds plausibility limits.")
    known = species_ids()
    seen_ok = False
    for g in groups:
        mm = re.fullmatch(r"(\d+):(\d+):([\d,]+)", g)
        if not mm:
            reject("Malformed point entry.")
        if known is not None and mm.group(2) in known:
            seen_ok = True
    if groups and known is not None and not seen_ok:
        reject("No known pet species in this export.")
    if not groups and not vendors:
        reject("Export contains no locations.")
    # duplicate: same install and same content already submitted
    pattern = f"*-{inst}-{check}.txt"
    if glob.glob(os.path.join(SUB, pattern)) or glob.glob(os.path.join(SUB, "merged", pattern)):
        reject("Duplicate: this exact export was already submitted. / Duplikat: Dieser Export wurde bereits eingereicht.")
    text = f"PC2|{payload}"
    name = f"issue-{number}-{inst}-{check}.txt"
elif manual:
    m = re.search(r"PC[12]\|[0-9:,;|V]+", body)
    text = m.group(0) if m else ""
    valid = bool(re.fullmatch(r"PC1\|[\d:,;]+", text) or re.fullmatch(r"PC2\|[\d:,;]*\|V\|[\d:,;]*", text))
    if not valid or len(text) > MAX_CHARS:
        reject("No valid PetCompass export string found.")
    name = f"issue-{number}.txt"
else:
    reject("No valid PetCompass export (PC3/PC4) found. Please update PetCompass and export again. / Kein gültiger PetCompass-Export (PC3/PC4) gefunden. Bitte PetCompass aktualisieren und neu exportieren.")

os.makedirs(SUB, exist_ok=True)
with open(os.path.join(SUB, name), "w", encoding="utf-8", newline="\n") as f:
    f.write(text + "\n")
print(f"Stored {len(text)} characters in {name}")
