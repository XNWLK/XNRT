# Changelog

## v0.3.9

- Loot popup: a note can go along with any answer now, not only Other. Type it into the box, then press BiS, Upgrade, Offspec, Other or X. Everyone sees it in the Loot tab, and it is kept in the raid log and its exports. "My answer" puts your last note back into the box. Enter in the box only ends the typing; it used to answer Other. Players with an older XNRT see the answer without the note.
- "Only show loot I can use": rogues see one-handed axes and druids see polearms. XNRT passed on both for them by mistake.

## v0.3.8

**Loot**
- A loot popup from a raid you left no longer stays open or comes back; it ends when you leave the group.
- Answers, assignments and trades reach a raid leader who was loading, did a /reload or was in a boss fight at that moment.
- "Give out all" takes only the loot of this raid that you have, and the button says how many items that is.
- Assign: new choice "Nobody (disenchant / bank)" for an item no player gets.
- An item added by hand and looted afterwards is one entry, not two. Items whose name was not loaded get it later.
- Loot is logged for the boss it dropped from, also when it is assigned later, and never lands in the wrong raid log.
- A note typed for one item stays with that item. The next trade that waits opens by itself.
- Fixed: a changed copy of the addon could name itself the winner of another player's item.

**Raid log**
- "Continue this log" in the Raid tab: for a log that was stopped by mistake, up to 12 hours later. The Raid tab has Start log and Stop log too, and Start log takes the team that is picked in the Team tab.
- A log that was never stopped: XNRT asks at login or when you join a group, and can stop it at the time the raid ended. A dungeon group or battleground after the raid no longer counts into it.
- Chat reminders, only you see them: no log is running when a raid begins (can be turned off), and a good moment for a /reload, which saves the log in case the game crashes.
- Fight reports: everyone who died is shown (the list was always empty), every attempt has its own report (the same fight could be saved several times), and kill times are right after a /reload during the fight. "Avoidable damage" shows only when the game counted any.
- After a relog the combat log comes back on for a running log also when it was on before Start log.
- Export for Discord: straight columns, and a long text comes in parts that each fit one message.
- Importing a log of a raid you logged yourself says so, because History would count both.

**Groups and messages**
- "Who has XNRT", the break timer and shared lockouts are right after a /reload and for players who join later. Long messages survive a boss fight.
- The break timer says when the break is over, with a sound, and is still there after a /reload.
- Splitting works with more than 20 players. A new layout gets a free name, and XNRT asks before it replaces one. You can swap players while a sort is running; `/xnrt sort stop` ends a sort.

**Tools and windows**
- Buff check: players who are offline or whose buffs cannot be read are named as not checked (they counted as ready before). Spirit is only asked for when somebody in the raid has it. "Post missing buffs" checks again first when the last check is old.
- New page Tools > Settings: the lowest loot rarity to log, sharing your lockouts, the combat log, and the reminder to start a log.
- Greyed-out buttons say why, the picked row in a list is easy to read, long menus stay on the screen, and questions have buttons instead of "type yes".

**Account sync**
- About ten times faster (with 60 logs it took more than four minutes, now about half a minute).
- It looks again right before writing: if the game was started or a file changed meanwhile, it starts over. If one file cannot be written, no account changes.
- A team name that was removed or renamed on one account stays gone on the others.

## v0.3.7

- Loot popup: new tick box in the Loot tab, "Only show loot I can use" (on by default). An item your character cannot use opens no popup: armor types your class cannot wear (cloth for everyone; leather for rogues, druids, hunters, shamans, warriors, paladins; mail for warriors and paladins, hunters and shamans from level 40; plate for warriors and paladins from level 40), weapons your class cannot learn, shields, librams / idols / totems of other classes, and tokens or set items whose tooltip names other classes. XNRT passes on it for you with the note "can't use", so the giver sees why. "My answer" still opens the popup for any item; items the game cannot tell about always show.
- Test tab: the fake drops are now real WoW: Forever raid items (cloth, leather, mail and plate pieces, weapons, two class tokens); the old ones did not load in the game.
- "Only show loot I can use": an item your game has not loaded yet (never seen it, so its "Classes: ..." line is not there yet) no longer pops up by mistake. XNRT asks the game for the item and waits for it (at most 3 seconds), then shows the popup, passes "can't use", or shows the popup when it still cannot tell. Several items given out at once each wait on their own and keep their order. Answering by hand ("My answer") meanwhile wins.
- New `/xnrt usable <item link or id>`: shows what XNRT sees for that item on your character (class, level, item type, the "Classes:" line) and whether you can use it.
- Loot popup: "Pass all" no longer opens a window. The button itself turns into "are you sure?" Yes / No (Yes and No take clicks after half a second). It turns back into "Pass all" with No, after 5 seconds, or when the items in the popup change.

