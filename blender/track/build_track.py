"""Builds the E30 track meshes from TRK_Centerline (F3.3-F3.4):
TRK_Road (road surface), TRK_Guardrail, TRK_Delineators,
TRK_Wall_Collision-colonly (invisible walls, collision only in Godot),
the CP_xx checkpoint empties and the SPAWN empty (F3.5),
TRK_Road_Collision-colonly and TRK_Grass-col (F3.6).

Run inside E30_GAME_track.blend (Scripting tab, or exec(open(path).read())).
Re-run it whenever TRK_Centerline changes; it replaces all of them.

Cross-section copied from the render road (ENV-Road / ENV-RoadMarkings):
  asphalt 2 x 3.8 m, shoulders 1.4 m dropping 0.7 m, white edge lines
  0.15 m wide at 3.40-3.55 m, yellow centre line 0.16 m wide.
The markings are part of the road mesh (own material slots) instead of a
separate mesh 6 mm above it, so the game has no z-fighting.
"""
import bpy, bmesh, math
from mathutils import Vector
from mathutils.geometry import interpolate_bezier

CURVE = "TRK_Centerline"
OUT = "TRK_Road"
STEP = 1.0             # metres between cross-sections
MAX_BANK_DEG = 4.0     # banking in the tightest corners
BANK_RADIUS = 60.0     # radius where banking reaches 1/4 of the max (k * 60 * max, clamped)
UV_SCALE = 0.25        # 1 UV unit = 4 m

# (lateral offset m, height m, material index) from left edge to right edge.
# Material index of a face = the value at its left vertex.
PROFILE = [
    (-5.20, -0.70, 0),  # left shoulder outer edge
    (-3.80,  0.00, 0),  # asphalt edge
    (-3.55,  0.00, 1),  # white edge line
    (-3.40,  0.00, 0),
    (-0.08,  0.00, 2),  # yellow centre line
    ( 0.08,  0.00, 0),
    ( 3.40,  0.00, 1),  # white edge line
    ( 3.55,  0.00, 0),
    ( 3.80,  0.00, 0),
    ( 5.20, -0.70, 0),  # right shoulder outer edge
]
MATERIALS = ["ENV-Asphalt", "ENV-RoadPaint", "ENV-RoadPaintYellow"]


def sample_curve(ob, step):
    """Dense points along the cyclic Bezier, resampled to an even spacing."""
    sp = ob.data.splines[0]
    bps = sp.bezier_points
    mw = ob.matrix_world
    dense = []
    n = len(bps)
    for i in range(n):
        a, b = bps[i], bps[(i + 1) % n]
        seg = interpolate_bezier(a.co, a.handle_right, b.handle_left, b.co, 24)
        dense.extend(mw @ p for p in seg[:-1])
    # resample by arc length
    d = [0.0]
    for i in range(1, len(dense) + 1):
        d.append(d[-1] + (dense[i % len(dense)] - dense[i - 1]).length)
    total = d[-1]
    count = int(round(total / step))
    out, j = [], 0
    for k in range(count):
        s = total * k / count
        while d[j + 1] < s:
            j += 1
        t = (s - d[j]) / max(d[j + 1] - d[j], 1e-9)
        out.append(dense[j].lerp(dense[(j + 1) % len(dense)], t))
    return out, total


def smooth(values, radius):
    n = len(values)
    return [sum(values[(i + o) % n] for o in range(-radius, radius + 1)) / (2 * radius + 1) for i in range(n)]


def track_frames():
    """Cross-section frames every STEP metres: (point, tangent, banked right, banked up)."""
    ob = bpy.data.objects[CURVE]
    pts, total = sample_curve(ob, STEP)
    n = len(pts)
    tang = [(pts[(i + 1) % n] - pts[i - 1]).normalized() for i in range(n)]
    # signed curvature in the ground plane (+ = left turn), smoothed over about +-10 m
    curv = []
    for i in range(n):
        a, b = tang[i - 1].to_2d().normalized(), tang[(i + 1) % n].to_2d().normalized()
        ang = math.atan2(a.x * b.y - a.y * b.x, a.dot(b))
        curv.append(ang / (2 * STEP))
    curv = smooth(curv, int(10 / STEP))
    bank = [max(-1.0, min(1.0, k * BANK_RADIUS)) * math.radians(MAX_BANK_DEG) for k in curv]

    frames = []
    for i in range(n):
        t = tang[i]
        right = t.cross(Vector((0, 0, 1))).normalized()
        b = bank[i]   # positive bank (left turn) lifts the right side
        right_b = (right * math.cos(b) + Vector((0, 0, 1)) * math.sin(b)).normalized()
        up = right_b.cross(t).normalized()
        frames.append((pts[i], t, right_b, up))
    return frames, total, bank


