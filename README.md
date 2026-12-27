# XNRT

Raid leading for **World of Warcraft: Forever**, inside the game: sorted raid groups, raid logs for your teams
(bosses, loot, attendance, raid time) with the combat log for Warcraft Logs, and handing out loot with a popup where
everyone says what the item means to them.

Type `/xnrt` in the game.

## What it does

**Team**
- The eight raid groups at a glance. Click two players to swap them.
- **Sort groups by class**: every group in your class order (for example Warlock, Warlock, Mage, Mage, Shaman).
- Saved **layouts**, and **split the raid**: one 20-player raid into two equally strong 10-player raids.
- Your **team names** ("Xn raid", "PUG" ...) and **Start log** / **Stop log** / **Assign log**: start a log when the
  raid begins, put it on the team, stop it when you are done. Start log turns on the combat log for Warcraft Logs
  until you stop it.

**Raid log** (kept on your own computer - anyone can log, or not)
- Every boss pull, wipe and kill, with **fight reports** from the game's own damage meter: damage, healing,
  interrupts, dispels, damage taken, and who died.
- **Loot** of epic and better (you can pick a lower rarity), and who got it in the end.
- **Attendance**: who was there, for how many minutes and boss kills. The raid time from start to stop.
- Stopped too early? **Continue this log**. Forgot to stop? XNRT asks, and can stop it at the time the raid ended.
- Share a log with another player as a code, or export it for Discord or a spreadsheet.
- Raids you did not log: [Xn's WCL Analyzer](https://xnwlk.github.io/WCL/) turns a whole Warcraft Logs report into a
  log code (bosses, wipes, fight reports, attendance; no loot), imported the same way into History.

**Loot**
- The raid leader presses **Give out** (or **Give out all** for every item at once): everyone
  with XNRT gets a popup with the item and answers **BiS**, **Upgrade**, **Offspec** or **Other**, with a
  note if they like.
  Everyone sees all answers. Tick **Assists can give out and assign** to let the raid's assists do it too.
- **Assign** gives the item to a player: it goes into the log, one line in raid chat says so (can be
  turned off), and a trade opens with the item put in. Or to **Nobody**: disenchanted, or for the guild bank.
- **Hide assigned** keeps a long loot list short; **Pass all** in the popup asks first.
- **Only show loot I can use** (on by default): items your class cannot wear or use (armor type, weapon type,
  tokens and set items for other classes) open no popup - XNRT passes for you with the note "can't use".

**History**
- By team: every raid, every player's attendance, all their items (and what they answered for them), buff check
  results, and their damage or healing per kill over the weeks.

**Raid tools**
- Ready check and **buff check** (flask, food, class buffs) - also by itself on every ready check. Players who are
  offline or cannot be read are named as not checked.
- **Consumables check**: everyone with XNRT counts the items you choose in their bags.
- Pull timer and break timer (the break shows for everyone with XNRT).
- **Ground markers**: a small window with the eight markers and clear all, also on keys.
- **Mouseover marking**: hold a key and move the mouse over enemies - skull, cross, square ... in your order.
- **Loot rules** for the master looter: for each rarity - leave it, give it to yourself, or give it to one player.
- **Lockouts**: who is saved to which raid this week, alts included.
- **Version check**: who in the raid has XNRT.
- **Settings**: the lowest loot rarity to log, sharing your lockouts, the combat log with Start log, and a chat line when
  a raid begins and no log is running.

## Sharing

Loot popups, answers, the break timer, lockouts and the version check go only to the players in your raid group -
never to guild or public chat. During boss fights the game holds addon messages; XNRT sends them when the fight is
over.

## Install

Unzip the release's `XNRT-x.y.z.zip` into `World of Warcraft\_forever_\Interface\AddOns` and restart the game.

## Several WoW accounts

`XNRT-Sync-x.y.z.zip` on the [releases page](https://github.com/XNWLK/XNRT/releases) is a small Windows program
(needs [Node.js](https://nodejs.org), the LTS version) that joins the raid logs, team names and lockouts of all WoW
accounts on one PC. Unzip it anywhere, close the game and double-click `Sync accounts.cmd`. It makes a backup first; a
deleted log stays deleted.

## More from Xn

- [Xn's Forever Warlock Sim](https://xnwlk.github.io/WarlockSIM/) - the Warlock DPS simulator for WoW: Forever
- [Xn's Warlock Sim](https://www.curseforge.com/wow/addons/xns-warlock-sim) - the simulator inside the game
- [XNDR](https://www.curseforge.com/wow/addons/xndr) - diminishing returns of your crowd control
- [Warlock Arcade](https://www.curseforge.com/wow/addons/warlock-arcade) - little Warlock games
- [Forever Warlocking](https://xnwlk.github.io/ForeverWarlocking/) - practise your rotation in 3D

## License

Copyright (c) 2026 XNWLK. This project is free software under the GNU General Public License, version 3 (GPL-3.0): you may
use, change and share it, and a version you share must come under the same license, with its source code. The full text
is in [LICENSE](LICENSE). It comes without any warranty.

The license covers Xn's own work only. The game pictures in `web/` (item icons, raid marks, boss pictures) and the
game's names belong to Blizzard Entertainment and other owners and are not covered by it. fengari (MIT) and sprintf-js
(BSD-3-Clause), both packed in `web/fengari.js`, keep their own licenses, which are at the top of that file.

This is a fan project, not affiliated with or endorsed by Blizzard Entertainment. World of Warcraft and Warcraft are
trademarks of Blizzard Entertainment, Inc.
