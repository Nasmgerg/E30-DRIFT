extends Node
## Game settings (F5.5), autoloaded as "Settings". Saved to user://settings.cfg.
## Graphics quality: 0 = low, 1 = medium, 2 = high.
## Low: no sun shadows, 75 % 3D resolution, FXAA, no glow, simpler meshes sooner.
## Medium: shadows, MSAA 2x, glow, cherry tree shadows.
## High: MSAA 4x, longer shadow distance, SSAO, all tree shadows.

signal changed

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High"]

var master_volume := 0.8
var sound_pack := &"synth"   # key of CarAudio.PACKS
var fullscreen := false
var vsync := true
var quality := 1
var show_fps := false


func _ready() -> void:
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())   # loud moments must not clip
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master_volume", master_volume)
	sound_pack = StringName(str(cfg.get_value("audio", "sound_pack", sound_pack)))
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	vsync = cfg.get_value("video", "vsync", vsync)
	quality = clampi(cfg.get_value("video", "quality", quality), 0, QUALITY_NAMES.size() - 1)
	show_fps = cfg.get_value("video", "show_fps", show_fps)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sound_pack", String(sound_pack))
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.save(PATH)


## Applies everything to the running game. Scenes call it again on load so new
## lights pick up the shadow setting.
func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	if DisplayServer.get_name() != "headless":
		var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		# only on a real change, so a maximized window stays maximized
		if is_full != fullscreen and not Engine.is_embedded_in_editor():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		var sync := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != sync:
			DisplayServer.window_set_vsync_mode(sync)
	var vp := get_viewport()
	vp.positional_shadow_atlas_size = 1024   # only the headlight uses it, with no casters
	match quality:
		0:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.scaling_3d_scale = 0.75
			vp.mesh_lod_threshold = 3.0
		1:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.scaling_3d_scale = 1.0
			vp.mesh_lod_threshold = 1.5
		_:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.scaling_3d_scale = 1.0
			vp.mesh_lod_threshold = 1.0
	for light in get_tree().get_nodes_in_group(&"sun"):
		if light is DirectionalLight3D:
			light.shadow_enabled = quality > 0
			light.directional_shadow_max_distance = 130.0 if quality < 2 else 220.0
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# environment effects (F7.4, F7.6): glow from medium, SSAO on high; no SSR,
	# the matt asphalt shows no reflections but they cost the most
	for we in get_tree().get_nodes_in_group(&"world_env"):
		var env: Environment = (we as WorldEnvironment).environment
		if env:
			env.glow_enabled = quality >= 1
			env.ssao_enabled = quality >= 2
	for n in get_tree().get_nodes_in_group(&"quality_listener"):
		n.apply_quality(quality)
	changed.emit()
