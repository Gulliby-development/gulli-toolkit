<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-CraftProfit</h1>

<p align="center"><b>Profitable crafts and the cheapest way to level a profession, from your bags, your bank and auction prices.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=CraftProfit-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window: the stops of the run, and the auction stop with its Buy button" width="720"></p>

<p align="center"><img src="side.png" alt="The small window beside the auction house" width="420"></p>

<p align="center"><img src="bar.png" alt="The craft bar: 63 of 200 made, 1 h 23 min left" width="560"></p>

---

Want to level Tailoring without losing your gold? Gulli CraftProfit looks at what you have, what things cost at the auction and at vendors, and draws a route: take this from the bank, buy that at the auction, craft these, learn this at the trainer, sell the rest.

## Features

- **A route, step by step.** The stops stand in a list on the left: bank, auction, vendor, crafts, selling, each with the real game icon. The stop you pick opens large on the right with its items and one main button. A stop gets a tick when its items are in your bags, and **You are here** marks the stop for the place you just opened.
- **Buy at the auction from the route.** At the auction stop, press **Check price**, then **Buy**: two presses for each item, because the game lets an addon buy only when you click. A counter shows how far you are ("Click 3 of 4"). The button stays in one place, so you can just keep clicking. Patterns are bought the same way: the first press looks for the pattern, the second buys the cheapest one.
- **No bad surprises.** When the auction asks more than the plan, the button turns yellow and says **Buy anyway**, with **Skip item** beside it. You set how much more is still fine in Settings (10% at first).
- **Who to go to.** A pattern only some vendors sell, or a recipe only one trainer teaches, shows the name and the zone on its line. **Show on map** puts a pin on that spot and opens the map there. Right now the Shadoweave trainers teach their recipes only from skill 200 (it should be 175, a game bug), so CraftProfit plans them from 200 until the game is fixed.
- **Buy for the whole way at once.** At the auction house or a vendor, the stop of your first run also buys what the later runs need there (marked "also for the run to 190"), so you do not walk back after every few skill points. Away from them, each run shows only its own purchases, once. Switch off **Buy for the later runs too** in Settings to buy run by run: then tap a run on the bar over the stops (185, 190 and so on), and its auction and vendor stops buy for that run right away, wherever you are on the way.
- **The route stays yours.** When you buy or craft the first thing of a route, the route is pinned: its recipes and its shopping stay as they are, whatever the prices do. A note says so, with **Undo**. You can also pin it yourself with the round lock button beside **Recalculate**. A pinned route shows a strip under the title, what you have **Bought** and what is **Left to buy**, and "have 600 of 1693" on each line. The round button now says **Refresh stock**: it counts your bags again and never changes the recipes. Want to know if the prices now give a better way? Press **Is there a better route?**: your route and a new calculation stand side by side, what you already bought counts as paid for in both, and you choose **Keep my route** or **Go over to the new one**. **Unpin** makes the route free again. Switch off **Pin the route at the first purchase** in Settings if you only want to pin by hand.
- **Several routes.** Each character keeps one pinned route for each profession, up to ten in all. Once you have one, **Routes** at the top of the window lists them with how far each one is and what is left to buy.
- **A big craft bar.** Crafting 40 bolts, or 400? While a batch runs, a big bar stands in place of the game's cast bar: what you make, "12 of 40", how long the rest takes ("1 h 21 min" for a long batch) and the time it will be done. It works with the **Make** button and with the game's own profession window. It also tells you when the batch stopped or your materials will not last. It starts off: switch it on in Settings. Three switches in Settings, under **While crafting**; move it in the toolkit's **Unlock frames** mode. Without Gulli Toolkit there is no **Unlock frames**: hold Shift and drag the bar or panel by its top edge, and it stays where you leave it.
- **Profit in the game's own profession window.** Each recipe in the game's list shows what one craft earns or loses, at the right of its name. Under the reagents of the chosen recipe a small block shows the cost, the profit and the return in percent (ROI), the price and where the item sells best, your chance of a skill point and how many you can make now. The profit is that of a craft that sells: the price, less the auction's cut, less the reagents. Point at the block to see this sum line by line, and below it the profit if only a share of your crafts sells. Click the block to open Craft Profit. Both parts are switches: in Settings under **In the profession window**, and on the toolkit's **Tweaks** page. If another addon already shows the same there (Auctionator, Profession Sage, Arbitrage, Peon and others), that part stays off until you switch it on yourself. It needs auction prices.
- **Mark a stop done.** Made or bought something another way? Press **Mark done** on the stop (crafts and purchases, in every stage), and the route goes on from the next one. **Not done** puts it back.
- **New ranks on the way.** When a route crosses a rank cap, it shows how that rank is learned. Cooking and First Aid learn Expert from a book: the route sends you to the vendor who sells it on your side (Expert Cookbook, Expert First Aid - Under Wraps). Artisan Cooking is the quest Clamlette Surprise at Dirge Quikcleave in Gadgetzan, and Artisan First Aid is Triage (Theramore or Hammerfall): the quest's items (12 Giant Egg, 10 Zesty Clam Meat, 20 Alterac Swiss) are bought with the route, ahead of time, so you just hand the quest in and keep levelling. For the other professions the Artisan rank stop names the trainers who teach it (Brikk Keencraft in Booty Bay for Blacksmithing, and so on). Both quests need level 35: below that the route stops at 225 and says why.
- **Vendor discounts.** A vendor price you saw is kept for the character who saw it, with that character's discounts in it. Before you see a vendor, its price counts the discount of your best capital standing and the Legacy node **Bartering** (5% per rank, read from the game).
- **Buy at a vendor in one click.** At a vendor stop, **Buy all** buys everything this vendor sells for the run, patterns too. Vendors sell whole stacks: when you need 4 and it comes in fives, you get 5.
- **A small window beside the auction house and the vendor.** Open the auction house with a run planned, and the buy stop opens next to it. Open a vendor who sells something the run needs, and the vendor stop opens beside the vendor's window, with **Buy all**. It closes by itself when you close that window or walk away. When Waylaid Crates has work at the auction house too, both share that place as tabs, each with a number: what is left to buy. A switch in Settings turns it off.
- **The real skill-up chances.** CraftProfit knows when each recipe turns yellow, green and grey in WoW Forever (Forever changed many of them, and added its own recipes), so it knows how often a craft raises your skill. When the game shows another colour, it trusts the game.
- **One run at a time.** The route is your next run: one kind of craft, with only the shopping it needs. Craft it, and the route plans the next run from your new skill and the new prices. The bar over the stops still shows how far the whole way is.
- **The whole way, run by run.** A bar over the stops shows every run up to your target skill. Each run is named by the skill it ends at (155, 185 and so on), with its craft and the gold it gains or loses. Tap one to see that run; under the stops, **Crafts** says how many crafts that run takes. The runs follow the whole route of the tab you picked, so a stretch the route crafts through never shows a question mark. A red one with a question mark is a stretch where no recipe you know raises the skill; learn a new one, and the route goes on. The target skill is at the end of the bar: change it with **-** and **+**.
- **Routes side by side.** Up to four ways to level, from the cheapest to the fastest, and three ways to just make money: on the recipes of your levelling route (**On the way**), from what you already have, or also buying reagents and patterns when the craft still pays. A money run is one recipe, crafted while it still pays and the market still takes it: at most 50 crafts at a time (craft them, and the next run is planned), each one gaining at least **Least gain per craft** (5 silver at first), and never more for the auction than are on sale there now once CraftProfit has read the lots. It does not raise your skill, and it buys at most a few stacks of one reagent at the auction (**Auction buy, at most**), because only a few sell at the cheapest price. Each tab shows the gold, the target skill and all the crafts of the whole way, so you can compare them.
- **Why a money run ends where it does.** The craft stop of a money run says what stopped it, by the setting's own name: it buys no more Silk Cloth because **Auction buy, at most** is 40, the rest would only sell to a vendor, or one more craft gains less than your least gain. So you know which number to change; the **Settings** button beside it opens the tab.
- **Or say how many yourself.** On the same stop, **How many to craft** has **-** and **+** (Shift takes ten steps), and a click on the number lets you type it, up to 200. The shopping, the crafts and the profit are counted again for your number, past the limits in Settings. When some of those crafts lose gold, the stop says how many. **Automatic** gives the number back to CraftProfit. One number is kept at a time: set one on another route, and this one is automatic again.

