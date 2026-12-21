"""Exports the game track from E30_GAME_track.blend to godot/assets/track/track.glb (F3.7).

Run inside Blender after build_track.py. Exports only what the game needs:
visible meshes (road, guardrail, delineators, grass), collision-only meshes
(-colonly / -col suffixes, read by Godot's importer), the CP_xx checkpoints
and SPAWN. Custom properties (gate_width, gate_height) go out as glTF extras.
"""
import bpy, os

OUT = r"D:\\Tools\\E30-DRIFT\\godot\\assets\\track\\track.glb"
COLLECTIONS = ["TRK_Road", "TRK_Collision", "TRK_Checkpoints"]
EXTRA = ["SPAWN"]


def export():
    names = set(EXTRA)
    for c in COLLECTIONS:
        names.update(o.name for o in bpy.data.collections[c].objects)
    if bpy.context.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    hidden = []
    for ob in bpy.context.view_layer.objects:
        sel = ob.name in names
        if sel and ob.hide_get():
            ob.hide_set(False)
            hidden.append(ob)
        ob.select_set(sel)
    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format='GLB', use_selection=True, export_apply=True,
        export_yup=True, export_extras=True, export_cameras=False, export_lights=False,
        export_animations=False, export_materials='EXPORT')
    for ob in hidden:
        ob.hide_set(True)
    return {"file": OUT, "objects": sorted(names), "bytes": os.path.getsize(OUT)}


result = export()
print(result)
