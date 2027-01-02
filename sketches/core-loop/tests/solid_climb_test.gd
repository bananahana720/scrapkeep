extends SceneTree
# smoke: timeout=120s
# guards: src/movement/fast_solids.gd _physics_process

# A crowd at the foot of a cliff goes for a ball on top of it. A machine at mid distance does not sweep: it is set on the
# ground, and the ground there rises 48 m within a few steps. So some of them come up at hundreds of metres a second.
# Whichever does so near the ball lets the ball pass (fast_solids.gd). Without that rule the ball is struck and
# SolidWatch ends the run. At 60, 90 and 120 Hz in the first park.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const FastSolids := preload("res://src/movement/fast_solids.gd")
const T := preload("res://tests/support/t.gd")

const CLIFF := Vector3(-20.0, 0.0, -40.0)
const ROWS := 5
const COLUMNS := 8
const SECONDS := 5.0
# So near the cliff some are that fast in nearly every climb. From 12 m it was one climb in five.
const FROM_M := 6.0

var t := T.new("solid_climb_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	var original := Engine.physics_ticks_per_second
	var fast := 0
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var seen := await _climb()
		print("%d Hz: %s" % [hz, seen])
		fast += seen["fast"]
		t.eq("%d Hz steps of a machine that was that fast and solid for the ball" % hz, seen["solid"], 0)
	t.check("some came near the ball too fast to be solid", fast > 0, "%d steps" % fast)
	Engine.physics_ticks_per_second = original
	game.free()
	quit(t.verdict())


func _climb() -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var home: Vector3 = game.ctx.terrain.spawn_point(1) + CLIFF
	game.player.reset_to(game.ctx.terrain.drop_point(home.x, home.z, 1.0))
	var crowd: Array = []
	for row in ROWS:
		for column in COLUMNS:
			var spot := home + Vector3(3.0 * (column - 0.5 * COLUMNS), 0.0, FROM_M + 3.0 * row)
			var enemy = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(spot.x, spot.z, 1.6))
			enemy.hp = 1.0e7
			crowd.append(enemy)
	var out := {"fast": 0, "solid": 0, "most": 0.0}
	var was := {}
	var delta := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(SECONDS * Engine.physics_ticks_per_second):
		await physics_frame
		var ball: Vector3 = game.player.ball_position()
		for enemy in crowd:
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			var id: int = enemy.get_instance_id()
			var at: Transform3D = enemy.global_transform
			if enemy.collision_layer != 0 and was.has(id) and at.origin.distance_to(ball) < FastSolids.NEAR_M - 2.0:
				var speed: float = FastSolids.stride_at(ball, was[id], at) / delta
				out["most"] = maxf(out["most"], speed)
				if speed > SolidWatch.LIMIT_MPS:
					out["fast"] += 1
					out["solid"] += int(not game.player.exceptions.holding(enemy))
			was[id] = at
	return out