def link_object(name, me, collection, hide_render=False):
    ob = bpy.data.objects.get(name) or bpy.data.objects.new(name, me)
    ob.data = me
    col = bpy.data.collections.get(collection) or bpy.data.collections.new(collection)
    if col.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(col)
    if ob.name not in col.objects:
        col.objects.link(ob)
    ob.hide_render = hide_render
    return ob


def new_mesh(name, materials):
    me = bpy.data.meshes.get(name) or bpy.data.meshes.new(name)
    # Set the material slots first: clearing them after to_mesh() resets every face to slot 0.
    me.materials.clear()
    for m in materials:
        me.materials.append(bpy.data.materials[m])
    return me


def build_road(frames, total, bank):
    n = len(frames)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows = []
    for p, t, right_b, up in frames:
        rows.append([bm.verts.new(p + right_b * off + up * h) for off, h, _ in PROFILE])
    for i in range(n):
        r0, r1 = rows[i], rows[(i + 1) % n]
        v0, v1 = i * STEP * UV_SCALE, (i + 1) * STEP * UV_SCALE
        for c in range(len(PROFILE) - 1):
            # winding: left-near, right-near, right-far, left-far -> normal points up
            f = bm.faces.new((r0[c], r0[c + 1], r1[c + 1], r1[c]))
            f.material_index = PROFILE[c][2]
            u0, u1 = PROFILE[c][0] * UV_SCALE, PROFILE[c + 1][0] * UV_SCALE
            for loop, (u, v) in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                loop[uv].uv = (u, v)
    bm.normal_update()
    up_faces = sum(1 for f in bm.faces if f.normal.z > 0)

    me = new_mesh(OUT, MATERIALS)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    link_object(OUT, me, "TRK_Road")
    return {"length_m": round(total, 1), "sections": n, "faces": len(me.polygons),
            "faces_up": up_faces, "max_bank_deg": round(math.degrees(max(abs(x) for x in bank)), 2)}


# ---------------------------------------------------------------- F3.4 props
# Measured on the render scene: W-beam rail 0.31 m tall at 0.44-0.75 m, 4.24 m left of
# the centre; posts 0.07 x 0.08 m every 2 m; red/white delineators 0.1 m square,
# 1.15 m tall, every 16 m, 4.05 m right of the centre.
RAIL_OFFSET = -4.24
# W-beam profile: (distance towards the road, height). Closed loop with a flat back.
RAIL_PROFILE = [(0.00, 0.44), (0.05, 0.47), (0.05, 0.53), (0.00, 0.57), (0.00, 0.62),
                (0.05, 0.66), (0.05, 0.72), (0.00, 0.75), (-0.04, 0.75), (-0.04, 0.44)]
POST_SPACING = 2.0
POST_SIZE = (0.07, 0.08)
POST_Z = (-0.42, 0.72)
DELIN_OFFSET = 4.05
DELIN_SPACING = 16.0
# (bottom, top, material index): white, red band, white
DELIN_BANDS = [(-0.15, 0.65, 0), (0.65, 0.86, 1), (0.86, 1.00, 0)]
WALL_LEFT = -4.20     # in front of the guardrail
WALL_RIGHT = 5.60     # just past the shoulder, the car may use the shoulder
WALL_Z = (-1.5, 2.0)


def shoulder_height(off):
    """Height of the road profile at a lateral offset (the shoulders drop off)."""
    a = abs(off)
    return 0.0 if a <= 3.8 else -0.7 * min(a - 3.8, 1.4) / 1.4


