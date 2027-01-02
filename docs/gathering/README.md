<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Gathering</h1>

<p align="center"><b>Herbs, ore and skins: where to go at your skill, and a loop that takes you there.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Gathering-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window: zones on the left, the loop of the chosen zone on the right" width="760"></p>

---

You ride through a zone and hope for a yellow dot. Gathering knows where herbs and ore grow. It picks the zone that is best for you now and leads you from place to place.

## Features

- **Where to go.** All zones in one list, the best one first. Pick what counts: skill points, gold per hour, or what your route in Craft Profit and your goals in Farm Tracker still need.
- **A loop for every zone.** Each zone has ready loops for herbs, for ore and for both. You see how many places a loop has and how long one round takes. Untick a herb or an ore you do not want, and the loop leaves its places out: their marks go from the maps and the ground, and so do the detours made only for them.
- **Lead me.** The addon starts at the nearest point of the loop. A small panel shows the next place, how far it is and what grows there. The game's own waypoint stands on it. You can turn the loop around, skip a place, and leave the loop for a while: the panel shows the way back. If you come right by a later place, it leads you there first. At a place with several spots it leads to the nearest one.
- **Your skill in colours.** Every place shows if it gives skill always, often, rarely or never. The mark has a shape too, not only a colour. What you cannot gather yet stays hidden until you ask for it.
- **On both maps.** The places and the loop are on the zone map and at the minimap. At the minimap and on the farm map a place is an empty ring, so the game's yellow dot shows inside it when something grows there. A small bar of icons in the top right corner of the zone map shows or hides herbs, ore, the loop and what is above your skill. A place you gathered a moment ago stays pale (unless another one right beside it is still open) and out of the loop for ten minutes.
- **Gold per hour.** The number counts all that a round brings: the herb or ore, the side herbs such as Swiftthistle, gems, stones and the scarce materials, each by its chance and its auction price. Your rank in the Legacy talent **Bountiful Harvest** counts too. The tooltip of a zone shows what the sum is made of, and the tooltip of a herb or vein shows its loot.
- **On the ground.** With the extra download **Gulli Gathering Ground**, the loop is a line of gold dots on the ground in front of you. Places near you get a ring and a light in the colour of your skill, and the one you are led to has its price above. A blue way leads to the nearest place where something stands right now, and only when **What grows now** has seen it there. With **Lead me** on, a green way leads back to the loop when you left it. Each part has its own switch.
- **Light on the target.** Run up to an herb or a vein and it glows in the colour of your skill: orange, yellow, green, grey, or red when your skill is too low. Beside it stand the key that gathers it, its name and the skill it asks for. A small mark says the same as the colour: two arrows, one arrow, a dash, a padlock. Too far away, it also says how far. Turn your back to it and the light stays on it; where nothing can be drawn in the world, an arrow at your feet points to it. It is on from the start and works without Gulli Toolkit.

  ![A herb with the light and its label](light.png)
- **Sound for what you gather.** Off at first, in **Settings**. A blue flash and a sound when a herb or vein you gather now comes into reach. Each one rings once, and what you left out of the loop stays quiet.
- **Directions in caves.** Where nothing can be drawn on the ground, a thin circle round your feet points to the nearest places, each with its distance.
- **What grows now.** The addon can ask the minimap which of the known places have something standing at this moment. Those get a white glow on both maps, the circle points there first, and the blue way on the ground leads only to them. On a loop you are led to such a place beside it at once, and then back to the loop. Places it saw empty lose their ring on the ground for a while, and the loop skips stops where all is empty. It cannot look while you hold a mouse button, so run with the keys or autorun. It is on from the start. Your minimap may flicker for a moment while it looks. If that disturbs you, turn it off in **Settings**, **Finding**.
- **Farm map.** A key you set in Settings makes the minimap big and see-through, in the middle of the screen, so you see the road and the dots at once. It can open by itself when you mount. In a fight it hides or fades. A small cross closes it.
- **Find Herbs and Find Minerals in turn.** The game can only search for one of them at a time. If you have both professions, the addon can change between them while you ride. This is off at first, because each change takes a global cooldown.
- **Short reminders.** The search went off after a death. A trainer can teach you the next rank. And, when you switch it on, a looted body near you can be skinned. Each one has its own switch.
- **A guide book.** Every herb and ore with the skill it needs, its price and the zones where it grows most.
- **Tooltips.** A herb, an ore or a beast in the world shows the skill it needs and how many of its items you still want.

<p align="center"><img src="book.png" alt="The guide book: every herb and ore, and where it grows most" width="760"></p>

<p align="center"><img src="next.png" alt="The panel with the next places on the loop" width="300"></p>

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Gathering comes with it.

