# Manual validation in WoW Forever

## First hover in Durotar

- [ ] Accept **Sting of the Scorpid (789)** from Gornek in Durotar. Check that the quest log shows **0/10** tails.
- [ ] Before combat, hover over a living **Scorpid Worker (3124)** without holding a modifier key. With this release, the English tooltip should show **Scorpid Worker Tail — 64.5% (20/31)**. On a French client, expect **Queue de scorpide ouvrier — 64,5 % (20/31)**. Move the pointer away and back twice. The tail should appear once on each hover.
- [ ] Repeat at **1/10** and again at **10/10**, before turning in the quest. At 1/10, the tooltip should still show **20/31**. At 10/10, the tail line should disappear.

The client record for quest 789 identifies the required item as 4862. [Quest 789](https://questing.wiki/wow-forever/quests/789/) · [Bundled Everloot observations](../../DropSense/Data/Drops.lua)

## Bear tongues and creeper ichor

- [ ] Accept **Elixir of Suffering (496)** from Apothecary Lydon in Tarren Mill. With **0/10** tongues and **0/1** ichor, hover over a living **Gray Bear (2351)**. The tongue line should show **26.1% (6/23)**. On a **Forest Moss Creeper (2350)**, the ichor line should show **16.7% (1/6)**.
- [ ] Hover over an **Elder Gray Bear (2356)** and then a **Giant Darkfang Spider (4415)**. Neither tooltip should show a line for this quest.
- [ ] Collect all **10/10** tongues and hover over another Gray Bear. The tongue line should disappear. If you still need the ichor, its line should still appear on a Forest Moss Creeper.

## Hillsbrad Human Skulls

- [ ] On a Horde character eligible for **Souvenirs of Death (546)**, accept the quest from Deathguard Samsa in Tarren Mill. Check that the log shows **0/30** skulls, then close it. Keep modifier keys released for the first hover.
- [ ] Before combat or looting, hover over a living **Hillsbrad Peasant (2267)** at Hillsbrad Fields. With this release, the English tooltip should show **Hillsbrad Human Skull — 27.8% (20/72)**. On a French client, expect **Crâne d'humain d'Hillsbrad — 27,8 % (20/72)**. Move the pointer away and back twice. Check for exactly one skull line each time.
- [ ] After the first skull, check that the log shows **1/30** and the peasant tooltip still shows **20/72**. At **30/30**, keep the quest in your log and hover over another living peasant. The skull line should disappear. If no other objective matches, only the native tooltip lines should remain.

The expected counts are from the December 7, 2026 release. They may change after a later import. [Everloot observations](https://everloot.app/database/drops) · [Quest objective and giver](https://www.wowhead.com/forever/quest=546/souvenirs-of-death)

## Diagnose a missing line at 0/30

If the skull line is missing on the first hover, target the same peasant. Run these commands to check the creature ID, whether the quest is active and which objective fields the client returns.

```text
/dump UnitGUID("target"), UnitIsDeadOrGhost("target")
/dump GetBuildInfo(), GetLocale(), C_QuestLog.IsOnQuest(546)
/dump C_QuestLog.GetQuestObjectives(546)
```

The sixth field of the GUID should be 2267. The log should return one objective of type `item` with localized text, `numFulfilled=0`, `numRequired=30` and `finished=false`.

To test the required-item link separately at 0/30, run `/dump GetQuestLogItemLink("required", 1, 546)`. Record the link, `nil` or the error message. A matching link contains `item:3692`. Quest 546 has a bundled item mapping that works independently of this check.
