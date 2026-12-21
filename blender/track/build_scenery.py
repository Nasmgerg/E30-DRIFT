"""Builds the scenery around the E30 track (F7.1-F7.2). Run inside E30_GAME_track.blend
after build_track.py.

- TRK_Grass_Verge-col: a ribbon along both sides of the road (up to 36 m): a flat
  grass verge continuing the banked shoulder edge to 11.2 m, then easing into the
  natural slope (about 1 : 2.5). Trimmed on the inside of tight bends and where
  it would reach another part of the road. Its outer edge dips under the grid.
- TRK_Terrain-col: terrain grid (6 m) from the render scene's terrain heights
  (blender/track/track_survey.json); hidden 2 m under the road and the ribbon.
  Godot makes collision from the -col suffix (group Grass for the verge).
- SCN_Pine, SCN_Cherry: low-poly tree meshes (exported to godot/assets/scenery).
- blender/track/scatter.json: tree positions in Godot coordinates, built from
  distance-to-road rules; Godot draws them with MultiMeshInstance3D.
- BG_Mount1, BG_Mount2, BG_CityLights: the render scene's mountain rings and city
  lights, appended from E30_EVO.blend and decimated (225k -> about 13k / 9k faces).
"""
import bpy, bmesh, json, math, random
from mathutils import Vector, noise
from mathutils.kdtree import KDTree

ROOT = r"D:\Tools\E30-DRIFT"
SURVEY = ROOT + r"\blender\track\track_survey.json"
SCATTER_OUT = ROOT + r"\blender\track\scatter.json"

GRID_STEP = 6.0
AREA = (-238.0, 438.0, -338.0, 488.0)   # x min, x max, y min, y max (inside the survey grid)
VERGE_END = 11.2                        # shoulder (5.2) + grass strip (6.0)
UNDER_ROAD = 5.2
MAX_SLOPE_RUN = 2.5                     # metres across per metre of height when blending

ns = {"BUILD_TRACK_FUNCTIONS_ONLY": True}
exec(open(ROOT + r"\blender\track\build_track.py", encoding="utf-8").read(), ns)


def survey_height():
    s = json.load(open(SURVEY))["terrain"]
    xs, ys, zs = s["xs"], s["ys"], s["z"]
    def h(x, y):
        fx = (x - xs[0]) / (xs[1] - xs[0])
        fy = (y - ys[0]) / (ys[1] - ys[0])
        i = max(0, min(len(xs) - 2, int(fx)))
        j = max(0, min(len(ys) - 2, int(fy)))
        tx, ty = min(max(fx - i, 0.0), 1.0), min(max(fy - j, 0.0), 1.0)
        z00, z10, z01, z11 = zs[j][i], zs[j][i + 1], zs[j + 1][i], zs[j + 1][i + 1]
        return (z00 * (1 - tx) + z10 * tx) * (1 - ty) + (z01 * (1 - tx) + z11 * tx) * ty
    return h


def smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


RIBBON_REACH = 36.0          # verge ribbon width from the road centre (m)
RIBBON_STEP = 2               # every 2nd 1 m frame
RIBBON_OFFSETS = [5.2, 8.2, 11.2, 14.0, 18.0, 23.0, 29.0, 36.0]


def ribbon_profile(p, r, u, side, natural, reach):
    """Heights of the verge ribbon at RIBBON_OFFSETS on one side of a frame.
    Up to 11.2 m it continues the banked shoulder edge (flat grass verge), then it
    eases into the natural terrain; its outer edge dips 0.6 m so the terrain grid
    covers the seam."""
    verge = []
    flat_r = Vector((r.x, r.y, 0.0)).normalized()
    base = p + r * (side * 5.2) + u * -0.70
    pts = []
    for o in [o for o in RIBBON_OFFSETS if o < reach - 1e-6] + [reach]:
        if o <= VERGE_END:
            q = p + r * (side * o) + u * -0.70
        else:
            q = p + flat_r * (side * o)
            z = natural(q.x, q.y)
            if abs(o - reach) < 1e-6:
                z -= 0.6
            q = Vector((q.x, q.y, z))
        pts.append(q)
    return pts


