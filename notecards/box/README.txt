━━━━━━━━━━━━━━━━━━━━━━━━━━━ Aresia ━━━━━━━━━━━━━━━━━━━━━━━━━━━

Thank you for getting Aresia! This card only covers the basics. The Help buttons in the menus explain the rest.

━━━━━━━━━━━━━━ Website

The full manual, with every menu, plugin and chat command:
https://aresia-collar.pages.dev/

You can also send bug reports, ideas and questions there.

━━━━━━━━━━━━━━ Getting Started

1. Turn on RLV in your viewer and relog. The restrictions and a few other features need it.
2. Wear your collar and the Aresia HUD.
3. Touch the HUD to open the menu. Other people touch your collar.

━━━━━━━━━━━━━━ Using Your Own Collar

Your collar has to be modifiable.

1. Rez your collar, right-click it and choose Edit.
2. Tick Edit Linked, click a part, and type one of these in its Description (not its Name):

- $leash_point: where the leash starts, like the front ring
- $lock: a part that only shows while locked, like a padlock
- $bell: a bell you can show or hide with the Bell plugin
- $hovertext: where the Hovertext plugin's text floats
- $nohide: a part that stays visible when the collar is hidden

3. Untick Edit Linked, then drop the collar script into the Content tab.
4. Take the collar back and wear it.

You only need the ones you want. One part can have two, like: $leash_point $nohide

If you change $leash_point later, select the collar and use Build → Scripts → Reset Scripts.

Leash starting in the wrong spot? That can happen with rigged collars. Link a small invisible prim where you want it, and put $leash_point on that instead.

━━━━━━━━━━━━━━ Using Your Own Leash Handle

Your handle has to be modifiable.

1. Rez your handle, right-click it and choose Edit.
2. Tick Edit Linked, click the part the leash should end at, and type $leash_point in its Description.
3. Untick Edit Linked, then drop the leash holder script into the Content tab. If another leash script is in there, take it out.
4. Take it back and wear it while you hold the leash.

It does everything the Leash Holder from Leash → Get Holder does, so the wearer follows you to other regions too. Wear one or the other, not both.

━━━━━━━━━━━━━━ Leash Handle and OpenCollar

The Leash Holder also works with OpenCollar collars, and so does your own handle with the script in it. Wear it and grab the leash of someone in an OpenCollar collar: the leash goes to your handle.

Following you to other regions only works with Aresia collars.

━━━━━━━━━━━━━━ Welding

With Settings → Weldable on, an Owner can weld your collar shut. Only an Unwelder takes the weld off, and one comes with your collar:

1. Rez the Unwelder or wear it, and stand close to it.
2. An Owner clicks it and picks you.
3. Both stay within 5 metres until it's done: 60 seconds, or an hour if you do it yourself.

Keep at least one Owner on your list, or nobody can unweld it.

━━━━━━━━━━━━━━ Adding Your Own Things

Edit the HUD and drop these into its Content tab:

- Poses: any animation
- Layers: an animation with a name that starts with +
- Plugins: the plugin's script

━━━━━━━━━━━━━━ Updating

1. Press Update in the main menu. Everything arrives in your inventory, one thing at a time. Keep each one.
2. Find the new HUD in your Objects folder: it's the one that isn't worn.
3. Right-click it and choose Add, not Wear.
4. Answer Yes on your old HUD to keep your settings. Missed the question? Click the new HUD, then Settings → ▶ → Import.
5. Add your plugins to the new HUD again.

━━━━━━━━━━━━━━ Other Cards

- COMMANDS: every chat command
- CHANGELOG: what's new in each version
- OPENSOURCE: where to find Aresia's scripts
- REPORTS: how to send a bug report, an idea or a question
- ATTRIBUTIONS and OpenCollar License: credits

Need help or found a bug? Send me a message.
