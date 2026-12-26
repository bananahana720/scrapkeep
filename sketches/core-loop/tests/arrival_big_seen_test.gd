extends SceneTree
# smoke: fixed-fps=60

# The machines that take no turn in the queue wait for the player's eye or ear as every other does (arrival_seen_test): a rack
# of drones, which asks only for its lead, and the miniboss and the rogues, which ask nobody.
#   behind  each stands 14 m behind a resting ball. Its first warning comes only once the player has seen or heard it, and
#           it does come. The census of the arrivals (tools/arrival_census.gd) watches and says the same.
#   reused  the census keeps what a machine did when its body comes back as another machine.
# PLANT --plant-rack -> [90 Hz: swarm_remnant warns only once it is let in], [90 Hz: swarm_remnant: the census finds nothing unheard]
# PLANT --plant-miniboss -> [90 Hz: miniboss warns only once it is let in], [90 Hz: miniboss: the census finds nothing unheard]
# PLANT --plant-rogue -> [90 Hz: rogue_crane warns only once it is let in], [90 Hz: rogue_skip warns only once it is let in]

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Census := preload("res://tools/arrival_census.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["swarm_remnant", "miniboss", "rogue_crane", "rogue_skip"]
const RATES := [60, 90, 120]
const BEHIND_M := 14.0
const LIMIT_S := 15.0
const STURDY_HP := 1.0e9
const PLANTS := {
	"--plant-rack": ["res://src/combat/attack_budget.gd", "	if _barred(unit) or OnTheHook.holds(unit):\n		withdraw(unit)\n		return false\n	if not unit.is_inside_tree()",
		"	if OnTheHook.holds(unit):\n		withdraw(unit)\n		return false\n	if not unit.is_inside_tree()"],
	"--plant-miniboss": ["res://src/combat/miniboss.gd", " and not AttackBudget.waits_unseen(self)", ""],
	"--plant-rogue": ["res://src/combat/rogue.gd", " and not AttackBudget.waits_unseen(self)", ""],
}

var t := T.new("arrival_big_seen_test")
var game


func _initialize() -> void:
	for plant: String in PLANTS:
		if T.plant_active(plant):
			var script: GDScript = load(PLANTS[plant][0])
			assert(script.source_code.count(PLANTS[plant][1]) == 1, "the planted line is gone from %s" % PLANTS[plant][0])
			script.source_code = script.source_code.replace(PLANTS[plant][1], PLANTS[plant][2])
			script.reload()
	_run.call_deferred()


func _run() -> void:
	_reused()
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kind: String in KINDS:
			await _behind(kind, hz)
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _behind(kind: String, hz: int) -> void:
	var label := "%d Hz: %s" % [hz, kind]
	seed(1)
	Enemy.reset_for_tests()
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.world.director.paused = true
	for i in hz:
		await physics_frame
	var census := Census.new()
	game.events.enemy_spawned.connect(func(body: Node3D, of: String): census.spawned(body, of))
	var cam: Camera3D = game.camera.cam
	var back := Vector3(cam.global_basis.z.x, 0.0, cam.global_basis.z.z).normalized()
	var one: Node3D = game.combat.spawn_enemy(kind, game.player.shown_position() + back * BEHIND_M + Vector3.UP * 2.0)
	for machine in get_nodes_in_group("enemy"):
		# The ball's own weapons shoot at what is near.
		machine.max_hp = STURDY_HP
		machine.hp = STURDY_HP
	var rack = one.get("swarm")
	var clock := 0.0
	var warned_s := INF
	var waited := false
	while clock < LIMIT_S and warned_s == INF:
		await physics_frame
		clock += 1.0 / hz
		census.sample(cam, 1.0 / hz, game.player.shown_position())
		var who: Node3D = rack.lead() if rack != null else one
		if who.telegraph() != null:
			warned_s = clock
			waited = who.get_meta("arrival_state") == "entering"
	t.check("%s warns" % label, warned_s < INF, "after %.2f s" % warned_s)
	t.check("%s warns only once it is let in" % label, warned_s < INF and not waited, "after %.2f s" % warned_s)
	var read := census.reading()
	t.eq("%s: the census counts its warning" % label, read.warnings, 1)
	t.eq("%s: the census finds nothing unheard" % label, [read.unheard, read.early_warnings], [0, 0])
	game.free()


func _reused() -> void:
	var census := Census.new()
	var body := Node3D.new()
	root.add_child(body)
	census.spawned(body, "chaser")
	census.spawned(body, "chaser")
	t.eq("the census keeps both machines of one body", census.reading().crews, 2)
	body.free()