def build_terrain(frames):
    natural_raw = survey_height()
    n = len(frames)
    kd = KDTree(n)
    for i, (p, t, r, u) in enumerate(frames):
        kd.insert(Vector((p.x, p.y, 0.0)), i)
    kd.balance()

    def natural(x, y):
        """Render terrain + a little noise, eased to verge height near the road
        (1 : 2.5 slope), so the coarse grid never rises over the road edges and the
        insides of hairpins become level infields."""
        nat = natural_raw(x, y) + 0.6 * noise.noise(Vector((x * 0.05, y * 0.05, 0.0)))
        co, idx, dist = kd.find(Vector((x, y, 0.0)))
        verge_h = frames[idx][0].z - 0.72
        dh = nat - verge_h
        width = max(8.0, min(70.0, abs(dh) * MAX_SLOPE_RUN))
        return verge_h + dh * smoothstep(VERGE_END, VERGE_END + width, dist)

    # local radius (for the inside of tight bends)
    def radius_at(i):
        a, b = frames[i - 3][1].to_2d().normalized(), frames[(i + 3) % n][1].to_2d().normalized()
        ang = abs(math.atan2(a.x * b.y - a.y * b.x, a.dot(b)))
        return 6.0 / max(ang, 1e-4), (1 if (a.x * b.y - a.y * b.x) > 0 else -1)   # +1 = left turn

    # --- verge ribbon, both sides, trimmed where it would reach another part of the road
    bm = bmesh.new()
    reach_of = {}
    rows = {-1: [], 1: []}
    idxs = list(range(0, n, RIBBON_STEP))
    for i in idxs:
        p, t, r, u = frames[i]
        rad, turn = radius_at(i)
        for side in (-1, 1):
            reach = RIBBON_REACH
            if side == -turn:          # inside of the bend is the left side for a left turn (side -1)
                reach = min(reach, max(VERGE_END + 2.0, rad * 0.8))
            flat_r = Vector((r.x, r.y, 0.0)).normalized()
            for o in RIBBON_OFFSETS:
                q = p + flat_r * side * o
                co, j, dist = kd.find(Vector((q.x, q.y, 0.0)))
                gap = min(abs(j - i), n - abs(j - i))
                if gap > 30 and dist < 14.0:
                    reach = min(reach, max(VERGE_END, o - 4.0))
                    break
            reach_of[(i, side)] = reach
            rows[side].append(ribbon_profile(p, r, u, side, natural, reach))
    for side in (-1, 1):
        vrows = [[bm.verts.new(q) for q in prof] for prof in rows[side]]
        m = len(vrows)
        for k in range(m):
            a, b = vrows[k], vrows[(k + 1) % m]
            c = min(len(a), len(b))
            for q in range(c - 1):
                quad = (a[q], a[q + 1], b[q + 1], b[q]) if side > 0 else (a[q], b[q], b[q + 1], a[q + 1])
                bm.faces.new(quad)
            if len(a) != len(b):      # stitch a shorter row to a longer one with a triangle fan
                long_, short_ = (a, b) if len(a) > len(b) else (b, a)
                for q in range(len(short_) - 1, len(long_) - 1):
                    tri = (long_[q], long_[q + 1], short_[-1])
                    if (long_ is a) != (side > 0):
                        tri = tuple(reversed(tri))
                    try:
                        bm.faces.new(tri)
                    except ValueError:
                        pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    me = ns["new_mesh"]("TRK_Grass_Verge-col", ["TRK_Terrain"])
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    ns["link_object"]("TRK_Grass_Verge-col", me, "TRK_Road")
    verge_faces = len(me.polygons)

    # --- terrain grid; hidden under the ribbon where the ribbon covers it
    x0, x1, y0, y1 = AREA
    nx = int((x1 - x0) / GRID_STEP) + 1
    ny = int((y1 - y0) / GRID_STEP) + 1
    from mathutils.bvhtree import BVHTree
    vb = bmesh.new()
    vb.from_mesh(me)
    ribbon_bvh = BVHTree.FromBMesh(vb)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    verts = []
    for j in range(ny):
        row = []
        for i in range(nx):
            x, y = x0 + i * GRID_STEP, y0 + j * GRID_STEP
            z = natural(x, y)
            co, idx, dist = kd.find(Vector((x, y, 0.0)))
            if dist < 5.2 + 0.5:
                z = frames[idx][0].z - 2.0
            else:
                hit = ribbon_bvh.ray_cast(Vector((x, y, 1000.0)), Vector((0, 0, -1)))
                if hit[0] is not None:
                    # under the ribbon: well below it, except near its outer edge
                    ii = idx - idx % RIBBON_STEP
                    p, t, r, u = frames[ii]
                    side = 1 if (Vector((x, y, 0)) - Vector((p.x, p.y, 0))).dot(r) > 0 else -1
                    reach = reach_of.get((ii, side), RIBBON_REACH)
                    if dist < reach - GRID_STEP * 1.2 or reach < RIBBON_REACH:
                        z = min(z, hit[0].z - 2.0)
            row.append(bm.verts.new((x, y, z)))
        verts.append(row)
    vb.free()
    for j in range(ny - 1):
        for i in range(nx - 1):
            f = bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
            for loop in f.loops:
                loop[uv].uv = (loop.vert.co.x / 20.0, loop.vert.co.y / 20.0)
    bm.normal_update()
    if "TRK_Terrain" not in bpy.data.materials:
        m = bpy.data.materials.new("TRK_Terrain")
        m.diffuse_color = (0.14, 0.2, 0.09, 1.0)
    me = ns["new_mesh"]("TRK_Terrain-col", ["TRK_Terrain"])
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    ns["link_object"]("TRK_Terrain-col", me, "TRK_Road")
    return kd, natural, len(me.polygons) + verge_faces


