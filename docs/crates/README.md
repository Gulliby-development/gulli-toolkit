<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Crates</h1>

<p align="center"><b>Fills your Waylaid Crates the cheapest way: from your bags, your bank and the auction house.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Crates-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window" width="380"> <img src="favor.png" alt="The Favor tab" width="380"> <img src="history.png" alt="The History tab" width="380"></p>

---

A Waylaid Crate takes any one bundle from its list: 10 Wintersbite, 10 Firebloom, 20 Purple Lotus or 10 Arthas' Tears. Which one is cheapest for you? Gulli Crates works it out and buys the rest.

## Features

- **Opens at the auction house.** Carry a crate and open the auction house: the window opens beside it, and closes by itself when you close the auction house or walk away. A switch on the Settings tab turns this off. When Craft Profit has a run to buy for too, both windows share that place as tabs, like in a browser; the number on a tab is how many lines are left to buy.
- **Pick the crates.** Every crate in your bags is listed. Untick the ones you want to keep for later, and tick them again at any time: the price follows at once.
- **The cheapest bundle.** **Calculate** prices every bundle of every crate. What you already have costs nothing. At the auction house, it reads every listing of what you buy, so buying 100 of something pays for the more expensive lots too, and a cheaper bundle or crate takes over when the cheap lots run out. Away from the auction house it uses Auctionator's lowest price, and the total starts with **~** to show it is an estimate.
- **Your bank counts.** Items in your bank are used too, and the list says so in orange: take them out before you fill the crate. A switch on the Settings tab turns this off.
- **Several crates at once.** Your stock is shared fairly: a stack that fills one crate is not split over two.
- **Buy what is missing.** Press **Buy** to go through the list. For each line, the first press asks the auction house for the real price and shows it on the button. The second press buys.
- **No surprises.** If the real price is much higher than Auctionator's, the line turns orange. Press **Skip** to leave a line out.
- **History.** The History tab lists every crate you filled: which bundle, when, and what you paid at the auction house for it. Filter by today, 7 days or all, with the totals on top.
- **Fill from the bags.** Open your bags: when a crate in them can be filled from what the bags hold, a slim strip stands over the bags with a count ("3 of 12") and one button. Each click on **Fill crate** fills the next crate: it puts the right item in by itself. The strip also stands on the window of a bag addon and closes with it. When all are filled, the strip says so and goes away. In a fight the button waits. A switch on the Settings tab turns the strip off, and you can move it in the toolkit's Unlock mode. Without Gulli Toolkit there is no **Unlock frames**: hold Shift and drag the bar or panel by its top edge, and it stays where you leave it.
- **Bought is bought.** A crate whose items are already in your bags leaves the plan and waits at the top of the History as ready to fill, with what you paid. When you come back to the auction house, the plan is made again, so nothing is offered twice. What you bought and did not take from the mailbox yet counts too: the plan says **in the mail**.
- **Old prices.** When Auctionator's prices are more than 4 hours old, a yellow note at the top of the window asks you to run a full scan first. Its cross closes it until your next visit to the auction house.
- **Refresh.** The round arrow at the top looks at your bags again and calculates anew. When no crate is left, or all is bought and you left the auction house, the old plan is cleared by itself.
- **A Favor goal.** The Favor tab asks how much Merchant's Favor you want: pick 30, 100, 250, 500 or 1000, click the number and type any goal up to 1000, or step with **-** and **+** (hold Shift to step by 50). Each crate pays its own Favor: Apprentice 5, Journeyman 10, Expert 15, Artisan 20, and crafted crates (fabrics, ingots, parts) twice as much. **Calculate** looks at every crate up to your level, in your bags and on the auction house, and finds the mix that reaches your goal for the least gold, each crate with its cheapest bundle. It shows how many crates, the total and the price of one Favor. **Buy** buys the crates and their bundles, two presses a line as always.
- **Settings.** The Settings tab holds the switches every tab uses: open at the auction house, use the bank, read the auction listings, and the strip over the bags.
- **All 30 crates.** Apprentice, Journeyman, Expert and Artisan: herbs, ore, textiles, curiosities, fabrics, ingots and parts.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Crates comes with it.

**By hand:** download `Gulli-Crates-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

You also need a price addon for the prices: [Auctionator](https://www.curseforge.com/wow/addons/auctionator), auxForever, Naowh Forever, TradeSkillMaster, Hammerprice, Auctioneer or Forever Profiteer. Scan the auction house with it now and then. The shopping list and the note about old prices work with Auctionator only.

## How to use it

1. Put the crates in your bags and go to the auction house.
2. Untick the crates you do not want, press **Calculate**.
3. Press **Buy** until the list is done.
4. Open your bags and press **Fill crate** on the strip over them, once for each crate (or use each crate yourself): it takes the bundle from your bags. Then hand the sealed crate in at your trade hub.

Type `/gcr` to open the window anywhere.

## FAQ

<details>
<summary><b>Why two presses per line?</b></summary>

The game lets an addon ask for a price and buy at the auction house only when you press a button yourself, for each step. So each line takes two presses: one for the price, one to buy. It never buys without your press.
</details>

<details>
<summary><b>Why does the real price differ from the plan?</b></summary>

Away from the auction house, the plan uses Auctionator's lowest price of one item, and buying 20 may take some more expensive ones too. That is why the total starts with **~** there. At the auction house, **Calculate** reads the real listings and counts every lot you would buy. Prices can still move between the plan and your press, so the button always shows the real price before you buy.
</details>

<details>
<summary><b>How much Favor does a crate give?</b></summary>

Apprentice 5, Journeyman 10, Expert 15, Artisan 20; crafted crates (fabrics, ingots, parts) 10, 20, 30 and 40. These come from the game's quest data for "A Sealed Crate". The Artisan numbers are not in that data yet and follow the same steps. Sometimes a crate pays double (a Performance Bonus); the plan never counts on it. The tab only uses crates up to your level, and only crates the auction house sells.
</details>

<details>
<summary><b>Where does the list of bundles come from?</b></summary>

From the crate's own tooltip in the game. If the game cannot give it, from a table in the addon, made from the WoW Forever guides on wowforever.ninja and urgametips.com.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
