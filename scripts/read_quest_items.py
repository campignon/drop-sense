"""Export unambiguous collection objectives from a Forever 71309 questcache.wdb.

Only template IDs and quantities are exported. No quest text or character state.
"""
import struct
import sys
from pathlib import Path

OUTPUT = Path(__file__).resolve().parents[1] / "DropSense" / "Data" / "QuestItems.lua"


def requirements(record):
    if len(record) < 543:
        return
    count = struct.unpack_from("<I", record, 436)[0]
    start, stride = 488, 43
    end = start + stride * count
    if not count or end + 12 > len(record):
        return
    items = {}
    for i in range(count):
        at = start + i * stride
        objective, kind, slot, item, amount = struct.unpack_from("<IIbii", record, at)
        # Only the fixed, visible, undescribed ITEM records inspected in 71309.
        # Skip records with other layouts instead of guessing where the next begins.
        if not objective or kind != 1 or slot != i or item <= 0 or amount <= 0:
            return
        if amount in items or record[at + 33:at + stride] != bytes(9) + b"\x80":
            return
        items[amount] = item
    # Check that the fixed block ends at a plausible localized title boundary.
    size = int.from_bytes(record[end:end + 2], "big") >> 7
    title = record[end + 12:end + 12 + size]
    if not size or len(title) != size:
        return
    try:
        if not title.decode("utf-8").isprintable():
            return
    except UnicodeDecodeError:
        return
    return items


def extract(blob):
    if blob[:4] != b"TSQW" or struct.unpack_from("<I", blob, 4)[0] != 71309:
        raise ValueError("unrecognized Forever WDB build")
    offset, result = 24, {}
    while offset < len(blob):
        quest, size = struct.unpack_from("<II", blob, offset)
        offset += 8
        if (quest, size) == (0, 0) and offset == len(blob):
            break
        record = blob[offset:offset + size]
        if len(record) != size or size < 4 or struct.unpack_from("<I", record)[0] != quest:
            raise ValueError("invalid WDB record")
        offset += size
        items = requirements(record)
        if items:
            result[quest] = items
    return result


if __name__ == "__main__":
    quests = extract(Path(sys.argv[1]).read_bytes())
    if not quests:
        sys.exit("No supported quest templates found.")
    lines = ["-- Blizzard Forever 1.60.1.71309 questcache.wdb; generated offline.",
             "-- Each row contains pairs of distinct required quantity and item ID.",
             "local _, ns = ...", "ns.questItems = {"]
    for quest, items in sorted(quests.items()):
        fields = ",".join(f"{n},{item}" for n, item in sorted(items.items()))
        lines.append(f"    [{quest}]={{{fields}}},")
    OUTPUT.write_bytes(("\n".join(lines + ["}", ""])).encode("ascii"))
    print(f"{len(quests)} quest templates")
