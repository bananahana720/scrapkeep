# smoke: timeout=600s fixed-fps=60 (every wait is counted in physics frames)
extends SceneTree

# A boost on steep ground, in a loop, in the air and off a wall, for every way a boost can point. The real ball on plain
# solids, once with the boost and once without. Height and speed half a second later are set against the boost along the
# roll. It prints a table; the checks only say that each ride was the ride it claims to be, and that no rule brakes.
# PLANT --plant-brake -> [no boost brakes the ball]

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

const RULES := ["roll", "key", "key_or_none", "key45"]
const RATES := [60, 90, 120]
const W := Vector2(0, 1)
const A := Vector2(-1, 0)
const S := Vector2(0, -1)
const LOOP_R := 12.0
const PARTS := 180
const LOOP_AT := Vector3(0, 0, 0)
const SLOPE_AT := Vector3(500, 0, 0)
const AIR_AT := Vector3(-500, 100, 0)
const SETTLE_S := 1.0 / 15.0
const LATER_S := 0.5
# where, the angle there (of the slope, along the loop, or of the flight), the speed, the key. Into a loop the ball rolls
# from the bottom at that speed, because the grip on the wall comes only with the roll up to it.
const RIDES := {
	"slope 25 up, W": ["slope", 25.0, 15.0, W],
	"slope 45 up, W": ["slope", 45.0, 20.0, W],
	"slope 60 up, W": ["slope", 60.0, 25.0, W],
	"slope 45 up, A": ["slope", 45.0, 20.0, A],
	"slope 45 down, S": ["slope", -45.0, 15.0, S],
	"loop bottom, W": ["loop", 4.0, 32.0, W],
	"loop upright part, W": ["loop", 80.0, 32.0, W],
	"loop past upright, W": ["loop", 96.0, 32.0, W],
	"loop roof, W": ["loop", 150.0, 32.0, W],
	"off a ramp, rising, W": ["air", 40.0, 20.0, W],
	"off a ramp, rising, A": ["air", 40.0, 20.0, A],
	"off a ramp, rising, S": ["air", 40.0, 20.0, S],
	"falling, W": ["air", -40.0, 20.0, W],
	"falling, S": ["air", -40.0, 20.0, S],
	"kicked back off a wall, W still held": ["back", 35.0, 18.0, W],
}

var t := T.new("boost_rides_test")
var _player
var _tuning
var _source := Intent.Scripted.new()
var _slope: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	for i in PARTS:
		var angle := TAU * i / PARTS
		_slab(world, LOOP_AT + _loop_point(angle), _lean(angle), Vector3(16.0, 1.0, TAU * LOOP_R / PARTS * 1.15))
	_slope = _slab(world, SLOPE_AT, Basis.IDENTITY, Vector3(200.0, 2.0, 200.0))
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
	print("RIDE hz|ride|rule|v_before|v_after|v_end|v_end_plain|height|height_plain|height_against_roll|speed_against_roll|spent|grounded")
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for ride: String in RIDES:
			await _compare(hz, ride)
	Engine.physics_ticks_per_second = normal
	world.free()
	quit(t.verdict())


func _compare(hz: int, ride: String) -> void:
	var plain := await _ride(ride, "")
	var today := {}
	for rule: String in RULES:
		var got := await _ride(ride, rule)
		if rule == "roll":
			today = got
		print("RIDE %d|%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%s|%s" % [hz, ride, rule, got["before"], got["after"], got["end"], plain["end"],
			got["height"], plain["height"], got["height"] - today["height"], got["end"] - today["end"], got["spent"], got["grounded"]])
		var kind: String = RIDES[ride][0]
		t.check("the ride is the one it says", got["grounded"] == (kind == "slope" or kind == "loop" and RIDES[ride][1] < 100.0),
			"%d Hz %s: grounded %s" % [hz, ride, got["grounded"]])
		var least: float = plain["after"] - 0.3
		t.check("no boost brakes the ball", got["after"] - (30.0 if T.plant_active("--plant-brake") else 0.0) >= least,
			"%d Hz %s, %s: %.2f, without a boost %.2f m/s" % [hz, ride, rule, got["after"], plain["after"]])


func _ride(ride: String, rule: String) -> Dictionary:
	var row: Array = RIDES[ride]
	var hz := Engine.physics_ticks_per_second
	var angle := deg_to_rad(row[1])
	var lean := _lean(angle)
	var at := AIR_AT
	match row[0]:
		"slope":
			_slope.transform = Transform3D(lean, SLOPE_AT - lean.y)
			PhysicsServer3D.body_set_state(_slope.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _slope.global_transform)
			at = SLOPE_AT + lean.y * 1.02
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
	else:
		for i in roundi(SETTLE_S * hz):
			await physics_frame
	var from: Vector3 = _player.ball_position()
	var before: float = _player.body().linear_velocity.length()
	var grounded: bool = _player.state.grounded
	if rule != "":
		_source.press = {"shift_pressed": true}
	var after := 0.0
	for i in roundi(LATER_S * hz):
		await physics_frame
		if i == 1:
			after = _player.body().linear_velocity.length()
	return {"before": before, "after": after, "end": _player.body().linear_velocity.length(), "height": _player.ball_position().y - from.y,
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
