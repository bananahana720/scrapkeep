extends Node
# A red mark in the way of a rolling ball, on a level field of the first park: `agent-play.mjs start --ground dodge`.
# Key 0 sends the ball off for the next pass. Each pass is one mark, WARN_S from its first sight to the blow, and is
# written down in a "[dodge]" line: out or hit, how far, which keys and when Shift came.

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")

signal passed(row: Dictionary)

const FROM := Vector3(-277.5, 0.0, 196.4)
const WAY := Vector3.BACK
# Speed, how far the mark's middle lies to the right of the way (the nearest way out is on the other side), and how far
# it lies beyond the place a ball that just rolls on has reached at the blow. A mark that falls short is best left ahead,
# one that lies beyond is best left to the side: each of the four places comes three times.
const PASSES := [
	[15.0, 1.5, 0.0], [25.0, -1.5, 4.0], [15.0, -1.5, -2.0], [25.0, 1.5, 2.0], [25.0, 1.5, -2.0], [15.0, -1.5, 4.0],
	[15.0, 1.5, 2.0], [25.0, -1.5, 0.0], [25.0, 1.5, 4.0], [15.0, -1.5, 2.0], [25.0, 1.5, 0.0], [15.0, -1.5, -2.0],
]
const WARN_S := 1.0
const ROLL_S := 0.3
const AFTER_S := 0.6
const RADIUS := 7.5
const HURT := 12.0
const SETTLE_TICKS := 60

var game
var number := 0
var _wait := SETTLE_TICKS
var _open := false
var _clock := -1.0
var _down := false
var _mark: Node3D
var _row := {}


func _physics_process(delta: float) -> void:
	if not _open:
		if game.flow != null and game.flow.in_stage() and game.player != null and not get_tree().paused:
			_wait -= 1
			if _wait <= 0:
				_begin()
		return
	var down := Input.is_physical_key_pressed(KEY_0)
	if down and not _down and _clock < 0.0:
		send()
	_down = down
	if _clock >= 0.0:
		_step(delta)


func _begin() -> void:
	_open = true
	game.ctx.calm = true
	game.world.set_physics_process(false)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	game.events.boosted.connect(func(_dir: Vector3): _shift("boost"))
	game.events.verb_failed.connect(func(verb: String, _reason: String, _at: Vector3):
		if verb == "boost":
			_shift("refused"))
	_place(0.0)


# The next pass, or one of its own: the ball leaves at once.
func send(own := []) -> void:
	var plan: Array = own if not own.is_empty() else PASSES[number % PASSES.size()]
	number += 1
	_place(plan[0])
	_clock = 0.0
	_row = {"pass": number, "speed": plan[0], "right": plan[1], "beyond": plan[2], "shift": "none", "shift_s": -1.0, "keys": ""}


func _place(speed: float) -> void:
	var at: Vector3 = game.ctx.terrain.drop_point(FROM.x, FROM.z, Tuning.RADIUS + 0.05)
	game.run.hp = game.run.max_hp
	game.player.reset_to(at, WAY * speed)
	game.camera.snap(WAY)


func _step(delta: float) -> void:
	_clock += delta
	var ball: Vector3 = game.player.shown_position()
	if _mark == null:
		if _clock >= ROLL_S and not _row.has("out"):
			var at: Vector3 = ball + WAY * (float(_row["speed"]) * WARN_S + float(_row["beyond"])) + WAY.cross(Vector3.UP) * float(_row["right"])
			_mark = Telegraph.ring(self, game.ctx.terrain, Threat.Type.INSTANT, at, RADIUS)
		elif _clock >= ROLL_S + WARN_S + AFTER_S:
			_clock = -1.0
			_place(0.0)
			passed.emit(_row)
		return
	var move: Vector2 = game.player.intent.move
	var held := ("W" if move.y > 0.3 else "S" if move.y < -0.3 else "") + ("D" if move.x > 0.3 else "A" if move.x < -0.3 else "")
	if held != "" and not String(_row["keys"]).ends_with(held):
		_row["keys"] += (" " if _row["keys"] != "" else "") + held
	var warned := _clock - ROLL_S
	if warned < WARN_S:
		_mark.set_progress(warned / WARN_S)
		return
	_strike(ball)


func _strike(ball: Vector3) -> void:
	var from_middle := Vector2(ball.x - _mark.center.x, ball.z - _mark.center.z).length()
	_row["out"] = not _mark.contains(ball)
	_row["spare"] = from_middle - RADIUS
	_mark.set_progress(1.0)
	_mark.land()
	_mark.queue_free()
	_mark = null
	if not _row["out"]:
		game.run.damage(HURT, "pulse")
	print("[dodge] pass %d, %d m/s, mark %s %+d m: %s, %.1f m from its edge, keys [%s], shift %s at %.2f s" % [_row["pass"], _row["speed"],
		"right" if _row["right"] > 0.0 else "left", _row["beyond"], "OUT" if _row["out"] else "HIT", _row["spare"], _row["keys"], _row["shift"], _row["shift_s"]])


func _shift(what: String) -> void:
	if _mark != null and _row["shift"] == "none":
		_row["shift"] = what
		_row["shift_s"] = _clock - ROLL_S
