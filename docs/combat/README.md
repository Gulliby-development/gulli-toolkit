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

Combat knows all nine classes and their talent trees. It shows a few small frames near the middle of the screen. You choose which ones you want and where they stand. One of them can show the next ability to press, if you want that.

## Features

- **Next step.** One big icon with the ability to press next for your tree. It is dim while you wait for it. It only shows: you press the button yourself.
- **Cooldowns.** The main abilities that matter for your tree, with the time until each is ready. The icon is bright while the ability is worth pressing.
- **Your effects.** Your main effects on the target and on yourself. A dim icon means the effect is missing.
- **Procs.** An icon appears when a short effect lets you do something now, and goes away with it.
- **Resource.** Mana, rage or energy, and combo points for rogues and cats. Mana turns red when it is low.
- **Swing timer.** The time to your next hit, for both hands and for the hunter's shot. A paladin also sees the seal and the copies it left.
- **Fight timer.** How long the fight lasts, with the boss's name. Before the pull it shows the countdown of the game, DBM or BigWigs.
- **Hawks.** A hunter's hawks and the time each has left. This bar moved here from Gulli Reminders, with your switch and place.
- **Tank timer.** The big defensives that run now: your own as a tank, the tanks' as a healer.
- **Boss debuffs.** The debuffs on a boss, whoever put them there. Pick them one by one, or take a set for your role.
- **Other targets.** Your effects on up to four more enemies, each with the one that ends first.
- **Hit cards.** What a special hit did, for a moment beside the target: seal hits, Windfury, extra attacks, the big hit of your class, the damage of a trinket you used. A hunter sees how late the next Auto Shot came after a step into melee. Also whether your interrupt worked and whether a taunt missed.
- **Item effects.** Procs of weapons, enchants and sets, combat potions and Fear Ward, with the time left.
- **Out of reach.** A word in the middle when your swing does not reach the target.
- **Marks at the nameplates.** Execute, Hammer of Wrath or Shadow Word: Death at 20% health, Overpower while you can use it, and for a tank loose enemies and a threat warning.
- **Windfury Totem.** A shaman sees who of the party has its effect.
- **Trinkets.** Your two trinkets with their cooldowns. A left click uses one, a right click picks another from your bags. In a fight the change waits for its end. Save pairs, mark favourites, hide the ones you never wear.
- **Trinkets by themselves.** Each talent tree has a list for each slot. Out of a fight the first ready trinket of the list goes on. It waits while the worn one still works. A riding trinket can go on with your mount.
- **Weapon swap.** Save two weapon sets and switch between them with one button or key, also in a fight.
- **Sounds.** Choose a sound for a proc, an ended effect, the next step, a card, a miss, a threat warning and the end of a tank's defensive, or use your own file. All are off at first.

## Make it yours

- **Frames.** Every frame has its own switch, its own place and its own size. There is also one size and one opacity for all of them.
- **Class.** Every ability of your tree has a switch. Switch one off and the next one in the list takes its place.
- **Choices.** Some trees have a question of their own: how many seal copies a Retribution paladin gathers before Judgement, how many charges an Arcane mage waits for, whether Whirlwind or Bloodthirst comes first, a filler spell for a Fire warlock, and how late a hunter still starts an Aimed Shot.

<p align="center"><img src="class.png" alt="The Class page" width="380"></p>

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

Yes, when you switch on the frame **Next step**. It is off at first, like every frame. It follows class guides and what the game still tells an addon in a fight, so take it as a hint, not as a rule. It never presses anything for you.
</details>

<details>
<summary><b>Why do the cards show amounts only when I am alone?</b></summary>

In a group the game does not say whose hit it was. Switch on **From the combat log** on the **Cards** page and reload once. It gives the filter "My actions" of the game's combat log its own colors, and the color then tells your hits from others'. When you switch it off, your colors come back.
</details>

<details>
<summary><b>Where are missing buffs, food and potions?</b></summary>

Gulli Reminders shows missing buffs, stances, poisons and pets. Buff Advisor knows the consumables. Combat leaves those to them.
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

The addon is GPL-3.0. Some of its class rules come from an MIT licensed project; the notice is in `LICENSES.txt` in the addon's folder. The font of the amounts is made from Fira Sans (SIL Open Font License).
</details>
