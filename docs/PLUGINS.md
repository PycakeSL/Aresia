# Plugins

Plugins are optional extras for the HUD. The ones here are in `src/plugins`, and their help cards in
`notecards/plugins`. To add one, put its script and its help card in the HUD's root prim, under the in-world
names in its table. How to build the rest of the collar is in [SETUP.md](SETUP.md).

- [Spy](#spy): tells Owners what the wearer does
- [Curfew](#curfew): Home at set hours
- [Wardrobe](#wardrobe): outfits, stripping and locked clothes
- [AntiAFK](#antiafk): checks that the wearer is there
- [Timer](#timer): locked for a set time
- [Proximity](#proximity): restrictions that depend on who is near
- [Bell](#bell): a bell on the collar
- [Locations](#locations): where the wearer may go
- [Hovertext](#hovertext): floating text over the collar

## Writing your own

The main menu's **Plugins** page lists every script in the HUD's root prim that follows these rules:

- the script's name starts with `*` (e.g. `*mytoy`)
- it writes its button label to linkset data `plugin_mytoy`
- it writes the link message number it listens on to `plugin_mytoy_channel`

The Plugins page shows 6 plugins a page; with more, ◀ and ▶ at the bottom right switch pages.

A plugin can also be reached by chat: `<prefix> mytoy [words]` sends the words after the name
(as typed, one space apart) to the plugin's link number, with the speaker as `id`. No words
(`""`) is what the Plugins button sends, so it opens the plugin's menu. The collar has already
checked the speaker's access and kept the locked wearer out. Anything else the plugin allows,
it checks itself. A plugin's commands go away with its script.

Plugins aren't moved by an update: put them in the new HUD. Their settings move if the plugin
keeps them in `$` keys (Spy, Curfew, Wardrobe, AntiAFK, Timer, Proximity, Bell, Locations and
Hovertext do).

A plugin can hold RLV restrictions too: it writes them, comma separated, to its own linkset
key `rlv_req:<name>` (for example `rlv_req:curfew` = `tploc,tplm,tplure`), deletes the key to
lift them, and sends link message `83282041` after each change. `rlv_core.lsl` merges every
`rlv_req:` key with the collar's own, so nothing else needs changing. `<name>` has to be the script's
name without the `*`: while no such script is in the HUD, `rlv_core.lsl` deletes the key, so a plugin
that's gone holds nothing. The plugin has to write it again when it starts.

## Spy

Reports what the wearer does by IM, after the wearer agrees, to each Owner who turned on My
Reports (off for everyone until they do): Home, Detach,
Local chat, Login, Teleports, Activity, Relay and Sitting, each with its own toggle. It's one
script and a notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/spy.lsl` | `*spy` | script (Mono): the menu, the consent question, the watching and the reports |
| `notecards/plugins/~Spy_Help.txt` | `~Spy_Help` | notecard, given by Spy → Help |

Reports come as IMs from ":" (the HUD renames itself for it), one line per event in the
order it happened, for example `Cupcake Puppy · 22:13 SLT Teleport → Rising Gorge
(232,198,3600)` (the place is a map link you can click). Each event comes as its own IM, right
away. `settings.lsl` must be in the HUD too: it sends them.

Settings to check: `SPY_LINK` (8100) must not be used by another plugin. `CHECK_INTERVAL` and
`LOGIN_WAIT` set how often it checks and how long the Login report waits for RLV. `FAST_INTERVAL`
(0.5 s) is how often it checks for sitting while Sitting is on, and the longest a report waits
before it's sent. `REPORT_NAME` is the name the reports come from.

## Curfew

Keeps the wearer at Home during set hours (Start → End, Second Life time) on chosen days.
Home is the spot from Settings → Set Home, and Curfew counts the wearer as Home within a
radius of it (2 m to 1000 m, or the whole parcel), so a skybox can be Home without the
ground below. With RLV it teleports the wearer Home when curfew starts (Teleport), and can
hold them there (Lockdown: no teleporting away, and a teleport back 10 s after leaving).
The radius starts as Parcel (the whole Home parcel).
Warnings, Skip Next / Release, and reports to Owners with My Reports on. One script and a
notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/curfew.lsl` | `*curfew` | script (Mono): the menus, the schedule, the teleport Home, Lockdown and the reports |
| `notecards/plugins/~Curfew_Help.txt` | `~Curfew_Help` | notecard, given by Curfew → Help |

It needs `rlv_core.lsl` (which merges any `rlv_req:` source) for Lockdown,
and `settings.lsl` for the reports.

Settings to check: `CURFEW_LINK` (8200) must not be used by another plugin. `WARN_MINUTES` (the
minutes before the start the wearer is warned), `LEAVE_TIME` (seconds outside Home under Lockdown
before the teleport back), `MAX_TELEPORT_TRIES` / `TELEPORT_RETRY_WAIT`, `MAX_RADIUS`, `LOCKDOWN_RESTRICTIONS` (its RLV limits)
and `DEFAULT_SETTINGS` (a new curfew's hours, days, radius and switches).

## Wardrobe

Dresses and undresses the wearer from their #RLV folders (needs RLV). The wearer makes
`#RLV/Aresia/Outfits` (one folder per outfit, grouped as deep as they like), `#RLV/Aresia/Gear`
(things worn with any outfit, as deep as they like) and `#RLV/Aresia/Body` (mesh body, head,
hair, skin layers: what stays on through outfit changes; an outfit change won't run without
it; each folder right in Body is a body, and Wear on one takes the other bodies off first;
deeper in Body, Wear replaces what's on the same spots, Add goes over). Strip lists what's worn
(attachments by name, clothing layers) to take off one by one;
Strip All and an outfit's Wear take everything off but Body, the collar, HUDs and what's
locked (Body is locked while the rest comes off), then put the outfit on over Body. A folder with something worn can be locked
(what's worn from it can't be taken off), with the rank of who locked it. One script and a notecard,
both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/wardrobe.lsl` | `*wardrobe` | script (Mono): the menus, the folder browser, Strip, outfit changes and the locks |
| `notecards/plugins/~Wardrobe_Help.txt` | `~Wardrobe_Help` | notecard, given by Wardrobe → Help |

No other script needs changing: the locks are the RLV source `rlv_req:wardrobe`, merged by
`rlv_core.lsl`. Taking one attachment off by name needs RLV 2.9.20+ or
Firestorm 4.7.9+ (`@remattach:<uuid>`).

Settings to check: `WARDROBE_LINK` (8400) must not be used by another plugin. `ROOT_FOLDER` and
`SECTION_FOLDERS` are the folder names (`Aresia`; `Outfits`, `Gear`, `Body`): change them and the help
card together. `STRIP_WAIT` (3 s between taking everything off and dressing), `REFRESH_WAIT`,
`RLV_TIMEOUT`, `MAX_LOCKS` (20), and `MAX_NAME_LENGTH` / `MAX_PATH_LENGTH` (how much of a name fits a list;
longer ones push the menus past 512 bytes).

## AntiAFK

Catches the wearer going AFK. Activity is the movement keys, the camera moving around the
avatar, local chat and the AntiAFK menu (not where the avatar is: a leash moves an AFK avatar
too). After Idle minutes without any (or when the viewer marks them Away), the wearer is asked
"Are you there?" and has Answer seconds to press I'm Here. Optional random spot checks ask
even while they're active, with the button in a new place each time. No answer: AFK. Owners
with My Reports on are told; Announce says it in local chat; Send Home teleports them Home
(RLV, Settings → Set Home); the Penalty holds the restrictions chosen for it while AFK and
for a set time after they're back. The wearer can take breaks (Breaks on), Owners give
them. One script and a notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/antiafk.lsl` | `*antiafk` | script (Mono): the menus, the watching, the questions, the penalty, breaks and reports |
| `notecards/plugins/~AntiAFK_Help.txt` | `~AntiAFK_Help` | notecard, given by AntiAFK → Help |

It needs `settings.lsl`: that one lets the locked wearer's `antiafk break` /
`antiafk back` through the lock and Strict (the locked wearer can't open plugins otherwise).
The penalty is the RLV source `rlv_req:antiafk`, merged by `rlv_core.lsl`. Its
restrictions are chosen in RLV → Restrictions (Penalty → Restrictions opens it "choosing for
AntiAFK"), so it needs `rlv_restrict.lsl`: there's no second list.

Settings to check: `ANTIAFK_LINK` (8500) must not be used by another plugin. `IDLE_BUTTONS`,
`ANSWER_BUTTONS`, `CHECKS_BUTTONS`, `PENALTY_BUTTONS`, `BREAK_BUTTONS` (the menus' choices, 6 at most; longer labels can
push the menus past 512 bytes), `MAX_MINUTES` (480: the longest Idle, Checks or break by
chat), `MAX_PENALTY_MINUTES` (10080, 7 days: the longest Penalty Time, by Custom or chat),
`CAMERA_MOVE` / `CAMERA_TURN` (how much the
camera must move to count), `ALARM_SOUND` (a sound played with each question: a sound in the HUD
or a UUID; empty = none) and `DEFAULT_SETTINGS` (off, Idle 10 min, 60 s to answer, no spot checks,
Announce and Send Home off, Penalty 15 min with nothing chosen, Breaks on).

## Timer

A lockdown for a set time. Start locks the collar (if it isn't locked yet), holds the restrictions
chosen for it, and with Sit Lock keeps the wearer seated: on the furniture they
sit on when it starts (Force Sit them there first), or on the ground, and sits them back after
a relog. When the time is up, all of it lets go (a lock that was there before stays). Owners
can add time or release the wearer early; the wearer can start their own lockdown and add time,
but never end it early. Hide Time, Random (half to the full time) and Online Only (the time
only counts while logged in) are options. One script and a notecard, both in the HUD's root
prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/timer.lsl` | `*timer` | script (Mono): the menus, the lockdown, Sit Lock and reports |
| `notecards/plugins/~Timer_Help.txt` | `~Timer_Help` | notecard, given by Timer → Help |

It needs `main.lsl` (it locks and unlocks the collar with the starter's rank,
and the locked wearer's Plugins button opens Timer while a lockdown runs) and of `settings.lsl`
(the locked wearer's `timer` chat command passes while a lockdown runs). The restrictions are
the RLV source `rlv_req:timer`, chosen in RLV → Restrictions (Timer → Restrictions opens it
"choosing for Timer"), so it needs `rlv_restrict.lsl`, as AntiAFK's Penalty.

Settings to check: `TIMER_LINK` (8600) must not be used by another plugin. `TIME_BUTTONS` and `ADD_TIME_BUTTONS`
(the Time and Add Time menus' choices, 6 at most), `MAX_MINUTES` (10080, 7 days: the longest
lockdown, and the most left after Add Time), `WARN_MINUTES` (15, 5 and 1 minutes left: when the
wearer is told), `SIT_RETRY` (15 s between Sit Lock's tries) and `DEFAULT_SETTINGS` (1 h, nothing chosen,
Sit Lock, Hide Time, Random and Online Only off).

## Proximity

Restrictions that follow the Owners. Mode Apply: the restrictions chosen for it go on while an
Owner is near the wearer, and come off when they leave. Mode Lift: they're on while no Owner is
near, and come off while one is. Range is 5 to 50 m, a typed distance, or the whole region; Trust
Counts makes Trust users count too; Tell Wearer tells the wearer when someone comes or goes. One
script and a notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/proximity.lsl` | `*proximity` | script (Mono): the menus and the check for who is near |
| `notecards/plugins/~Proximity_Help.txt` | `~Proximity_Help` | notecard, given by Proximity → Help |

Nothing else changes for it. The restrictions are the RLV source `rlv_req:proximity`, chosen in
RLV → Restrictions (Proximity → Restrictions opens it "choosing for Proximity"), so it needs the
`rlv_restrict.lsl` that has that mode, as Timer does.

Settings to check: `PROXIMITY_LINK` (8700) must not be used by another plugin. `CHECK_INTERVAL` (5 s
between checks), `LEAVE_DELAY` (30 s: how long nobody is near before they count as gone),
`RANGE_BUTTONS` (the Range menu's choices, 6 at most; 0 = Region), `MAX_RANGE` (255 m, the longest
typed range) and `DEFAULT_SETTINGS` (off, Apply, 20 m, Trust Counts off, Tell Wearer on).

## Bell

A bell on the worn collar. It rings when the wearer presses or lets
go of a movement key (walking off, stopping, jumping, crouching), again and again while they run
(every **Delay**, 1 s at first), when they bump into something, and when someone touches a bell
prim. With **Leash** on it also rings while the wearer is led. While on, it takes the movement
keys (they still move the avatar), so the viewer may show **Release Keys**, as with AntiAFK. Only
the collar rings it: with no collar worn it's silent. Show / Hide shows or hides the collar's
bell prims (`$bell` in the description; see [SETUP.md](SETUP.md)). Sound (Brass 1, Silver 1,
Silver 2, or a Custom sound UUID), Volume 1 to 10, Delay 0.5 to 5 s, and Ring (rings it once;
Owners, Trust and the wearer). One script and a notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/bell.lsl` | `*bell` | script (Mono): the menus and the ringing |
| `notecards/plugins/~Bell_Help.txt` | `~Bell_Help` | notecard, given by Bell → Help |

It needs `src/collar/collar.lsl` in the worn collar: it shows or hides the
`$bell` prims, plays the rings from the first one (a new ring restarts the sound), and tells the HUD when someone touches one.
The bell sounds are OpenCollar's (CC BY-SA 4.0), credited in `notecards/box/ATTRIBUTIONS.txt`.

Settings to check, at the top of `bell.lsl`: `BELL_LINK` (8800) must not be used by another
plugin; `DEFAULT_SETTINGS` (off, Brass 1, volume 5, shown, Delay `DEFAULT_DELAY`, Leash on).
- Running: `DEFAULT_DELAY` (1 s: the Delay until someone changes it in the menu),
  `MIN_DELAY` / `MAX_DELAY` / `DELAY_STEP` (0.5 to 5 s, in 0.5 s steps), `RUN_SPEED` (4 m/s:
  forward or back this fast is running, as is always-run).
- Keys, bumps, touches: `MIN_KEY_GAP` (0: each tap rings; e.g. 0.3 makes quick taps
  ring once), `RING_ON_BUMP` (TRUE: bumping into something rings), `RING_ON_TOUCH` / `TOUCH_WAIT` (TRUE,
  10 s: touching a bell prim rings it, the same person once every 10 s).
- Leash: `LEASH_CHECK_INTERVAL` (0.2 s between looks at the speed, only while on with Leash on), `LEAD_START_SPEED` /
  `LEAD_STOP_SPEED` (0.5 and 0.25 m/s: being led starts and stops), `KEY_PAUSE` (1 s after a key, the
  speed doesn't ring), `MIN_LEASH_GAP` (0.4 s between its start and stop rings).
- `RING_BUTTON_WAIT` (2 s between Rings), `SOUND_NAMES` / `SOUND_KEYS` (the Sound menu, 9 at most).

In `collar.lsl`: `BELL_TAG` (`$bell`) and `MAX_RINGING_PARTS` (1: a new ring restarts
the sound; 2 or more lets that many rings sound over each other).

## Locations

Keeps the wearer out of places, or only in them. **Mode** Block List (anywhere but the places
listed) or Allow List (only the places listed); **Places** are whole regions or single parcels
(Add Parcel and Add Region take where the wearer is; Type Region takes any region's name or a
map link). Somewhere not allowed, the wearer is told to leave, and with RLV is teleported back
after 10 seconds: to the last allowed spot or Home (**Send Back**). Home's parcel (Settings →
Set Home) is always allowed. **With Owner** allows anywhere while an Owner is in the region;
Owners can turn on **My Reports**. Nothing teleports while a leash of the same rank or higher
holds the wearer. One script and a notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/locations.lsl` | `*locations` | script (Mono): the menus, the place check and the teleport back |
| `notecards/plugins/~Locations_Help.txt` | `~Locations_Help` | notecard, given by Locations → Help |

Nothing else changes for it. It needs RLV for the teleport back (without it, only the warning).

Settings to check, at the top of `locations.lsl`: `LOCATIONS_LINK` (8900) must not be used by
another plugin; `CHECK_INTERVAL` (5 s between looks, and at once after a teleport), `LEAVE_TIME` (10 s to leave
before the teleport), `MAX_TELEPORT_TRIES` / `TELEPORT_RETRY_WAIT` (3 tries, 60 s apart), `LOGIN_WAIT` (40 s at most
for the RLV check after a login), `MAX_PLACES` (30), `MAX_LABEL_LENGTH` (22: longer place names are
cut on the Places page), `TELEPORT_LIFTS` (the collar's own limits lifted around the teleport) and
`DEFAULT_SETTINGS` (off, Block List, back to the last allowed spot, With Owner on).

## Hovertext

A floating text over the worn collar: **Text** (typed, `\n` starts a new line), **Color** (nine
colors, or Custom), **▲ / ▼** (moves the `$hovertext` prim 2 cm up or down) and **Enable / Disable**. One script and a notecard, both in the HUD's root prim:

| File | In-world name | Type |
|---|---|---|
| `src/plugins/hovertext.lsl` | `*hovertext` | script (Mono) |
| `notecards/plugins/~Hovertext_Help.txt` | `~Hovertext_Help` | notecard, given by Hovertext → Help |

It needs `src/collar/collar.lsl` in the worn collar, which shows the text: over
the prim with `$hovertext` in its description, else over the collar itself (see [SETUP.md](SETUP.md)).

Settings to check, at the top of `hovertext.lsl`: `HOVERTEXT_LINK` (9000) must not be used by
another plugin; `COLORS` (the Color page, 9 at most), `MAX_TEXT_BYTES` (200, the longest text),
`MOVE_STEP` (0.02 m, how far ▲ and ▼ move per press) and `DEFAULT_SETTINGS` (off, white). In `collar.lsl`: `TEXT_TAG`
(`$hovertext`), `TEXT_EMPTY_LINES` (8, the empty lines that lift the text over the head on a collar without a
`$hovertext` prim) and `MAX_TEXT_DISTANCE` (1 m, how far from the collar ▲ and ▼ can take the prim).

▲ and ▼ need the `$hovertext` prim, as a linked prim and not the collar's root. They're made for a collar worn on
the **neck**; on the chest or spine, up and down go sideways.
