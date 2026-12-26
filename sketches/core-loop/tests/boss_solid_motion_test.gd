extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
# PLANT --plant-old-drum -> [waking built solid parts]

const T := preload("res://tests/support/t.gd")
const Probe := preload("res://tests/support/solid_probe.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Posture := preload("res://src/combat/boss_posture.gd")

var t := T.new("boss_solid_motion_test")
var pending: Array[PhysicsBody3D] = []
var probes: Array[Probe] = []
var woken: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(713)
	var game := Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.rng.seed = 713
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	Harness.boot(game)
	game.run.set_max_hp(99999.0)
	await physics_frame
	game.process_mode = Node.PROCESS_MODE_DISABLED
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for row in Worlds.ROWS:
			var boss = Harness.module(game, row.id)
			if t.check("load " + row.boss, boss != null and boss.get_script().resource_path == Worlds.boss_of(row.id).script):
				# Combat.Ground reads these two bindings for arena heights.
				game.ctx.boss = boss
				game.flow.in_arena = true
				await _fight(boss, row.boss, hz)
				game.flow.in_arena = false
				game.ctx.boss = game.boss
	Engine.physics_ticks_per_second = original
	t.check("found boss modules", not Worlds.ROWS.is_empty())
	game.free()
	quit(t.verdict())


func _added(node: Node) -> void:
	if node is PhysicsBody3D:
		node.process_mode = Node.PROCESS_MODE_ALWAYS
		woken.append(node)
	if node is AnimatableBody3D or node is CharacterBody3D:
		pending.append(node)


func _collect(id: String) -> void:
	for i in range(pending.size() - 1, -1, -1):
		var part = pending[i]
		if not is_instance_valid(part):
			pending.remove_at(i)
		elif (part.collision_layer & 5) != 0 and not part.get_shape_owners().is_empty():
			var name := String(part.kind) if part is CharacterBody3D else String(part.name)
			# Keep one ball seated through floor drops and landings, even
			# when the passing ball happens to be between contacts.
			for only in _targets(part):
				for seated in [true, false]:
					var probe := Probe.new()
					probe.only = only
					probe.setup(part, id + "/" + name + ("" if only == null or String(only.name).begins_with("@") else "/" + String(only.name)))
					probe.seated = seated
					root.add_child(probe)
					probes.append(probe)
			pending.remove_at(i)
			if part is CharacterBody3D:
				part.live = Callable()


# A machine of stacked shapes, like the Mind's tower on its drum, is narrower at one height than at
# another, so each shape gets its own ball.
func _targets(part: PhysicsBody3D) -> Array:
	var shapes := part.get_children().filter(func(child: Node) -> bool: return child is CollisionShape3D and child.shape != null and not child.disabled)
	return shapes if part is CharacterBody3D and shapes.size() > 1 else [null]


func _fight(boss, id: String, hz: int) -> void:
	node_added.connect(_added)
	boss.enter_arena(Vector3.ZERO)
	# The scene boss advances through flow. Run its normal tick directly
	# here while the rest of the game stays parked.
	var direct: bool = boss.has_method("advance")
	if not direct:
		boss.process_mode = Node.PROCESS_MODE_ALWAYS
	var tick := 0
	for phase in range(1, Posture.CHUNKS + 1):
		if phase > 1:
			if direct:
				boss.jump_to_phase(phase)
			else:
				boss.warden.posture_model().chunks = Posture.CHUNKS - phase + 1
		for frame in hz * 6:
			if direct:
				boss.advance(1.0 / hz)
			_collect(id)
			for probe in probes:
				probe.sample(tick, hz)
			await physics_frame
			tick += 1
	# The Waking's drum left the hall's floors: nothing solid moves there any more, so there is nothing to roll against.
	var none_moves := id == "waking" and not T.plant_active("--plant-old-drum")
	t.check(id + (" moves nothing solid" if none_moves else " built solid parts"), probes.is_empty() == none_moves, "%d probes" % probes.size())
	var measured := {}
	for probe in probes:
		if measured.has(probe.label):
			measured[probe.label].combine(probe)
		else:
			measured[probe.label] = probe
	for probe in measured.values():
		probe.report(t, hz)
	for probe in probes:
		probe.free()
	probes.clear()
	node_added.disconnect(_added)
	pending.clear()
	# Nothing of the machine takes another step once its hall is gone.
	for node in woken:
		if is_instance_valid(node):
			node.process_mode = Node.PROCESS_MODE_INHERIT
	woken.clear()
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.exit_arena()
	await physics_frame
