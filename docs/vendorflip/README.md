<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-VendorFlip</h1>

<p align="center"><b>Buys what the auction house sells for less than a vendor pays, so you can sell it on.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=VendorFlip-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The deals" width="380"> <img src="history.png" alt="The History tab" width="380"></p>

---

Players often put items on the auction house for less than a vendor pays for them. Vendor Flip finds them for you. Stand at the auction house, click down the list, then sell everything at the next vendor.

## Features

- **A scan as often as you like.** While the auction house is open, Vendor Flip looks at the cheapest lots of the market every minute. Pick another wait in the settings: from 5 seconds to 5 minutes. The line at the top tells you when the next scan comes. **Scan now** beside it scans at once; while a scan runs, the same button is **Stop scan**, so you can buy at once. A good lot shows in the list as soon as the scan finds it, so you can buy it before the scan ends. What you bought moves to the bottom of the list and leaves it when the next scan starts: it is in the History.
- **A dense list.** Small text and low rows, so many lines fit. Each line shows the item, how many one click buys, the auction price of one, what a vendor pays for one and your gain from that click. The best gain is on top. Point at a line to see how many are on sale.
- **Buy with clicks.** Each line has its own button. The big button at the bottom always buys the top line, so you can press it again and again.
- **A queue.** Click more lines while one is being bought: they wait in a queue, and each press of the big button buys the next one. While you buy, the scan waits, so your purchase goes through at once.
- **Two clicks for goods, one for gear.** Ore, herbs, leather and other goods are sold in stacks: the first click asks the auction house for the real price, the second buys. Gear and bags are bought one at a time: a line is one item, and it stays while more are on sale at that price. The window keeps words few: point at a list's tab or at the big button to read what it does.
- **Never at a loss.** If the price went up since the scan and a vendor would now pay less, the line says **Too costly** and nothing is bought. It only buys out: it never bids.
- **Your limits.** Lines you cannot pay for, or that would take the gold you keep, or the bag slots you keep free, are not shown. Lines below your least gain are not shown either. Set the least gain and the gold you keep in gold, silver and copper: press - or + on each, or type the number. The least gain goes down to 1 copper.
- **Only what you want.** Choose what to buy: gear (weapons and armour) and goods and the rest. Each of the two has its own quality ticks, from grey to purple.
- **It waits for you.** When you search the auction house yourself, the scan waits, so your own results stay on screen.
- **Buy to disenchant.** If your character is an enchanter, the **Disenchant** list shows green, blue and purple gear that costs less than the dust, essence, shards or Nexus Crystal it gives, by the table counted in WoW Forever. Items the game never disenchants are left out. On a big market it looks through green, blue and purple weapons and armour kind by kind, so cheap gear far down the list is found too. Turn off both **Gear** and **Goods and the rest** under "Sell to a vendor: what to buy" and the scan looks only for gear to disenchant: it skips the rest of the market and is much shorter. At a goblin auction house (Booty Bay, Gadgetzan, Everlook) it keeps that house's prices apart and still counts the materials at your faction's prices, where you sell them. It buys only up to nine tenths of what an item gives on average, so a bad run still pays. These items are for you to disenchant: Vendor Flip never sells them to a vendor. With Gulli Bag Space, a History line of such a purchase shows what its disenchant really gave, once you disenchant it with Bag Space's key or button.
- **Its own prices.** Every scan remembers the lowest price of each item, for 14 days. Nothing long runs by itself: press **Read the whole market** at the bottom of the settings when you want the prices of the whole market. Beside it you see how many prices are kept and how old they are. The other Gulli addons (Craft Profit, Waylaid Crates, Tooltip and more) use these prices, so they work without another price addon.
- **Sell at the vendor.** At any vendor a notice offers to sell what you bought here, with what the vendor pays. Turn on **Sell at once at a vendor** to sell without the notice. It sells only what Vendor Flip bought and you took from the mailbox, never your own items and never items you protected in the toolkit. What you used, mailed or put in the bank meanwhile is yours: it is not offered any more.
- **Keep one.** Right-click a line in the History tab to keep that item: it is not sold.
- **History.** Everything you bought to sell, with what you paid and what the vendor pays, green once it is sold. Today, 7 days or all, with your gain on top. Beside the list's title stands what you really earned so far: what vendors paid you and what your disenchants gave, without the items that still wait. Gear you bought in the game's own auction window for less than its disenchant gives is added when you take it from the mailbox, with the price from the auction's letter.
- **Beside the auction house.** The window opens beside the auction house and closes by itself when you close it or walk away. When Waylaid Crates or Craft Profit have work there too, the windows share that place as tabs. The number on the tab is how many lines are left to buy.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Vendor Flip comes with it.

**By hand:** download `Gulli-VendorFlip-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

Vendor Flip works on its own. With the Gulli Toolkit hub it also shows in `/gulli`.

## How to use it

1. Go to the auction house. Vendor Flip opens beside it and scans.
2. Press the big button, or a line's own button, until the list is done. Goods take two presses.
3. Go to a vendor and press **Sell** on the notice.

Type `/gvf` to open the window anywhere, `/gvf scan` to scan now.

## FAQ

<details>
<summary><b>Why two presses for goods?</b></summary>

The game lets an addon ask for a price and buy at the auction house only when you press a button yourself, for each step. So goods take two presses: one for the price, one to buy. It never buys without your press.
</details>

<details>
<summary><b>Can it scan every few seconds?</b></summary>

Yes, down to every 5 seconds. But the auction house limits how many questions an addon may ask, about 100 a minute. So with a short wait each scan reads fewer lots, the best ones first. A scan a minute reads the most lots in each scan and leaves room for your own searches.
</details>

<details>
<summary><b>Does it use Auctionator?</b></summary>

No. It reads the auction house itself, and the vendor price comes from the game.
</details>

<details>
<summary><b>How does it know what disenchanting gives?</b></summary>

It uses a table by item level that players counted in WoW Forever (taken from the DustFlip addon, MIT licence): green armour gives dust about 75% of the time, an essence 20% and a shard 5%; a green weapon gives an essence about 75% of the time. Blue gear gives its shard (below item level 21 it gives what a green does). Purple gear gives shards up to item level 55, then mostly a Nexus Crystal. Epics from Hyjal Summit and Barrow Deeps also give a Malleable Essence of Nature. Items the game never disenchants are skipped. Then it takes off the auction house cut. The prices of dust, essences and shards come from its own scans: for each material it reads the lots on sale and takes the price that a tenth of them reach, so one cheap lot does not count, and a price that jumped counts at most a quarter over its usual level. **Scan now** reads these prices again (each at most every 15 minutes), and when one changes, the lines already on the list are counted again. A line shows only when the materials have a price. Point at a line to see the materials and their prices.
</details>
