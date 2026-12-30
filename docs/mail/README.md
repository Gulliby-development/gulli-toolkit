<p align="center"><img src="icon.png" alt="" width="96"></p>

<h1 align="center">Gulli-Mail</h1>

<p align="center"><b>Takes everything from the mailbox in one tap, and gives you your characters and recent recipients as names to tap.</b></p>

<p align="center">
  <a href="https://github.com/Gulliby-development/gulli-toolkit/releases"><img src="https://img.shields.io/github/v/release/Gulliby-development/gulli-toolkit?filter=Mail-*&label=download&color=d9a441&style=for-the-badge" alt="Download the latest release"></a>
  <img src="https://img.shields.io/badge/WoW-Forever-17302d?style=for-the-badge" alt="For WoW Forever">
  <img src="https://img.shields.io/badge/languages-8-17302d?style=for-the-badge" alt="8 languages">
</p>

<p align="center"><img src="window.png" alt="The window" width="560"></p>

---

Ten letters from the auction house mean ten taps per letter. Gulli Mail takes them all in one.

## Features

- **Take all.** Money and items from every letter, one after the other.
- **Take one kind.** Under **Take all**, the same tiles as for sending: cloth, herbs, ore, leather, elemental, dust, gems, consumables (potions, elixirs, flasks, scrolls, oils and stones, handy for what you bought at the auction) or all goods. Each tile shows how many wait in the mail.
- **Take one material.** Tap a tile, such as **Cloth**, and a list opens under it: all cloth first, then each cloth in your mail with its number, the most first. Tap **Runecloth** and only Runecloth comes out of every letter; tap the first line for the whole kind. No money is taken. When the mail holds only one material of a kind, the tile takes it at once.
- **Craftsman's Writ plan.** With [Craftsman's Writ](../craftsmanswrit/README.md) installed and a plan pinned, a **Craftsman's Writs** card shows under the tiles while the letters hold things of the plan. **Take for today** takes only what today's writs need. The days of the plan are a row of buttons: tap a day to take that day's things (a tick: you have it all, a number: how much waits in the mail). **All** takes everything of the plan, or **What fits** takes whole days while your bags have room. A long plan (up to 31 days) shows a week at a time. A warning tells you when letters run out before their day (mail from the auction lasts 30 days). Without Craftsman's Writ, or without a plan and writs in the mail, the card is not there.
- **Safe.** Letters with cash on delivery are left alone. It stops when your bags are full. An item the game will not give you (a unique item you already have) stays in its letter, and you are told how many.
- **More than 50 letters.** The game shows 50 letters at a time. When more wait on the server, Take all asks for them and goes on (the server sends them about once a minute).
- **Every letter in a list.** Who sent it, what is in it, how many days are left. **Take** one letter, **Return** a player's letter, or tick several and **Take selected**.
- **A total.** What this visit brought, with the auction sales apart. It also goes to the toolkit's Recent feed.
- **No lost mail.** A warning when letters with items or money run out within three days, also for your other characters when you log in.
- **Names to tap.** Your other characters on this realm and faction, the last 10 players you wrote to or took a letter from, your friends and your guild. Type to search.
- **Faster sending.** Put all cloth, herbs, ore, leather, elemental, dust, gems or consumables (or all trade goods) into the letter with one tap. Each tile shows the item you have most of and how many stacks go; hover it to see the list; the **Auction** tile puts in everything a price addon (Auctionator, auxForever, Naowh Forever, TradeSkillMaster, Hammerprice, Auctioneer or Forever Profiteer) says sells for more at the auction than at a vendor, after the auction's cut, for the character who sells there; **All gold** puts in all your gold (the postage stays, so the letter can be sent) and shows the amount before you tap. A tap on a tile or on **All gold** opens the game's send tab by itself.
- **Send in the panel.** A line says who gets the letter and what is in it, and **Send** beside it sends it. The name stays after the letter went, so the next one to the same character needs no new tap. Nothing is sent without your tap on **Send**.
- **Craft Profit route, a stage at a time.** With [Craft Profit](../craftprofit/README.md) installed, a levelling route you bought at the auction house waits in your mail, and your bags may not hold all of it. A card named after the profession shows under the tiles while the letters hold things of the route. **Take for stage 1-59** takes only what the nearest stage needs. The stages are a row of buttons: tap one to take that stage's things (a tick: taken, a number: how much waits in the mail). **All** takes everything of the route, or **What fits** takes whole stages in order while your bags keep 2 free slots. A line tells you when the mail does not hold all of a stage, and a warning when letters run out in 3 days or less. A stage you have levelled past leaves the row. The card is there for a pinned route or one you bought for with the **Buy** buttons; without Craft Profit it is not there.
- **Mailing rules.** Each kind of goods goes to one of your characters: herbs to your alchemist, cloth to your tailor, leather to your leatherworker, ore to your blacksmith or engineer, dust to your enchanter. You need to set nothing: Gulli Mail knows the professions of each character you logged in with and picks the one with the highest skill. Change the recipient, turn a rule off or add your own (any kind, any character) on the **Mailing rules** page. At the mailbox, **By rules** on the **Write** tab lists what would go and to whom; **Fill** puts one letter together, and you press **Send**.
- **A subject is never missing.** A letter with only gold gets its subject filled in with the amount, and a letter with items the first item's name when the game left it empty, so **Send** works right away. Change it if you like; a subject you typed stays.
- **A log** of the last 50 letters you took from.

