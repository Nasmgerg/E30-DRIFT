# E30 Drift

A small arcade drift game made with **Godot 4.8**: a red BMW M3 E30 EVO on a closed Japanese mountain road at sunset, with lap times and drift scoring.

> Work in progress. Status, plan and devlog: see [`docs/DEVLOG.md`](docs/DEVLOG.md).

## Planned features

- Arcade drift handling (keyboard and gamepad)
- Closed touge-style loop track built in Blender
- Lap timer, best lap, drift score with combo multiplier
- Chase camera, engine sound, tyre smoke and skid marks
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
