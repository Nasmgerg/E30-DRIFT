class_name CarAudio
extends Node3D
## Car sounds (F6.1, F6.2): engine, tyre squeal, exhaust pops and wall impacts.
## Add as a child of the Vehicle.
##
## Engine: two sets of RPM loops (throttle on / coasting), all playing at once; each
## frame the two loops of a set nearest the engine RPM get the volume (crossfade),
## pitch-shifted to the exact RPM, and throttle blends the on/off sets. The throttle here
## follows the pedal: the wheelspin limit only takes a little of the volume. A pack can have
## a second pair of sets for the bonnet camera. The engine plays in stereo without a
## position: it is always the player's own car, and 3D players dull the treble.
##
## Sound packs (Settings.sound_pack):
## - synth: loops made by tools/audio/synth_sounds.py, always there;
## - scibsound: recordings from the SCIBSOUND "BMW M3 E30 Drift" mod. The files are not
##   in the repository; tools/audio/import_scibsound.py makes them from the download, and
##   the released game carries them encrypted (SoundVault). Without them it uses synth.

const PACKS := {
	&"synth": {
		"label": "Synthesised",
		"dir": "res://assets/audio/",
		"rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000, 8000],
		"views": [""],
		"pops": 0,
		"gain_db": [0.0],   # per view
	},
	&"scibsound": {
		"label": "SCIBSOUND E30",
		"dir": "res://assets/audio/scibsound/",
		"rpms": [750, 1000, 1300, 1650, 2050, 2500, 3000, 3500, 4000, 4500, 5000, 5500, 6000, 6500, 7000, 7500, 8000],
		"views": ["ext_", "int_"],   # from behind the car, from the driver's seat
		"pops": 4,
		"gain_db": [8.0, 8.0],
	},
}

@export var engine_volume_db := -4.0
@export var squeal_volume_db := -8.0
@export var impact_volume_db := 0.0
## Lateral tyre slip (rad) where the squeal starts and where it is at full volume.
@export var squeal_slip_start := 0.2
@export var squeal_slip_full := 0.6
## Exhaust pops (packs that have them), as in the SCIBSOUND mod: one soft pop when the
## throttle closes, only above some RPM: at every gear change, and mostly when lifting off.
@export_range(0.0, 1.0) var pop_chance := 0.765
@export var pop_volume_db := 4.5   # over the mod's own level
@export var pop_inside_db := -4.0
@export var pop_rpm_start := 2500.0
@export var pop_rpm_full := 3500.0

var _car: Vehicle
var _controller: E30Controller
var _pack: StringName
var _rpms: Array = []
var _views: Array[Array] = []   # per view: [on voices, off voices]
var _gain_db: Array = []   # per view
var _active := -1            # view that plays now
var _pops: Array[AudioStreamPlayer] = []
var _squeal: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
var _throttle := 0.0
var _squeal_level := 0.0
var _pop_throttle := 0.0   # follows the engine's throttle quickly
var _pop_armed := false
var _pop_gear := 0
var _shift_pop := false
var _pop_wait := 0.0


## True when all files of the pack are in this build.
static func has_pack(pack: StringName) -> bool:
	if not PACKS.has(pack):
		return false
	var p: Dictionary = PACKS[pack]
	return SoundVault.has("%sengine_%soff_%d.wav" % [p["dir"], p["views"][-1], p["rpms"][-1]]) \
			and SoundVault.has("%styre_squeal.wav" % p["dir"])


func _ready() -> void:
	_car = get_parent() as Vehicle
	_controller = _car.get_parent() as E30Controller if _car else null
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
	for view in _views:
		for p in view[0] + view[1]:
			p.queue_free()
	for p in _pops:
		p.queue_free()
	if _squeal:
		_squeal.queue_free()
	_views.clear()
	_pops.clear()
	var info: Dictionary = PACKS[pack]
	_rpms = info["rpms"]
	_gain_db = info["gain_db"]
	_active = -1
	for view in info["views"]:
		var on: Array[AudioStreamPlayer] = []
		var off: Array[AudioStreamPlayer] = []
		for rpm in _rpms:
			on.append(_make_engine_voice("%sengine_%son_%d.wav" % [info["dir"], view, rpm]))
			off.append(_make_engine_voice("%sengine_%soff_%d.wav" % [info["dir"], view, rpm]))
		_views.append([on, off])
	for i in info["pops"]:
		var p := AudioStreamPlayer.new()
		p.stream = SoundVault.stream("%spop_%d.wav" % [info["dir"], i + 1])
		add_child(p)
		_pops.append(p)
	_squeal = _make_player("%styre_squeal.wav" % info["dir"], true)


