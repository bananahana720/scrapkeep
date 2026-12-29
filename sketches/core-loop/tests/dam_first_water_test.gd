# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# Whoever rolls at the Dam's gates when the fight begins, on whichever side of the yard, is carried by the first water
# and takes a part off the Warden. Nobody has to know a gate for it.
# PLANT --plant-one-gate -> [60 Hz, from (-30.0, 500.0) at 16 m/s: the first water carries it and takes a part off]: one gate at the other side opens instead of all

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# Across, along and the way it rolls. The last is the roll of a player who passed the one gate that was open.
const ROLLS := [
	[Vector2(-30, 500), Vector2(0, 16)],
	[Vector2(-10, 500), Vector2(0, 16)],
	[Vector2(12, 500), Vector2(0, 20)],
	[Vector2(30, 500), Vector2(0, 12)],
	[Vector2(-9, 499), Vector2(8, 14)],
]

var t := T.new("dam_first_water_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _roll(from: Vector2, way: Vector2, hz: int) -> Array:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	var w = game.flow.warden
	var d = w.mount_driver
	var over := Vector3(way.x, 0.0, way.y)
	game.camera.snap(over.normalized())
	game.player.reset_to(game.ctx.terrain.drop_point(w.home.x + from.x, from.y, 1.05), over)
	game.player.source.hold = {"move": Vector2(0, 1)}
	var rode := false
	var path := []
	for i in 9 * hz:
		await physics_frame
		if T.plant_active("--plant-one-gate") and d.count.given:
			d.count.jammed = false
			d.count.given = false
			d.count.lane = -signi(int(from.x))
		rode = rode or d.riding
		if i % int(hz * 0.5) == 0:
			path.append(game.player.shown_position().snapped(Vector3.ONE))
		if w.chunks_left() < 3:
			return [true, rode, float(i) / hz, path]
	return [false, rode, 9.0, path]


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	await physics_frame
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for roll in ROLLS:
			var end: Array = await _roll(roll[0], roll[1], hz)
			t.check("%d Hz, from %s at %.0f m/s: the first water carries it and takes a part off" % [hz, roll[0], roll[1].length()], end[0] and end[1], str(end))
	quit(t.verdict())