## Install

**With [Runeloader](https://github.com/Gulliby-development/runeloader)** (Android): install **Gulli Toolkit**. Mail comes with it.

**By hand:** download `Gulli-Mail-<version>-forever.zip` from the [releases](https://github.com/Gulliby-development/gulli-toolkit/releases) and unpack it into `Interface/AddOns`. Then type `/reload`.

## How to use it

1. Open a mailbox. The panel opens next to it, and closes by itself when you close the mailbox or walk away.
2. Tap **Take all**, a tile under it (such as **Herbs**) to pick one herb or all of them, or **Take** on one letter.
3. To write, open **Write** and tap a name. Use the tiles under the names to fill the letter, then press **Send**.
4. To send your goods to your crafters, tap **Fill** beside a line under **By rules**, then press **Send**. Tap **Fill** again for the next letter.
5. Type `/gml` away from a mailbox for the panel's switch, the mailing rules and the log.

## FAQ

<details>
<summary><b>The list of names is empty</b></summary>

It fills by itself. Your other characters on the realm show up after you log in with each of them once, with the addon on. Players you send mail to, and players whose letters you take, show up too. Until then the list says **No names yet**. A character with a surname shows by its whole name (such as Bullet Rainy) once you log in with it, or as soon as the addon has seen that whole name once (a letter from it, your guild, your friends, or a name you wrote to).
</details>

<details>
<summary><b>The panel is in my way</b></summary>

Type `/gml` away from a mailbox and switch off **Show the panel at the mailbox**.
</details>

<details>
<summary><b>Where are the Take all switches?</b></summary>

They are gone since 1.16.0. **Take all** takes everything but cash on delivery and GM letters. To take only some things, tap a tile under it and pick a material or the whole kind, or use **Take** on one letter.
</details>

<details>
<summary><b>Herbs do not go to my alchemist</b></summary>

Log in once with your alchemist, with the addon on: then Gulli Mail knows that character's professions. A character who has the profession itself keeps its goods, and nothing is ever sent to the character you play. Rules made before 1.16.0 were removed with that version; add them again on the **Mailing rules** page.
</details>

<details>
<summary><b>Is it tested in the game?</b></summary>

Not yet in WoW Forever itself. It is tested on a fake game client. If something does not work, tell us on GitHub.
</details>

---

<p align="center"><sub>Part of <a href="../../README.md">Gulli Toolkit</a>. A fan project, not affiliated with Blizzard Entertainment. Free software under the <a href="../../LICENSE">GPLv3</a>.</sub></p>
