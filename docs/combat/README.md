<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Combat</h1>

<p align="center"><b>What your class needs on the screen in a fight, and nothing else.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Combat-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="fight.png" alt="The frames in a fight" width="520"></p>

---

Combat knows all nine classes and their talent trees. It shows a few small frames near the middle of the screen. You choose which ones you want and where they stand. It never tells you what to press next.

## Features

- **Cooldowns.** The two or three abilities that matter for your tree, with the time until each is ready. The icon is bright while the ability is worth pressing.
- **Your effects.** Your main effects on the target and on yourself. A dim icon means the effect is missing.
- **Procs.** An icon appears when a short effect lets you do something now, and goes away with it.
- **Resource.** Mana, rage or energy, and combo points for rogues and cats. Mana turns red when it is low.
- **Swing timer.** The time to your next hit, for both hands and for the hunter's shot. A paladin also sees the seal and the copies it left.
- **Fight timer.** How long the fight lasts, with the boss's name. Before the pull it shows the countdown of the game, DBM or BigWigs.
- **Hawks.** A hunter's hawks and the time each has left. This bar moved here from Gulli Reminders, with your switch and place.
- **Tank timer.** The big defensives that run now: your own as a tank, the tanks' as a healer.
- **Boss debuffs.** The seven main debuffs on a boss, whoever put them there.
- **Trinkets.** Your two trinkets with their cooldowns. A left click uses one, a right click picks another from your bags. In a fight the change waits for its end.
- **Weapon swap.** Save two weapon sets and switch between them with one button or key, also in a fight.
- **Sounds.** One for a proc and one for an effect that ended. Both are off at first.

<p align="center"><img src="window.png" alt="The window" width="380"></p>

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): search for **Gulli Combat**, or install **Gulli Toolkit** with its modules.

**By hand:** download `Gulli-Combat-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then restart the game.

## How to use it

1. Every frame is hidden at first. Type `/gcb` and press **Unlock frames**.
2. Switch on the frames you want, drag them where you like them, and press **Save and lock**.
3. Without Gulli Toolkit the switches are in the window itself. Hold Shift and drag a frame to move it.

For the weapon swap, take the first set in your hands and press **Save what I hold**. Do the same with the second set. Then set a key.

## FAQ

<details>
<summary><b>I see nothing.</b></summary>

All frames start hidden, so switch on what you need. The class frames show only in a fight; the switch **Only in a fight** changes that. Some frames need a talent tree, so they come at level 10.
</details>

<details>
<summary><b>Why is there no number on some cooldowns?</b></summary>

In a fight WoW Forever hides cooldowns, effects and mana from addons. The game itself still draws them, so you see its sweep and its time.
</details>

<details>
<summary><b>Does it tell me the best next ability?</b></summary>

No. It shows what is ready and what is missing. The choice is yours.
</details>

<details>
<summary><b>Where is my hawk bar from Gulli Reminders?</b></summary>

It is here now. While Combat is installed, Reminders does not show it. Your switch and its place came over the first time you logged in. When you switch Combat off in the hub, the bar rests with it.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client, and the pictures here are drawn outside the game from the addon's own code. If something does not work, tell us on GitHub.
</details>

<details>
<summary><b>Licences</b></summary>

The addon is GPL-3.0. Some of its class rules come from an MIT licensed project; the notice is in `LICENSES.txt` in the addon's folder.
</details>
