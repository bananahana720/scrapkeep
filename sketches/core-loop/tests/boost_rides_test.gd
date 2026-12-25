# smoke: timeout=600s fixed-fps=60 (every wait is counted in physics frames)
extends SceneTree

# A boost on steep ground, off a ramp, in a loop, in the air and off a wall. The real ball on plain
# solids, without a boost, with today's and with the one a held key steers. Off the level the steered one may cost neither
# height nor speed.
# PLANT --plant-brake -> [off the level the steered boost costs no height and no speed]

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const W := Vector2(0, 1)
const A := Vector2(-1, 0)
const WA := Vector2(-1, 1)
const S := Vector2(0, -1)
const LOOP_R := 12.0
const PARTS := 180
const LOOP_AT := Vector3(0, 0, 0)
const SLOPE_AT := Vector3(500, 0, 0)
const RAMP_AT := Vector3(900, 50, 0)
const AIR_AT := Vector3(-500, 100, 0)
const SETTLE_S := 1.0 / 15.0
const LATER_S := 0.5
const RAMP_LATER_S := 0.8
# where, the angle there (of the slope, along the loop, or of the flight), the speed, the key. Into a loop the ball rolls
# from the bottom at that speed, because the grip on the wall comes only with the roll up to it. A ramp ends in the air,
# and Shift comes LIP_S before its edge. "level" marks the rides on which a held key may point the boost.
const RIDES := {
	"slope 10 up, W": ["slope", 10.0, 15.0, W],
	"slope 10 up, A": ["level", 10.0, 15.0, A],
	"slope 13 up, W+A": ["level", 13.0, 15.0, WA],
	"slope 16 up, A": ["slope", 16.0, 15.0, A],
	"slope 16 up, W+A": ["slope", 16.0, 15.0, WA],
	"slope 25 up, A": ["slope", 25.0, 15.0, A],
	"slope 45 up, W": ["slope", 45.0, 20.0, W],
	"slope 45 up, A": ["slope", 45.0, 20.0, A],
	"slope 60 up, W": ["slope", 60.0, 25.0, W],
	"slope 60 up, W+A": ["slope", 60.0, 25.0, WA],
	"slope 45 down, S": ["slope", -45.0, 15.0, S],
	"ramp 20, W": ["ramp", 20.0, 20.0, W],
	"ramp 20, W+A": ["ramp", 20.0, 20.0, WA],
	"ramp 35, W": ["ramp", 35.0, 22.0, W],
	"ramp 35, W+A": ["ramp", 35.0, 22.0, WA],
	"loop bottom, W": ["loop", 4.0, 32.0, W],
	"loop 45, W+A": ["loop", 45.0, 32.0, WA],
	"wall, W": ["loop", 80.0, 32.0, W],
	"wall, W+A": ["loop", 80.0, 32.0, WA],
	"loop past upright, W": ["loop", 96.0, 32.0, W],
	"loop roof, W": ["loop", 150.0, 32.0, W],
	"rising, W": ["air", 40.0, 20.0, W],
	"rising, A": ["air", 40.0, 20.0, A],
	"rising, S": ["air", 40.0, 20.0, S],
	"falling, W": ["air", -40.0, 20.0, W],
	"falling, S": ["air", -40.0, 20.0, S],
	"off a wall, W still held": ["back", 35.0, 18.0, W],
}
const LIP_S := 0.2
const RAMP_HALF := 12.0
# The most height and speed the steered boost may cost against today's, as a share, and the noise allowed beside it.
const COST := 0.02
const NOISE := 0.02

var t := T.new("boost_rides_test")
var _player
var _tuning
var _source := Intent.Scripted.new()
var _slope: StaticBody3D
var _ramp: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	for i in PARTS:
		var angle := TAU * i / PARTS
		_slab(world, LOOP_AT + _loop_point(angle), _lean(angle), Vector3(16.0, 1.0, TAU * LOOP_R / PARTS * 1.15))
	_slope = _slab(world, SLOPE_AT, Basis.IDENTITY, Vector3(200.0, 2.0, 200.0))
	_ramp = _slab(world, RAMP_AT, Basis.IDENTITY, Vector3(60.0, 2.0, RAMP_HALF * 2.0))
	var events := GameEvents.new()
	world.add_child(events)
	_tuning = Tuning.new()
	_player = PlayerBall.new()
	world.add_child(_player)
	_player.setup(_tuning, events, AIR_AT)
	_player.source = _source
	_player.fit_class(ClassDef.by_id("pylon_engineer"))
	_player.drive_basis = Basis.IDENTITY
	var normal := Engine.physics_ticks_per_second
	print("RIDE hz|ride|rule|v_before|v_after|v_end|height|top|spent|grounded")
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for ride: String in RIDES:
			await _compare(hz, ride)
	Engine.physics_ticks_per_second = normal
	world.free()
	quit(t.verdict())


