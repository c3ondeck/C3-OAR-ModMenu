<div align="center">

```
     ___________
    / ____/__  /
   / /     /_ <
  / /___ ___/ /
  \____//____/
```

# C3 mod menu for One Armed Robber

A one-click mod menu for **One Armed Robber**, with its own in-game window.
Built for solo play and lobbies you host with friends.

</div>

## Install

1. Download this repository as a zip (**Code → Download ZIP**) and extract it anywhere.
2. Double-click **`Install.bat`**.


Run it again any time to update. Your `config.lua` is kept.

> If Windows shows "Windows protected your PC", click **More info → Run anyway**. The installer is a plain PowerShell script you can read in `install.ps1`.

## Using it

The C3 window opens a few seconds after the game starts, and closes when the game closes.
**Insert** or **F1** shows and hides it. Hover over any button for a description.

Play in **windowed** or **borderless** mode so the menu can sit on top of the game.

## Features

| Key | Feature | What it does |
|---|---|---|
| F2 | Noclip | Fly through walls. Space goes up, Left Ctrl goes down |
| F3 | Midas Touch | Turns the prop or NPC you're aiming at into a gold bar |
| F4 | Speed | Cycles movement speed x1 / x2 / x4 |
| F5 | Rapid fire | Your gun fires as fast as it can, full auto |
| F6 / F7 / F8 | Spawn valuables | A real gold bar / cash / jewellery in front of you |
| F10 | Make It Rain | Cash and gold bars fall from the sky around you |
| F11 | Yeet Cops | Launches every NPC into the air |
| Alt+1 | Jewel Stand | Spawns a jewellery display stand to smash |
| Alt+2 | Ram | Spawns a battering ram |
| Alt+3 | Keycard | Spawns a keycard |
| Alt+4 | Duffel | Spawns a duffel bag |
| Alt+5 | Weapon Bag | Spawns a weapon bag |
| Alt+6 | Statue | Freezes every NPC in place |
| Alt+7 | Moon Jump | Low gravity and high jumps |
| Alt+8 | Size | Normal / giant / tiny |

Spawning and the chaos features only work solo or when you're the host.

## Project layout

```
Install.bat               one-click installer (runs install.ps1)
install.ps1               finds the game, installs UE4SS, the mod and the C3 window
OARModMenu/               the UE4SS Lua mod
  Scripts/main.lua        features, hotkeys and the link to the C3 window
  Scripts/config.lua      class paths and tuning values
C3Menu/C3Menu.cs          the C3 window (WinForms, C# 5 / .NET Framework 4)
```

### For modders

Press **F9** in a level to write the game's loaded weapon, valuable and NPC classes to `scout.txt` in the mod folder.
Add new class paths to `config.lua` to spawn other items.

## Uninstall

Delete `OAR\Binaries\Win64\ue4ss\Mods\OARModMenu`, or delete `dwmapi.dll` and the `ue4ss` folder in `OAR\Binaries\Win64` to remove UE4SS entirely.

---

<div align="center">

made by **C3** · [GitHub](https://github.com/c3ondeck?tab=repositories) · [Ko-fi](https://ko-fi.com/c3ondeck)

</div>