def tree_meshes():
    """Tree meshes, 1 unit = 1 m. Pine: four slim smooth tiers like the pines in the
    render. Cherry: a branching trunk with blossom cards (alpha texture in Godot)."""
    from mathutils import Matrix
    col = bpy.data.collections.get("SCN_Trees") or bpy.data.collections.new("SCN_Trees")
    if col.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(col)

    def mat(name, rgb):
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        m.diffuse_color = (*rgb, 1.0)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1.0)
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
        return m
    bark, needles, blossom = mat("SCN_Bark", (0.05, 0.035, 0.03)), mat("SCN_Needles", (0.025, 0.05, 0.03)), mat("SCN_Blossom", (0.95, 0.62, 0.72))

    def tube(bm, p0, p1, r0, r1, seg, index):
        """Tapered open tube between two points."""
        axis = (p1 - p0)
        rot = axis.to_track_quat('Z', 'Y').to_matrix()
        rings = []
        for p, r in ((p0, r0), (p1, r1)):
            rings.append([bm.verts.new(p + rot @ Vector((math.cos(k / seg * math.tau) * r, math.sin(k / seg * math.tau) * r, 0))) for k in range(seg)])
        for k in range(seg):
            f = bm.faces.new((rings[0][k], rings[0][(k + 1) % seg], rings[1][(k + 1) % seg], rings[1][k]))
            f.material_index = index
            f.smooth = True

    def finish(bm, name, mats):
        me = bpy.data.meshes.get(name) or bpy.data.meshes.new(name)
        me.materials.clear()
        for m in mats:
            me.materials.append(m)
        bm.to_mesh(me)
        bm.free()
        return me

    # pine: (base height, base radius, tier height)
    bm = bmesh.new()
    bm.loops.layers.uv.new("UVMap")
    tube(bm, Vector((0, 0, -0.5)), Vector((0, 0, 2.0)), 0.24, 0.2, 6, 0)
    seg = 12
    for z, r, h in ((1.1, 2.35, 4.4), (3.7, 1.95, 4.0), (6.2, 1.5, 3.6), (8.4, 1.0, 3.8)):
        tip = bm.verts.new((0, 0, z + h))
        under = bm.verts.new((0, 0, z + 0.5))
        ring = [bm.verts.new((math.cos(k / seg * math.tau) * r, math.sin(k / seg * math.tau) * r, z)) for k in range(seg)]
        for k in range(seg):
            f = bm.faces.new((ring[k], ring[(k + 1) % seg], tip))
            f.material_index, f.smooth = 1, True
        for k in range(seg):
            f = bm.faces.new((ring[(k + 1) % seg], ring[k], under))
            f.material_index = 1
    pine = finish(bm, "SCN_Pine", (bark, needles))

    # cherry: recursive branches, blossom cards around the outer branches
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rnd = random.Random(11)
    tips = []

    def branch(p, d, length, r, depth):
        q = p + d * length
        tube(bm, p, q, r, r * 0.68, 6 if depth < 2 else 4, 0)
        if depth >= 2:
            tips.append(q)
            tips.append(p.lerp(q, 0.5))
        if depth == 4:
            return
        n = 3 if depth < 2 else 2
        turn = rnd.uniform(0, math.tau)
        for k in range(n):
            a = turn + k / n * math.tau + rnd.uniform(-0.4, 0.4)
            side = Vector((math.cos(a), math.sin(a), 0))
            nd = (d * rnd.uniform(0.55, 0.9) + side * rnd.uniform(0.65, 1.0) + Vector((0, 0, 0.12))).normalized()
            branch(q, nd, length * rnd.uniform(0.62, 0.8), r * 0.62, depth + 1)
    branch(Vector((0, 0, -0.4)), Vector((0.05, 0.02, 1)).normalized(), 2.3, 0.2, 0)
    for t in tips:
        size = rnd.uniform(0.9, 1.35)
        m = Matrix.Translation(t + Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), rnd.uniform(-0.1, 0.3)))) \
            @ Matrix.Rotation(rnd.uniform(0, math.tau), 4, 'Z') @ Matrix.Rotation(rnd.uniform(0.3, 1.5), 4, 'X')
        quad = [bm.verts.new(m @ Vector((x * size / 1.0, y * size / 1.0, 0))) for x, y in ((-0.7, -0.7), (0.7, -0.7), (0.7, 0.7), (-0.7, 0.7))]
        f = bm.faces.new(quad)
        f.material_index = 1
        for loop, c in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = c
    cherry = finish(bm, "SCN_Cherry", (bark, blossom))

    for name, me in (("SCN_Pine", pine), ("SCN_Cherry", cherry)):
        ob = bpy.data.objects.get(name) or bpy.data.objects.new(name, me)
        ob.data = me
        if ob.name not in col.objects:
            col.objects.link(ob)
        ob.location = (-400, 0, 0) if name == "SCN_Pine" else (-410, 0, 0)   # out of the way; export moves them to 0
    tris = lambda me: sum(len(p.vertices) - 2 for p in me.polygons)
    return tris(pine), tris(cherry)