<p align="center"><img src="count.png" alt="The craft stop of a money run: why the run ends there, and how many to craft" width="720"></p>

- **Level, do not farm.** A levelling route crafts only what the skill points need. It no longer crafts a green recipe twenty times for one point just because it sells well. That money has its own route tile, **On the way**: the best money run on the recipes your levelling route uses, with what it gains and how many crafts it takes. Tap it to make that run.
- **What you make, you use.** Bolts or bars made on an early run are kept for the later runs that need them, not sold and bought again. The sale stop says so: "keep for the run to 190".
- **More than the auction takes?** When you make more of one item than the auction sells (the **sell at most** setting), the rest goes to a vendor, and its line says what it would bring at the auction later. You choose.
- **When a route stops short, it says why.** Some professions have a stretch where no recipe gives points. In WoW Forever, smelting gives no Mining points between 140 and Mithril, so you raise Mining by mining ore there. The route then says from which skill to which no recipe helps.
- **How many crafts at most.** **Crafts to the target, at most** keeps the levelling routes short. It starts on auto: the skill points you still need plus 5 (from 175 to 200 that is 30), and it follows the target skill when you change it. Only the crafts that raise your skill count. Smelting bars or cutting stones for them is preparation: it is not limited, and the route shows it beside them ("Crafts: 26 + 40 prep"). Set your own number with **-** and **+**. The round button left of **-** opens a short list: **auto**, your own number, or **no limit**. When no route keeps within it, you see the one with the fewest crafts, marked in red.
- **How much you may lose.** Set **Ready to lose**, and CraftProfit picks the fastest way to level that stays within it. Ways that cost more are marked.
- **Not levelling?** Switch off **Level the profession**, and you only see the crafts that make money. When your skill is at the top, the money routes open by themselves.
- **You choose the rest.** On the **Settings** tab: use your bags and bank or not, buy at the auction or only at vendors, buy patterns, go to the trainer, sell at the auction or to a vendor. After the first **Calculate**, the route changes on its own, and the changed stops light up.
- **Everything from the auction.** Switch on **All from the auction** under **Take from** on the **Settings** tab (it is off at first), and the route buys all it can at the auction house, also when a vendor is cheaper: vials, threads, dyes, patterns and the rank books. Only what the auction does not have comes from a vendor.
<p align="center"><img src="settings.png" alt="The Settings tab" width="720"></p>