**By hand:** download `Gulli-Gathering-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

**Drawing on the ground** needs one more download, `Gulli-GatheringGround-<version>-forever.zip`, from the same page. It is about 54 MB, and 105 MB on the disk, because it holds the height of the land. It rarely changes. Runeloader installs it with the toolkit. Everything else works without it.

## How to use it

1. Type `/ggt`. The zones that suit your skill are on the left.
2. Click a zone. The map shows its loop.
3. Press **Lead me** and follow the panel. **Stop** ends it.

Commands: `/ggt` opens the window, `/ggt lead` leads along the best loop of your zone, `/ggt stop` ends it, `/ggt farm` opens the farm map.

## FAQ

<details>
<summary><b>I am at the place and nothing is there.</b></summary>

The map shows places where a herb or an ore can grow. Not all of them have something at the same moment, and another player may have been faster. The game's yellow dot on the minimap shows what stands there now: look for a ring with a yellow dot inside. Or turn on **What grows now** in **Settings**: such places then get a white glow.
</details>

<details>
<summary><b>"What grows now" does nothing, or my minimap flickers.</b></summary>

The line **Right now** in **Settings** says what it waits for. It needs Find Herbs or Find Minerals on, a mouse that rests with no button held, and no fight. It waits in a town, in flight, in gamepad mode, with a rotating minimap and while the farm map is open. To look at a place, the addon moves the minimap away for a split second and shows a picture of it meanwhile, so you may see a short flicker. If that disturbs you, turn it off: everything else works without it. A game update can close this way at any time. The line then says so.
</details>

<details>
<summary><b>Can I try it without Herbalism or Mining?</b></summary>

Yes. Turn on **Settings**, **Without the profession**. Herbs and ore then show on the maps, on the ground and with the light on them, also for a character who has not learned to gather them. You do not need Find Herbs or Find Minerals for this. The light is red, since you cannot gather them yet. The switch is off from the start.

</details>

<details>
<summary><b>Does the light change my game settings?</b></summary>

Yes, while it is on. The game must mark the thing in front of you, so the addon turns on a few settings for interacting. Your own values come back when you turn off **Light on the target**, and when you leave the game.
</details>

<details>
<summary><b>Nothing is drawn on the ground.</b></summary>

Open **Settings** and look at **Ground data**. If it says **Not installed**, you need the extra download. If it says **Waits**, you track a quest or a marker on the map: without a loop the addon leaves them alone, so stop tracking them or press **Lead me**. In caves, dungeons and on some steep places nothing is drawn, because the addon is not sure how high the ground is. While it draws, it uses the game's own waypoint. Your waypoint and your tracked quest come back when it stops.
</details>

<details>
<summary><b>Does the ground data slow the game down?</b></summary>

The game loads only the continent you are on, and only when something is drawn. That takes about 45 to 60 MB of memory. Without Herbalism, Mining or a loop nothing is loaded. If your device is slow, turn off **Loop**, **Places** and **Way to a place** in **Settings**.
</details>

<details>
<summary><b>Some herbs do not show.</b></summary>

What needs more skill than you have is hidden at first. Open **Settings** and turn on **Above my skill**.
</details>

<details>
<summary><b>I have no Herbalism or Mining. What do I see?</b></summary>

Every zone and every loop, ordered by how many places you pass. Once you learn a profession, the list is made for your skill. **Herbs** and **Ore** at the top pick what counts, and one of them is always on. The two switches on the world map hide the marks there; turned on, they also bring that kind back in the window.
</details>

<details>
<summary><b>How exact is the gold per hour?</b></summary>

It is an estimate, best used to compare zones. It takes the average loot of each herb and vein, today's auction prices, the length of the loop and your speed (on foot, or on the best mount you can ride: +60% or +100%, also while you stand on foot; the tooltip of a zone says which), and it counts that other players take most of what grows. We set it beside 22 zones that players measured: half of the zones were within 1.6 times of the real number, some were farther off. Heavy Thorium grows at the same places as Rich Thorium, and nobody has published how often. We count one Heavy for eight Rich there, until somebody has a better number. An empty server gives more, a crowded zone less. **Bountiful Harvest** raises only the scarce materials (Pyrite, Bauxite, Pitchblende, Frilled Lichen, Rosecap, Stranglevine), so gems and Swiftthistle do not change with it. The loot of a few new herbs and veins is not known yet. They say so in the list and add nothing to the sum.
</details>

<details>
<summary><b>The Gold list shows places, not gold.</b></summary>

Prices come from an addon that reads the auction house, such as Gulli Vendor Flip or Auctionator. Read the auction house with it at least once a week: prices older than 7 days do not count.
</details>

<details>
<summary><b>What does "For crafting" show?</b></summary>

Zones with the herbs and ores you still need: for your route in Gulli Craft Profit, or for a goal you set in Gulli Farm Tracker. Calculate a route or set a goal there first. Until then the list is ordered by the number of places.
</details>

<details>
<summary><b>Is there a list of zones for skinning?</b></summary>

Not yet. For skinning there is the reminder about bodies near you and the line in the tooltip of a beast.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>
