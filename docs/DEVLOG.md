# Devlog

Newest entry first. The full project plan lives in a separate planning doc ("E30 Drift – Godot játék projektterv").

| Date | Phase | What happened | Result / next step |
| --- | --- | --- | --- |
| 2026-12-20 | F3.0 | Surveyed the render scene (Blender 5.3): ENV-Road is a plain mesh (no curve), about 295 m long along Y and 57 m wide in total, 5.9k tris; markings, guardrail, delineators are separate meshes. ENV-Terrain is 24 km wide with 528k tris (too heavy for the game). Car: body 81.5k tris, each wheel about 7k (rim+tire), car faces Blender -Y (front axle at y=-1.35) | The loop will be a new closed curve that reuses this road section's shape; terrain gets rebuilt low-poly |
| 2026-12-20 | F1.2 | Copied addons/gevp (with its MIT LICENSE) into godot/addons; merged GEVP input map (gamepad deadzone 0.1 for throttle, brake, steering), 120 physics ticks, physics interpolation on, Jolt | Open the project once in Godot to verify |
| 2026-12-20 | F1.1 / gate 1 | GEVP demo_drift runs on Godot 4.8 without errors, 60 FPS (V-Sync cap) on the Legion 5; drifting works, a bit hard on keyboard | Decision: GEVP is the base (option a) |
| 2026-12-20 | F0 | Godot 4.8-stable downloaded (D:\Tools), Windows x86_64 export template installed, Git LFS initialised, private GitHub repo (Nasmgerg/E30-DRIFT), base files (.gitignore, .gitattributes, README, CREDITS, LICENSE, docs), empty Godot project in godot/ | First push, then F1 technical test with Godot Easy Vehicle Physics |
| 2026-12-20 | Plan | Research, two independent reviews, project plan with phases F0–F8 | Start F0 |