- **Disenchant what you make.** An enchanter can switch on **Disenchant crafted gear** under **Sell** on the **Settings** tab. When the dust, essences and shards bring more at the auction than the item itself, the route plans a **Disenchant** stop and sells the materials at the auction, never to a vendor. The worth follows a table counted in WoW Forever: armour gives dust about 75% of the time, an essence 20% and a shard 5%; a weapon gives an essence about 75% of the time. Blue gear gives its shard, purple gear shards or mostly a Nexus Crystal from item level 56.
- **Honest money.** Under the stops: what you buy, what your own materials are worth, what the sales bring and the result, red when you lose gold. The auction cut (5%, or 15% at a neutral auction), the deposit you lose when an item does not sell, and how many of one item the market will take. Your own cloth counts at what you could sell it for.
- **Straight to Auctionator.** At the auction stop, **To Auctionator** puts everything the run buys there into an Auctionator shopping list, with the amounts.
- **Real lot prices.** At the auction house, **Update prices** reads the lots of what the run buys. Buying 60 cloth then costs what the cheapest 60 really cost, not 60 times the first lot.
- **Craft from the route.** At a craft stop, **Make 142** crafts the run in the open profession window, and **Recipe** shows it there. Tap the recipe row to show it too. A stop that makes several things (three kinds of bars, say) goes from one to the next as the game finishes them: the row being made says **Next**, a finished one **Made**, and the button moves on to the next craft. The game crafts only with the profession window open, so while it is closed the button says **Open Tailoring**: the first press opens the window at the recipe, the next one crafts. While it crafts, a thin bar under the stop shows how many of the batch are made, and the craft that runs moves in it. Did your skill already go past the first stage? The stage your skill is in now counts your crafts and your skill just like the first one, and a pattern you bought and learned counts as bought.
- **Your second profession helps.** A Blacksmith or Engineer who also mines can smelt the bars: when buying ore and smelting it is cheaper than buying bars, the route has a Smelting stop, and its button opens the Mining window. It uses only the smelting recipes you already know, so a bar that needs a higher Mining skill is not planned. Open your Mining (Smelting) window once, so CraftProfit can read them.
- **A craft you do not want?** At a craft stop, press **Without this craft**: every route is planned again without it. It works for any craft, whether you know it, learn it from a trainer or buy its pattern. On the **Settings** tab, **Crafts to avoid** lists them: type a name or a recipe ID to add one, press **Use again** to put one back.
- **Rather craft something else?** At a craft stop of a levelling route, press **Another recipe**: up to six other recipes for the same skill points, each with its crafts, its cost (sales counted in) and the difference to the recipe the route has now. A click takes one. It stays for that stretch of this character's route until your skill is past it, whatever the prices do, and **Let the route choose** gives it back.

