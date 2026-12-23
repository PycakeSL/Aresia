<div align="center">

<img src="docs/readme/logo.svg" alt="Aresia logo" width="160">

# Aresia

**An upgraded collar system for anyone to enjoy.**<br>
Free and open source, for Second Life.

[![Marketplace](docs/readme/button-marketplace.svg)](https://marketplace.secondlife.com/p/Aresia-Collar-System/29052672)&nbsp;
[![Website](docs/readme/button-website.svg)](https://aresia-collar.pages.dev/)

</div>

## Why open source?

I have tried a lot of collar systems in Second Life. Some are better than others, but I have my biases. I started this project a while ago with the intention of making it closed source. However, I believe a system like this is better off free and open for everyone, because any problems can then be dealt with transparently.

## What it does

- **Your own collar:** works with any collar you can modify. The scripts live in a HUD, and the collar only needs one.
- **Access:** Owner and Trust ranks, a block list, and Public, Friends and Group.
- **Lock and Weld:** a welded collar only comes off with an Unwelder.
- **Leash:** follow, anchor, pass, and teleports that bring the wearer along.
- **RLV:** more than 70 restrictions, a relay, Force Sit and exceptions.
- **Capture:** lets people without access capture the wearer, if it's turned on.
- **Animations:** poses, and layers that play on top of them.
- **Plugins:** Spy, Curfew, Wardrobe, AntiAFK, Timer, Proximity, Bell, Locations and Hovertext.

## Getting it

**Just want to wear it?** Get it on the [Marketplace](https://marketplace.secondlife.com/p/Aresia-Collar-System/29052672). The [website](https://aresia-collar.pages.dev/) explains every menu and chat command.

**Want to build or change it?** Start with the [setup guide](docs/SETUP.md). The [plugin guide](docs/PLUGINS.md) covers each plugin and how to write your own.

| Folder | What's in it |
|---|---|
| [`src`](src) | The scripts, by the object they go in: `hud`, `plugins`, `collar`, `leash_holder` and `unwelder` |
| [`notecards`](notecards) | The help cards for the HUD and the plugins, and the cards that come in the box |
| [`assets`](assets) | The poses from OpenCollar |
| [`docs`](docs) | The guides |

## Bugs and ideas

Found a problem or have an idea? Open an issue here, or use the form on the [website](https://aresia-collar.pages.dev/). For a script error, copy the whole message and say what you were doing.

Changes are welcome too. Each script has its settings at the top.

## License

Aresia is under the [GNU GPL version 3](LICENSE): use it, change it and share it, but if you share a changed version, its code has to stay open too.

The sounds, leash textures and [poses](assets/opencollar) Aresia uses from [OpenCollar](https://github.com/OpenCollarTeam/OpenCollar) keep their own licenses. They're listed in [ATTRIBUTIONS](notecards/box/ATTRIBUTIONS.txt).

<sub>Aresia isn't made or supported by Linden Lab or OpenCollar.</sub>
