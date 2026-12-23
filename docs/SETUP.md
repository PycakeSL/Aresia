# Setting up Aresia

How to build Aresia from the files here. Just want to wear it? Get it on the
[Marketplace](https://marketplace.secondlife.com/p/Aresia-Collar-System/29067947).

You need two objects: a **collar** you can modify and a **HUD** (one prim is enough). The RLV features also need a
viewer with RLV turned on.

Make the HUD, leash holder and unwelder with the same avatar, or they ignore each other.

## 1. The collar

1. Tag its prims, if you want any of these. A tag goes in the prim's **Description**, and one prim can have several.

   | Tag | What the prim does |
   |---|---|
   | `$leash_point` | The leash starts here. Its name is shown in the Leash menu. |
   | `$lock` | Only shows while the collar is locked. |
   | `$bell` | Shown or hidden by the Bell plugin. |
   | `$hovertext` | The Hovertext plugin's text floats here. |
   | `$nohide` | Stays visible when the collar is hidden. |

2. Put [`collar.lsl`](../src/collar/collar.lsl) in the root prim, with **Mono** ticked. If you change the leash point later,
   reset the script.

## 2. The HUD

Everything goes in the HUD's root prim.

1. **Scripts:** add every script in [`src/hud`](../src/hud), with **Mono** ticked. Name each one like its file, without `.lsl`.
   The one exception is `capture.lsl`: name it `!capture`.
2. **Notecards:** make one from each file in [`notecards/hud`](../notecards/hud), with the same name, without `.txt`.
3. **Poses:** add your own, or upload [the ones from OpenCollar](../assets/opencollar). A name starting with `+` makes it a
   Layer, which plays on top of the pose. A name starting with `~` hides it from the menu.
4. **Plugins:** add the ones you want. See the [plugin guide](PLUGINS.md).

Each script has its settings at the top. To change the name in the menus, edit `SYSTEM_NAME` in `main.lsl`.

## 3. Wear it

1. Select the HUD and use **Build → Scripts → Reset Scripts** once.
2. Wear the collar and the HUD. They find each other.
3. Touch either one to open the menu. Until someone is an Owner, the wearer can change everything.

**Resetting the HUD while the collar is unlocked wipes all its settings.** Putting in a new `main.lsl` does too. To keep them,
lock the collar first, or set `WIPE_ON_RESET` to `FALSE`.

If a script stops with a "Stack-Heap Collision", raise **Settings → Memory Limit** and reset that script.

## Leash holder (optional)

The leasher wears this, and the leash ends at it.

1. Put `$leash_point` in the description of the prim the leash should end at.
2. Add [`holder.lsl`](../src/leash_holder/holder.lsl).
3. To let people get one from **Leash → Get Holder**, name it `Aresia - Leash Holder`, make it copy and transfer, and
   put it in the HUD. The name is `HOLDER_ITEM` in `leash.lsl`.

## Unwelder (optional)

This is the only way to take off a weld, so make one if you use **Settings → Weldable**.

1. Put [`unwelder.lsl`](../src/unwelder/unwelder.lsl) in an object.
2. Name the part the fire comes out of `Flame Point`.
3. The sounds work by themselves. To use your own, change `CLICK_SOUND` (short) and `HISS_SOUND` (a loop) in the script.

Only an Owner of the welded collar can use it. It takes 60 seconds, or an hour on your own collar. Keep at least one Owner
while welded, or nothing can unweld it.

## Updates (optional)

Without this, the menu says "(Updates offline)" and everything else works.

The Update button needs a Second Life experience and your own delivery server, which isn't included here.

1. Save `main.lsl` with your experience selected.
2. Add these to the experience's data. The names are settings in `main.lsl`:

   | Setting | What to store under that name |
   |---|---|
   | `PRODUCT_KEY` | The newest version, like `1.0.1` |
   | `REDELIVERY_URL_KEY` | Your server's address |
   | `WEBSITE_KEY` | Your website, linked from the main menu (optional) |

The HUD sends your server `owner=<owner key>&redeliver=<PRODUCT_KEY>` as a POST. Keep the server's address in the experience's
data only: just the scripts saved with your experience can read it there.

When someone wears a new HUD next to their old one, the old one offers to move their settings over. Plugins have to be
added again by hand.

## Giving it away

Settings clear themselves when the collar and HUD get a new owner. Put these in the box as notecards:

- The cards in [`notecards/box`](../notecards/box). `ATTRIBUTIONS` has to be there, for the sounds, textures and poses from
  OpenCollar.
- `OpenCollar License`, with the text of [this file](../assets/opencollar/LICENSE.txt).

Keep OpenCollar's poses full permission (modify, copy, transfer).
