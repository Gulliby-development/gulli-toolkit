<p align="center"><img src="icon.png" width="96" alt=""></p>

# Gulli-MobFinder

Type the mobs you look for. When one of them shows its nameplate, you hear a sound.

<p align="center"><img src="window.png" alt="The window" width="400"> <img src="card.png" alt="The card when a mob is found" width="400"></p>

## Features

- **Add a mob with one click.** Hold **Alt** and click a mob or its corpse: it goes on the list, and a notice with **Undo** shows. Or right-click the target's portrait and choose **Look for this mob**.
- **A list of mobs.** Type a name, take your target, or press **Zone rares** to add every rare of the zone you are in. A part of the name is enough, and the case does not matter (also in Russian); a mob taken from your target is looked for by its whole name. Each mob on the **Mobs** page has its own switch and shows how often and where it was found.
- **Quest mobs in one click.** With Auto Quest on, the **Mobs** page lists the quest mobs near you that your quest mob button looks for. Press **Add** beside one, or **Add all**.
- **Dungeon rares by themselves.** With Dungeon Journal's run tracker on, the rare mobs of the dungeon you enter go into the list by themselves (one chat line says which). A rare you take off the list stays off.
- **Zone rares in every language.** Rares are found by their game id, so the list works in any client language.
- **A card when a mob is found.** It shows the portrait, name, level and rare or elite, with your Target key on the button. **Target** takes the mob as your target, **Tell group** writes where it is in the group chat (in a fight in a dungeon the game does not let addons write there, so the line waits in your chat box: press Enter), **Pin** puts a pin on the map. The card closes itself after 30 seconds. Place it in **Unlock frames** in `/gulli`.
- **A key for Target.** Bind one key in the window (a mouse wheel or a middle or side mouse button works too); it targets the last mob found.
- **Not only nameplates.** Your target, your mouseover and the group's targets count too, so it finds a mob even when its nameplate is hidden. Rare icons on the minimap count as well.
- **No false alarms.** Players' pets and mobs another player already tagged do not count. The same mob alerts again only after a minute.
- **Pick a sound.** Raid warning, ready check, alarm clock and more. It plays even when game effects are muted. It can repeat until you look, for waiting on a rare.
- **Four settings, no more.** The sound, the Target key, repeating the sound, and flashing screen edges. Everything else just works.
- **Found history.** The last 50 finds with the zone and the time. **Pin** shows the place on the map.
- **Shared with the group.** Group members with Mob Finder hear about your finds, and you about theirs. Nothing is written in the chat.
- Works alone, or as a module of **Gulli Toolkit**. The Toolkit home page shows how many mobs it looks for.
- Speaks English, Deutsch, Español, Français, Polski, Português, Русский and 中文 (it follows the game language).

## Install

Install it in [Runeloader](https://github.com/Gulliby-development/runeloader): search for **Gulli-MobFinder** and press **Install**. Or download the zip from the releases and unpack it into `Interface/AddOns`.

Open the window with `/gmf` or from the addon menu at the minimap.

## FAQ

**Why does it not find a mob I can see?**
The game makes a nameplate only for a mob that is close enough and only when nameplates are on. The addon turns on enemy nameplates for you. A friendly NPC needs friendly nameplates (Options, Interface, Nameplates).

**Does it work in dungeons?**
Yes, for rares. Inside a dungeon or raid every rare mob alerts by itself, even if it is not on your list: the sound, the flashing screen edges and the card. Sometimes the game hides the mob's name there; then the card says "Rare" and has no Target button. Normal mobs you typed by part of a name cannot be found inside, since the game hides their names.

**Can it target the mob for me?**
Yes, with one click or key press: press **Target** on the card or your Target key. The game does not let an addon target on its own. In combat the button keeps the mob from before the fight and takes the new one after it.

<details>
<summary>Slash commands</summary>

- `/gmf` opens the window.
- `/gmf on`, `/gmf off` switch the search.
- `/gmf add <name>` adds a name, `/gmf target` adds your target.
- `/gmf rares` adds the rares of your zone.
- `/gmf list` shows the list, `/gmf clear` empties it.

</details>

<details>
<summary>How it works</summary>

A timer (`C_Timer.NewTicker`) runs every 2 seconds and reads `C_NamePlate.GetNamePlates()`. For each plate it reads `UnitName` of the plate's unit and compares it with the list. `NAME_PLATE_UNIT_ADDED` runs the same check at once. Dead mobs do not count. On WoW 12 a creature's name can be a secret value (in instances): the addon checks `issecretvalue` first and skips such a plate instead of raising an error. Inside a party or raid instance every unit whose `UnitClassification` is `rare` or `rareelite` is a find, also when its name and GUID are secret (the classification never is). The sound plays with `PlaySound(id, "Master")`. It also reads `target`, `mouseover` and `partyNtarget`, and `C_VignetteInfo` for minimap rares. Zone rares come from `Data.lua`, built by `tools/mobfinder/build_data.py` from the QuestieDB Forever data; they are matched by the npc id in the unit GUID. The **Target** button is a `SecureActionButtonTemplate` button with a `/targetexact` macro, changed only out of combat. Shared finds go over the addon prefix `GulliMF`.

</details>
