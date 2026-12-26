extends SceneTree

# A shader the driver first meets in the middle of a fight holds the picture, up to a second on a computer that has
# never run the game. So everything a fight can put into the picture has to stand in the warm-up of its park first
# (bake_warm.gd). The driver compiles once for each pair of a material's code and a mesh's vertex layout: a warm-up
# that shows the right material on the wrong mesh does not help, which is how an elite's crest was missed.
#
# Each case puts the real thing into the Flume and asks for its pairs among those the park's warm-up showed.
# Evidence limit: the headless renderer compiles nothing. tools/gpu_baseline.gd with "spy" counts on a real card.
#   -- --plant-no-elites   leaves the elites out of the warm-up: their cases go red

const T := preload("res://tests/support/t.gd")
const DrawKinds := preload("res://tools/draw_kinds.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const ArrivalGates := preload("res://src/world/arrival_gates.gd")
const Director := preload("res://src/world/director.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Accretion := preload("res://src/build/accretion.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const STAGE := 2
const WAIT_FRAMES := 3600

var game
var t := T.new("fight_draws_test")
var warmed := {}


class Warmer extends BakeWarm:
	func show_all(skip: Array) -> Dictionary:
		var kinds := {}
		for step: Dictionary in _extra_queue:
			if step.kind in skip or step.kind not in ["elite", "combat_group"]:
				continue
			var holder := _step_extra(step)
			if holder != null:
				kinds.merge(DrawKinds.of_tree(holder))
				holder.free()
		return kinds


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
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for frame in WAIT_FRAMES:
		if game.ctx.terrain.is_ready(STAGE) and game.ctx.terrain.rows_ready(STAGE):
			break
		await physics_frame
	t.eq("the fight is in the Flume", game.flow.stage_def().map, "park_flume")

	var warmer := Warmer.new()
	warmer.ctx = game.ctx
	root.add_child(warmer)
	warmer.set_process(false)
	warmer.queue_row_extras(game.flow.stage_def(), game.run.world)
	warmed = warmer.show_all(["elite"] if "--plant-no-elites" in OS.get_cmdline_user_args() else [])
	t.check("the warm-up shows its views", warmed.size() > 50, str(warmed.size()))

	_elites()
	await _foreman()
	_shell()
	_load()
	_wreck()
	_signs()
	_scrap()
	await _dressing()
	warmer.free()
	game.free()
	quit(t.verdict())


func _covered(what: String, node: Node, among := warmed) -> void:
	var kinds := DrawKinds.of_tree(node)
	var missing := kinds.keys().filter(func(kind: String) -> bool: return not among.has(kind))
	t.check(what + " is in the warm-up", not kinds.is_empty() and missing.is_empty(), "%d of %d missing: %s" % [missing.size(), kinds.size(), missing])


func _elites() -> void:
	for affix: String in EliteAffixes.biome_ids(game.run.world):
		var gates := ArrivalGates.new()
		root.add_child(gates)
		gates.present([{"at": Vector2.ZERO, "kind": Director.KIND_NAMES.find("chaser"), "left": 0.5, "affix": affix}], game.ctx.terrain, Vector3.ONE)
		var crests := gates.get_child(0)
		t.check("a %s elite announces itself" % affix, crests.visible and crests.multimesh.visible_instance_count == 1)
		_covered("the crest of an arriving %s elite" % affix, crests)
		gates.free()
		var body := Node3D.new()
		root.add_child(body)
		_covered("what a %s elite wears" % affix, EliteAffixes.attach_affix_rig(body, affix))
		body.free()


func _foreman() -> void:
	var at: Vector3 = game.player.ball_position()
	var ground: Callable = game.ctx.terrain.drop_point
	game.combat.spawn_enemy("chaser", ground.call(at.x + 30.0, at.z + 6.0, 2.0))
	var boss = game.combat.spawn_enemy("foreman", ground.call(at.x + 36.0, at.z + 3.0, 2.0))
	for frame in 90:
		if boss.mend_bead_count() > 0:
			break
		await physics_frame
	t.check("the foreman holds a crew", boss.mend_bead_count() > 0)
	for part: Node in boss.get_children():
		if part.name in ["ForemanTethers", "ForemanMendBead0"]:
			_covered("%s" % part.name, part)


func _shell() -> void:
	var from: Vector3 = game.player.ball_position() + Vector3(20.0, 4.0, 0.0)
	var shell := Projectile.new()
	game.add_child(shell)
	shell.setup(game.player, game.ctx.terrain, game, func() -> bool: return true, from, from + Vector3(8.0, -4.0, 0.0), 2.0)
	_covered("a lobber's shell", shell)
	t.check("the shell can be knocked back", shell.bat())
	_covered("a shell on its way back", shell)
	# The warm-up shows its views at a thousandth of their size: a sign that ignores its size would fill the picture.
	for view in Projectile.warm_views():
		var paint := view.material_override as BaseMaterial3D
		t.check("a view of the shell in the warm-up stays tiny", paint == null or paint.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED or paint.billboard_keep_scale)
		view.free()
	shell.free()


# The load of a built thrower is its own mesh, and shows with its machine and not in the queue.
func _load() -> void:
	var holder := BakeWarm.spawn_view(BakeWarm.kit_of("lobber"), root, game.player, game.ctx.spawner.get("ground"), "lobber")
	BakeWarm.glow_warm(holder)
	var shown := DrawKinds.of_tree(holder)
	var at: Vector3 = game.player.ball_position()
	var lobber = game.combat.spawn_enemy("lobber", game.ctx.terrain.drop_point(at.x + 30.0, at.z, 2.0))
	var stones := Projectile.new()
	game.add_child(stones)
	stones.setup(game.player, game.ctx.terrain, game, func() -> bool: return true, at, at + Vector3(8.0, 0.0, 0.0), 2.0, lobber)
	# Each call makes a new one, and it belongs to whoever asked.
	var own_load: Node = lobber.machine.shot() if lobber.machine != null else null
	t.check("the lobber throws its own load", own_load != null)
	if own_load != null:
		own_load.free()
	stones.bat()
	shown.merge(warmed)
	_covered("a lobber's load on its way back", stones, shown)
	stones.free()
	holder.free()


# A cracked plate goes down with its sign lit, in the paint of a wreck.
func _wreck() -> void:
	var at: Vector3 = game.player.ball_position()
	var brute = game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(at.x - 30.0, at.z, 2.0))
	var sign_on_it := brute.find_child("FractureChevron", true, false) as MeshInstance3D
	EnemyModelKit.wear(sign_on_it)
	_covered("the sign on a wrecked plate", sign_on_it)


func _signs() -> void:
	var at: Vector3 = game.player.ball_position() + Vector3.UP * 3.0
	for shape: String in ["ring", "flash", "chevron", "star", "arc", "bolt"]:
		var slot: Dictionary = game.presentation.vfx.glyph("reward_offered", at, 1.0, 2.0, 1.0, Vector3.ZERO, shape)
		if t.check("a %s sign is shown" % shape, not slot.is_empty()):
			_covered("a %s sign" % shape, slot.node)


# Scrap that joins the ball while a crowd fights never had its line, so its mesh is another one than that of lined scrap.
func _scrap() -> void:
	root.set_meta("horde_active", true)
	var rider := Accretion.new()
	root.add_child(rider)
	rider.setup()
	rider.show_build(400.0, [], [])
	root.remove_meta("horde_active")
	t.check("scrap sticks to the ball", rider.chunk_count() > 0)
	var chunk: MeshInstance3D = rider.get_children().filter(func(node) -> bool: return node is MeshInstance3D)[0]
	t.check("it has no line round it", chunk.material_override.next_pass == null)
	_covered("scrap that comes off the ball in a crowd", chunk)
	# On the ball it is cut open toward the camera like everything else there.
	BallLooks.ride("cutaway", rider)
	_covered("scrap on the ball in a crowd", chunk)
	rider.free()


func _dressing() -> void:
	var dressing: Node3D = game.presentation.set_dressing
	for frame in WAIT_FRAMES:
		if dressing.is_built():
			break
		await physics_frame
	var names: Array = dressing.batches.map(func(view) -> String: return String(view.name))
	# A park with litter of its own lays no loose rock (set_dressing.gd, _queue_batches).
	var own_litter: bool = names.any(func(label: String) -> bool: return label.begins_with("Litter_"))
	var wanted := ["DustMotes", "SandStreaks"] if own_litter else ["BrokenRock", "DustMotes", "SandStreaks"]
	var late: Array = dressing.batches.filter(func(view) -> bool: return view.name in ["BrokenRock", "DustMotes", "SandStreaks"])
	t.check("the park has its dust and sand, and loose rock only without litter of its own", late.size() == wanted.size() and wanted.all(func(label: String) -> bool: return names.has(label)), str(late))
	for view in late:
		_covered("%s" % view.name, view)
