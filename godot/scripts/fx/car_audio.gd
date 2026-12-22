class_name CarAudio
extends Node3D
## Car sounds (F6.1, F6.2): engine, tyre squeal, exhaust pops and wall impacts.
## Add as a child of the Vehicle.
##
## Engine: two sets of RPM loops (throttle on / coasting), all playing at once; each
## frame the two loops of a set nearest the engine RPM get the volume (crossfade),
## pitch-shifted to the exact RPM, and throttle blends the on/off sets.
##
## Sound packs (Settings.sound_pack):
## - synth: loops made by tools/audio/synth_sounds.py, always there;
## - scibsound: recordings from the SCIBSOUND "BMW M3 E30 Drift" mod. The files are not
##   in the repository; tools/audio/import_scibsound.py makes them from the download.
##   Without them the game uses synth.

const PACKS := {
	&"synth": {
		"label": "Synthesised",
		"dir": "res://assets/audio/",
		"on": [1000, 2000, 3000, 4000, 5000, 6000, 7000, 8000],
		"off": [1000, 2000, 3000, 4000, 5000, 6000, 7000, 8000],
		"pops": 0,
	},
	&"scibsound": {
		"label": "SCIBSOUND E30",
		"dir": "res://assets/audio/scibsound/",
		"on": [1555, 1860, 2090, 2385, 2630, 2880, 3155, 3440, 3705, 4040, 4305, 4685, 5010, 5400, 5645, 5930],
		"off": [790, 950, 1155, 1380, 1620, 1920, 2260, 2650, 3110, 3585, 4105, 4660, 5230, 5770, 6300, 6850],
		"pops": 3,
	},
}

@export var engine_volume_db := -4.0
@export var squeal_volume_db := -8.0
@export var impact_volume_db := 0.0
## Lateral tyre slip (rad) where the squeal starts and where it is at full volume.
@export var squeal_slip_start := 0.2
@export var squeal_slip_full := 0.6
## Exhaust pops (packs that have them): lifting off the throttle above this RPM.
@export var pop_volume_db := -7.0
@export var pop_min_rpm := 4500.0

var _car: Vehicle
var _pack: StringName
var _on_rpms: Array = []
var _off_rpms: Array = []
var _on: Array[AudioStreamPlayer3D] = []
var _off: Array[AudioStreamPlayer3D] = []
var _pops: Array[AudioStreamPlayer3D] = []
var _squeal: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
var _throttle := 0.0
var _squeal_level := 0.0
var _pops_left := 0
var _pop_wait := 0.0
var _was_on := false


## True when all files of the pack are in this build.
static func has_pack(pack: StringName) -> bool:
	if not PACKS.has(pack):
		return false
	var p: Dictionary = PACKS[pack]
	return ResourceLoader.exists("%sengine_on_%d.wav" % [p["dir"], p["on"][-1]]) \
			and ResourceLoader.exists("%sengine_off_%d.wav" % [p["dir"], p["off"][-1]]) \
			and ResourceLoader.exists("%styre_squeal.wav" % p["dir"])


func _ready() -> void:
	_car = get_parent() as Vehicle
	_impact = _make_player("res://assets/audio/impact.wav", false)
	_load_pack()
	Settings.changed.connect(_load_pack)
	if _car:
		_car.contact_monitor = true
		_car.max_contacts_reported = maxi(_car.max_contacts_reported, 8)
		_car.body_entered.connect(_on_body_entered)


## Builds the players of the chosen pack; does nothing when it is already loaded.
func _load_pack() -> void:
	var pack := Settings.sound_pack if has_pack(Settings.sound_pack) else &"synth"
	if pack == _pack:
		return
	_pack = pack
	for p in _on + _off + _pops:
		p.queue_free()
	if _squeal:
		_squeal.queue_free()
	_on.clear()
	_off.clear()
	_pops.clear()
	var info: Dictionary = PACKS[pack]
	_on_rpms = info["on"]
	_off_rpms = info["off"]
	for rpm in _on_rpms:
		_on.append(_make_player("%sengine_on_%d.wav" % [info["dir"], rpm], true))
	for rpm in _off_rpms:
		_off.append(_make_player("%sengine_off_%d.wav" % [info["dir"], rpm], true))
	for i in info["pops"]:
		_pops.append(_make_player("%spop_%d.wav" % [info["dir"], i + 1], false))
	_squeal = _make_player("%styre_squeal.wav" % info["dir"], true)


