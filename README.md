# E30 Drift

A small arcade drift game made with **Godot 4.8**: a red BMW M3 E30 EVO on a closed Japanese mountain road at sunset, with lap times and drift scoring.

> Work in progress. Status, plan and devlog: see [`docs/DEVLOG.md`](docs/DEVLOG.md).

## How to play (v0.1 test build)

1. Unzip `E30-Drift-v0.1-windows.zip` anywhere and run `E30-Drift.exe` (Windows 10/11, 64-bit). Keep the `.exe` and the `.pck` file together.
2. Start a race, cross the start line, drive the loop. Checkpoints must be passed in order.
3. Best lap and best drift lap are saved on your PC (`%APPDATA%\Godot\app_userdata\E30 Drift`).

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Throttle / brake | W / S or Up / Down | right / left trigger |
| Steer | A / D or Left / Right | left stick |
| Handbrake | Space | A |
| Reset to last checkpoint | Backspace | B |
| Camera (chase / bonnet) | V | RB |
| Pause | Esc | Start |

## Planned features

- Arcade drift handling (keyboard and gamepad)
- Closed touge-style loop track built in Blender (done: 1.5 km, terrain, trees, sunset sky)
- Lap timer, best lap, drift score with combo multiplier (done in v0.1)
- Chase and bonnet camera, engine sound, tyre squeal, smoke and skid marks (done)
- Windows build (download from Releases)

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

## Credits and licenses

Code: MIT (see `LICENSE`). The car model is **"[FREE] BMW M3 E30" by Martin Trafas**, licensed under CC BY 4.0 and modified for this project; full list in [`CREDITS.md`](CREDITS.md).

Unofficial fan project. Not affiliated with or endorsed by BMW AG. BMW and M3 are trademarks of BMW AG.