<p align="center"><img src="pick.png" alt="The other recipes for a stretch, with their cost and the difference" width="720"></p>

- **Mail and your other characters.** Items waiting in your mailbox count as yours. What you bought with the **Buy** buttons stays known until you take it from the mail, also after you log out, and also when the mail setting is off. With [Gulli Mail](../mail/README.md) the mail stop has a **Take from the mail** button at an open mailbox, and the mailbox itself shows your route stage by stage, so you take only what the next stage needs. Switch on **Other characters**, and items your alts carry count too (read from Gulli Chores); the route says who sends them.
- **You gather it?** Right-click a reagent in the stop list, or type `/gcp gather <item link>`, and the route stops buying it. A **Gather** stop shows how much to collect. Right-click it again to buy it again. Things a vendor sells are always bought, never gathered.
- **Run log.** Press **Start the run**, craft, then **Finish the run**: you see the gold the plan promised and what you really made or spent.
- **In the item tooltip:** how many of it the chosen run needs.
- **In the game's profession window:** point at a recipe's item to see your chance of a skill-up now, at which skill the recipe turns yellow, green and grey, and how its profit is worked out (not when you switched off both parts under **In the profession window**). WoW Forever moved many of these levels, and the game shows only the colour.
- **Crafts now.** Your recipes in their game colour, sorted by profit per craft, and how many you can make from what you have. Tap a column head to sort by it; point at a row to see its reagents and how its profit is worked out: the auction price, less the cut, less the reagents. This is the profit of a craft that sells. The last line shows the profit if only a share of your crafts sells (**Share of finished goods that sells**, 80% at first). The routes and **My items** count with that share. Crafting materials such as bolts of cloth, bars or Mooncloth always sell, so they have no such line.
- **My items.** For each material in your bags and bank: sell at the auction, sell to a vendor, or craft it.
- **Crafts with a cooldown.** Mooncloth, the alchemy transmutes and Cured Rugged Hide can be made only once a day or once in a few days. A route makes such a craft at most once, and only when it is ready; the rest of the way uses other recipes. The craft stop and the tooltips say how often it can be made, and while it waits the lists show the time left in red after its name ("CD 3d 4h").
- **Why this craft.** Point at a craft stop of the route, or at its recipe, to see why the planner chose it, point by point: its colour and how many crafts a point takes, where the reagents come from (your bags, the bank, made by you, a vendor or the auction), what the item sells for, what a point costs or earns, and why it beat a cheaper one (fewer crafts). Under them stand the next best recipes for that stretch, with how much more or less a point they cost.
- **Which station a craft needs.** Some recipes of WoW Forever are made at a camp station, such as the Sewing Machine or the Alchemy Laboratory. The craft stop names it and says where it is now: near you, in your bags, in the bank, missing, or how many minutes until you can set it up again. The recipe's tooltip says the same. A route keeps the crafts of one station together when the prices are close. For an anvil or a forge you see its name.

<p align="center"><img src="station.png" alt="A craft stop that says where the Sewing Machine is" width="720"></p>

