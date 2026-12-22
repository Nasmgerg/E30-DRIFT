class_name SoundVault
extends RefCounted
## Sounds the game may play but must not hand out as files (the SCIBSOUND pack, on its
## author's request). The released game has them in one AES-256 encrypted file, written by
## tools/pack_sounds.gd; neither that file nor its key is in the repository. While the
## loose WAV files are in the project folder (the developer's PC), those are used.
## This keeps the sounds out of casual reach; a program that can play a sound can never
## hide it completely.

const FILE := "res://assets/audio/scibsound.dat"
const KEY_SCRIPT := "res://scripts/fx/sound_vault_key.gd"

static var _sounds := {}   # file name -> AudioStreamWAV
static var _opened := false


static func has(path: String) -> bool:
	return ResourceLoader.exists(path) or _vault().has(path.get_file()) and _in_vault_folder(path)


static func stream(path: String) -> AudioStreamWAV:
	if ResourceLoader.exists(path):
		return load(path)
	return _vault().get(path.get_file())


static func key() -> PackedByteArray:
	if not ResourceLoader.exists(KEY_SCRIPT):
		return PackedByteArray()
	return Marshalls.base64_to_raw((load(KEY_SCRIPT) as GDScript).get_script_constant_map().get("KEY", ""))


static func _in_vault_folder(path: String) -> bool:
	return path.get_base_dir() == FILE.get_basename()


static func _vault() -> Dictionary:
	if _opened:
		return _sounds
	_opened = true
	var k := key()
	if k.size() != 32 or not FileAccess.file_exists(FILE):
		return _sounds
	var f := FileAccess.open_encrypted(FILE, FileAccess.READ, k)
	if f == null:
		return _sounds
	var raw: Dictionary = f.get_var()
	for file: String in raw:
		var s := AudioStreamWAV.new()
		s.format = raw[file][0]
		s.mix_rate = raw[file][1]
		s.stereo = raw[file][2]
		s.data = raw[file][3]
		_sounds[file] = s
	return _sounds
