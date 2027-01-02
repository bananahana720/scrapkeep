extends SceneTree

# A shader the driver first meets in the middle of a fight holds the picture, up to a second on a computer that has
# never run the game. So everything a fight can put into the picture has to stand in the warm-up of its park first
# (bake_warm.gd). The driver compiles once for each pair of a material's code and a mesh's vertex layout: a warm-up
# that shows the right material on the wrong mesh does not help, which is how an elite's crest was missed.
#
# Each case puts the real thing into the Flume and asks for its pairs among those the park's warm-up showed.
# Evidence limit: the headless renderer compiles nothing. tools/gpu_baseline.gd with "spy" counts on a real card.
#   -- --plant-no-elites   leaves the elites out of the warm-up: their cases go red
#   -- --plant-no-loose    leaves out what lies loose: marks, wrecks, rubble and light on the ground go red
#   -- --plant-no-coats    leaves out the coat of what is opened between the lens and the ball
#   -- --plant-no-boss     leaves out what the boss of this world brings later: pulse, burners and poured metal go red
# PLANT --plant-late-number -> [nothing got its number only in the fight, with a foreman and its crew] (a paint of the warm-up gets it later)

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
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const PitHoistLook := preload("res://src/combat/pit_hoist_look.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const FurnacePressure := preload("res://src/boss/furnace_pressure.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")
const BrindleRider := preload("res://src/presentation/brindle_rider.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const RivalScrap := preload("res://src/combat/rival_scrap.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")

const STAGE := 2
const WAIT_FRAMES := 3600
const NUMBERED := "stencil_reference=%d" % BodyPixels.NUMBER

var game
var t := T.new("fight_draws_test")
var warmed := {}
var _shown := {}
var _without_number := {}
var _stood_before := {}


class Warmer extends BakeWarm:
	func show_all(skip: Array) -> Dictionary:
		var kinds := {}
		for step: Dictionary in _extra_queue:
			if step.kind in skip or step.get("id", "") in skip or step.kind not in ["elite", "combat_group"]:
				continue
			var holder := _step_extra(step)
			if holder != null:
				kinds.merge(DrawKinds.of_tree(holder))
				holder.free()
		return kinds


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Headless seats no moving rig by itself, and only a rig stays standing.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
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
	warmer.queue_row_extras(game.flow.stage_def(), game.run.world, "brindle")
	var plants := OS.get_cmdline_user_args()
	warmed = warmer.show_all((["elite"] if "--plant-no-elites" in plants else []) + (["fx_loose"] if "--plant-no-loose" in plants else []) + (["brindle_status"] if "--plant-no-boss" in plants else []))
	t.check("the warm-up shows its views", warmed.size() > 50, str(warmed.size()))

	_learn(warmed)
	# What the park itself is built of is drawn while it loads.
	_stood_before = DrawKinds.of_tree(root)
	_elites()
	await _foreman()
	var late: MeshInstance3D
	if "--plant-late-number" in plants:
		late = MeshInstance3D.new()
		late.mesh = BoxMesh.new()
		late.material_override = StandardMaterial3D.new()
		root.add_child(late)
		_learn(DrawKinds.of_tree(late))
		BodyPixels.mark(late.material_override)
	_numbered("with a foreman and its crew")
	_shell()
	_load()
	_wreck()
	await _torn()
	_signs()
	_scrap()
	await _dressing()
	await _marks()
	await _rubble()
	await _wrecks()
	_far_machines()
	_ore_warning()
	_boss()
	await _later()
	await _opened("--plant-no-coats" in plants)
	await _lost()
	warmer.free()
	game.free()
	quit(t.verdict())


func _covered(what: String, node: Node, among := warmed) -> void:
	var kinds := DrawKinds.of_tree(node)
	var missing := kinds.keys().filter(func(kind: String) -> bool: return not among.has(kind))
	t.check(what + " is in the warm-up", not kinds.is_empty() and missing.is_empty(), "%d of %d missing: %s" % [missing.size(), kinds.size(), missing])


# What the warm-up has shown, and how it would read without the number.
func _learn(shown: Dictionary) -> void:
	for kind: String in shown:
		_shown[kind] = true
		_without_number[_plain(kind)] = true


# A paint gets the number that keeps a danger mark off it (body_pixels.gd) when a body puts it on. Shown before that, it
# is another paint to the driver. So whatever stands in the fight with the number and was only shown without it is named
# here, also when no case above asks for it.
func _numbered(when: String) -> void:
	var late := {}
	var seen := DrawKinds.of_tree(root)
	for kind: String in seen:
		if NUMBERED in kind and not _shown.has(kind) and not _stood_before.has(kind) and _without_number.has(_plain(kind)):
			var view: Node = seen[kind]
			late[String(view.get_path())] = kind
	var any := seen.keys().any(func(kind: String) -> bool: return NUMBERED in kind)
	var _ok := t.check("nothing got its number only in the fight, %s" % when, any and late.is_empty(), "%s%s" % [late, "" if any else ", no paint has a number"])


static func _plain(kind: String) -> String:
	return " ".join(Array(kind.split(" ")).filter(func(word: String) -> bool: return not word.begins_with("stencil_")))


# What the boss of this world brings out only in the middle of the fight.
func _boss() -> void:
	var stand := Node3D.new()
	root.add_child(stand)
	var wave := FurnacePressure.Wave.new()
	stand.add_child(wave)
	wave.mount_pulse()
	_covered("the pulse of a venting furnace", stand)
	stand.free()
	var sled := Node3D.new()
	root.add_child(sled)
	BrindleRider.mount_boosters(sled)
	_covered("the burners of the last phase", sled)
	sled.free()
	# The live pour is cast on the bank of the bowl; its paint and the shape of its cast are the same.
	var pour := MeshInstance3D.new()
	pour.mesh = BankFlood.cast(PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK]))
	pour.material_override = ShaderMaterial.new()
	pour.material_override.shader = BankFlood.Pour
	root.add_child(pour)
	_covered("the poured metal", pour)
	pour.free()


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


