# Manual validation in WoW Forever

The expected community rates below use the December 10, 2026 Everloot snapshot bundled with DropSense 0.3.0. Use a character with no DropSense history for the initial personal counts. [Bundled Everloot observations](../../DropSense/Data/Drops.lua)

## Other loot with Shift

- [ ] With no matching quest, hover over a living **Elder Gray Bear (2356)**. Press Shift without moving the pointer. Expect one row for each of items 3730, 3702 and 11406, in that order. Their rates are **2/3 (66.7%)**, **1/3 (33.3%)** and **1/3 (33.3%)**. If an ID appears while WoW loads its name, keep Shift held and the pointer still. The localized name should replace the ID on the same row with the same counts. Release Shift and check that all three rows disappear immediately.
- [ ] With **Souvenirs of Death (546)** as your only active collection quest and its objective incomplete, hold Shift over a **Hillsbrad Peasant (2267)**. The skull should appear once in the quest section, followed by all ten other items in a single list. Release Shift and check that the quest section is still visible. Press Shift again and check for the same ten rows.
- [ ] Repeat on the peasant’s corpse before looting it. Toggling Shift should leave the personal count unchanged. On a **Giant Darkfang Spider (4415)**, Shift should add no Everloot list for this snapshot.

## First hover in Durotar

- [ ] Accept **Sting of the Scorpid (789)** from Gornek in Durotar. Check that the quest log shows **0/10** tails.
- [ ] Before combat, hover over a living **Scorpid Worker (3124)** without holding a modifier key. Under **Scorpid Worker Tail**, expect **20/31 (64.5%)** and **No personal loot windows**. In French, expect **20/31 (64,5 %)** and **Aucune fouille personnelle**. Move the pointer away and back twice. The tail should appear once on each hover.
- [ ] With auto-loot off, kill one worker. Before opening its loot, hover over the corpse twice. Expect the same two lines as on the living worker. Open and close its loot and hover over the same corpse. Expect **1/1 (100%)** if a tail appeared or **0/1 (0%)** after an identifiable miss. Leave an item on the corpse if possible, reopen it and check that the denominator stays the same.
- [ ] Repeat with auto-loot enabled. At **9/10**, loot one worker at a time and note your personal counts before each loot. When the tenth tail drops, keep the quest in the log. On that corpse, both personal counts should have increased by one and the Everloot rate should still be **20/31**. Check that the tail is absent on another living worker and on an earlier corpse. If the final corpse is still present after `/reload`, its tooltip should still show the same result.

The client record for quest 789 identifies the required item as 4862. [Quest 789](https://questing.wiki/wow-forever/quests/789/)

## Bear tongues and creeper ichor

- [ ] Accept **Elixir of Suffering (496)** from Apothecary Lydon in Tarren Mill. With **0/10** tongues and **0/1** ichor, hover over a living **Gray Bear (2351)**. The community tongue rate should show **13/41 (31.7%)**. On a **Forest Moss Creeper (2350)**, the ichor rate should show **2/25 (8%)**.
- [ ] On a fresh history, hover over an **Elder Gray Bear (2356)** and a **Giant Darkfang Spider (4415)**. Neither should show a line for this quest. For a discovery test, loot Elder Gray Bears while you still need tongues. Track distinct identifiable corpses. If a tongue appears, close the loot and hover over that corpse. Expect **No data** for Everloot and **1/N** for your sample, including earlier misses. If you still need tongues, check for the same lines on the next living Elder Gray Bear.
- [ ] Collect all **10/10** tongues and hover over another Gray Bear. The tongue line should disappear. If you still need the ichor, its line should still appear on a Forest Moss Creeper.

## Hillsbrad Human Skulls

- [ ] On a Horde character eligible for **Souvenirs of Death (546)**, accept the quest from Deathguard Samsa in Tarren Mill. Check that the log shows **0/30** skulls, then close it. Keep modifier keys released for the first hover.
- [ ] Before combat or looting, hover over a living **Hillsbrad Peasant (2267)** at Hillsbrad Fields. Under **Hillsbrad Human Skull**, expect **20/72 (27.8%)** for Everloot. In French, expect **20/72 (27,8 %)**. Move the pointer away and back twice. Check for exactly one skull name each time.
- [ ] After the first skull, check that the log shows **1/30** and the peasant tooltip still shows **20/72**. At **30/30**, keep the quest in your log and hover over another living peasant. The skull line should disappear. If no other objective matches, only the native tooltip lines should remain.

The quest requires 30 Hillsbrad Human Skulls. [Quest objective and giver](https://www.wowhead.com/forever/quest=546/souvenirs-of-death)

## Empty and unrelated loot windows

- [ ] While you still need an item, note your personal rate on a corpse. Target that same corpse and keep the pointer over it. If the loot window opens with no items or money, closing it should increase only the denominator by one, even if the corpse immediately loses its loot sparkle. For example, **5/9 (55.6%)** should become **5/10 (50%)**. Reopening the same corpse or killing another creature without looting it should leave the count unchanged.
- [ ] Repeat with two different lootable corpses under the pointer and target while the slotless window opens. Check that neither receives a miss. Try opening a bag, fishing and skinning beside a corpse. These actions should leave its personal counts unchanged.

## Diagnose a missing line at 0/30

If the skull line is missing on the first hover, target the same peasant. Run these commands to check the creature ID, whether the quest is active and which objective fields the client returns.

```text
/dump UnitGUID("target"), UnitIsDeadOrGhost("target")
/dump GetBuildInfo(), GetLocale(), C_QuestLog.IsOnQuest(546)
/dump C_QuestLog.GetQuestObjectives(546)
```

The sixth field of the GUID should be 2267. The log should return one objective of type `item` with localized text, `numFulfilled=0`, `numRequired=30` and `finished=false`.

To test the required-item link separately at 0/30, run `/dump GetQuestLogItemLink("required", 1, 546)`. Record the link, `nil` or the error message. A matching link contains `item:3692`. Quest 546 has a bundled item mapping that works independently of this check.
