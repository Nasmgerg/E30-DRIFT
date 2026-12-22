# E30 Drift

A small arcade drift game made with **Godot 4.8**: a red BMW M3 E30 EVO on a closed Japanese mountain road at sunset, with lap times and drift scoring.

![Two linked drifts through the S-bend](docs/screenshots/drift.gif)

| | |
| --- | --- |
| ![The car](docs/screenshots/front.png) | ![Final corner](docs/screenshots/final_corner.png) |
| ![Start of a drift](docs/screenshots/drift.png) | ![Behind the start line](docs/screenshots/start.png) |

> v0.1 test build: download it from [Releases](https://github.com/Nasmgerg/E30-DRIFT/releases). Plan and history: [`docs/DEVLOG.md`](docs/DEVLOG.md).

## Features

- Arcade drift handling for keyboard and gamepad, with a drift assist
- 1.5 km closed touge loop built in Blender: 15 corners, two hairpins, a 270 m downhill straight
- Lap timer, saved best lap, drift score with a combo multiplier
- Chase and bonnet camera, exhaust pops, tyre squeal, smoke, skid marks, headlights and working brake lights
- Round rev counter with a drift angle lamp, and a live minimap of the loop
- Sunset sky, cherry trees and falling petals from the original Blender render scene
- Four graphics levels, from Low to Ultra (3D grass, sun beams, soft shadows)
- Two engine sounds: recordings by SCIBSOUND from the [E30 drift sound mod](https://www.overtake.gg/downloads/scibsound-bmw_m3_e30_drift-sound-mod.38591/), and a synthesised one

## How to play

1. Download `E30-Drift-v0.1-windows.zip` from [Releases](https://github.com/Nasmgerg/E30-DRIFT/releases), unzip it anywhere, and run `E30-Drift.exe`. Keep all files of the folder together.
2. Start a race, cross the start line, drive the loop. Checkpoints must be passed in order.
3. To drift: steer into the corner, tap the handbrake, then stay on the throttle. Steer the other way to straighten the car.
4. Best lap and best drift lap are saved on your PC (`%APPDATA%\Godot\app_userdata\E30 Drift`).

Windows may show a SmartScreen warning, because the game is not code-signed: *More info > Run anyway*.
Needs 64-bit Windows 10/11 and a graphics card with Direct3D 12 or Vulkan. If it runs slowly, set Graphics to Low in Settings.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Throttle / brake | W / S or Up / Down | right / left trigger |
| Steer | A / D or Left / Right | left stick |
| Handbrake | Space | A |
| Reset to last checkpoint | Backspace | B |
| Camera (chase / bonnet) | V | RB |
| Pause | Esc | Start |

## Tech

| Part | Tool |
| --- | --- |
| Engine | Godot 4.8 (GDScript, Jolt physics) |
| Vehicle physics | based on [Godot Easy Vehicle Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics) (MIT) |
| 3D | Blender 5.x, exported as glTF 2.0 |

## Repository layout

```
blender/   Blender source files (Git LFS)
godot/     Godot project
docs/      devlog and tuning notes
```

## Building it yourself

Open `godot/project.godot` in Godot 4.8. The SCIBSOUND recordings are part of the released game with the author's permission, but on the author's request not of this repository, so a build from source uses the synthesised engine sound. To add them, download the mod from its page and run `tools/audio/import_scibsound.py`.

`tools/benchmark.bat` measures the frame rate and every render pass of the exported game on all graphics levels.

## Credits and licenses

Code: MIT (see `LICENSE`). The car model is **"[FREE] BMW M3 E30" by Martin Trafas**, licensed under CC BY 4.0 and modified for this project. The engine sound is by **SCIBSOUND**, used with permission: please do not extract or share the files. Full list in [`CREDITS.md`](CREDITS.md).

Unofficial fan project. Not affiliated with or endorsed by BMW AG. BMW and M3 are trademarks of BMW AG.