func _make_player(path: String, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var stream := load(path) as AudioStreamWAV
	if loop and stream:
		stream = stream.duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	p.stream = stream
	p.unit_size = 12.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p.volume_db = -80.0
	add_child(p)
	if loop:
		p.play()
	return p


func _physics_process(delta: float) -> void:
	if _car == null:
		return
	_update_engine(delta)
	_update_squeal(delta)
	_update_pops(delta)


func _update_engine(delta: float) -> void:
	_throttle = lerpf(_throttle, _car.throttle_amount, 1.0 - exp(-10.0 * delta))
	_blend(_on, _on_rpms, _throttle)
	_blend(_off, _off_rpms, 1.0 - _throttle)


## Gives the two loops around the engine RPM their share of the volume.
func _blend(voices: Array[AudioStreamPlayer3D], rpms: Array, level: float) -> void:
	var rpm := _car.motor_rpm
	var lo := 0
	while lo < rpms.size() - 2 and rpm >= rpms[lo + 1]:
		lo += 1
	var f := clampf((rpm - rpms[lo]) / float(rpms[lo + 1] - rpms[lo]), 0.0, 1.0)
	for i in voices.size():
		var w := 0.0
		if i == lo:
			w = 1.0 - f
		elif i == lo + 1:
			w = f
		_set_voice(voices[i], w * level, clampf(rpm / rpms[i], 0.4, 2.0), engine_volume_db)


## A few pops from the exhaust after lifting off the throttle at high RPM.
func _update_pops(delta: float) -> void:
	if _pops.is_empty():
		return
	var on := _car.throttle_input > 0.5
	if _was_on and not on and _car.motor_rpm > pop_min_rpm:
		_pops_left = randi_range(1, 3)
		_pop_wait = randf_range(0.05, 0.12)
	_was_on = on
	if on:
		_pops_left = 0
	if _pops_left > 0:
		_pop_wait -= delta
		if _pop_wait <= 0.0:
			_pops_left -= 1
			_pop_wait = randf_range(0.07, 0.22)
			var p: AudioStreamPlayer3D = _pops.pick_random()
			p.volume_db = pop_volume_db + randf_range(-6.0, 0.0)
			p.pitch_scale = randf_range(0.85, 1.15)
			p.play()


func _set_voice(p: AudioStreamPlayer3D, weight: float, pitch: float, base_db: float) -> void:
	# Equal-power crossfade. Silent loops keep running: a paused one starts too late when
	# the RPM jumps at a gear change, which leaves a short gap in the sound.
	var g := sqrt(clampf(weight, 0.0, 1.0))
	p.volume_db = base_db + linear_to_db(g) if g > 0.001 else -80.0
	if g > 0.001:
		p.pitch_scale = pitch


func _update_squeal(delta: float) -> void:
	var level := 0.0
	if _car.linear_velocity.length() > 3.0:
		for wheel in _car.wheel_array:
			if not wheel.is_colliding():
				continue
			var lat := absf(wheel.slip_vector.x)
			var lon := absf(wheel.slip_vector.y) * 0.6
			var s := maxf(lat, lon)
			level = maxf(level, clampf((s - squeal_slip_start) / (squeal_slip_full - squeal_slip_start), 0.0, 1.0))
	_squeal_level = lerpf(_squeal_level, level, 1.0 - exp(-12.0 * delta))
	_squeal.volume_db = squeal_volume_db + linear_to_db(_squeal_level) if _squeal_level > 0.01 else -80.0
	_squeal.stream_paused = _squeal_level <= 0.01
	_squeal.pitch_scale = 0.92 + 0.16 * _squeal_level


func _on_body_entered(body: Node) -> void:
	if body is CollisionObject3D and (body as CollisionObject3D).collision_layer & 2:
		var v := _car.linear_velocity.length()
		if v > 3.0:
			_impact.volume_db = impact_volume_db + linear_to_db(clampf(v / 20.0, 0.2, 1.0))
			_impact.pitch_scale = randf_range(0.9, 1.1)
			_impact.play()
