extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Augments := preload("res://src/movement/augments.gd")
const AimPose := preload("res://tools/support/aim_pose.gd")

# What the crosshair picks on a machine that wears a part, at 10, 20 and 35 m and at 60, 90 and 120 ticks
# a second. The game's own camera is turned, and its own aim is read on every tick.
# (a) on the chest it is the body, on the part it is the part, whatever was chosen before;
# (b) two machines overlapping: the chest in front is that body, the part beside it is still the part, and
#     a part behind the front machine is not;
# (c) a crosshair that trembles between body and part keeps its first choice, from either side. Planted: the
#     same trembling crosses the middle on every tick, so a plain "nearer wins" would change each time;
# (d) the mark on screen is one ring, the machine's own, and it stands on the part.
# smoke: timeout=180s

const EYE := Vector3(0.0, 3.5, 12.0)
const SHELF := Vector3(-45.0, 15.0, 6.0)
const DISTANCES := [10.0, 20.0, 35.0]
const RATES := [60, 90, 120]
# Behind the ball, and near enough to stay awake.
const AWAY := Vector3(0.0, 0.0, 20.0)
const PART_AT := Vector3(0.0, 1.9, -0.5)
const TREMBLE_DEG := 0.2
const TREMBLES := 60

var t := preload("res://tests/support/t.gd").new("worn_part_aim_test")
var _game
var _player
var _guard: Node3D
var _other: Node3D
var _part: Node3D
var _ball := Vector3.ZERO
var _gap := 0.0
var _beside := Vector3.ZERO


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _never() -> bool:
	return false


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("plated_brute", at)
	enemy.live = _never
	return enemy


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in roundi(0.5 * Engine.physics_ticks_per_second):
		await physics_frame
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	var def: Resource = ClassDef.by_id("pylon_engineer")
	_game.run.class_def = def
	_player.fit_class(def)
	_player.reset_to(_on_shelf(Vector3.ZERO, 1.05))
	for i in roundi(1.0 * Engine.physics_ticks_per_second):
		await physics_frame
	_ball = _player.ball_position()
	_guard = _machine(_on_shelf(Vector3.FORWARD * 20.0))
	_other = _machine(_on_shelf(AWAY))
	_part = Node3D.new()
	_guard.add_child(_part)
	_part.position = PART_AT
	_part.add_to_group(Augments.WORN_GROUP)
	_guard.set_meta(Augments.WORN, [_part])
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for gap: float in DISTANCES:
			var at := "%d m, %d Hz" % [int(gap), rate]
			await _one(at, gap)
			await _two(at, gap)
	Engine.physics_ticks_per_second = usual
	t.check("the ball lay still", _player.ball_position().distance_to(_ball) < 0.3, str(_player.ball_position() - _ball))
	await _marked()
	_game.free()
	quit(t.verdict())


func _on_shelf(off: Vector3, lift := 1.5) -> Vector3:
	return _game.ctx.terrain.drop_point(SHELF.x + off.x, SHELF.z + off.z, lift)


# The wearer `gap` ahead, the other one at `beside` from the ball. The ball itself lies still: a reset
# would wipe the aim that is to be held.
func _stand(gap: float, beside := AWAY) -> void:
	_gap = gap
	_beside = beside
	# The look comes with the picture, after the step, and must find them where they were put.
	_guard.velocity = Vector3.ZERO
	_other.velocity = Vector3.ZERO
	_guard.global_position = _on_shelf(Vector3.FORWARD * gap)
	_other.global_position = _on_shelf(beside) if is_zero_approx(beside.y) else _ball + beside


# What the aim holds after some ticks of looking at a point.
func _pick(point: Vector3, ticks := 3) -> Node3D:
	for i in ticks:
		_stand(_gap, _beside)
		_look_at(point)
		await physics_frame
	return _player.hook_marks()


func _named(body) -> String:
	return "part" if body == _part else ("body" if body == _guard else ("other" if body == _other else str(body)))


func _one(at: String, gap: float) -> void:
	_stand(gap)
	var chest := _guard.global_position
	var part := _part.global_position
	var got: Array = []
	for point: Vector3 in [chest, part, part, chest, chest, part]:
		got.append(_named(await _pick(point)))
	t.eq("(a) %s: chest, part, part, chest, chest, part" % at, got, ["body", "part", "part", "body", "body", "part"])
	for start: Vector3 in [chest, part]:
		var first := _named(await _pick(start))
		var changes := 0
		var crossed := 0
		var was_nearer := ""
		for i in TREMBLES:
			var look := _between(chest, part, TREMBLE_DEG if i % 2 == 0 else -TREMBLE_DEG)
			var nearer := "part" if look.angle_to(part - _ball - EYE) < look.angle_to(chest - _ball - EYE) else "body"
			crossed += 1 if nearer != was_nearer else 0
			was_nearer = nearer
			changes += 1 if _named(await _pick(_ball + EYE + look, 1)) != first else 0
		t.eq("(c) %s: trembling between them it stays the %s" % [at, first], changes, 0)
		t.check("(c) %s: planted: the tremble crosses the middle every tick" % at, crossed == TREMBLES, str(crossed))


# The look half way between two points, `off` degrees towards the second.
func _between(a: Vector3, b: Vector3, off: float) -> Vector3:
	var from := (a - _ball - EYE).normalized()
	var to := (b - _ball - EYE).normalized()
	var whole := from.angle_to(to)
	return from.slerp(to, 0.5 + deg_to_rad(off) / whole)


func _two(at: String, gap: float) -> void:
	# The other one stands closer and covers the wearer's right half.
	_stand(gap, Vector3(2.0, 0.0, 2.8 - gap))
	var got: Array = []
	for point: Vector3 in [_other.global_position, _part.global_position, _other.global_position]:
		got.append(_named(await _pick(point)))
	t.eq("(b) %s: the chest in front, the part beside it, the chest" % at, got, ["other", "part", "other"])
	# Now it stands right in the way of the part.
	_stand(gap, _ball.direction_to(_part.global_position) * (gap - 3.5))
	t.check("(b) %s: a part behind it is not picked" % at, await _pick(_part.global_position) != _part)


# The ring the player sees, from the aim the game itself keeps while the camera looks at the part.
func _marked() -> void:
	var sockets: Node = _game.find_child("GrappleSockets", true, false)
	t.check("(d) the marks are there", sockets != null)
	if sockets == null:
		return
	for point: String in ["part", "body"]:
		_stand(20.0)
		await _pick(_part.global_position if point == "part" else _guard.global_position, 60)
		var rings: Array = sockets.get_children().filter(func(node): return node is Node3D and node.visible and node.has_method("on_machine"))
		var want: Node3D = _part if point == "part" else _guard
		t.eq("(d) %s: one ring, the machine's own" % point, rings.map(func(ring): return String(ring.name)), ["MachineRing"])
		t.check("(d) %s: it stands there" % point, rings.size() == 1 and rings[0].global_position.distance_to(want.global_position) < 0.3,
			"%s, wanted %s" % [rings.map(func(ring): return ring.global_position), want.global_position])


func _look_at(point: Vector3) -> void:
	AimPose.point(_game.camera, _ball + EYE, (_ball + EYE).direction_to(point))