def scatter(kd, frames, terrain_obj):
    """Tree positions on the terrain, in Godot coordinates (x, z, -y)."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(terrain_obj.data)
    bvh = BVHTree.FromBMesh(bm)
    rnd = random.Random(2026)
    x0, x1, y0, y1 = AREA
    out = {"pine": [], "cherry": []}

    def ground(x, y):
        hit = bvh.ray_cast(Vector((x, y, 500.0)), Vector((0, 0, -1)))
        return hit[0], hit[1]

    # pines: noise-clustered forest beyond the verges
    tries = 0
    while len(out["pine"]) < 2200 and tries < 60000:
        tries += 1
        x, y = rnd.uniform(x0 + 5, x1 - 5), rnd.uniform(y0 + 5, y1 - 5)
        co, idx, dist = kd.find(Vector((x, y, 0)))
        if dist < 16.0:
            continue
        density = 0.5 + 0.5 * noise.noise(Vector((x * 0.012, y * 0.012, 3.0)))
        if rnd.random() > density * min(1.0, (dist - 16.0) / 25.0 + 0.3):
            continue
        loc, nrm = ground(x, y)
        if loc is None or nrm.z < 0.8:
            continue
        s = rnd.uniform(0.9, 1.6)
        out["pine"].append([round(loc.x, 2), round(loc.z - 0.2, 2), round(-loc.y, 2), round(rnd.uniform(0, math.tau), 3), round(s, 2)])

    # cherry trees: in groups along the verges, mostly the outside of the loop like in the render
    n = len(frames)
    i = 0
    while i < n:
        i += rnd.randint(15, 45)
        if i >= n:
            break
        p, t, r, u = frames[i]
        side = -1 if rnd.random() < 0.7 else 1
        for k in range(rnd.randint(1, 3)):
            off = side * rnd.uniform(14.0, 20.0)
            q = p + r * off + t * rnd.uniform(-6, 6)
            co, idx, dist = kd.find(Vector((q.x, q.y, 0)))
            if dist < 13.5:
                continue
            loc, nrm = ground(q.x, q.y)
            if loc is None or nrm.z < 0.75:
                continue
            s = rnd.uniform(0.9, 1.3)
            out["cherry"].append([round(loc.x, 2), round(loc.z - 0.1, 2), round(-loc.y, 2), round(rnd.uniform(0, math.tau), 3), round(s, 2)])
    bm.free()
    with open(SCATTER_OUT, "w") as f:
        json.dump({"note": "Tree positions (Godot coords): x, y, z, yaw (rad), scale. Built by build_scenery.py.", **out}, f)
    return len(out["pine"]), len(out["cherry"])


RENDER_FILE = r"C:\path\to\E30_EVO.blend"


def import_backdrop():
    """Appends the render's mountains and city lights once, decimated."""
    col = bpy.data.collections.get("SCN_Backdrop") or bpy.data.collections.new("SCN_Backdrop")
    if col.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(col)
    wanted = {"ENV-Mount1": ("BG_Mount1", 0.03), "ENV-Mount2": ("BG_Mount2", 0.02), "ENV-CityLights": ("BG_CityLights", 1.0)}
    missing = [src for src, (new, r) in wanted.items() if new not in bpy.data.objects]
    if not missing:
        return
    with bpy.data.libraries.load(RENDER_FILE, link=False) as (data_from, data_to):
        data_to.objects = [n for n in data_from.objects if n in missing]
    for o in data_to.objects:
        new, ratio = wanted[o.name]
        col.objects.link(o)
        if ratio < 1.0:
            md = o.modifiers.new("dec", "DECIMATE")
            md.decimate_type = 'COLLAPSE'
            md.ratio = ratio
            dg = bpy.context.evaluated_depsgraph_get()
            me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
            o.modifiers.remove(md)
            old = o.data
            o.data = me
            bpy.data.meshes.remove(old)
        o.name = new
        o.data.name = new


def build():
    import_backdrop()
    frames, total, bank = ns["track_frames"]()
    kd, natural, faces = build_terrain(frames)
    pine_tris, cherry_tris = tree_meshes()
    n_pine, n_cherry = scatter(kd, frames, bpy.data.objects["TRK_Terrain-col"])
    return {"terrain_faces": faces, "pine_tris": pine_tris, "cherry_tris": cherry_tris, "pines": n_pine, "cherries": n_cherry}


result = build()
print(result)