- **Search and item stats.** On Crafts now, My items and Recipes, the **Search** box over the list keeps only the rows whose name has what you type. On Recipes, **Only mine** shows the recipes you already know instead of the ones you can get. Point at a row, or at a craft or reagent of the route, to see the item's own game tooltip with its stats, and the reagents and source under it.
- **Simulation: try a profession before you level it.** Turn on **Simulation** at the top of the window (or type `/gcp sim`), pick any profession, the skill to start from and the skill to reach. You can also name the recipe you want it for, such as Mooncloth. Press **Calculate** and you see the whole way: what the materials and the recipes cost, what the sales bring back, every run with its price, the character level that skill needs, and after how many crafts (or days, for a craft with a cooldown) the levelling has paid for itself. Your settings apply as they are, except the ones that mean nothing for a new character: the simulation always levels, always learns from the trainer and has no crafts limit (those settings show grey). Every recipe counts as not learned, so the trainer and the patterns are in the price; patterns that need a reputation and specialization recipes are left out. **Empty bags** counts everything as bought. **Shopping** (beside **Whole way**) is the list of everything the whole way buys, added up. At the auction house or a vendor it opens by itself, and its **Buy** buttons work like a normal run: buy it all on this character and mail it to your alt, who can then level the profession in one go. Apart from that, nothing is bought or crafted, and nothing is saved unless you ask: a violet strip shows you are in the simulation, the stops of the runs are only to look at, and **Exit simulation** forgets it and brings your real profession back. A `/reload` ends it too. To keep a simulated route, press the round lock button beside **Recalculate**: the route goes into **Routes**, where you can open it again later with the same recipes. On a character that has this profession, **Walk it** there turns it into that character's own pinned route.
- **Recipes.** Patterns you can buy or learn: from the trainer, a vendor (with the vendor's name), a quest, a drop or the auction, with the price, the profit per craft and after how many crafts the profit has paid for the pattern. The best profit first. Recipes that WoW Forever does not give (the Season of Discovery ones the game still lists, such as Invoker's Cord) are left out. A pattern that needs a reputation your character does not have yet shows **Reputation** as its source, and no route buys it. The game tells your reputation only after you open the reputation window once (U): until then such patterns are left out, and an orange note over the route asks you to open it. A recipe of a specialization your character did not choose (Gnomish or Goblin Engineering, Dragonscale, Elemental or Tribal Leatherworking, Armorsmith or Weaponsmith) shows **Specialization**, and no route uses it.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. CraftProfit comes with it.

