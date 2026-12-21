"""Exports the game track from E30_GAME_track.blend (F3.7, F7):
- godot/assets/track/track.glb: road, rail, posts, verge, terrain, collision
  meshes (-colonly / -col), CP_xx checkpoints and SPAWN (extras on);
- godot/assets/scenery/scenery.glb: tree meshes (SCN_Pine, SCN_Cherry at the
  origin) and the backdrop (BG_Mount1, BG_Mount2, BG_CityLights);
- godot/assets/scenery/scatter.json: copy of blender/track/scatter.json.
Run inside Blender after build_track.py and build_scenery.py.
"""
import bpy, os, shutil

ROOT = r"D:\Tools\E30-DRIFT"
TRACK_OUT = ROOT + r"\godot\assets\track\track.glb"
SCENERY_OUT = ROOT + r"\godot\assets\scenery\scenery.glb"


def select_only(names):
    if bpy.context.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    unhidden = []
    for ob in bpy.context.view_layer.objects:
        sel = ob.name in names
        if sel and ob.hide_get():
            ob.hide_set(False)
            unhidden.append(ob)
        ob.select_set(sel)
    return unhidden


def gltf(path, extras):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True, export_apply=True,
        export_yup=True, export_extras=extras, export_cameras=False, export_lights=False,
        export_animations=False, export_materials='EXPORT')


def export():
    track = {"SPAWN"}
    for c in ("TRK_Road", "TRK_Collision", "TRK_Checkpoints"):
        track.update(o.name for o in bpy.data.collections[c].objects)
    unhidden = select_only(track)
    gltf(TRACK_OUT, True)
    for ob in unhidden:
        ob.hide_set(True)

    scenery = set(o.name for o in bpy.data.collections["SCN_Trees"].objects)
    scenery.update(o.name for o in bpy.data.collections["SCN_Backdrop"].objects)
    trees = [bpy.data.objects[n] for n in ("SCN_Pine", "SCN_Cherry")]
    old_loc = [ob.location.copy() for ob in trees]
    for ob in trees:
        ob.location = (0, 0, 0)
    unhidden = select_only(scenery)
    gltf(SCENERY_OUT, False)
    for ob, loc in zip(trees, old_loc):
        ob.location = loc
    for ob in unhidden:
        ob.hide_set(True)
    shutil.copyfile(ROOT + r"\blender\track\scatter.json", ROOT + r"\godot\assets\scenery\scatter.json")
    return {"track": sorted(track), "track_bytes": os.path.getsize(TRACK_OUT),
            "scenery": sorted(scenery), "scenery_bytes": os.path.getsize(SCENERY_OUT)}


result = export()
print(result)
