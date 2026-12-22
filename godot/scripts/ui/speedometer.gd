class_name Speedometer
extends Control
## Round rev counter with the gear in the middle and the speed in its open lower part.
## Colours from the sunset: the arc fills from cream through amber to coral. The small
## lamp shows a running drift and its angle.

const FROM := deg_to_rad(150.0)    # 0 rpm, lower left
const SWEEP := deg_to_rad(240.0)
const RADIUS := 98.0
const CREAM := Color(1.0, 0.93, 0.82)
const AMBER := Color(1.0, 0.72, 0.25)
const CORAL := Color(1.0, 0.30, 0.26)
const DIM := Color(1.0, 0.95, 0.9, 0.30)

var car: Vehicle

var _centre := Vector2(118, 110)
var _top_rpm := 9000.0   # end of the scale
var _red_rpm := 7500.0
var _rpm := 0.0
var _font: Font
var _slanted: FontVariation
var _dial: Control


func _init(vehicle: Vehicle) -> void:
	car = vehicle
	custom_minimum_size = Vector2(236, 214)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_slanted = FontVariation.new()
	_slanted.base_font = _font
	_slanted.variation_embolden = 0.6
	_slanted.variation_transform = Transform2D(Vector2(0.92, 0.0), Vector2(0.18, 1.0), Vector2.ZERO)
	if car:
		_red_rpm = car.max_rpm * 0.94
		_top_rpm = (ceilf(car.max_rpm / 1000.0) + 1.0) * 1000.0
	# the fixed parts are drawn once, below the moving ones
	_dial = Control.new()
	_dial.show_behind_parent = true
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.draw.connect(_draw_dial)
	add_child(_dial)


func _process(delta: float) -> void:
	if car == null:
		return
	_rpm = lerpf(_rpm, car.motor_rpm, 1.0 - exp(-25.0 * delta))
	queue_redraw()


func _angle(rpm: float) -> float:
	return FROM + SWEEP * clampf(rpm / _top_rpm, 0.0, 1.0)


func _text(on: Control, font: Font, text: String, centre: Vector2, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := centre + Vector2(-w * 0.5, (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(3, roundi(font_size / 7.0)), Color(0.05, 0.02, 0.05, 0.6 * color.a))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_dial() -> void:
	# a soft dark disc, so the dial reads on the road and on the sunlit grass
	for i in 6:
		_dial.draw_circle(_centre, RADIUS + 12.0 - i * 3.0, Color(0.07, 0.03, 0.07, 0.085), true, -1.0, true)
	_dial.draw_arc(_centre, RADIUS, FROM, _angle(_red_rpm), 64, DIM, 3.0, true)
	_dial.draw_arc(_centre, RADIUS, _angle(_red_rpm), FROM + SWEEP, 24, Color(CORAL, 0.55), 5.0, true)
	var steps := roundi(_top_rpm / 500.0)
	for i in steps + 1:
		var rpm := i * 500.0
		var dir := Vector2.from_angle(_angle(rpm))
		var red := rpm >= _red_rpm
		var long := i % 2 == 0
		_dial.draw_line(_centre + dir * (RADIUS - (10.0 if long else 6.0)), _centre + dir * (RADIUS - 2.0),
				CORAL if red else Color(CREAM, 0.8 if long else 0.4), 2.0 if long else 1.0, true)
		if long:
			_text(_dial, _font, str(roundi(rpm / 1000.0)), _centre + dir * (RADIUS - 21.0), 13, CORAL if red else Color(CREAM, 0.75))


func _draw() -> void:
	if car == null:
		return
	# rev arc
	var end := _angle(_rpm)
	var count := maxi(2, ceili((end - FROM) / 0.06))
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in count + 1:
		var t := i / float(count)
		var rpm := _rpm * t
		points.append(_centre + Vector2.from_angle(lerpf(FROM, end, t)) * RADIUS)
		var c := CREAM.lerp(AMBER, clampf(rpm / (_red_rpm * 0.6), 0.0, 1.0)).lerp(CORAL, smoothstep(_red_rpm * 0.7, _red_rpm, rpm))
		colors.append(Color(c, lerpf(0.35, 1.0, t)))
	draw_polyline_colors(points, colors, 6.0, true)
	var tip := Vector2.from_angle(end)
	draw_line(_centre + tip * (RADIUS - 16.0), _centre + tip * (RADIUS + 5.0), Color.WHITE, 3.5, true)

	var shift := _rpm > _red_rpm
	var gear := "R" if car.current_gear < 0 else ("N" if car.current_gear == 0 else str(car.current_gear))
	_text(self, _slanted, gear, _centre + Vector2(-2, -6), 54, CORAL if shift else AMBER)

	# drift lamp with the angle of the slide
	var lv := car.global_transform.basis.inverse() * car.linear_velocity
	var slip := absf(rad_to_deg(atan2(lv.x, -lv.z))) if lv.length() > 5.0 and lv.z < 0.0 else 0.0
	var on := slip > 12.0
	_text(self, _font, "DRIFT %d°" % roundi(slip) if on else "DRIFT", _centre + Vector2(0, -50), 13, AMBER if on else DIM)

	_text(self, _slanted, str(int(lv.length() * 3.6)), _centre + Vector2(-4, 60), 62, Color.WHITE)
	_text(self, _font, "km/h", _centre + Vector2(0, 96), 14, Color(CREAM, 0.8))
