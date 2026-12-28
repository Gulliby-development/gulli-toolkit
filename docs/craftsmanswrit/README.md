<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-CraftsmansWrit</h1>

<p align="center"><b>The cheapest way to your trade camp standing with Craftsman's Writs, with every Coin Pouch counted.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=CraftsmansWrit-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The Today tab" width="380"> <img src="plan.png" alt="The Plan tab" width="380"></p>

---

In WoW Forever a Craftsman's Writ is a one-time quest: bring one crafted item to a customer and the trade camp (Azeroth Commerce Authority or Durotar Supply and Logistics) gives you reputation and a Coin Pouch. There are 150 writs in three ranks: Journeyman (175 reputation), Expert (225, from level 20) and Artisan (300, from level 35). Each writ can be handed in once. Once you finished You're Hired!, the plan also counts the 4000 reputation of Special Deliveries, which comes after three more writs. Craftsman's Writ tells you what you can hand in now, finds the cheapest writs to the standing you want, buys them and leads you to the customers.

## Features

- **Today.** Your standing with the camp and how much is left to the next one, how many of the writs you have handed in, and every writ you carry: ready to hand in, still missing its item, in the bank or already handed in. Each one shows what handing it in costs from here: the item you still need at the auction, less its Coin Pouch. Sealed Writs in your bags are listed too.
- **A plan to the standing you want.** Pick it (the next one, Friendly, Honored, Revered or Exalted). Craftsman's Writ picks the writs that get you there for the least gold. Each writ is planned once, and a writ you handed in is never planned again. Writs above your level are left out.
- **A plan that stays.** The plan pins itself when you buy the first thing for it or hand in its first writ (one click on **Undo** takes that back), or press the pin button. A pinned plan counts game days from the day you pinned it (a new day starts at the daily reset). The **Plan** tab shows the days as a ribbon, what each day asks for, and what you still have to buy. The **Today** tab shows today's writs of the plan first. If you miss a day, the plan says so and moves those writs to the next day by itself; **Do not catch up** drops them instead. **Recalculate prices** reads the prices again and keeps the steps. **Is there a cheaper plan?** shows the plan you have and a new one side by side. Each character has one running plan; the plans of your other characters are under **Plans** at the top.
- **Coin Pouches in plain sight.** Every turn-in gives a Coin Pouch with gold in it. The plan shows it on every line and on top: **Purchases**, minus **Coin Pouches**, equals **Total**. A writ that costs less than its pouch is marked **profit** in green, and the plan always takes it; one that costs more shows its **loss** in red. Craftsman's Writ learns what your pouches really hold when you open them.
- **Bags and bank first.** Writs and items you already have cost nothing, also the ones you bought that still wait in the mailbox. The bank counts too (switch it off if you like).
- **Sealed Writs.** A Sealed Writ holds a random writ of its rank. The plan can count it at the mean price of that rank's items: switch **Sealed Writs** on in the settings (it starts off).
- **Run less, if you like.** The plan is the cheapest one. Two switches in the settings change that (both start off): **Run less** starts at the customer with the cheapest writs and takes only customers close to it, and **One continent** keeps the plan on one continent when that reaches your goal.
- **Real auction prices.** Prices come from your price addon (Auctionator and others). At the auction house, **Calculate** (and **Recalculate**) plans the whole way again and reads the real listings, so an item that is sold out stays out of the plan and buying many also counts the more expensive ones. Away from the auction house it uses only your price addon. A long plan (a far standing) is worked out over a few moments with a moving bar, so the game never stops while it counts.
- **Buy in steps.** At the auction house the window opens beside the auction window. The **Buy** button buys the plan step by step: one writ a step, first the writs, then the item it asks for. Each step shows a dot for every writ: green when you have it or bought it, the next one to buy has a ring. Items sold in stacks are bought all at once; writs and other single items are bought one press at a time.
- **Lead me.** Once the writs and their items are bought, **Lead me** takes you through the day in three steps, shown on the small tracker. **1. Mailbox** (only with [Gulli Mail](../mail/README.md) installed): at a mailbox, **Take for today** takes just today's writs and items from your letters. **2. Accept:** one button, **Accept the next one**; each press uses the next writ in your bags and takes its quest, until all are in your quest log. **3. Route:** it puts the customers in a route from where you stand (the nearest first, then the nearest to that one), pins the first, and after each hand-in pins the next. **Skip** goes past a step. A long list of stops scrolls inside the tracker; the grip under it in **Unlock frames** sets how high it may grow. At the end of the day it says what tomorrow's day of the plan holds. Without Gulli Mail there is no mailbox step: the route leads at once and says when something still waits in the mailbox or the bank. Customers the data does not know yet come last and are learned when you take or hand in their writ.
- **Diplomat counted.** The Legacy perk Diplomat gives more reputation. Craftsman's Writ reads what you really get after a turn-in and plans with it.
- **All writs and history.** The Writs tab lists every writ of your side, with a search by writ, item, trade, customer or zone (type "hinterlands" to see every writ handed in there), its customer and what one turn-in costs now, the best gain on top (or by profession); a writ handed in says so. History lists what you handed in, with what it cost and what its pouch gave, for a day, a week or all time.
- **Tooltips.** Writs, Sealed Writs, Coin Pouches and the items writs ask for get a line in their tooltip: the rank, the reputation, the customer, the cost per 100 reputation, and your other characters who hold one.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Craftsman's Writ**.

**By hand:** download `Gulli-CraftsmansWrit-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

Craftsman's Writ works on its own. With the Gulli Toolkit hub it also shows in `/gulli`. For prices, install a price addon such as Auctionator.

## How to use it

1. Type `/gcw` and open **Plan**. Pick the standing you want.
2. Go to the auction house and press **Calculate**, then **Buy** until everything is bought.
3. Open the Sealed Writs, take the writs, and press **Lead me** on the **Today** tab.
4. If you could not hand in everything, come back: the **Today** tab says which writs of the plan are still open.

Type `/gcw` (or the old `/gwr`) to open the window, `/gcw lead` to start the guide, `/gcw stop` to end it, `/gcw pouches` to see what the pouches hold, `/gcw perf` to see how long the window and the last plan took.

## FAQ

<details>
<summary><b>Why can the total be below zero?</b></summary>

Because of the Coin Pouches. A cheap writ can cost less than the gold its pouch gives. Then you earn gold and reputation at the same time.
</details>

<details>
<summary><b>Can I hand in the same writ again?</b></summary>

No. Since the hotfix of December 8, 2026 each of the 150 writs is a one-time quest. The plan takes each writ once, and a writ you handed in leaves every plan. Plans pinned before that hotfix drop their extra copies of a writ by themselves.
</details>

<details>
<summary><b>What if I skip a day?</b></summary>

The writs of that day move to the next day, and the plan ends a day later if they were the last ones. You can also press **Do not catch up**: then the plan forgets them and ends on time with less reputation.
</details>

<details>
<summary><b>Why two presses to buy?</b></summary>

The game lets an addon ask for a price and buy at the auction house only when you press a button yourself, for each step. It never buys without your press.
</details>

<details>
<summary><b>Where does the data come from?</b></summary>

The list of writs, the items they ask for and their customers come from AllTheThings' WoW Forever data (MIT licence). The average of a Coin Pouch comes from what players report, until you open your own.
</details>
