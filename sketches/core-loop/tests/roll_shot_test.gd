extends SceneTree

# slow: it starts the whole game and fires the pilot's real gun from a ball at each speed
const Game := preload("res://src/game.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# A shot let go while the ball rolls fast hits harder, and the player sees it: a thicker shot and a wider mark where it
# lands. It is fired the way a player fires, from a ball held at each speed.

# Longer than a shot flies, so that none of the speed before is still on its way.
const SETTLE := 80

var _t := T.new("roll_shot_test")
var _game: Node
var _source := Intent.Scripted.new()
var _seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.set("test_mode", true)
	_game.set("table", "park")
	root.add_child(_game)
	while _game.get("flow") == null:
		await physics_frame
	var ctx: Object = _game.get("ctx")
	ctx.set("calm", true)
	var flow: Object = _game.get("flow")
	var _started: Variant = flow.call("press_start")
	var _chosen: Variant = flow.call("choose_class", 1)
	await physics_frame
	var fight: Object = _game.get("combat")
	var bolts: Object = fight.get("bolts")
	var told: Callable = bolts.get("on_flight")
	bolts.set("on_flight", func(bolt: Dictionary, from: Vector3, to: Vector3) -> void:
		if _seen.is_empty():
			_seen = bolt
		if told.is_valid():
			told.call(bolt, from, to))
	var ball: Object = _game.get("player")
	ball.set("source", _source)
	var by_tier: Array[Dictionary] = []
	for tier: int in [SpeedTier.WALK, SpeedTier.CRUISE, SpeedTier.FAST, SpeedTier.BLAZING]:
		by_tier.append(await _shot(ball, tier))
	var damage := by_tier.map(func(bolt: Dictionary) -> float: return bolt["damage"])
	var wide := by_tier.map(func(bolt: Dictionary) -> float: return Bolts.width(bolt))
	_check("up to a cruise a shot is as strong as one from a standing ball", is_equal_approx(damage[0], damage[1]) and is_equal_approx(wide[0], wide[1]), str(damage))
	_check("a fast ball's shot hits half as hard again, a blazing one's twice", is_equal_approx(damage[2], damage[0] * 1.5)
		and is_equal_approx(damage[3], damage[0] * 2.0), str(damage))
	_check("and each flies clearly thicker than the last", wide[2] > wide[1] * 1.4 and wide[3] > wide[2] * 1.3, str(wide))
	_only_when_it_counts(bolts, by_tier[0])
	_marks(by_tier[0], by_tier[3])
	_game.free()
	quit(_t.verdict())


func _check(what: String, ok: bool, detail := "") -> void:
	var _ok: Variant = _t.check(what, ok, detail)


func _shot(ball: Object, tier: int) -> Dictionary:
	var tuning: Object = ball.get("tuning")
	var cruise: float = tuning.call("f", "cruise")
	var multiple: float = SpeedTier.MULTIPLES[tier]
	var speed := maxf(multiple * cruise * (1.4 if tier == SpeedTier.BLAZING else 1.1), 1.0)
	for i in SETTLE + 180:
		var _held: Variant = ball.call("set_velocity_now", Vector3.RIGHT * speed)
		_source.press = {"fire_pressed": true} if i > SETTLE and i % 8 == 0 else {}
		if i == SETTLE:
			_seen = {}
		await physics_frame
		if i > SETTLE and not _seen.is_empty():
			break
	_check("a ball at %.0f m/s fires at its tier" % speed, not _seen.is_empty() and ball.call("speed_tier") == tier, str(ball.call("speed_tier")))
	return _seen.duplicate()


# Through the real strike: what takes nothing from a machine leaves no mark, though the bolt met it.
func _only_when_it_counts(bolts: Object, shot: Dictionary) -> void:
	var ctx: Object = _game.get("ctx")
	var spawner: Object = ctx.get("spawner")
	var lands: Callable = bolts.get("on_hit")
	for row: Array in [["chaser", 1], ["miniboss", 1], ["warden", 0]]:
		var kind: String = row[0]
		var machine: Node3D = spawner.call("spawn_enemy", kind, Vector3(0.0, 300.0, 0.0))
		if kind == "warden":
			var spec: Dictionary = machine.get("spec")
			spec["is_shut"] = func() -> bool: return true
		var _cleared: Variant = bolts.call("clear")
		lands.call(shot.duplicate(), machine, machine.global_position, "")
		var marks: Array = bolts.call("ticks")
		_check("marks a shot leaves on a %s%s: %d" % [kind, " that is shut" if kind == "warden" else "", row[1]], marks.size() == row[1], str(marks))
		machine.queue_free()


func _marks(slow: Dictionary, fast: Dictionary) -> void:
	for hz: int in [60, 90, 120]:
		var bolts := Bolts.new()
		root.add_child(bolts)
		bolts.setup()
		var drawn: MultiMesh = (bolts.get_child(3) as MultiMeshInstance3D).multimesh
		bolts.tick(slow, Vector3.ZERO)
		bolts.tick(slow, Vector3(0.5, 0.0, 0.0))
		_check("the bolts of one volley share a mark at %d Hz" % hz, bolts.ticks().size() == 1, str(bolts.ticks().size()))
		bolts.tick(fast, Vector3(9.0, 0.0, 0.0))
		var marks := bolts.ticks()
		_check("a fast shot's mark is larger, a slow one's is not at %d Hz" % hz, marks[1]["fast"] and not marks[0]["fast"]
			and Bolts.tick_tall(marks[1]) > Bolts.tick_tall(marks[0]) * 1.3, str(marks))
		var stood := 0
		for i in hz:
			bolts.show_for(1.0 / hz)
			stood += 1 if drawn.visible_instance_count == 2 else 0
		_check("a mark is gone after a moment at %d Hz" % hz, absf(float(stood) / hz - Bolts.TICK_S) < 0.02 and drawn.visible_instance_count == 0, str(stood))
		for n in Bolts.TICKS + 3:
			bolts.tick(slow, Vector3(9.0 * n, 0.0, 0.0))
		_check("a crowd never draws more than its pool at %d Hz" % hz, bolts.ticks().size() == Bolts.TICKS, str(bolts.ticks().size()))
		bolts.free()