## The stream as a gapless loop.
func _loop(path: String) -> AudioStreamWAV:
	var stream := SoundVault.stream(path).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream


func _make_engine_voice(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _loop(path)
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


func _make_player(path: String, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _loop(path) if loop else load(path)
	p.unit_size = 12.0
	p.attenuation_filter_cutoff_hz = 20500.0   # off: the camera is always close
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
	var throttle := _car.throttle_amount
	if throttle > 0.2 and _controller:   # not in a gear change or on the rev limiter
		throttle = maxf(throttle, _controller.pedal * 0.8)
	var rate := 30.0 if _car.is_shifting else 12.0   # a gear change cuts the engine at once
	_throttle = lerpf(_throttle, throttle, 1.0 - exp(-rate * delta))
	var cam := get_viewport().get_camera_3d()
	var inside := cam is ChaseCamera and (cam as ChaseCamera).mode == ChaseCamera.Mode.HOOD
	var active := _views.size() - 1 if inside else 0
	if active != _active:
		_active = active
		for i in _views.size():
			for p in _views[i][0] + _views[i][1]:
				p.stream_paused = i != active   # the other view costs nothing
	_blend(_views[active][0], _throttle * _throttle)   # half throttle is 6 dB down
	_blend(_views[active][1], 1.0 - _throttle)


## Gives the two loops around the engine RPM their share of the volume.
func _blend(voices: Array, level: float) -> void:
	var rpm := _car.motor_rpm
	var lo := 0
	while lo < _rpms.size() - 2 and rpm >= _rpms[lo + 1]:
		lo += 1
	var f := clampf((rpm - _rpms[lo]) / float(_rpms[lo + 1] - _rpms[lo]), 0.0, 1.0)
	for i in voices.size():
		var w := 0.0
		if i == lo:
			w = 1.0 - f
		elif i == lo + 1:
			w = f
		_set_voice(voices[i], w * level, clampf(rpm / _rpms[i], 0.4, 2.0))


func _set_voice(p: AudioStreamPlayer, weight: float, pitch: float) -> void:
	# Equal-power crossfade. Silent loops keep running: a paused one starts too late when
	# the RPM jumps at a gear change, which leaves a short gap in the sound.
	var g := sqrt(clampf(weight, 0.0, 1.0))
	if g > 0.001:
		p.volume_db = engine_volume_db + _gain_db[_active] + linear_to_db(g)
		p.pitch_scale = pitch
	elif p.volume_db > -79.0:
		p.volume_db = -80.0


## One pop when the throttle closes: lifting off, or at the start of a gear change. The
## smoothing keeps the rev limiter from setting off a rattle.
func _update_pops(delta: float) -> void:
	if _pops.is_empty():
		return
	_pop_throttle = lerpf(_pop_throttle, _car.throttle_amount, 1.0 - exp(-25.0 * delta))
	_pop_wait -= delta
	if _pop_throttle > 0.35 and not _car.is_shifting:
		_pop_armed = true
	var gear := _car.current_gear
	if gear < _pop_gear and gear > 0 and _pop_throttle < 0.35:
		_pop_armed = true   # shifting down off the throttle: real drivers blip it
		_shift_pop = true
	_pop_gear = gear
	if _pop_armed and (_pop_throttle < 0.1 or _car.is_shifting):
		_pop_armed = false
		var chance := 1.0 if _car.is_shifting or _shift_pop else (pop_chance if _pop_wait <= 0.0 else 0.0)
		_shift_pop = false
		var level := clampf((_car.motor_rpm - pop_rpm_start) / (pop_rpm_full - pop_rpm_start), 0.0, 1.0)
		if level > 0.0 and randf() < chance:
			_pop_wait = 0.5   # tapping the throttle must not sound like a machine gun
			var p: AudioStreamPlayer = _pops.pick_random()
			p.volume_db = engine_volume_db + _gain_db[_active] + pop_volume_db + linear_to_db(level) \
					+ (pop_inside_db if _active > 0 else 0.0)
			p.play()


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
