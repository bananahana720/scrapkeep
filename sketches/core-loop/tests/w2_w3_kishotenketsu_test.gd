extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const World := preload("res://src/world/world.gd")
const Activities := preload("res://src/world/activities.gd")
const Rogue := preload("res://src/combat/rogue.gd")

var _t := T.new("w2_w3_kishotenketsu_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await physics_frame

	_check_world_miniboss_selection()
	_check_rogue_skip_wall_carve_and_facts()
	_check_rogue_tender_verb_brace_perch_drop_and_facts()
	_check_tick_rate_determinism()

	_game.free()
	quit(_t.verdict())


func _check_world_miniboss_selection() -> void:
	_t.eq("world 1 keeps Drop Hammer miniboss", World.miniboss_kind_for_world(1), "miniboss")
	_t.eq("world 2 selects rogue_skip", World.miniboss_kind_for_world(2), "rogue_skip")
	_t.eq("world 3 selects rogue_tender", World.miniboss_kind_for_world(3), "rogue_tender")
	_t.eq("relay miniboss matches world 2 rogue_skip", Activities.miniboss_kind_for_world(2), "rogue_skip")
	_t.eq("relay miniboss matches world 3 rogue_tender", Activities.miniboss_kind_for_world(3), "rogue_tender")

	# Live spawn through World.spawn_miniboss_at on W2 and W3 (no generic W1 miniboss!).
	_game.ctx.calm = false
	_game.world.director.world = 2
	_game.world.spawn_miniboss_at(Vector2(10.0, 10.0))
	var w2_nodes := get_nodes_in_group("enemy").filter(func(n): return n.get("kind") == "rogue_skip")
	_t.check("World spawns rogue_skip in W2", w2_nodes.size() >= 1)
	for n in w2_nodes:
		n.free()

	_game.world.director.world = 3
	_game.world.spawn_miniboss_at(Vector2(14.0, 14.0))
	var w3_nodes := get_nodes_in_group("enemy").filter(func(n): return n.get("kind") == "rogue_tender")
	_t.check("World spawns rogue_tender in W3", w3_nodes.size() >= 1)
	for n in w3_nodes:
		n.free()
	_game.ctx.calm = true


func _check_rogue_skip_wall_carve_and_facts() -> void:
	var skip = _game.ctx.spawner.spawn_enemy("rogue_skip", Vector3(0.0, 20.0, 0.0))
	skip.set_physics_process(false)
	skip.live = func(): return true
	var phases: Array[String] = []
	var synergies: Array = []
	skip.attack_phase.connect(func(f: Dictionary):
		phases.append(String(f.get("phase", "")))
		if f.has("biome_synergy"):
			synergies.append([f.get("phase"), f.get("biome_synergy")]))
	var emitted := []
	skip.biome_synergy.connect(func(rk: String, verb: String, _at: Vector3): emitted.append([rk, verb]))

	# Force "dump" (index 1 in attacks ["haul", "dump"]) to verify wall-carve/collapse + canonical phases.
	skip.begin_attack_seq(Vector3(0.0, 0.0, -10.0), 1)
	_t.check("rogue_skip dump enters windup and sets wall_carve_active",
		skip.attack == "dump" and skip.wall_carve_active and "windup" in phases)
	var step := 1.0 / 90.0
	var guard := 0
	while skip.state != Rogue.State.WEAK and guard < 1000:
		skip.step_sim(step)
		guard += 1
	_t.check("rogue_skip dump executes wall-carve/collapse and canonical windup->strike->recover",
		skip.carve_collapse_count == 1
		and emitted == [["rogue_skip", "wall_carve_collapse"]]
		and "windup" in phases and "strike" in phases and "recover" in phases
		and synergies.any(func(s): return s[1] == "wall_carve_collapse"),
		"phases=%s count=%d emitted=%s" % [phases, skip.carve_collapse_count, emitted])

	# Verify interrupted attack emits canonical cancelled phase.
	phases.clear()
	skip.begin_attack_seq(Vector3(0.0, 0.0, -10.0), 0)
	skip.enter_phase(2)
	_t.check("rogue_skip phase transition mid-windup emits canonical cancelled", "cancelled" in phases, str(phases))
	skip.finish_attack_cleanup()
	skip.free()


func _check_rogue_tender_verb_brace_perch_drop_and_facts() -> void:
	var tender = _game.ctx.spawner.spawn_enemy("rogue_tender", Vector3(0.0, 20.0, 0.0))
	tender.set_physics_process(false)
	tender.live = func(): return true
	var phases: Array[String] = []
	var syms: Array = []
	var emitted := []
	tender.attack_phase.connect(func(f: Dictionary):
		phases.append(String(f.get("phase", "")))
		if f.has("biome_synergy"):
			syms.append([f.get("phase"), f.get("biome_synergy")]))
	tender.biome_synergy.connect(func(rk: String, verb: String, _at: Vector3): emitted.append([rk, verb]))

	# Attack 0: harpoon -> verb_brace stance.
	tender.begin_attack_seq(Vector3(0.0, 0.0, -10.0), 0)
	_t.check("rogue_tender harpoon activates verb_brace", tender.attack == "harpoon" and tender.verb_braced and bool(tender.get_meta("verb_braced", false)))
	var pos_before: Vector3 = tender.global_position
	tender.knock(Vector3.RIGHT, 20.0)
	_t.check("verb_brace resists shove during harpoon windup", tender.global_position.distance_to(pos_before) < 0.01)

	# Finish harpoon -> whip -> perch_drop.
	var step := 1.0 / 90.0
	var guard := 0
	while tender.state != Rogue.State.WEAK and guard < 1000:
		tender.step_sim(step)
		guard += 1
	phases.clear()
	tender.begin_attack_seq(Vector3(0.0, 0.0, -10.0), 1)
	_t.check("rogue_tender whip activates perch_drop_active", tender.attack == "whip" and tender.perch_drop_active)
	guard = 0
	while tender.state != Rogue.State.WEAK and guard < 1000:
		tender.step_sim(step)
		guard += 1
	_t.check("rogue_tender whip executes perch-drop, clears brace, emits canonical attack_phase",
		tender.perch_drop_count == 1 and not tender.verb_braced
		and emitted == [["rogue_tender", "verb_brace_perch_drop"]]
		and "windup" in phases and "strike" in phases and "recover" in phases
		and syms.any(func(s): return s[1] == "perch_drop"),
		"phases=%s count=%d emitted=%s" % [phases, tender.perch_drop_count, emitted])
	tender.finish_attack_cleanup()
	tender.free()


func _check_tick_rate_determinism() -> void:
	var counts := []
	for hz in [60, 90, 120]:
		var skip = _game.ctx.spawner.spawn_enemy("rogue_skip", Vector3(0.0, 20.0, 0.0))
		skip.set_physics_process(false)
		skip.live = func(): return true
		skip.begin_attack_seq(Vector3(0.0, 0.0, -10.0), 1)
		var dt := 1.0 / float(hz)
		var guard := 0
		while skip.state != Rogue.State.WEAK and guard < hz * 10:
			skip.step_sim(dt)
			guard += 1
		counts.append(skip.carve_collapse_count)
		skip.finish_attack_cleanup()
		skip.free()
	_t.eq("rogue_skip wall-carve triggers consistently at 60/90/120 Hz", counts, [1, 1, 1])