# A rogue crane loses a piece at a good ram.
func _torn() -> void:
	@warning_ignore("unsafe_method_access")
	var at: Vector3 = game.player.ball_position()
	@warning_ignore("unsafe_method_access")
	var crane: Variant = game.combat.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(at.x - 40.0, at.z, 2.0))
	await physics_frame
	@warning_ignore("unsafe_method_access")
	crane.tear_off(Vector3(4.0, 6.0, 0.0))
	var pieces := root.find_children("*", "MeshInstance3D", true, false).filter(func(view: Node) -> bool: return view is RivalScrap)
	if t.check("a rammed crane loses a piece", not pieces.is_empty()):
		for piece: Variant in pieces:
			_covered("a piece torn off a crane", piece)
	_numbered("with a rammed crane")
	@warning_ignore("unsafe_method_access")
	crane.free()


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
	_numbered("with scrap on the ball in a crowd")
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


# The marks on the floor lie on meshes that are built anew for each picture.
func _marks() -> void:
	var at: Vector3 = game.player.ball_position()
	game.player.indicator.set_shape("test", {"kind": "ring", "centre": at, "radius": 2.0})
	await process_frame
	await process_frame
	_covered("a mark of the ball's own", game.player.indicator)
	game.player.indicator.clear("test")
	var arrow: Node3D = game.combat.find_child("WayOutPaint", true, false)
	arrow.set_process(false)
	arrow.paint({"dir": Vector3.FORWARD, "metres": 4.0}, at)
	_covered("the arrow out of a blow", arrow)
	arrow.set_process(true)
	for window: Node3D in GroundLight.warm_views():
		_covered("light on the ground", window)
		window.free()


