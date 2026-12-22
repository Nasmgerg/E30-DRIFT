extends SceneTree
## Writes assets/audio/scibsound.dat, the encrypted sound pack of the released game (read
## by scripts/fx/sound_vault.gd). Run it after tools/audio/import_scibsound.py and an
## import by the editor, before the export:
##   Godot --headless --path godot -s res://tools/pack_sounds.gd
## The key is made once and kept in sound_vault_key.gd. Both files are git-ignored.

const FILE := "res://assets/audio/scibsound.dat"
const FOLDER := "res://assets/audio/scibsound/"
const KEY_SCRIPT := "res://scripts/fx/sound_vault_key.gd"


func _init() -> void:
	var key: PackedByteArray
	if FileAccess.file_exists(KEY_SCRIPT):
		key = Marshalls.base64_to_raw((load(KEY_SCRIPT) as GDScript).get_script_constant_map()["KEY"])
	else:
		key = Crypto.new().generate_random_bytes(32)
		var k := FileAccess.open(KEY_SCRIPT, FileAccess.WRITE)
		k.store_string("extends RefCounted\n## Key of the sound pack; not for the repository.\n\nconst KEY := \"%s\"\n" % Marshalls.raw_to_base64(key))
		k.close()
	var sounds := {}
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".wav"):
			var s: AudioStreamWAV = load(FOLDER + file)
			sounds[file] = [s.format, s.mix_rate, s.stereo, s.data]
	var f := FileAccess.open_encrypted(FILE, FileAccess.WRITE, key)
	f.store_var(sounds)
	f.close()
	print("scibsound.dat: %d sounds, %.1f MB" % [sounds.size(), FileAccess.get_file_as_bytes(FILE).size() / 1e6])
	quit()