func _compare(hz: int, ride: String) -> void:
	var kind: String = RIDES[ride][0]
	var plain := await _ride(ride, "")
	var today := await _ride(ride, "roll")
	var got := await _ride(ride, "key")
	if T.plant_active("--plant-brake"):
		got["height"] -= 1.0
	for row: Array in [["none", plain], ["roll", today], ["key", got]]:
		var r: Dictionary = row[1]
		print("RIDE %d|%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%s|%s" % [hz, ride, row[0], r["before"], r["after"], r["end"], r["height"], r["top"], r["spent"], r["grounded"]])
	# At 120 steps the ball has lost the wall of the loop by then, with every boost.
	if hz < 120 or kind != "loop":
		t.check("the ride is the one it says", got["grounded"] == (kind in ["slope", "level", "ramp"] or kind == "loop" and RIDES[ride][1] < 100.0),
			"%d Hz %s: grounded %s" % [hz, ride, got["grounded"]])
	if kind == "level":
		return
	for what: String in ["height", "top", "end"]:
		t.check("off the level the steered boost costs no height and no speed", got[what] >= today[what] - absf(today[what]) * COST - NOISE,
			"%d Hz %s, %s: %.2f, today %.2f" % [hz, ride, what, got[what], today[what]])


func _ride(ride: String, rule: String) -> Dictionary:
	var row: Array = RIDES[ride]
	var hz := Engine.physics_ticks_per_second
	var angle := deg_to_rad(row[1])
	var lean := _lean(angle)
	var at := AIR_AT
	match row[0]:
		"slope", "level":
			_slope.transform = Transform3D(lean, SLOPE_AT - lean.y)
			PhysicsServer3D.body_set_state(_slope.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _slope.global_transform)
			at = SLOPE_AT + lean.y * 1.02
		"ramp":
			_ramp.transform = Transform3D(lean, RAMP_AT - lean.y)
			PhysicsServer3D.body_set_state(_ramp.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _ramp.global_transform)
			at = RAMP_AT + lean.y * 1.02 + lean.z * (RAMP_HALF - 2.0)
		"loop":
			lean = _lean(0.0)
			at = LOOP_AT + _loop_point(0.0) + lean.y * 1.52
	_tuning.set_option("boost_steer", "roll" if rule == "" else rule)
	var way := -lean.z
	if row[0] == "back":
		way.z = -way.z
	_source.hold = {"move": row[3]}
	_source.press = {}
	_player.reset_to(at, way * row[2])
	_player.state.boost_cooldown = 0.0
	_player.state.boost_buffer = 0.0
	if row[0] == "loop":
		for i in 2 * hz:
			if _along_loop(_player.ball_position()) >= angle:
				break
			await physics_frame
	elif row[0] == "ramp":
		for i in 3 * hz:
			var v: Vector3 = _player.body().linear_velocity
			if (_player.ball_position() - RAMP_AT).dot(-lean.z) >= RAMP_HALF - v.length() * LIP_S:
				break
			await physics_frame
	else:
		for i in roundi(SETTLE_S * hz):
			await physics_frame
	var from: Vector3 = _player.ball_position()
	var before: float = _player.body().linear_velocity.length()
	var grounded: bool = _player.state.grounded
	if rule != "":
		_source.press = {"shift_pressed": true}
	var after := 0.0
	var top := -INF
	for i in roundi((RAMP_LATER_S if row[0] == "ramp" else LATER_S) * hz):
		await physics_frame
		top = maxf(top, _player.ball_position().y - from.y)
		if i == 1:
			after = _player.body().linear_velocity.length()
	return {"before": before, "after": after, "end": _player.body().linear_velocity.length(), "top": top, "height": _player.ball_position().y - from.y,
		"spent": _player.state.boost_cooldown > 0.0, "grounded": grounded}


# Up is square to the ground, forward is up the slope or on along the ring.
func _lean(angle: float) -> Basis:
	return Basis(Vector3.RIGHT, Vector3(0, cos(angle), sin(angle)), Vector3(0, -sin(angle), cos(angle)))


# How far round the ring from its lowest point, 0 to TAU.
func _along_loop(at: Vector3) -> float:
	return fposmod(atan2(LOOP_AT.z - at.z, LOOP_AT.y + LOOP_R - at.y), TAU)


# The middle of a slab of the ring, whose inner face lies half a metre further in.
func _loop_point(angle: float) -> Vector3:
	return Vector3(0, LOOP_R, 0) - _lean(angle).y * (LOOP_R + 0.5)


func _slab(world: Node3D, at: Vector3, lean: Basis, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(lean, at)
	world.add_child(body)
	return body
