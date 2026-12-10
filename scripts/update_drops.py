"""Rebuild the bundled Lua table from a complete public Everloot rollup."""
import json
import os
import re
import shlex
import sys
from functools import partial
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError
from urllib.parse import urljoin, urlsplit
from urllib.request import Request, urlopen


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "DropSense" / "Data" / "Drops.lua"
ENDPOINT = "https://everloot.app/api/rollups/drops"
FIRST = ENDPOINT + "?limit=500"
AUDIT_NPCS = (2356, 4415)


class SnapshotChanged(ValueError):
    """Two pages describe different revisions of the rollup."""


def read_api_key():
    key = os.environ.get("EVERLOOT_API_KEY")
    if key is None:
        try:
            lines = (ROOT / ".env").read_text(encoding="utf-8-sig").splitlines()
        except FileNotFoundError:
            return ""
        key = ""
        for line in lines:
            name, separator, value = line.partition("=")
            if separator and name.strip() == "EVERLOOT_API_KEY":
                words = shlex.split(value, comments=True)
                if len(words) > 1:
                    raise ValueError("Expected one token for EVERLOOT_API_KEY in .env.")
                key = words[0] if words else ""
    key = key.strip()
    if key and not re.fullmatch(r"[!-~]+", key):
        raise ValueError("Invalid EVERLOOT_API_KEY. Expected a single ASCII token without whitespace.")
    return key


def fetch(url, api_key=""):
    request = Request(url, headers={"Accept": "application/json", "User-Agent": "DropSense/0.1.0",
                                    "Cache-Control": "no-cache"})
    if api_key:
        # urllib drops this header on redirects. Each validated next page gets its own request.
        request.add_unredirected_header("Authorization", f"Bearer {api_key}")
    try:
        with urlopen(request, timeout=30) as response:
            return json.load(response)
    except HTTPError as error:
        if api_key and error.code in (401, 403):
            raise OSError(f"Everloot denied access (HTTP {error.code}). Check EVERLOOT_API_KEY.") from None
        if error.code != 429:
            raise
        delay = error.headers.get("Retry-After", "")
        advice = f"Retry in {delay} seconds." if delay.isdecimal() else "Retry later."
        raise OSError(f"Everloot rate limit reached (HTTP 429). {advice}") from error


def integer(value, minimum=0):
    if type(value) is not int or value < minimum:
        raise ValueError(f"invalid integer {value!r} (minimum {minimum})")
    return value


def comment(value):
    if not isinstance(value, str) or not value.strip() or len(value.splitlines()) != 1:
        raise ValueError("invalid metadata")
    return value


def download(read, first=FIRST):
    creatures, measured = {}, {}
    offset, rates_read = 0, 0
    url, snapshot = first, None
    seen_urls = set()
    while True:
        if url in seen_urls or urlsplit(url)._replace(query="", fragment="").geturl() != ENDPOINT:
            raise ValueError("unexpected next URL or pagination loop")
        seen_urls.add(url)
        page = read(url)
        if page["unreachable"] is not False or page.get("stats", {}).get("unreachable"):
            raise ValueError("Everloot reports unreachable storage")
        rates, zeros = page["rates"], page["measuredZeros"]
        if not isinstance(rates, list) or not isinstance(zeros, list) or page["offset"] != offset:
            raise ValueError("invalid page or unexpected offset")
        total, rate_total = integer(page["total"]), integer(page["totalRates"])
        credit = comment(page["attribution"]["credit"])
        if "CC BY-SA 4.0" not in credit:
            raise ValueError("unexpected data licence")
        stamp = comment(page["dataAsOf"]) if page["dataAsOf"] is not None else "undated"
        signature = {"dataAsOf": stamp, "total": total, "totalRates": rate_total, "credit": credit}
        if snapshot is not None and snapshot != signature:
            changes = ", ".join(f"{key}: {snapshot[key]!r} -> {value!r}"
                                for key, value in signature.items() if snapshot[key] != value)
            raise SnapshotChanged(f"Everloot snapshot changed at offset {offset} ({changes}).")
        snapshot = signature
        for row in rates:
            npc = row.get("sourceNpcId")
            if not npc and row.get("sourceObjectId"):
                continue
            npc = integer(npc, 1)
            item = integer(row["itemId"], 1)
            windows, hits = integer(row["kills"], 1), integer(row["drops"], 1)
            if hits > windows or row.get("sourceObjectId"):
                raise ValueError(f"invalid observation on NPC {npc}")
            denominator, items = creatures.setdefault(npc, (windows, {}))
            if denominator != windows or item in items:
                raise ValueError(f"conflicting or duplicate observation on NPC {npc}")
            items[item] = hits
        for row in zeros:
            if row.get("sourceNpcId") in AUDIT_NPCS:
                measured[row["sourceNpcId"]] = integer(row["kills"], 1)
        rates_read += len(rates)
        consumed = len(rates) + len(zeros)
        offset += consumed
        following = page["next"]
        if following is None:
            if offset != total or rates_read != rate_total:
                raise ValueError("incomplete rollup")
            return creatures, measured, stamp, credit
        if not isinstance(following, str) or not following or not consumed or offset >= total:
            raise ValueError("invalid continuation")
        url = urljoin(url, following)


def update(output=OUTPUT, read=None):
    api_key = read_api_key()
    first = ENDPOINT + "?limit=5000" if api_key else FIRST
    if read is None:
        read = partial(fetch, api_key=api_key)
    try:
        creatures, measured, stamp, credit = download(read, first)
    except SnapshotChanged as error:
        print(f"{error} Discarding these pages and restarting once from page 1.", file=sys.stderr)
        creatures, measured, stamp, credit = download(read, first)
    lines = [f"-- {credit}", f"-- {FIRST} | dataAsOf: {stamp}",
             "-- Layout: windows, itemID, windowsWithItem, ...", "local _, ns = ...", "ns.drops = {"]
    for npc, (windows, items) in sorted(creatures.items()):
        fields = [str(windows)]
        for item, hits in sorted(items.items()):
            fields.extend((str(item), str(hits)))
        lines.append(f"    [{npc}]={{{','.join(fields)}}},")
    lines.append("}")
    tmp = None
    try:
        with NamedTemporaryFile(mode="w", encoding="utf-8", newline="\n", dir=output.parent,
                                delete=False) as out:
            tmp = Path(out.name)
            out.write("\n".join(lines) + "\n")
        os.replace(tmp, output)
    finally:
        if tmp is not None:
            tmp.unlink(missing_ok=True)
    return creatures, measured, stamp


if __name__ == "__main__":
    try:
        creatures, measured, stamp = update()
    except (OSError, KeyError, TypeError, ValueError) as error:
        sys.exit(f"Import interrupted. Previous database preserved. {error}")
    print(f"{len(creatures)} NPCs, data as of {stamp}.")
    for npc in AUDIT_NPCS:
        if npc in creatures:
            windows, items = creatures[npc]
            print(f"NPC {npc}:", ", ".join(f"item {i}: {n}/{windows}" for i, n in sorted(items.items())))
        elif npc in measured:
            print(f"NPC {npc}: {measured[npc]} recorded empty windows.")
        else:
            print(f"NPC {npc}: no published row in this snapshot.")