func _rubble() -> void:
	var fall := RubbleFall.new()
	game.add_child(fall)
	var at: Vector3 = game.player.ball_position() + Vector3(40.0, 0.0, 0.0)
	fall.configure("test", at, 3.0, 0.1, game.ctx.terrain, game.player, Callable())
	var burst: Node3D
	for frame in WAIT_FRAMES:
		await physics_frame
		burst = fall.find_child("RubbleImpactBurst", true, false) if is_instance_valid(fall) else null
		if burst != null or not is_instance_valid(fall):
			break
	if t.check("the rubble bursts where it lands", burst != null):
		_covered("the burst of falling rubble", burst)
	if is_instance_valid(fall):
		fall.queue_free()


# Some machines are not taken apart: they stay standing in the paint of a wreck.
func _wrecks() -> void:
	var at: Vector3 = game.player.ball_position()
	for kind: String in ["boom_tender", "plated_brute"]:
		var shown := _stood(kind)
		OffShift.clear(self)
		var body = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(at.x + 30.0, at.z + 12.0, 2.0))
		for frame in ceili(0.2 * Engine.physics_ticks_per_second):
			await physics_frame
		body.take_damage(1.0e6)
		for frame in Engine.physics_ticks_per_second:
			if not OffShift.standing(self).is_empty():
				break
			await physics_frame
		await process_frame
		var left := OffShift.standing(self)
		if t.check("a beaten %s stays" % kind, left.size() == 1, str(left)):
			_covered("a %s that stays" % kind, left[0], shown)
	OffShift.clear(self)


func _far_machines() -> void:
	var pool = game.combat.horde_pool
	var holder := BakeWarm.spawn_view(BakeWarm.kit_of("chaser"), root, game.player, game.ctx.spawner.get("ground"), "chaser")
	pool.cache_dressing("chaser", holder.get_child(0).crowd_model_root())
	var far: Node3D = pool.warm_proxy("chaser")
	var live = pool.attach_proxy("chaser", game.combat.spawn_enemy("chaser", game.player.ball_position() + Vector3(30.0, 2.0, 0.0)))
	if t.check("the crowd draws distant chasers", live != null and far != null):
		_covered("a distant chaser", live, DrawKinds.of_tree(far))
		far.free()
	holder.free()


func _ore_warning() -> void:
	var cue := PitHoistLook.view(PitHoistLook.ore_warning(), null)
	var shown := {}
	for view: Node3D in PitHoistLook.warm_views():
		shown.merge(DrawKinds.of_tree(view))
		view.free()
	_covered("the sign under falling ore", cue, shown)
	cue.free()


# What some machines put into the park only in the fight.
func _later() -> void:
	var at: Vector3 = game.player.ball_position()
	var net = game.combat.spawn_enemy("gap_net", game.ctx.terrain.drop_point(at.x + 14.0, at.z + 12.0, 2.0))
	for frame in Engine.physics_ticks_per_second:
		if not net.nets.is_empty():
			break
		await physics_frame
	if t.check("a net is hung", not net.nets.is_empty()):
		_covered("the net", net.nets[0].mesh, _stood("gap_net"))
	var burrower = game.combat.spawn_enemy("burrower", game.ctx.terrain.drop_point(at.x - 14.0, at.z + 12.0, 2.0))
	await physics_frame
	burrower.take_damage(1.0e6)
	var clods: Node3D
	for frame in 2 * Engine.physics_ticks_per_second:
		clods = root.find_child("BurrowClods*", true, false)
		if clods != null:
			break
		await physics_frame
	if t.check("a beaten burrower leaves clods", clods != null):
		_covered("the clods of a burrower", clods, _stood("burrower"))
	var brute = game.combat.spawn_enemy("plated_brute", game.ctx.terrain.drop_point(at.x - 14.0, at.z - 12.0, 2.0))
	await physics_frame
	brute.on_struck("ram", "", {"full": true})
	var plate: Node3D = root.find_child("FlungBrutePlate*", true, false)
	if t.check("a struck brute loses its plate", plate != null):
		_covered("the plate of a brute", plate, _stood("plated_brute"))
	var treads: Array = get_nodes_in_group("enemy_tread_batches")
	if t.check("the machines in this fight press a shadow into the ground", not treads.is_empty()):
		_covered("the shadow under a machine's wheels", treads[0])


