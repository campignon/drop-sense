# DropSense 0.3.0

Hover over a creature or its corpse in World of Warcraft Forever to see which items you still need from it. Each item appears once, even when two quests require it. **Everloot · All loot windows** shows how often the community saw it on that creature. **You · While needed** shows how often this character saw it while a quest still required it. Both lines appear without a modifier key.

## Installation

Extract **DropSense-0.3.0.zip** into `World of Warcraft/_forever_/Interface/AddOns/`. Check that `AddOns/DropSense/DropSense.toc` is in place, then type `/reload` in game. DropSense supports the English and French WoW Forever clients, interface 16001.

## Other loot with Shift

Hold **Shift** while hovering over a creature or its corpse to see the full list of other items Everloot has recorded on that NPC, even with no active quest. Each item takes one line with its community count and percentage. The most frequently observed items appear first. Items already in the quest section appear only there. Release Shift to close the list.

DropSense reads localized item names from the WoW client. If a name is missing when you hold Shift, DropSense asks WoW to load it. The row shows the item ID until the name arrives, then updates under the pointer. The drop counts and percentages come from the bundled Everloot data. [WoW Forever item API](https://wowaddons.gg/forever-api/C_Item)

## Your personal sample

A newly killed creature shows the same rates it showed alive. When its loot window closes, its tooltip updates. A corpse counts once for each identifiable item you still needed when you opened its loot. A stack counts as one success, even if you leave it on the corpse.

Once your active quests need no more copies, the item disappears from living creatures’ tooltips. You can still read the final rate on the corpse that supplied the item if DropSense can identify it. With area loot, that requires a single corpse to be the source of the item.

An Everloot match appears on the first hover, even with an empty personal history. If Everloot has no rate for a creature and item, the first personal sighting establishes the match. For example, four eligible misses followed by one sighting give **Everloot · All loot windows — No data** and **You · While needed — 1/5 (20%)**. Until either source establishes the match, the tooltip stays as it was. A known pair with no personal sample shows **No personal loot windows**. Four observed misses on a known pair show **0/4 (0%)**.

DropSense reads creature GUIDs from individual loot slots and snapshots objectives before auto-loot can complete them. It counts an empty loot window when it can identify a single lootable corpse. Unopened kills, ambiguous windows and unreadable loot are skipped. The history is saved per character on this computer across sessions. [Loot events](https://wowaddons.gg/forever-api/C_Loot) · [Loot sources by slot](https://warcraft.wiki.gg/wiki/API:GetLootSourceInfo)

## Loot data in this release

The ZIP covers **2,000 NPCs and 7,889 NPC/item pairs** from the Everloot snapshot for **December 10, 2026 at 05:31 UTC**. An NPC counts toward coverage if at least one loot window for that NPC contained an observed item. [Everloot drop feed](https://everloot.app/api/rollups/drops?limit=500)

For **Elixir of Suffering (496)**, the quest log asks for ten Gray Bear Tongues (3476) and one Creeper Ichor (3477).

| NPC | Everloot observations | Tooltip for quest 496 with a fresh personal history |
|---|---|---|
| Elder Gray Bear (2356) | Three loot windows. Items 3702 (1/3), 3730 (2/3) and 11406 (1/3). | No tongue line. |
| Giant Darkfang Spider (4415) | No entry in the bundled snapshot. | No ichor line. |
| Gray Bear (2351) | Gray Bear Tongue in 13 of 41 loot windows. | **13/41 (31.7%)** while you still need tongues. |
| Vicious Gray Bear (2354) | Gray Bear Tongue in 5 of 34 loot windows. | **5/34 (14.7%)** while you still need tongues. |
| Forest Moss Creeper (2350) | Creeper Ichor in 2 of 25 loot windows. | **2/25 (8%)** while you still need ichor. |

You can also test the first hover with either of these quests. [In-game validation checklist](docs/testing/manual-validation.md)

| Quest | NPC and item | Expected rate in this release |
|---|---|---|
| Sting of the Scorpid (789) | Scorpid Worker (3124), Scorpid Worker Tail (4862) | **20/31 (64.5%)** |
| Souvenirs of Death (546) | Hillsbrad Peasant (2267), Hillsbrad Human Skull (3692) | **20/72 (27.8%)** |

In Everloot’s **13/41**, the first number counts loot windows that contained the item, once per window. The second counts all eligible windows recorded for that creature, including those where the item did not drop. Contributors may have been at different stages of the quest. [Everloot methodology](https://everloot.app/methodology) · [Data attribution and license](DropSense/Data/NOTICE.txt)

## How DropSense identifies items before the first drop

The documented return value of `C_QuestLog.GetQuestObjectives(questID)` includes the objective type, localized text, completion flag, and current and required counts. It has no item ID field. [WoW Forever quest log API](https://wowaddons.gg/forever-api/C_QuestLog)

DropSense includes the requirements for **922 quests** from quest records in the French Forever client, build **1.60.1.71309**. It stores only quest IDs, item IDs and required quantities. Quest 546 requires 30 skulls (3692). Quest 496 requires ten tongues (3476) and one ichor (3477).

When the quest log changes, DropSense checks that the quest is active and that all its objectives match the stored requirements. Distinct required quantities identify the items even if the objectives appear in a different order. DropSense keeps the items you still need and uses the quest log for their localized names. This works with an empty item cache.

For an objective without a matching template, DropSense reads the item ID from a link in the objective text, if available. Otherwise, it accepts a link from `GetQuestLogItemLink("required", …)` only when the item name matches the objective. If neither provides a usable link, DropSense skips that objective. [How to inspect the links for an active quest](docs/testing/manual-validation.md#diagnose-a-missing-line-at-030)

## Update the data and build the ZIP

Run these commands from the repository root with Python 3.9 or later.

```sh
python scripts/update_drops.py
python scripts/package.py
```

For regular imports, copy `.env.example` to `.env` in the repository root and paste your free Everloot key after `EVERLOOT_API_KEY=`. Git ignores this local file. Only the offline importer reads it. [Example file](.env.example) · [Everloot API keys](https://everloot.app/docs/api/keys)

The importer requests 5,000 rows per page with a key or 500 anonymously. For automation, set the `EVERLOOT_API_KEY` environment variable. It takes precedence over `.env`, including when explicitly set to an empty value for anonymous access.

The importer follows Everloot’s `next` links and replaces the Lua table only after it verifies the last page and the totals. If the snapshot date, totals or attribution change between pages, it reports which fields changed, discards the partial download and starts once more from page one. If the second attempt also spans two snapshots, run the command again later. An incomplete import, an HTTP error or an `unreachable` response leaves the previous file intact. On HTTP 429, the importer prints the retry delay if Everloot supplies one. [Everloot API reference](https://everloot.app/docs/api/rollups-drops)

The packaging script includes the files listed in the TOC and the data notice.

The quest-to-item table is included in the ZIP. To regenerate it from the quest cache for the same client build, run `python scripts/read_quest_items.py "path/to/questcache.wdb"`. Coverage depends on which quest records that cache contains. The extractor accepts quests whose objectives are all supported collection objectives with distinct required quantities. Everloot supplies all bundled loot observations.

## Tests

Run the regression tests with Python and Lua 5.1.

```sh
python -B -m unittest discover -s Tests
lua Tests/run.lua frFR
lua Tests/run.lua enUS
```
