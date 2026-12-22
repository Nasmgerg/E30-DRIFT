# Drift tuning log

One row per change: what, from what to what, and how it felt. Newest entry first.

| Date | Parameter | Old → new | Feel (keyboard / gamepad) | Keep? |
| --- | --- | --- | --- | --- |
| 2026-12-22 | ride height (wheel ray origins) | front 0.371 -> 0.326 m, rear 0.391 -> 0.331 m; track front 1.394 -> 1.370, rear 1.418 -> 1.402 m | user: wheels cut into the arches, wants stock height. Handling the same in the bot test | keep |
| 2026-12-22 | car body friction (PhysicsMaterial) | 1.0 -> 0.05 | the car slides along the guardrail instead of sticking to it; 24 bot laps: resets 7 -> 0, wall time 42.5 -> 9.9 s | keep |
| 2026-12-21 | drift assist (rewritten) | kick + spin guard -> slip-angle controller: neutral 30 deg, steering +/-14 deg, handbrake 36 deg, turn_accel 4.5, drift_push_accel 1.4 | keyboard bot: entry peaks 37-43 deg for any handbrake length at 50-110 km/h, 0 spins (old: 43-64 deg) | test |
| 2026-12-21 | steering (new controller) | fixed 0.85 rad lock -> lock limited by speed (grip_accel 13, extra_angle_deg 5), steer_in 0.18 s, steer_out 0.10 s; drift_countersteer 0.85, drift_trim_deg 10 | keyboard bot: 7 laps, 0 spins | test |
| 2026-12-21 | handbrake_strength | 0.5 -> 0.35 | starts the slide without killing the speed | test |
| 2026-12-21 | GEVP steering filters | countersteer_assist 0.45 -> 0, steering_slip_assist 0.35 -> 10 (off), steering_speed / countersteer_speed -> 200 (off) | they fought the new controller | keep |
| 2026-12-21 | coefficient_of_friction["Road"] | tried 2.0 / 2.25 / 2.5 with the new controller | 2.0 slides a little more (1 wall touch in 2 laps), 2.5 is worse (5 hits, 1 reset); stays 2.25 | keep |
| 2026-12-21 | coefficient_of_friction["Road"] | 2.5 → 2.25 | user: 2.5 too sticky without handbrake; straight-line stability now comes from the drift assist, so grip can go back down. Bot test: holds a 30 deg drift about 4 s of 6 | test |
| 2026-12-21 | handbrake (new controller) | GEVP: full force + clutch in → 50 % force, clutch stays out | user: handbrake was just a second brake and did not help drifting | test |
| 2026-12-21 | drift assist (new) | straight yaw damping 3.0, handbrake kick 1.6 rad/s × 5.0, spin guard from 50 deg, drift push 2 m/s² | all values are exported on the DriftAssist node | test |
| 2026-12-21 | coefficient_of_friction["Road"] | 2.0 → 2.5 | fixes the high-speed spin: at 2.0 the rear tyres kept about 25-45 % wheelspin in 3rd gear, lost side grip and the car spun at about 115 km/h. At 2.5: straight to 155 km/h, power oversteer at 60 km/h still works (headless test) | test (needs a feel check) |
| 2026-12-20 | max_torque | 800 → 600 Nm | rear wheels spun up even when driving straight, car snapped left or right at random | test |
| 2026-12-20 | vehicle_mass | 1200 → 1300 kg | closer to the demo car, a bit more traction | test |
| 2026-12-20 | front / rear tyre width | 225 / 225 → 245 / 275 mm | 225 rear gave much less grip than the demo car (275) | test |
| 2026-12-20 | front / rear camber | 0.136 → 0.035 rad (7.8 → 2 deg) | wheels looked strongly tilted | test |
| 2026-12-20 | max_steering_angle | 1.2 rad (69 deg) → 0.85 rad (49 deg) | front wheels flicked left-right while drifting | test |
| 2026-12-20 | countersteer_assist | 0.75 → 0.45 | less automatic countersteer, less wheel flicking | test |
| 2026-12-20 | steering_slip_assist | 0.5 → 0.35 | lets the player hold more angle | test |
| 2026-12-20 | steering_speed / countersteer_speed | 4.25 / 11.0 → 3.0 / 8.0 | smoother keyboard steering | test |