## v0.3.6

- Loot: only the raid leader (on WoW: Forever that is also the master looter) can give out, assign and close items for the raid now. New tick box in the Loot tab, "Assists can give out and assign", lets the raid's assists do it too. Off by default; only the raid leader can change it, and everyone with XNRT in the raid follows the leader's choice (also after a /reload or joining late).
- Loot tab: "Give out all" gives out every item in the list that is not given out or assigned yet, all at once.
- Loot popup: "Pass all" now asks "Are you sure?" first (Yes / No).
- Loot tab: "Hide assigned" tick box hides the items that already have a winner, so a long list stays short (remembered).

## v0.3.5

- Account sync for everyone: each release now has a second download, `XNRT-Sync-x.y.z.zip`, a small Windows program (needs Node.js) that joins the raid logs, team names and lockouts of all WoW accounts on one PC. If the game is not in the usual folder, it asks once where it is.

## v0.3.4

- Loot popup: now at the top middle of the screen and held by its top edge, so new items only add rows below and nothing moves under the mouse. Drag the title to move it (the spot is remembered), right-click the title to put it back. For half a second after it shows or its items change, its buttons (and "Pass all") take no clicks, so a click meant for something else cannot land on a new item or on "Pass all".
- Two of the same item are two loot entries (also "[Item]x2"), each given out, assigned, traded and removed on its own. Before, the same item for the same player within a minute counted once.

## v0.3.3

- Assign now says it in raid chat (party chat in a party), sent once by whoever pressed Assign: "[Item] has been assigned to Name for BiS" (Upgrade, Offspec or their Other text; nothing after the name if they passed or did not answer). If the game blocks addon chat, the line goes out when it allows again. Checkbox "Say assigned loot in raid chat" in the Loot tab, on by default.

## v0.3.2

- Account sync (Windows, for players with several WoW accounts on one PC): `Sync accounts.cmd` joins the raid logs,
  team names and lockouts of all accounts after the game is closed (backups first). A deleted log stays deleted.

## v0.3.1

- Raids from Warcraft Logs: Xn's WCL Analyzer (https://xnwlk.github.io/WCL/) turns a whole Warcraft Logs report into an
  XNRT log code (bosses, every attempt with a fight report, who was there and for how long - no loot, the combat log
  has none). Paste it at History > Import a log code. The same report imported twice stays one log; the Raid tab marks
  such logs "from Warcraft Logs".
- Loot tab: Remove button for any item (asks first). An item still open for the raid closes for everyone; only the
  player who gave it out, or the raid leader or an assist, can close it for others.

## v0.3.0

A big rebuild. XNRT is rebuilt around Xn's raid nights. Everything is kept on your own computer - there are no shared teams, no
leaders or officers in XNRT any more; raid leader and assist come from the game.

- **Team tab** (first tab): the raid groups and your list of team names (for example "Xn raid", "PUG").
  - **Start log** / **Stop log**: logs no longer start or stop by themselves. Start log also turns on the combat log
    for Warcraft Logs; it stays on until Stop log, also after leaving the raid or logging out and in again.
  - **Assign log**: puts the running log on a team. Team names can be added, renamed and removed at any time.
  - A log keeps the bosses killed (every attempt, with fight reports), the loot, who was there and for how many
    minutes, and the time from start to stop.
  - Fixed: sorting groups by class could swap the same two players forever. The groups are now sorted the way the
    game really orders them, and sorting always stops, with a plain message.
- **Loot tab**: the raid leader or an assist presses **Give out** on an item and everyone with XNRT gets a popup:
  BiS, Upgrade, Offspec, or Other with a note. Everyone sees everyone's answer. **Assign** gives the item to a player,
  writes it into the log and opens a trade with them with the item put in.
- **Raid tab**: the bosses, the loot and who got it, attendance and fight reports of the running log or any older one.
  A log can get or change its team here; export it, or share it as a code.
- **History tab**: by team - every raid, every player's attendance, items (with what they answered) and damage or
  healing over time.
- **Tools tab**: new **ground markers** window (eight markers, clear all, key bindings). **Loot rules** fixed: they
  gave nothing out in the game and broke the game's master loot window; they now only hand out loot as master looter,
  never touch the game's list, retry, and say why an item could not be given. `/xnrt lootdebug` shows what they see.