**By hand:** download `Gulli-CraftProfit-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

For auction prices, also install one of these and scan the auction once: **Auctionator**, **auxForever**, **Naowh Forever** (it already has prices from every auction house), **TradeSkillMaster**, **Hammerprice**, **Auctioneer** or **Forever Profiteer**. CraftProfit reads the first one that knows the item, a fresh price before an old one.

## How to use it

1. Open your profession window once. CraftProfit reads your recipes.
2. Open the bank once if you want it to count what is there.
3. Type `/gcp`. Press **Calculate** (the switches are on the **Settings** tab). A big profession takes a few seconds: a bar shows how far it is, and the game does not freeze. Then pick a route at the top (the arrows or the mouse wheel show more routes when they do not all fit) and follow the stops. Switching routes is instant. Switching the profession at the top right or changing the target calculates nothing: the window shows the last result, marked **Outdated**, until you press **Calculate**. When your bags or prices change, press the round **Recalculate** button at the top right. Once you start buying or crafting, the route is pinned and does not change any more (see **The route stays yours**).

## FAQ

<details>
<summary><b>Do I need Auctionator?</b></summary>

No. Any of the price addons above works. Without any of them, the route still goes on: what only the auction sells (ore, bars, cloth) gets a guessed price, marked "price guessed", from an old price or five times what a vendor pays for it. A banner over the route says so, only levelling routes show (a profit from guessed prices would mislead), and the auction switches in Settings are grey and off. Once you install a price addon, they come back as you left them. The real price is the one you see at the auction. With a price addon, a thing the auction never had and no vendor sells (such as Molten Core leather) is never planned.
</details>

<details>
<summary><b>Does it work with another profession window, such as Naowh Forever's?</b></summary>

Yes. CraftProfit reads your recipes from the game, not from the window, so any profession window works. It reads only your own professions: a profession you open from another player's link is not saved.
</details>

<details>
<summary><b>What about rods, hammers and other tools?</b></summary>

Some recipes need a tool in your bags: an enchanting rod (Runed Copper, Silver, Golden, Truesilver or Arcanite Rod), a Blacksmith Hammer, an Arclight Spanner, a Gyromatic Micro-Adjustor or a Philosopher's Stone. CraftProfit reads which tool each recipe needs from the game. When you do not have it, the route gets it once, before the crafts that need it: it buys it, makes it when that is cheaper, or takes yours from the bank. When nobody sells the tool, the route learns its recipe at the trainer and makes it first (learn the Runed Truesilver Rod, make it, then the enchants that need it). A recipe whose tool you cannot get is left out of the route. Crafts now shows such a recipe with nothing to make, and its tooltip says which tool is missing.
</details>

<details>
<summary><b>How does it know how many crafts a skill point takes?</b></summary>

An orange recipe always gives a point. A yellow or green one gives it less often, the closer it is to grey. CraftProfit knows the levels of every WoW Forever recipe, so it knows the chance. Only a recipe it does not know (marked as an estimate) is guessed from the colours the game showed.
</details>

<details>
<summary><b>I bought the reagents, pressed Recalculate and got another route. Why?</b></summary>

That was how it worked before version 1.35: every calculation started from zero, and with the reagents in your bags or new prices another recipe could look cheaper. Now the route is pinned at your first purchase or craft, and the button only counts your stock again. To see what a new calculation would say, press **Is there a better route?**: nothing changes until you choose.
</details>

<details>
<summary><b>Why does the route lose gold when Crafts now shows a profit?</b></summary>

Crafts now counts one craft sold at the auction. A run makes many of one item, and the auction only buys so many at that price (**At most of one item**, 20 at first); the rest go to a vendor for less. Each item goes where it brings more: to a vendor only when the vendor pays more than the auction after its cut and the deposit you lose on what does not sell. Raise or lower that setting to match your auction. The round button left of **-** sets **no limit**: then every unit goes to the auction. **Auction buy, at most**, **Ready to lose** and **Least gain per craft** have the same button (for the gain it means any gain), and **Ask before buying above the plan by** has it as **never**. A second click, or **-**, brings your number back.
</details>

<details>
<summary><b>Why does the whole way take hundreds of crafts?</b></summary>

Green and yellow recipes do not raise your skill every time, so one skill point can take more than one craft. The number on a route tile is for the whole way to your target. You do not need to plan it: follow one run, and the next one is planned for you.
</details>

<details>
<summary><b>Where do the recipe levels come from?</b></summary>

The skill levels, the recipes and the trainer prices come from the WoW Forever profession pages of Wowhead, collected by hand into `tools/craftprofit/wowhead-professions.json`; the Classic recipe tables of the [Skillet-Classic](https://github.com/b-morgan/Skillet-Classic) addon (GPLv3) fill in what Wowhead lacks. Where a pattern comes from (vendor, quest, drop) comes from the WoW Forever data of [QuestieDB](https://github.com/Questie/QuestieDB) (GPLv3), and from Wowhead where QuestieDB lacks it. A vendor's price is four times what a vendor pays for the pattern until you see the vendor. A recipe the trainer teaches is learned there, even when a vendor also sells its pattern. It costs what Wowhead says; when Wowhead does not know, it counts at the most a recipe of its skill costs (50 silver below 75, 1 gold below 150, 2 gold below 225, 2.5 gold above; marked ~). The prices you see at a trainer win and are kept for good, for all your characters. `tools/craftprofit/build_data.py` turns them into `Data.lua`. It also lists the recipes WoW Forever does not give: the Season of Discovery recipes (unless a Forever pattern teaches one) patterns with no vendor, quest or drop in Forever, and recipes Wowhead marks as not in the game. CraftProfit never plans those.
</details>

<details>
<summary><b>Does it buy or craft for me?</b></summary>

No. It only shows the route. You buy, craft and sell yourself.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. Type `/gcp probe` with a profession window open and send us what it prints. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
