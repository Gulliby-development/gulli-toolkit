<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-BuffAdvisor</h1>

<p align="center"><b>What to drink, eat and put on your weapon: for your class, your spec and the boss in front of you.</b></p>

<p align="center">
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.jpg" alt="The Kit page" width="640"></p>

<p align="center"><img src="raid.jpg" alt="The Raid page" width="640"></p>

---

WoW Forever has more than 300 flasks, elixirs, foods, oils and scrolls. Buff Advisor picks the ones that help your spec the most, shows which of them you already use, and lets you use the next one with one click.

## Features

- **Your kit.** One item for each place: flask, two elixirs, drink, food, main hand, off hand, camp, protection and a potion for the fight. The pick follows your class, spec and level.
- **Levelling, dungeon or raid.** The kit changes with where you are. **Auto** follows the game; you can also pick one yourself.
- **The boss.** In a raid, pick a boss or just target it. When the boss hits with magic, the kit adds the right protection potion.
- **Best or Budget.** **Budget** takes a cheaper item when it is nearly as strong. It needs a price addon such as Auctionator.
- **What you have.** Each place shows its state in words: the buff is on (with the time left), it ends soon, the item is in your bags, or you do not have it.
- **Why and what else.** Click a place to see why this item was picked, the other choices, and where to get it: who can craft it, the reagents and the prices.
- **One click to use it.** The button at the bottom uses the next item of your kit. Click an icon in the list to use that item.
- **A button on your screen.** A small satchel shows how many things you can use now. Put the mouse on it and a list flies out: a click on an icon uses that item, and a buff that already runs shows the time it has left beside its icon. In the settings you choose how the list unfolds (a line, a double list, a ring round the button or a fan) and to which side, and a small picture shows how it will look. In a fight the list stays open, because the game does not let an addon open it then. A right click on the satchel opens the window. It is hidden at first: turn it on in the toolkit's **Unlock frames** or with `/gba hud`.
- **Look at other classes.** The spec button also lists every other class, so you can see what is suggested for them.
- **The raid.** The **Raid** page shows who has food, elixirs, a flask and protection. One button tells the raid who is not ready, another tells only you. The game does not show the weapon buffs of other players.
- **The library.** Every consumable, by what it does, with a search and a switch for the items that are new in WoW Forever.
- **Shopping list.** With Auctionator, one button makes a shopping list of what your kit lacks.
- **In the tooltip.** An item of your kit says so in its tooltip.
- **With Reminders.** Inside a raid, Gulli Reminders shows an icon for a kit item that is in your bags and not used yet. A click uses it.
- **A book of its own.** Opened with `/gba`, the window is a small book. Inside the toolkit it looks like every other module.

## Install

Unpack `Gulli-BuffAdvisor` into `Interface/AddOns` and start the game again.

Buff Advisor works alone. With [Gulli Toolkit](../../README.md) installed, it also shows up in the toolkit's window.

## How to use it

1. Type `/gba`.
2. Look at the **Kit** page: a red mark means you do not have the item, a yellow one that its buff ends soon.
3. Press the button at the bottom to use the next item.
4. In a raid, open the **Raid** page (`/gba raid`) to see who is ready.

Commands: `/gba` opens the window, `/gba raid` opens the Raid page, `/gba hud` shows or hides the button on the screen.

## FAQ

**Does it use items by itself?**
No. An item is used only when you click.

**Why does a place say "not sure"?**
In a boss fight the game hides some buffs from addons. Buff Advisor then says so and never calls a buff missing.

**Where do the picks come from?**
From stat weights for each spec. They are a model, not a simulation. If you know better, click the place and take another item from the list.

**Why is there no price?**
Prices need a price addon, such as Auctionator.

<details>
<summary>Technical details</summary>

- Saved variables: `GulliBuffAdvisorDB` (settings) and `GulliBuffAdvisorCharDB` (your spec and boss).
- The item, recipe and weight data is built by `tools/buffadvisor/build_data.py` from a snapshot of Forever Buff Advisor 1.2.4 by Grimnix (MIT, see `tools/buffadvisor/ForeverBuffAdvisor-LICENSE.txt`).
- Other addons can read the kit through the global `GulliBuffAdvisor` (`Missing()`, `Context()`, `Open()`).

</details>
