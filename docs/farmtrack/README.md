<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-FarmTrack</h1>

<p align="center"><b>How much did you farm this session? A small panel on the screen tells you, with a goal if you want one.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=FarmTrack-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="panel.png" alt="The panel on the screen" width="276"> <img src="window.png" alt="The window" width="380"></p>

---

You go out to farm Mageweave, Mithril or gold. Farm Tracker counts what comes into your bags, how fast, and when you reach your goal.

## Features

- **Pick what you farm.** Up to three things at once: any item (cloth, ore, herbs, leather...) or gold. Drop an item on the window, type its id, link or name and press **Add**, press **Gold**, or press **Track** next to anything you looted.
- **A goal, if you want.** Type a number next to a target, such as 200 Mageweave or 50 gold. Leave it empty to just count.
- **A panel on the screen.** Big gold per hour, the session's total, and one bar that splits it: **safe** (looted gold and what a vendor pays) and **estimate** (auction and disenchant). Under it: what is already in your wallet, what is left to sell, repairs, free bag slots, and each target with its bar to the goal. It shows by itself once you earn something, and it stays when you press **New**. Click it to open the window.
- **Pause.** A wide **Pause** button stops the count. It also pauses by itself while you are away from the keyboard or resting in a city or an inn, and goes on when you are back. A switch turns that off.
- **Dungeon runs.** In a dungeon the panel shows the run's time, your best run and how far you are from it, and the run's gold. With Instance Limit it also shows how many dungeons of the hour you used and when a slot frees.
- **Compact panel.** One row: pause, gold per hour, the total, the run's time and the dungeon count. The minus and plus in the panel's corner fold and unfold it, and its top edge stays where you put it (only at the very bottom of the screen, with no room to open downward, it moves up).
- **Places.** The **Places** tab remembers where you farmed, for good: every dungeon and zone with its runs, the typical run (the middle one of the last runs, from three runs on), gold per hour, the total and how much of it is safe. Click a column to sort. Click a place to see its best run and its last runs. A cross removes a place, **Clear all** removes them all, and both have **Undo**.
- **Solo and group.** A dungeon you run both alone and in a group shows both, one under the other: runs, typical run, best run and gold per hour. The place's card says which one pays more. It also compares your runs with a buff and without it, once you have three of each.
- **Where your gold comes from.** The **Gold** tab is a ledger: what came in (auction, loot, vendors, quests, mail) and what went out (auction buys, trainers, repairs, deposits and postage, flights), for this session, today, 7 or 30 days, with a chart by day. Gold you send between your own characters is not counted.
- **What you sold.** Under **Sales** on the same tab: every item you sold at the auction, how many, your usual price and your best one, after the auction's cut. For the item you pick it says if today's price is a good time to sell. A sale is noted when you take its gold out of the mail.
- **Which mob pays.** **Places**, then **Mobs**: what one corpse of each kind of mob brings on average, from 10 corpses on, split into coins, vendor and auction, with everything it dropped.
- **Your routes.** **Places**, then **Routes**: the way you farmed in an open zone, drawn on its map, with a dot where loot came in and a mark on the most valuable finds. The game does not tell addons where you are inside a dungeon, so dungeons have no routes. **Remember routes** turns this off.
- **Run result.** After a dungeon run, a small card shows its time and gold beside your usual run. It comes when the run ends: you rest in a city or an inn, you start the next run, or you stayed out of the dungeon for 10 minutes. Without Gulli Instance Limit it comes as soon as you walk out. It goes away after a minute. To switch it off, use **Run result** in the settings; its place is set in **Unlock frames**.
- **Net profit.** Repairs are taken off the session's gold. A switch also takes off potions, food and other things you used up.
- **Valuable loot.** A notice when one drop is worth 10, 20, 50 or 100 gold or more. You pick the amount.
- **Only what you farm counts.** What you buy at a vendor or the auction house, take from the mail or the bank, or get in a trade does not count. Changing your gear does not count either: gloves you take off are not new loot. Using or selling items does not take them away. Turn on **Count mail and auction house** in the settings if you want letters and auction buys and sales to count too.
- **Gold.** Looted gold counts. Gold from selling to a vendor counts too; a switch turns that off.
- **What the loot is worth.** Grey things and plain white things (teeth, a white shield) count at the vendor price. Cloth, herbs, ore and other trade goods, quest items that players trade (the lungs and brains of the Blasted Lands beasts), and blue or purple gear that is not bound, count at the auction price from a price addon (Auctionator, auxForever, Naowh Forever, TradeSkillMaster, Hammerprice, Auctioneer or Forever Profiteer). When you know Enchanting, green, blue and purple gear counts at what it disenchants into when that is more. Without Enchanting, green gear counts at the vendor price. Without a price addon everything counts at the vendor price. It is an estimate. The toolkit's **This session** card shows the same estimate as its gold.
- **Honest about slow sellers.** Gear whose auction price is old may never sell at it. **Lower slow sellers** counts it at its disenchant or the vendor price instead. And a click on any item in the **Session** list counts that item at the vendor price; a second click takes it back. An enchanter who does not disenchant the loot turns **Count disenchanting** off, and gear counts at the auction or the vendor only.
- **Only a vendor.** If you never use the auction house, turn on **Sell everything to a vendor**. Then every item counts at what a vendor pays: no auction prices and no disenchanting. This changes the panel, the **Session** tab and the toolkit's **This session** card.
- **How the estimate is made.** The **Session** tab (the first one) shows the parts of the estimate: loot and quests, auction, vendor, disenchant, crafting, and the overall sum. Beside it, every looted item that adds something, with its price, how many and what it adds, and how it was judged (auction, vendor, disenchant). Items that add nothing, such as bound quest items, are left off. A thing you can trade that a vendor pays almost nothing for (a Craftsman's Writ) counts at the auction price. It also says why: vendor sales are not added again, since what you sold is already counted as items, and items with no auction price count at the vendor price.
- **Everything you looted.** The **Farm** tab lists every item that came into your bags this session, the most first, with the gold on top.
- **Goal reached.** A notice and a sound tell you, once. A switch turns it off. The toolkit's **Recent** list keeps it.
- **One session, until you leave the game.** A `/reload`, a dungeon and a quick relog (within 15 minutes) keep the count. Coming back to the game later, or **New session**, starts from zero. Your targets and goals stay.
- **Breaks do not count.** A long break between loots counts as 10 minutes at most, so the rate stays honest.
- **Move it.** The panel starts hidden. Turn it on and drag it in **Unlock frames** in `/gulli` (`/gulli unlock`); a right-click there puts it back. Opacity and size are settings in the window.

## How it looks

<p align="center"><img src="gold.png" alt="The ledger: what came in and what went out" width="420"> <img src="sales.png" alt="What you sold at the auction" width="420"></p>
<p align="center"><img src="mobs.png" alt="What one corpse of each mob brings" width="420"> <img src="routes.jpg" alt="A route on the zone's map" width="420"></p>
<p align="center"><img src="result.png" alt="The card after a dungeon run" width="380"></p>

These pictures are drawn from the addon's own code with sample numbers, not taken in the game.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Farm Tracker comes with it.

**By hand:** download `Gulli-FarmTrack-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

## How to use it

1. Type `/gft` (or open **Farm Tracker** in `/gulli`).
2. Drop the item you farm on **Drop an item here**, or type its id or name and press **Add** (Shift+click an item puts its link there). For gold, press **Gold**.
3. Type a goal next to it if you want one.
4. Go farm. The panel shows your progress.

Commands: `/gft add <item link, id or name> [goal]`, `/gft gold [goal in gold]`, `/gft clear`, `/gft reset` (new session).

## FAQ

<details>
<summary><b>I craft. How does that count?</b></summary>

What you craft is not new loot, so it does not count toward a farm goal. What you loot from a mob or a chest right after a craft is still loot. The estimate counts only what crafting adds: the end product, less the reagents it used. Reagents you bought at the auction house in this session count at the price you paid; the others at what they would bring. So 300 ore bought and made into bars adds only the difference, and bars made into a sword and sold to a vendor count once, as the sword. The **Session** tab shows it in the **Crafting** row, and the list shows what was crafted and what was used. A new session does not know what you paid before it.
</details>

<details>
<summary><b>Does it count items on my other characters?</b></summary>

No. Each character has its own session and its own targets. The **Gold** and **Places** tabs show all your characters; **This character** shows only this one's.
</details>

<details>
<summary><b>How do I delete what it remembers?</b></summary>

In the settings, under **What is kept**: **Clear all** for the places, the mobs and the gold, each with **Undo**. One place or one route goes with its cross.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>
