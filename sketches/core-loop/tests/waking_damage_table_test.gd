extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-warning -> [every bite was announced for 0.9 seconds]

# Everything that takes health on the first floor of the Waking, printed as a table: what, how much,
# how long it was announced and how long its mark was in the picture. The ball is driven by hands that
# do not look where they roll. Every mark has to reach the player, in the picture or at its edge.
# Evidence limit: made up hands, 30 seconds for each of five ways to roll and look. No human play.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const SECONDS := 30.0
const TOLD := 0.9

var t := T.new("waking_damage_table_test")
var game
var boss
var hands := Intent.Scripted.new()
var seen := 0.0
var told := 0.0
var hits: Array = []
var lit_at := [0.0, 0.0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = hands
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	game.events.player_blow.connect(func(blow: Dictionary): hits.append([blow.source, blow.amount, seen, told] + _where()))
	var short := 0
	var blows := 0
	for way: String in ["follow", "side", "back", "look", "still"]:
		boss.exit_arena()
		game.run.max_hp = 100000.0
		game.run.hp = 100000.0
		game.flow.in_arena = true
		boss.enter_arena(Vector3.ZERO)
		hits.clear()
		var out: Vector3i = await _play(way)
		blows += out.x
		short += out.z
		print("damage %-6s %d bites marked, %d for less than 0.6 s in the picture, %d announced for less than %.1f s, %d hits" % [way, out.x, out.y, out.z, TOLD, hits.size()])
		for hit in hits:
			print("damage        %s took %.1f, mark %.2f s in the picture, %.2f s in the picture or at its edge; %.0f m from the ball when lit, %.0f degrees off the look; ball %.0f m/s" % hit)
	t.check("bites were marked", blows >= 8, str(blows))
	t.check("every bite was announced for 0.9 seconds", short == 0, "%d of %d were not" % [short, blows])
	game.free()
	quit(t.verdict())


# How many bites were marked, how many hardly in the picture, how many hardly announced.
func _play(way: String) -> Vector3i:
	var hz := float(Engine.physics_ticks_per_second)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var turn := 0.0
	var out := Vector3i.ZERO
	var last := 0
	var lost := ""
	for i in int(SECONDS * hz):
		if i % int(1.4 * hz) == 0:
			turn = rng.randf_range(-1.6, 1.6)
		var time := i / hz
		match way:
			"follow":
				game.ctx.camera.yaw += turn / hz
				hands.hold = {"move": Vector2(0, 1)}
			"side":
				game.ctx.camera.yaw += 0.35 * turn / hz
				hands.hold = {"move": Vector2(1, 0).rotated(0.4 * turn)}
			"back":
				game.ctx.camera.yaw += 0.35 * turn / hz
				hands.hold = {"move": Vector2(0, -1).rotated(0.5 * turn)}
			"still":
				game.ctx.camera.yaw += 2.4 * sin(time * 0.9) / hz
				hands.hold = {}
			"look":
				game.ctx.camera.yaw += 2.4 * sin(time * 0.9) / hz
				hands.hold = {"move": Vector2(0, 1).rotated(2.4 * sin(time * 0.9 + 1.0))}
		await physics_frame
		if boss.phase != 1:
			break
		var mark: Node3D = boss.blow()
		var now := mark.get_instance_id() if mark != null else 0
		if now != last:
			if last != 0:
				if told < TOLD:
					print("damage        not announced, first at ", lost)
				out += Vector3i(1, int(seen < 0.6), int(told < TOLD))
			last = now
			lost = ""
			if mark != null:
				var to: Vector3 = (mark.centre - game.player.shown_position()) * Vector3(1, 0, 1)
				var look: Vector3 = -game.ctx.camera.yaw_basis().z
				lit_at = [to.length(), rad_to_deg(to.angle_to(look)) if to.length() > 0.1 else 0.0]
			seen = 0.0
			told = 0.0
		if mark != null and not mark.is_live():
			var here := _in_picture(mark)
			seen += float(here) / hz
			var edge := _at_edge()
			told += float(here or edge) / hz
			if not here and not edge and lost == "":
				var eye: Camera3D = game.ctx.camera.cam
				lost = "%s of %s, behind %s, foe %s, state %s" % [eye.unproject_position(mark.centre), root.get_visible_rect().size,
					eye.is_position_behind(mark.centre), is_instance_valid(game.hud.edge_markers.foe), game.flow.state_name()]
	return out


func _where() -> Array:
	return lit_at + [game.player.planar_velocity().length()]


func _at_edge() -> bool:
	if T.plant_active("--plant-no-warning"):
		return false
	return game.hud.edge_markers.markers(root.get_visible_rect().size).any(func(mark): return mark.get("head", "") == "blow")


# At least half of its circle.
func _in_picture(mark: Node3D) -> bool:
	var eye: Camera3D = game.ctx.camera.cam
	var inside := 0
	for i in 8:
		inside += int(eye.is_position_in_frustum(mark.centre + Vector3.BACK.rotated(Vector3.UP, i * TAU / 8.0) * 3.5))
	return inside >= 4
