extends Node3D
## Car sounds (F6.1, F6.2): engine, tyre squeal and wall impacts.
## Add as a child of the Vehicle.
##
## Engine: 8 RPM loops x 2 (throttle on / coasting) from assets/audio, all
## playing at once; each frame the two loops nearest the engine RPM get the
## volume (crossfade), pitch-shifted to the exact RPM, and throttle blends the
## on/off sets. The loops are made by tools/audio/synth_sounds.py.

const SAMPLE_RPMS := [1000, 2000, 3000, 4000, 5000, 6000, 7000, 8000]

@export var engine_volume_db := -4.0
@export var squeal_volume_db := -8.0
@export var impact_volume_db := 0.0
## Lateral tyre slip (rad) where the squeal starts and where it is at full volume.
@export var squeal_slip_start := 0.2
@export var squeal_slip_full := 0.6

var _car: Vehicle
var _on: Array[AudioStreamPlayer3D] = []
var _off: Array[AudioStreamPlayer3D] = []
var _squeal: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
var _throttle := 0.0
var _squeal_level := 0.0


func _ready() -> void:
	_car = get_parent() as Vehicle
	for rpm in SAMPLE_RPMS:
		_on.append(_make_player("res://assets/audio/engine_on_%d.wav" % rpm, true))
		_off.append(_make_player("res://assets/audio/engine_off_%d.wav" % rpm, true))
	_squeal = _make_player("res://assets/audio/tyre_squeal.wav", true)
	_impact = _make_player("res://assets/audio/impact.wav", false)
	_impact.stop()
	if _car:
		_car.contact_monitor = true
		_car.max_contacts_reported = maxi(_car.max_contacts_reported, 8)
		_car.body_entered.connect(_on_body_entered)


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


func _update_engine(delta: float) -> void:
	var rpm := clampf(_car.motor_rpm, SAMPLE_RPMS[0], SAMPLE_RPMS[-1])
	_throttle = lerpf(_throttle, _car.throttle_amount, 1.0 - exp(-10.0 * delta))
	var lo := clampi(int(rpm / 1000.0) - 1, 0, SAMPLE_RPMS.size() - 2)
	var f := clampf((rpm - SAMPLE_RPMS[lo]) / 1000.0, 0.0, 1.0)
	for i in SAMPLE_RPMS.size():
		var w := 0.0
		if i == lo:
			w = 1.0 - f
		elif i == lo + 1:
			w = f
		var pitch := clampf(rpm / SAMPLE_RPMS[i], 0.5, 2.0)
		_set_voice(_on[i], w * _throttle, pitch, engine_volume_db)
		_set_voice(_off[i], w * (1.0 - _throttle), pitch, engine_volume_db)


func _set_voice(p: AudioStreamPlayer3D, weight: float, pitch: float, base_db: float) -> void:
	# equal-power crossfade
	var g := sqrt(clampf(weight, 0.0, 1.0))
	var silent := g <= 0.001
	if p.stream_paused != silent:
		p.stream_paused = silent   # silent loops cost no mixing
	if silent:
		return
	p.volume_db = base_db + linear_to_db(g)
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