def box(bm, centre, t, r, u, sx, sy, z0, z1, mat):
    """Axis-aligned box in a frame: sx across (r), sy along (t), z0..z1 along u."""
    corners = []
    for z in (z0, z1):
        for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            corners.append(bm.verts.new(centre + r * (dx * sx / 2) + t * (dy * sy / 2) + u * z))
    b, top = corners[:4], corners[4:]
    faces = [(b[3], b[2], b[1], b[0]), tuple(top)] + [(b[i], b[(i + 1) % 4], top[(i + 1) % 4], top[i]) for i in range(4)]
    for f in faces:
        bm.faces.new(f).material_index = mat


def build_guardrail(frames):
    n = len(frames)
    bm = bmesh.new()
    rows = []
    for p, t, r, u in frames:
        side = -1.0 if RAIL_OFFSET < 0 else 1.0    # towards the road
        rows.append([bm.verts.new(p + r * (RAIL_OFFSET - side * d) + u * h) for d, h in RAIL_PROFILE])
    m = len(RAIL_PROFILE)
    for i in range(n):
        a, b = rows[i], rows[(i + 1) % n]
        for c in range(m):
            bm.faces.new((a[c], b[c], b[(c + 1) % m], a[(c + 1) % m]))
    step = int(round(POST_SPACING / STEP))
    for i in range(0, n, step):
        p, t, r, u = frames[i]
        # post just behind the rail (away from the road), heights relative to the road plane
        box(bm, p + r * (RAIL_OFFSET - 0.08), t, r, u, POST_SIZE[0], POST_SIZE[1], POST_Z[0], POST_Z[1], 0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = new_mesh("TRK_Guardrail", ["ENV-Guardrail"])
    bm.to_mesh(me)
    bm.free()
    link_object("TRK_Guardrail", me, "TRK_Road")
    return len(me.polygons)


def build_delineators(frames):
    bm = bmesh.new()
    step = int(round(DELIN_SPACING / STEP))
    count = 0
    for i in range(0, len(frames), step):
        p, t, r, u = frames[i]
        base = p + r * DELIN_OFFSET
        flat_r = Vector((r.x, r.y, 0)).normalized()
        flat_t = Vector((t.x, t.y, 0)).normalized()
        for z0, z1, mat in DELIN_BANDS:
            box(bm, base, flat_t, flat_r, Vector((0, 0, 1)), 0.1, 0.1, z0, z1, mat)
        count += 1
    me = new_mesh("TRK_Delineators", ["ENV-PostWhite", "ENV-PostRed"])
    bm.to_mesh(me)
    bm.free()
    link_object("TRK_Delineators", me, "TRK_Road")
    return count


def build_walls(frames):
    """Invisible walls on both sides; faces point towards the road."""
    n = len(frames)
    bm = bmesh.new()
    for off in (WALL_LEFT, WALL_RIGHT):
        h = shoulder_height(off)
        rows = [(bm.verts.new(p + r * off + Vector((0, 0, WALL_Z[0] + h))),
                 bm.verts.new(p + r * off + Vector((0, 0, WALL_Z[1]))))
                for p, t, r, u in frames]
        for i in range(n):
            a, b = rows[i], rows[(i + 1) % n]
            if off < 0:
                bm.faces.new((a[0], b[0], b[1], a[1]))   # normal points right, to the road
            else:
                bm.faces.new((a[0], a[1], b[1], b[0]))   # normal points left, to the road
    me = new_mesh("TRK_Wall_Collision-colonly", [])
    bm.to_mesh(me)
    bm.free()
    ob = link_object("TRK_Wall_Collision-colonly", me, "TRK_Collision", hide_render=True)
    ob.display_type = 'WIRE'
    return len(me.polygons)


# ---------------------------------------------------------------- F3.5 markers
CHECKPOINT_SPACING = 100.0   # metres; CP_00 is the start/finish line
GATE_WIDTH = 12.0            # covers road + shoulders
GATE_HEIGHT = 5.0


def place_empty(name, p, t, size, collection):
    ob = bpy.data.objects.get(name) or bpy.data.objects.new(name, None)
    col = bpy.data.collections.get(collection) or bpy.data.collections.new(collection)
    if col.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(col)
    if ob.name not in col.objects:
        col.objects.link(ob)
    ob.location = p
    # local +Y points along the driving direction; after the glTF axis swap it becomes -Z,
    # which is forward in Godot (the car also faces -Z)
    ob.rotation_euler = (0.0, 0.0, math.atan2(-t.x, t.y))
    ob.empty_display_type = 'SINGLE_ARROW'
    ob.empty_display_size = size
    return ob


def build_markers(frames, total):
    for ob in [o for o in bpy.data.objects if o.name.startswith("CP_")]:
        bpy.data.objects.remove(ob)
    count = int(total // CHECKPOINT_SPACING)
    step = len(frames) / count
    for k in range(count):
        p, t, r, u = frames[int(round(k * step)) % len(frames)]
        ob = place_empty("CP_%02d" % k, p + Vector((0, 0, GATE_HEIGHT / 2)), t, 6.0, "TRK_Checkpoints")
        ob["gate_width"] = GATE_WIDTH
        ob["gate_height"] = GATE_HEIGHT
        ob.scale = (1.0, 1.0, 1.0)   # keep scale 1: the gate size comes from the custom properties
    # spawn 6 m behind the start line, 0.6 m above the road
    p, t, r, u = frames[-int(6 / STEP)]
    place_empty("SPAWN", p + u * 0.6, t, 3.0, "TRK_Layout")
    return count


# ---------------------------------------------------------------- F3.6 collision
COLLISION_STEP = 1.0                       # metres between sections (same as the visible road: no gap)
COLLISION_PROFILE = [(-5.20, -0.70), (-3.80, 0.00), (3.80, 0.00), (5.20, -0.70)]
GRASS_WIDTH = 6.0                          # flat strip outside each shoulder, under the walls


def strip_mesh(frames, profile, step_every):
    """Quads between consecutive sections for a list of (offset, height) points."""
    bm = bmesh.new()
    rows = [[bm.verts.new(p + r * off + u * h) for off, h in profile]
            for p, t, r, u in frames[::step_every]]
    n = len(rows)
    for i in range(n):
        a, b = rows[i], rows[(i + 1) % n]
        for c in range(len(profile) - 1):
            bm.faces.new((a[c], a[c + 1], b[c + 1], b[c]))
    return bm


def build_collision(frames):
    every = int(round(COLLISION_STEP / STEP))
    bm = strip_mesh(frames, COLLISION_PROFILE, every)
    me = new_mesh("TRK_Road_Collision-colonly", [])
    bm.to_mesh(me)
    bm.free()
    ob = link_object("TRK_Road_Collision-colonly", me, "TRK_Collision", hide_render=True)
    ob.display_type = 'WIRE'
    road_faces = len(me.polygons)

    # Temporary grass strips (visible, Godot makes collision from the -col suffix).
    # The real terrain comes in F7.
    if "TRK_Grass" not in bpy.data.materials:
        m = bpy.data.materials.new("TRK_Grass")
        m.diffuse_color = (0.18, 0.32, 0.12, 1.0)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.18, 0.32, 0.12, 1.0)
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    bm = bmesh.new()
    for side in (-1, 1):
        prof = [(5.20, -0.70), (5.20 + GRASS_WIDTH, -0.70)]
        if side < 0:
            prof = [(-o, h) for o, h in reversed(prof)]
        part = strip_mesh(frames, prof, every)
        tmp = bpy.data.meshes.new("_tmp_grass")
        part.to_mesh(tmp)
        part.free()
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    me = new_mesh("TRK_Grass-col", ["TRK_Grass"])
    bm.to_mesh(me)
    bm.free()
    link_object("TRK_Grass-col", me, "TRK_Road")
    return road_faces, len(me.polygons)


def build():
    frames, total, bank = track_frames()
    info = build_road(frames, total, bank)
    info["guardrail_faces"] = build_guardrail(frames)
    info["delineators"] = build_delineators(frames)
    info["wall_faces"] = build_walls(frames)
    info["checkpoints"] = build_markers(frames, total)
    info["road_collision_faces"], info["grass_faces"] = build_collision(frames)
    return info


result = build()
print(result)