# A machine between the lens and the ball is opened: it wears a coat that is laid on past the scene, so its views do not
# tell of it.
func _opened(plant: bool) -> void:
	var at: Vector3 = game.player.ball_position()
	game.combat.set_process(false)
	var charged: Node3D
	for kind: String in ["boom_tender", "plated_brute", "splitter", "burrower"]:
		HordeCover.reset_for_tests()
		# The game dresses a machine in ink one picture after it stands, and only then lights it.
		var stood := BakeWarm.spawn_view(BakeWarm.kit_of(kind), root, game.player, game.ctx.spawner.get("ground"), kind)
		await process_frame
		BakeWarm.glow_warm(stood)
		_learn(DrawKinds.of_tree(stood))
		stood.free()
		if plant:
			HordeCover.reset_for_tests()
		var machine = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(at.x + 18.0, at.z - 12.0, 2.0))
		await physics_frame
		var shut: Array = machine.hull_parts().filter(func(part: GeometryInstance3D) -> bool: return not HordeCover.is_ready(part))
		t.check("the warm-up opens a %s once" % kind, not machine.hull_parts().is_empty() and shut.is_empty(), "%d of %d: %s" % [shut.size(), machine.hull_parts().size(), shut])
		charged = machine
	HordeCover.reset_for_tests()
	var holder := Node3D.new()
	root.add_child(holder)
	for view: Node3D in Enemy.warm_status_views():
		holder.add_child(view)
	if not plant:
		HordeCover.ready_coats(holder)
	holder.free()
	charged.set_diegetic_status("arc", true)
	for frame in 10:
		await physics_frame
	var rig: Node3D = charged.status_rig()
	if t.check("a charged machine carries its sparks", rig != null):
		for part: GeometryInstance3D in rig.find_children("*", "GeometryInstance3D", true, false):
			t.check("the warm-up opens %s once" % part.name, HordeCover.is_ready(part))
	_numbered("with one of each machine and what it throws")
	# What the warm-up does not know, such as a Warden, gets its coat while it is still far from the lens.
	HordeCover.reset_for_tests()
	var warden = game.ctx.spawner.spawn_enemy("warden", game.ctx.terrain.beacon_point(STAGE))
	await process_frame
	if t.check("the park has its Warden", is_instance_valid(warden) and not warden.hull_parts().is_empty()):
		var before: int = warden.hull_parts().filter(HordeCover.is_ready).size()
		game.combat.set_process(not plant)
		for frame in 4 * Engine.physics_ticks_per_second:
			await process_frame
		var parts: Array = warden.hull_parts().filter(func(part: GeometryInstance3D) -> bool: return part.is_inside_tree())
		var open: int = parts.filter(HordeCover.is_ready).size()
		t.check("a Warden's coat is ready before it comes to the lens", before < parts.size() and open == parts.size(), "%d, then %d of %d" % [before, open, parts.size()])


# What the warm-up shows of one kind of machine.
func _stood(kind: String) -> Dictionary:
	var holder := BakeWarm.spawn_view(BakeWarm.kit_of(kind), root, game.player, game.ctx.spawner.get("ground"), kind)
	BakeWarm.glow_warm(holder)
	var shown := DrawKinds.of_tree(holder)
	holder.free()
	shown.merge(warmed)
	return shown


# The first loss of a fight: the ball breaks in a paint of its own.
func _lost() -> void:
	var fall = game.presentation.ball_break
	fall.burst(Vector3.INF)
	await process_frame
	if t.check("the ball breaks", not fall.plates().is_empty()):
		_covered("the plates of a broken ball", fall)
	fall.mend()
