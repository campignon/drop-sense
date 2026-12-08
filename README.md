# DropSense 0.1.0

Hover over a living creature in World of Warcraft Forever to see which items it can drop for your active quests. The native tooltip shows each item you still need, the percentage of recorded Everloot windows that contained it, and the counts behind that percentage. If two quests require the same item, it appears once.

## Installation

Extract [DropSense-0.1.0.zip](dist/DropSense-0.1.0.zip) into `World of Warcraft/_forever_/Interface/AddOns/`. Check that `AddOns/DropSense/DropSense.toc` is in place, then type `/reload` in game. DropSense supports the English and French WoW Forever clients, interface 16001.

## Loot data in this release

The ZIP covers **1,904 NPCs and 7,295 NPC/item pairs** from the Everloot snapshot for **December 7, 2026 at 18:51 UTC**. The import read every page of the feed. An NPC counts toward coverage if at least one loot window for that NPC contained an observed item. [Everloot drop feed](https://everloot.app/api/rollups/drops?limit=500)

For **Elixir of Suffering (496)**, the quest log asks for ten Gray Bear Tongues (3476) and one Creeper Ichor (3477).

| NPC | Everloot observations | Tooltip for quest 496 |
|---|---|---|
| Elder Gray Bear (2356) | Three loot windows. Items 3702 (1/3), 3730 (2/3) and 11406 (1/3). | No tongue line. |
| Giant Darkfang Spider (4415) | No published entry for this NPC. | No ichor line. |
| Gray Bear (2351) | Gray Bear Tongue in 6 of 23 loot windows. | **26.1% (6/23)** while you still need tongues. |
| Vicious Gray Bear (2354) | Gray Bear Tongue in 5 of 34 loot windows. | **14.7% (5/34)** while you still need tongues. |
| Forest Moss Creeper (2350) | Creeper Ichor in 1 of 6 loot windows. | **16.7% (1/6)** while you still need ichor. |

You can also test the first hover with either of these quests. [In-game validation checklist](docs/testing/manual-validation.md)

| Quest | NPC and item | Expected rate in this release |
|---|---|---|
| Sting of the Scorpid (789) | Scorpid Worker (3124), Scorpid Worker Tail (4862) | **64.5% (20/31)** |
| Souvenirs of Death (546) | Hillsbrad Peasant (2267), Hillsbrad Human Skull (3692) | **27.8% (20/72)** |

In **6/23**, the first number counts loot windows that contained the item, once per window. The second counts all eligible windows recorded for that creature, including those where the item did not drop. Everloot does not establish whether contributors still needed the item when it failed to drop, so the tooltip says **Quest loot · All loot windows**. It rounds the percentage and shows both counts exactly. [Everloot methodology](https://everloot.app/methodology) · [Data attribution and license](DropSense/Data/NOTICE.txt)

## How DropSense identifies items before the first drop

The documented return value of `C_QuestLog.GetQuestObjectives(questID)` includes the objective type, localized text, completion flag, and current and required counts. It has no item ID field. [WoW Forever quest log API](https://wowaddons.gg/forever-api/C_QuestLog)

DropSense includes the requirements for **922 quests** from quest records in the French Forever client, build **1.60.1.71309**. It stores only quest IDs, item IDs and required quantities. Quest 546 requires 30 skulls (3692). Quest 496 requires ten tongues (3476) and one ichor (3477).

When the quest log changes, DropSense checks that the quest is active and that all its objectives match the stored requirements. Distinct required quantities identify the items even if the objectives appear in a different order. DropSense keeps the items you still need and uses the quest log for their localized names. This works with an empty item cache.

For other quests, DropSense can use an item link in the objective text or a required-item link whose name matches the objective exactly. Two items can share a name, so DropSense requires an item ID tied to the quest. Whether `GetQuestLogItemLink("required", …)` returns a usable link before the first drop still needs testing in Forever. [Quest log item link API](https://warcraft.wiki.gg/wiki/API_GetQuestLogItemLink)

The Lua tests simulate the first hover and objective completion in English and French. Validation on a logged-in character is still pending. [In-game validation checklist](docs/testing/manual-validation.md)

## Update the data and build the ZIP

Run these commands from the repository root with Python 3.9 or later.

```sh
python scripts/update_drops.py
python scripts/package.py
```

The importer follows Everloot’s `next` links to the last page, checks the totals and replaces the Lua table atomically. An HTTP error, an `unreachable` response, a snapshot that changes during import or a missing page leaves the previous file intact. The packaging script includes the files listed in the TOC and the data notice. [Everloot API reference](https://everloot.app/docs/api/rollups-drops)

The quest-to-item table is included in the ZIP. To regenerate it from the quest cache for the same client build, run `python scripts/read_quest_items.py "path/to/questcache.wdb"`. Coverage depends on which quest records that cache contains. The extractor accepts quests whose objectives are all supported collection objectives with distinct required quantities. All loot observations come from Everloot.

## Tests

Run the regression tests with Python and Lua 5.1.

```sh
python -B -m unittest discover -s Tests
lua Tests/run.lua frFR
lua Tests/run.lua enUS
```
