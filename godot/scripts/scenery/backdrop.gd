extends Node3D
## Shows only the backdrop meshes of scenery.glb (mountains, city lights) and
## hides the tree templates that scatter.gd draws. The backdrop never casts shadows.

func _ready() -> void:
	for child in get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = String(mi.name).begins_with("BG_")