- **Test tab** (for now): a made-up item drop to try Give out, the popup and Assign.
- Removed: assignments, the up-next reminder, the pull reminder, summons, soft reserves, sign-ups and invites, members
  and mains / alts.
- Older saved data from 0.2 is cleared (settings and lockouts are kept).
- Fixed: XNRT users in a group never found each other - nothing was ever sent (a game check that is always "no" on
  Forever held every message), and names arriving as "First-Last" were cut to the first name.
- `/xnrt comm` shows what XNRT sends and receives, to find problems in the game.

## v0.2.0

- Soft reserve (new Reserves tab): each raider reserves up to 1-3 items of a raid from the game's loot list; everyone
  sees all reserves; leaders lock and clear. When a reserved item drops, the master looter gets a panel to give it to
  the reserver or roll among several. Loot rules never hand out a reserved item on their own.
- Lockouts (Tools > Lockouts): who is saved to which raid, alts included - each XNRT user shares every character of
  their account. Can be turned off.
- Assignment check: raiders press "Got it" on their reminder; the Assignments page shows who has seen theirs and who
  not yet. Asked again when the page changes. Can be turned off.
- Pull reminder: when a boss is pulled, your assignment shows big on screen for a few seconds. Can be turned off.
- Fight reports for wipes too, with who died first; every attempt of a boss can be opened.
- Auto-fill: fills the empty rows of a boss page by role and class (tanks, healers, curses, decurse, interrupts ...).
- Buff and consumable checks are saved in the raid log; History shows who keeps missing flasks or food.
- Raid leaders see each player's damage or healing per kill as a chart in History, and who improved most.
- Looks: class and role icons next to names, item icons in loot lists, lists with columns and headers, a timeline of
  the raid night, boss pictures from the game's journal on the assignment page and the reminder.
- Split the raid: one click makes a layout of two equally strong raids (groups 1-2 stay with you, groups 3-4 go with
  the player you pick): tanks, healers and damage dealers spread, classes spread, strength balanced from the fight
  reports. Each raid leader invites their half (Tools > Invites). Members have a role (tank, healer, damage).
- Raid logs of a raid you were not in: the other raid's leader exports a code (Export > As a code for another XNRT)
  and you import it (History > Import a raid log). It also arrives by itself the next time you are in a group with them.
- Combat log for Warcraft Logs: when a raid log starts (also with "Start a log here"), leaders and officers write the
  game's combat log, with Advanced Combat Logging on; it stops when the raid is over. On / off in the Team tab.
- Loot rules (Tools > Loot rules): for each rarity - leave it, give it to me, or give it to a player - done by itself
  when you open a corpse. "Everything to me" in one click.
- The group's loot settings on the same page (group leader): loot method (group loot, free for all, master loot ...),
  the master looter, and the master loot threshold from grey up - lower than the game's own menu allows.
- WoW: Forever's names: players are "First Last" (first name + surname) everywhere - roster, sign-ups, assignments,
  loot, attendance, fight reports. Pasted sign-ups understand two-word names in any case.
- Add loot: one box for the item (or shift-click it in), one for the character; a first name is enough when only
  one player matches.
- "Jobs" are called assignments.
- Consumables show each item's icon.
- Mouseover marking: the mark order is a list of the eight marks - tick the ones to use, move them up or down.
- The summon list button shows and hides the list; summons target players by their raid slot.
- A team made while in the raid can be picked with "Switch team", and the raid receives it at once.
- Class order: the Done button has room of its own.
- Roster: the button row no longer overlaps ("Class order" sat on top of the layout buttons).
- The window's background is solid, so frames behind it no longer show through.
- Assignments: long boss names stay on one line; only leaders and officers see "Post to raid chat".
- Fight reports: the tabs read Damage, Healing, Interrupts, Dispels, Avoidable dmg, Damage taken, Deaths.
- History opens on the first player in the Players view.
- Consumables: one line per item - who has how many, and who has none.

## v0.1.0

The first version.

- Raid teams with three roles: leader, officer, raider. Players join their leader's team by themselves in the raid.
- Roster: the raid groups, click-to-swap, sort every group by your class order, saved layouts, members with main / alt
  and notes, sign-ups from the calendar or pasted, one-click invites.
- Assignments per boss (marks, jobs, players, a note), "up next" reminder for everyone, post to raid chat.
- Raid log: first trash pull, pulls, wipes, kills, clear time, loot and who got it, attendance and bench, fight
  reports from the game's damage meter.
- History of every raid and every player, export for Discord and spreadsheets.
- Tools: ready and buff check, consumables check, pull and break timers, invites by whisper, mouseover marking,
  summon list, version check.
- Everything is shared only with your raid group.
