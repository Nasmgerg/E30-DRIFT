# Usage (from the repo root): python blender/track/track_layout.py  -> loop.npy, stats.json
"""Draft closed-loop layout for the E30 track (F3.1).

Reuses the surveyed render road (368 m, northbound) and adds a new section
that climbs the hillside to the east and comes back down to the start.
Blender coordinates: X east, Y north, Z up, metres.
"""
import json, math, sys
import numpy as np
from scipy.interpolate import CubicSpline, RegularGridInterpolator
from scipy.ndimage import gaussian_filter1d

S = json.load(open(sys.argv[1] if len(sys.argv) > 1 else "blender/track/track_survey.json"))
old = np.array([p[:3] for p in S["centerline"]])          # existing road, south -> north
T = S["terrain"]
terrain = RegularGridInterpolator((np.array(T["ys"]), np.array(T["xs"])),
                                  np.array(T["z"], dtype=float), bounds_error=False, fill_value=None)

def arc(cx, cy, r, a0, a1, n):
    """Points on a circle, angles in degrees (0 = east, counter-clockwise)."""
    a = np.radians(np.linspace(a0, a1, n))
    return np.c_[cx + r * np.cos(a), cy + r * np.sin(a)]

# New section, from the north end of the old road back to its south end (clockwise loop).
new_ctrl = np.vstack([
    [[-3.5, 235], [6, 268], [28, 296], [55, 318]],        # T7 fast right sweeper, climbing NE
    [[78, 338], [92, 358]],                               # T8 left kink back to north
    [[95, 372]],
    arc(113, 380, 18, 180, 0, 9),                         # T9 uphill right hairpin (180 deg)
    [[131, 362], [134, 330]],
    [[148, 290], [168, 250], [152, 208], [172, 166]],     # T10-T12 esses on the hillside
    [[183, 115], [178, 62], [172, 15]],                   # T13 long fast right
    [[182, -25], [205, -52], [228, -64]],                 # T14 left kink, heading east
    arc(240, -80, 16, 90, -90, 9),                        # T15 right hairpin (180 deg)
    [[220, -100.7], [180, -110.1], [140, -119.5], [100, -128.9], [60, -138.3], [20, -147.7]],  # long downhill straight
    [[-12, -153], [-34, -146], [-46, -128]],              # final right after the straight
    [[-47, -110]],
])

pts2 = np.vstack([old[:, :2], new_ctrl])
# Closed Catmull-Rom style: periodic cubic spline over chord length.
loop = np.vstack([pts2, pts2[:1]])
d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(loop, axis=0), axis=1))]
cs = CubicSpline(d, loop, bc_type="periodic")
L = d[-1]
s = np.linspace(0, L, int(L / 2) + 1)
xy = cs(s)
seg = np.linalg.norm(np.diff(xy, axis=0), axis=1)
length = seg.sum()

# Curvature radius
d1 = cs(s, 1); d2 = cs(s, 2)
k = (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.maximum(np.linalg.norm(d1, axis=1) ** 3, 1e-9)
radius = 1 / np.maximum(np.abs(k), 1e-6)

# Elevation: keep the old road's own heights; new part follows terrain, smoothed, grade-limited.
n_old = len(old)
s_old_end = d[n_old - 1]
z = terrain(np.c_[xy[:, 1], xy[:, 0]])
on_old = s <= s_old_end
# old road heights by nearest survey point
for i in np.where(on_old)[0]:
    j = np.argmin(np.linalg.norm(old[:, :2] - xy[i], axis=1)); z[i] = old[j, 2]
z_new = gaussian_filter1d(z, 12, mode="wrap")
z = np.where(on_old, z, z_new)
z = gaussian_filter1d(z, 3, mode="wrap")
grade = np.diff(z) / np.maximum(seg, 1e-6)

# Self-clearance: minimum distance between parts of the loop more than 60 m apart along the path
P = xy[::3]; sp = s[::3]
dm = np.linalg.norm(P[:, None] - P[None], axis=2)
ds = np.abs(sp[:, None] - sp[None]); ds = np.minimum(ds, L - ds)
dm[ds < 60] = 1e9
clear = dm.min()

stats = {
    "length_m": round(float(length)),
    "min_radius_m": round(float(radius.min()), 1),
    "radius_below_20m_count": int((radius < 20).sum()),
    "max_grade_pct": round(float(np.abs(grade).max() * 100), 1),
    "z_range": [round(float(z.min()), 1), round(float(z.max()), 1)],
    "min_clearance_m": round(float(clear), 1),
}
print(json.dumps(stats))
np.save("loop.npy", np.c_[xy, z])
json.dump({"stats": stats, "s_old_end": float(s_old_end)}, open("stats.json", "w"))
