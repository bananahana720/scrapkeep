extends Node

const Combat := preload("res://src/combat/combat.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Roster := preload("res://src/combat/roster.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const DevCommands := preload("res://src/dev/dev_commands.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Panels := preload("res://src/build/panels.gd")
const Relics := preload("res://src/build/relics.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const FloodCycle := preload("res://src/world/flood_cycle.gd")
const BashToyDefs := preload("res://src/boss/bash_toy_defs.gd")
const GameContext := preload("res://src/core/context.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")

const RING_MIN := 9.0
const RING_STEP := 2.2
const LINE_GAP := 6.0
const AHEAD := 14.0
const BIG_CLEARANCE := 3.6
const MOB_CLEARANCE := 2.4
# How high over a skip of the Pit, or over a lid, the console lets the ball fall.
const SKIP_UP := 14.0
const BIG_KINDS := ["miniboss", "warden", "vault"]
const MAX_COUNT := 40
const TIME_MIN := 0.0
const TIME_MAX := 4.0
const TIME_FLOOR := 0.05
const STAGE_ALIASES := {"dam": 1, "flume": 2, "pit": 3, "sinkhole": 4, "islands": 5, "crown": 6}
const YARD_APPROACH_M := 50.0
const YARD_LOOK_BACK_M := 18.0
const YARD_STRIKE := 1000000.0
const STRESS_ITEMS := 25

var game
var god := false
var _time_scale := 1.0
var _frozen := false
var _stepping := false
var _phys_steps := 0
var _held_hook := Callable()
var _line: Array[Node3D] = []
var _spawned := 0
var _held_actions := {}
var yard_auto := false
var _stress_items: Array[String] = []


func setup(game_ref) -> void:
	game = game_ref
	name = "DevFight"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	release_all_actions()
	if _frozen and is_instance_valid(game):
		game.freeze_for_dev(false)
	_frozen = false
	_stepping = false
	Engine.time_scale = 1.0
	if god and is_instance_valid(game) and ctx() != null and ctx().run != null:
		set_god(false)


func ctx() -> Variant:
	return game.ctx if is_instance_valid(game) else null


func kinds(world := 0) -> Array[String]:
	var found: Array[String] = []
	for kind in Combat.KINDS + Rogue.ROWS.keys() + Fleet.SCRIPTS.keys() + Roster.ROWS.keys():
		if kind in found:
			continue
		if Roster.has(kind) and not Fleet.SCRIPTS.has(kind) and not kind in Combat.KINDS and not Rogue.ROWS.has(kind):
			if not Roster.row(kind).has("script") or not Roster.built(kind):
				continue
		if world == 0 or world_of(kind) in [0, world]:
			found.append(kind)
	return found


func world_of(kind: String) -> int:
	if Rogue.ROWS.has(kind):
		return int(Rogue.ROWS[kind].get("world", 0))
	return int(Roster.row(kind).get("world", 0))


func label(kind: String) -> String:
	if Rogue.ROWS.has(kind):
		return String(Rogue.ROWS[kind].name)
	var named := Roster.name_of(kind) if Roster.has(kind) else ""
	return named if named != "" else kind.replace("_", " ")


func spawn(kind: String, count := 1, affix := "", arrive := false) -> String:
	var c = ctx()
	if c == null or c.spawner == null or c.terrain == null:
		return "!no fight running yet: start a run first"
	if not game.flow.in_play():
		return "!spawn works during a run, not on the %s screen" % game.flow.state_name()
	if not (kind in Combat.KINDS or Rogue.ROWS.has(kind) or c.spawner.fleet.makes(kind)):
		var near := kinds().filter(func(k: String): return k.begins_with(kind))
		if near.size() != 1:
			return "!no enemy '%s'%s" % [kind, (" (did you mean %s?)" % ", ".join(near.slice(0, 5))) if not near.is_empty() else ""]
		kind = near[0]
	if affix != "" and not EliteAffixes.ROWS.has(affix) and affix != EliteAffixes.PLATED:
		var valid: Array = EliteAffixes.ROWS.keys()
		valid.append(EliteAffixes.PLATED)
		return "!no affix '%s' (%s)" % [affix, ", ".join(valid)]
	count = clampi(count, 1, MAX_COUNT)
	var ball: Vector3 = c.player.ball_position()
	var forward: Vector3 = -game.camera.yaw_basis().z
	if arrive:
		var queued: int = game.world.director.request_arrivals(kind, count, Vector2(ball.x, ball.z), Vector2(forward.x, forward.z), affix)
		if queued == 0:
			return "!the director cannot place %s here" % label(kind)
		return "queued %d of %d %s for arrival" % [queued, count, label(kind)]
	var centre := ball + Vector3(forward.x, 0.0, forward.z).normalized() * AHEAD
	var clearance := BIG_CLEARANCE if kind in BIG_KINDS else MOB_CLEARANCE
	for i in count:
		var at := centre
		if count > 1:
			var angle := TAU * float(i) / float(count)
			var radius := RING_MIN * 0.5 + RING_STEP * sqrt(float(count))
			at += Vector3(cos(angle), 0.0, sin(angle)) * radius
		var dropped: Vector3 = c.terrain.drop_point(at.x, at.z, clearance)
		var spawned: Node3D = c.spawner.spawn_enemy(kind, dropped, affix)
		if spawned != null and affix != "" and affix != EliteAffixes.PLATED and not spawned.has_meta("elite_affix"):
			EliteAffixes.apply_to_enemy(spawned, affix, int(EliteAffixes.row(affix).get("biome", 1)))
		_spawned += 1
	return "spawned %d %s%s ahead of the ball" % [count, label(kind), (" [%s]" % affix) if affix != "" else ""]


# One of each kind, side by side across the view, so many metres in front of the ball.
func line_up(metres: float, line: Array[String]) -> String:
	var c = ctx()
	if c == null or c.spawner == null or c.terrain == null or not game.flow.in_play():
		return "!no fight running yet: start a run first"
	var ball: Vector3 = c.player.ball_position()
	var view: Basis = game.camera.yaw_basis()
	# The last line leaves without a trace: no wreck and no scrap in the next picture.
	for old in _line:
		if is_instance_valid(old):
			old.queue_free()
	_line.clear()
	for i in line.size():
		if not line[i] in kinds():
			return "!no enemy '%s'" % line[i]
		var at := ball - view.z * metres + view.x * LINE_GAP * (i - (line.size() - 1) * 0.5)
		_line.append(c.spawner.spawn_enemy(line[i], c.terrain.drop_point(at.x, at.z, MOB_CLEARANCE), ""))
	_spawned += line.size()
	return "%d in a line, %.0f m ahead" % [line.size(), metres]


func answer_line(pose_name: String, left: bool) -> String:
	var done := 0
	for unit in _line:
		if is_instance_valid(unit) and unit.machine != null and unit.machine.answer(pose_name, left):
			done += 1
	return "%d of %d answer with %s" % [done, _line.size(), pose_name if pose_name != "" else "nothing"]


# Killed enemies wait in a pool with the body they were made with, so the field and the pool start empty.
func set_machines(on: bool) -> String:
	MachineBody.enabled = on
	var c = ctx()
	if c != null and c.spawner != null:
		for enemy in living():
			enemy.queue_free()
		c.spawner.horde_pool.clear()
		c.spawner.horde_pool.setup(c.root)
	return "the field is empty; enemies made from now on wear %s" % ("the built machines" if on else "the old look")


func living() -> Array:
	return game.get_tree().get_nodes_in_group("enemy").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion())


func clear(hard := false) -> String:
	var killed := 0
	var held := 0
	for enemy in living():
		if enemy.has_method("take_damage") and "hp" in enemy:
			enemy.take_damage(float(enemy.hp) + 1.0)
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and "hp" in enemy and float(enemy.hp) > 0.0:
			if hard:
				enemy.queue_free()
				killed += 1
			else:
				held += 1
		else:
			killed += 1
	if held > 0:
		return "cleared %d; %d posture-gated (Warden, boss parts) still standing: 'clear hard' removes them without credit" % [killed, held]
	return "cleared %d enemies" % killed


func set_god(on: bool) -> String:
	var c = ctx()
	if c == null or c.run == null:
		return "!no run state yet"
	if on and not god:
		_held_hook = c.run.defend_hook
		c.run.defend_hook = func(_amount: float, _hp: float) -> float: return 0.0
	elif not on and god:
		c.run.defend_hook = _held_hook
		_held_hook = Callable()
	god = on
	if on:
		c.run.heal(c.run.max_hp)
	return "god mode %s" % ("on: hull refills and hits deal nothing" if on else "off")


func heal() -> String:
	var c = ctx()
	if c == null or c.run == null:
		return "!no run state yet"
	c.run.heal(c.run.max_hp)
	return "hull %d / %d" % [int(c.run.hp), int(c.run.max_hp)]


func scrap(amount: int) -> String:
	var c = ctx()
	if c == null or c.run == null or c.player == null:
		return "!no run state yet"
	c.run.add_scrap(amount, c.player.ball_position())
	return "scrap +%d (now %d)" % [amount, c.run.scrap]


func cogs(amount: int) -> String:
	var c = ctx()
	if c == null or c.run == null:
		return "!no run state yet"
	c.run.add_cogs(amount)
	return "cogs +%d" % amount


func set_calm(on: bool) -> String:
	var c = ctx()
	if c == null:
		return "!no context yet"
	c.calm = on
	if on and is_instance_valid(game) and game.flow != null:
		game.flow.force_warden = false
	return "calm %s" % ("on: no packs, no Warden, no flood or event push" if on else "off: the director runs again")


func set_time(scale: float) -> String:
	scale = clampf(scale, TIME_MIN, TIME_MAX)
	var freeze := scale < TIME_FLOOR
	if freeze != _frozen:
		_frozen = freeze
		game.freeze_for_dev(freeze)
	if _frozen:
		return "time frozen: photo mode (the dev camera and looks still move; 'time 1' resumes)"
	_time_scale = scale
	Engine.time_scale = _time_scale
	return "time x%.2f" % _time_scale


func step_physics(ticks: int) -> Dictionary:
	if not is_inside_tree() or not is_instance_valid(game):
		return {"ok": false, "text": "!game is not inside the scene tree", "data": {}}
	ticks = clampi(ticks, 1, 3600)
	if game.pause_wanted():
		return {"ok": false, "text": "!game is paused by menu or workshop; run 'pick 1' or 'unpause' first", "data": {"paused": true}}
	var was_frozen := _frozen
	_stepping = true
	if was_frozen:
		game.freeze_for_dev(false)
	var start_steps := _phys_steps
	var target := start_steps + ticks
	var guard := 0
	while is_inside_tree() and _phys_steps < target:
		if not is_instance_valid(game) or game.pause_wanted():
			break
		await get_tree().physics_frame
		guard += 1
		if guard > ticks + 60:
			break
	_stepping = false
	if was_frozen and is_instance_valid(game):
		game.freeze_for_dev(true)
	var ran := _phys_steps - start_steps
	var run_time := float(ctx().run.run_time) if ctx() != null and ctx().run != null else 0.0
	if ran < ticks and is_instance_valid(game) and game.pause_wanted():
		return {"ok": false, "text": "!game is paused by menu or workshop; run 'pick 1' or 'unpause' first",
			"data": {"ticks": ran, "requested": ticks, "paused": true, "run_time": run_time}}
	return {"ok": true, "text": "stepped %d ticks" % ran, "data": {"ticks": ran, "run_time": run_time}}


func _process(_delta: float) -> void:
	if _frozen and not _stepping and not get_tree().paused:
		game.freeze_for_dev(true)


func toggle_freeze() -> String:
	return set_time(1.0 if _frozen else 0.0)


func time_scale() -> float:
	return _time_scale


func frozen() -> bool:
	return _frozen


func boss(phase := 0) -> String:
	var c = ctx()
	if c == null or game.flow == null:
		return "!no flow yet"
	if not game.flow.in_play():
		return "!start a run first"
	if phase > 0:
		if c.boss == null or not c.boss.has_method("jump_to_phase") or not c.boss.active():
			return "!no boss is awake: 'boss' enters the arena first"
		c.boss.jump_to_phase(phase)
		return "boss phase %d%s" % [phase, " (4 ejects: the defeat path)" if phase >= 4 else ""]
	if c.stages.BOSS == "":
		return "!this stage table has no boss"
	game.flow.enter_boss(Vector3.ZERO)
	return "into the boss arena of this world"


func summary() -> String:
	var c = ctx()
	var alive := living().size()
	var hull := "%d/%d" % [int(c.run.hp), int(c.run.max_hp)] if c != null and c.run != null else "-"
	return "enemies %d  hull %s  god %s  calm %s  time x%.2f" % [alive, hull, "on" if god else "off",
		"on" if c != null and c.calm else "off", _time_scale]


func _physics_process(_delta: float) -> void:
	if not get_tree().paused:
		_phys_steps += 1
	if god and ctx() != null and ctx().run != null and ctx().run.alive():
		ctx().run.heal(ctx().run.max_hp)
	if not _frozen and not is_equal_approx(_time_scale, 1.0) and not is_equal_approx(Engine.time_scale, _time_scale):
		Engine.time_scale = _time_scale
	if yard_auto:
		_step_yard_auto()


func register_extra(commands) -> void:
	commands.add("stage", "<1..6|dam|flume|pit|sinkhole|islands|crown>", "jump directly to a stage by index or park alias", _cmd_stage)
	commands.add("retry", "", "retry the current stage or boss arena", _cmd_retry)
	commands.add("seed", "<n>", "set deterministic run seed override and RNG seed", _cmd_seed)
	commands.add("pilot", "<index|id>", "launch a run from the title screen with a pilot by 1-based index or id", _cmd_pilot)
	commands.add("warp", "<x> <z> | spawn | beacon | landmark | vault | warden | lid | ahead [m]", "move the ball safely to a point or landmark", _cmd_warp)
	commands.add("vel", "<vx> <vy> <vz>", "set the ball's velocity vector directly", _cmd_vel)
	commands.add("speed", "<m/s>", "launch the ball forward along camera heading at m/s", _cmd_speed)
	commands.add("give", "<part_id> [count]", "grant a build part and recompute the build", _cmd_give)
	commands.add("parts", "[list|clear]", "list held parts or clear all held parts", _cmd_parts)
	commands.add("stress", "[on|off] [count]", "hold 25 different items at once to test the screen; off takes those away again", _cmd_stress)
	commands.add("panel", "<panel_id> [count]", "grant a hull panel by id", _cmd_panel)
	commands.add("drop_scale", "<mult>", "scale panel drop rate (0..50)", _cmd_drop_scale)
	commands.add("relic", "<relic_id>", "grant a pilot relic and sync abilities", _cmd_relic)
	commands.add("tune", "[key [value] | reset | dump | interp [on|off]]", "read or override movement and gameplay tuning", _cmd_tune)
	commands.add("quality", "<high|low|target>", "apply a graphics quality preset", _cmd_quality)
	commands.add("damage", "<amount>", "deal damage to the player hull", _cmd_damage)
	commands.add("hull", "<amount>", "set the player hull, past armour and without a blow", _cmd_hull)
	commands.add("meter", "", "fill the meter of the pilot's big one", _cmd_meter)
	commands.add("hurt", "<amount>", "alias for damage", _cmd_damage)
	commands.add("warden", "[engage|stagger|chip|break|skip [n]]", "inspect or drive the stage Warden", _cmd_warden)
	commands.add("beacon", "[unseal]", "inspect or unseal the stage beacon", _cmd_beacon)
	commands.add("flood", "[on|off]", "inspect or toggle the stage flood cycle", _cmd_flood)
	commands.add("press", "<action> [strength]", "hold a player action down through the real input path (forward, jump, boost, harpoon...)", _cmd_press)
	commands.add("release", "[action|all]", "let go of a held player action, or every one", _cmd_release)
	commands.add("mouse", "<dx> <dy>", "move the mouse by a relative amount through the real input path", _cmd_mouse)
	commands.add("yard", "[state | go | win | look | ring | cash | sluice]", "drive the stage crew and its Overtime bell, pot and sluice", _cmd_yard)
	var registry: DevCommands = commands
	registry.add("pinball", "", "leave the run for the pinball bowl", _cmd_pinball)
	registry.add("bash_toy", "[list | spawn [id|w1..w4] | next | state <name|next> | hit [part] [kind] | reset | info]", "spawn or inspect any of the 4 world bash toy centerpieces", _cmd_bash_toy)


func held_actions() -> Array:
	return _held_actions.keys()


func release_all_actions() -> void:
	for action in _held_actions.keys():
		_send_action(action, false, 0.0)
	_held_actions.clear()


func _cmd_press(args: Array[String]) -> Variant:
	if args.is_empty():
		return "!press <action> [strength]"
	var action := _player_action(args[0])
	if action == "":
		return "!unknown action %s (try forward, back, left, right, jump, boost, fire, harpoon, winch, haul, interact)" % args[0]
	var strength := 1.0
	if args.size() >= 2:
		if not args[1].is_valid_float():
			return "!press strength must be a number from 0 to 1"
		strength = clampf(args[1].to_float(), 0.0, 1.0)
	_send_action(action, true, strength)
	_held_actions[action] = strength
	return {"ok": true, "text": "press %s %.2f" % [action, strength],
		"data": {"action": action, "strength": strength, "held": held_actions()}}


func _cmd_release(args: Array[String]) -> Variant:
	if args.is_empty() or args[0] == "all":
		var all := held_actions()
		release_all_actions()
		return {"ok": true, "text": "released %d" % all.size(), "data": {"released": all, "held": []}}
	var action := _player_action(args[0])
	if action == "":
		return "!unknown action %s" % args[0]
	_send_action(action, false, 0.0)
	_held_actions.erase(action)
	return {"ok": true, "text": "release %s" % action, "data": {"released": [action], "held": held_actions()}}


func _cmd_mouse(args: Array[String]) -> Variant:
	if args.size() < 2 or not args[0].is_valid_float() or not args[1].is_valid_float():
		return "!mouse <dx> <dy>"
	var rel := Vector2(args[0].to_float(), args[1].to_float())
	if not rel.is_finite():
		return "!mouse motion must be finite"
	var ev := InputEventMouseMotion.new()
	ev.relative = rel
	ev.screen_relative = rel
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	return {"ok": true, "text": "mouse %.1f %.1f" % [rel.x, rel.y], "data": {"relative": [rel.x, rel.y]}}


func _player_action(raw: String) -> String:
	var want := raw.strip_edges().to_lower()
	if want == "":
		return ""
	var named := want if want.begins_with("cl_") or want.begins_with("ui_") else "cl_" + want
	return named if InputMap.has_action(named) else ""


func _send_action(action: String, pressed: bool, strength: float) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = strength
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _cmd_stage(args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or game.flow == null:
		return "!no flow yet"
	if not game.flow.in_play():
		return "!start a run first"
	if args.is_empty():
		return "!stage <1..%d|dam|flume|pit|sinkhole|islands|crown>" % int(c.stages.COUNT)
	var raw := args[0].to_lower()
	var idx := raw.to_int() if raw.is_valid_int() else int(STAGE_ALIASES.get(raw, -1))
	if idx < 1 or idx > int(c.stages.COUNT):
		return "!unknown stage '%s' (1..%d or dam|flume|pit|sinkhole|islands|crown)" % [args[0], int(c.stages.COUNT)]
	game.flow.enter_stage(idx, Vector3.ZERO, false)
	var def: Dictionary = game.flow.stage_def()
	var map_name := String(def.get("map", ""))
	return {"ok": true, "text": "stage %d (%s)" % [idx, map_name],
		"data": {"stage": idx, "world": int(c.stages.world_of(idx)), "map": map_name}}


func _cmd_retry(_args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or game.flow == null or c.run == null:
		return "!no flow yet"
	if not c.run.has_snapshot() or game.flow.state_name() in ["title", "class_select", "summary", "victory", "lap"]:
		return "!cannot retry from %s" % game.flow.state_name()
	game.flow.retry_stage()
	return {"ok": true, "text": "retried (%s)" % game.flow.state_name(),
		"data": {"state": game.flow.state_name(), "stage": int(c.run.stage)}}


func _cmd_seed(args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or c.run == null or c.rng == null:
		return "!no run context yet"
	if args.is_empty() or not args[0].is_valid_int():
		return "!seed <integer>"
	var n := args[0].to_int()
	c.run.run_seed_override = n
	c.rng.seed = n
	return {"ok": true, "text": "seed %d" % n, "data": {"seed": n}}


func _pilot_pool() -> Array[Resource]:
	var out: Array[Resource] = []
	var seen := {}
	if game != null and game.flow != null:
		for def in game.flow.classes:
			if def != null and not seen.has(String(def.id)):
				seen[String(def.id)] = true
				out.append(def)
	for def in ClassDef.all():
		if def != null and not seen.has(String(def.id)):
			seen[String(def.id)] = true
			out.append(def)
	return out


func _cmd_pilot(args: Array[String]) -> Variant:
	if game.flow == null:
		return "!no flow yet"
	if game.flow.state_name() != "title":
		return "!pilot starts a run from the title screen (currently %s)" % game.flow.state_name()
	var pool := _pilot_pool()
	if args.is_empty():
		var ids: Array[String] = []
		for def in pool:
			ids.append(String(def.id))
		return "!pilot <1..%d|id> (%s)" % [pool.size(), ", ".join(ids)]
	var raw := args[0]
	var chosen: Resource = null
	if raw.is_valid_int():
		var idx := raw.to_int() - 1
		if idx < 0 or idx >= pool.size():
			return "!no pilot %d (1..%d)" % [idx + 1, pool.size()]
		chosen = pool[idx]
	else:
		var needle := raw.to_lower()
		var exact: Array[Resource] = []
		var prefix: Array[Resource] = []
		for def in pool:
			var cid := String(def.id).to_lower()
			var dname := String(def.display_name).to_lower()
			if cid == needle or dname == needle:
				exact.append(def)
			elif cid.begins_with(needle) or dname.begins_with(needle):
				prefix.append(def)
		if exact.size() == 1:
			chosen = exact[0]
		elif exact.is_empty() and prefix.size() == 1:
			chosen = prefix[0]
		else:
			var ids: Array[String] = []
			for def in pool:
				ids.append(String(def.id))
			return "!unknown pilot '%s' (%s)" % [raw, ", ".join(ids)]
	if not game.flow.launch_from_title(chosen):
		return "!failed to launch pilot %s" % String(chosen.id)
	if game.presentation != null and game.presentation.get("hero_assets") != null and game.presentation.hero_assets.has_method("sync_players"):
		game.presentation.hero_assets.sync_players()
	return {"ok": true, "text": "launched pilot %s" % String(chosen.id),
		"data": {"pilot": String(chosen.id), "name": String(chosen.display_name)}}


func _cmd_warp(args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or c.player == null or c.terrain == null or game.flow == null:
		return "!no world yet"
	if not game.flow.in_play():
		return "!warp works during a run, not on %s" % game.flow.state_name()
	if args.is_empty():
		return "!warp <x> <z> | spawn | beacon | landmark | vault | warden | lid | ahead [m]"
	var pt := Vector3.INF
	var label_name := args[0].to_lower()
	if args.size() >= 2 and args[0].is_valid_float() and args[1].is_valid_float():
		pt = c.terrain.drop_point(args[0].to_float(), args[1].to_float(), 2.2)
		label_name = "coords"
	else:
		match label_name:
			"spawn":
				pt = c.terrain.spawn_point(c.run.stage)
			"beacon":
				var bp: Vector3 = c.terrain.beacon_point(c.run.stage)
				pt = c.terrain.drop_point(bp.x, bp.z, 2.2)
			"landmark":
				var lp: Vector3 = c.terrain.landmark_point(c.run.stage)
				if not lp.is_finite():
					return "!no landmark on stage %d" % c.run.stage
				pt = c.terrain.drop_point(lp.x, lp.z, 2.2)
			"vault":
				if not c.stages.has_vault():
					return "!no vault on this stage table"
				var vp: Vector3 = c.terrain.vault_point(c.run.stage)
				if not vp.is_finite():
					return "!no vault on stage %d" % c.run.stage
				pt = c.terrain.drop_point(vp.x, vp.z, 2.2)
			"warden":
				if not is_instance_valid(game.flow.warden):
					return "!no warden active"
				var wp: Vector3 = game.flow.warden.global_position
				var offset: Vector3 = c.player.ball_position() - wp
				offset.y = 0.0
				var side: Vector3 = offset.normalized() * 6.0 if offset.length() > 0.1 else Vector3(0.0, 0.0, 6.0)
				pt = c.terrain.drop_point(wp.x + side.x, wp.z + side.z, 2.2)
			"lid":
				pt = _over_the_nearest_lid(c)
				if not pt.is_finite():
					return "!nothing here that only a slam opens"
			"ahead":
				var dist := DevCommands.number(args, 1, 20.0)
				var fwd: Vector3 = -game.camera.yaw_basis().z if game.camera != null else Vector3.FORWARD
				fwd.y = 0.0
				fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
				var dest: Vector3 = c.player.ball_position() + fwd * dist
				pt = c.terrain.drop_point(dest.x, dest.z, 2.2)
			_:
				return "!warp <x> <z> | spawn | beacon | landmark | vault | warden | lid | ahead [m]"
	if not pt.is_finite():
		return "!warp destination is not finite"
	game.player.reset_to(pt, Vector3.ZERO)
	return {"ok": true, "text": "warped to %s (%.1f, %.1f, %.1f)" % [label_name, pt.x, pt.y, pt.z],
		"data": {"target": label_name, "pos": [pt.x, pt.y, pt.z]}}


# High over the nearest whole thing that only a slam opens.
func _over_the_nearest_lid(c) -> Vector3:
	var pieces = c.get("destructibles")
	var best := Vector3.INF
	if pieces == null or not pieces.has_method("break_by_of"):
		return best
	var ball: Vector3 = c.player.ball_position()
	for id: String in pieces.ids():
		if pieces.break_by_of(id) == "slam" and pieces.state_of(id) == "intact":
			var box: AABB = pieces.bounds_of(id)
			var over := box.get_center() + Vector3.UP * (box.size.y * 0.5 + SKIP_UP)
			if not best.is_finite() or over.distance_squared_to(ball) < best.distance_squared_to(ball):
				best = over
	return best


func _cmd_vel(args: Array[String]) -> Variant:
	if game.player == null or game.flow == null or not game.flow.in_play():
		return "!vel works during a run"
	if args.size() < 3 or not args[0].is_valid_float() or not args[1].is_valid_float() or not args[2].is_valid_float():
		return "!vel <vx> <vy> <vz>"
	var v := Vector3(args[0].to_float(), args[1].to_float(), args[2].to_float())
	if not v.is_finite():
		return "!velocity must be finite"
	game.player.set_velocity_now(v, "dev")
	return {"ok": true, "text": "vel (%.1f, %.1f, %.1f)" % [v.x, v.y, v.z],
		"data": {"vel": [v.x, v.y, v.z], "speed": v.length()}}


func _cmd_speed(args: Array[String]) -> Variant:
	if game.player == null or game.flow == null or not game.flow.in_play():
		return "!speed works during a run"
	if args.is_empty() or not args[0].is_valid_float():
		return "!speed <m/s>"
	var s := args[0].to_float()
	if not is_finite(s):
		return "!speed must be finite"
	var fwd: Vector3 = -game.camera.yaw_basis().z if game.camera != null else Vector3.FORWARD
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var v := fwd * s
	game.player.set_velocity_now(v, "dev")
	return {"ok": true, "text": "speed %.1f m/s" % s,
		"data": {"vel": [v.x, v.y, v.z], "speed": s}}


func _cmd_give(args: Array[String]) -> Variant:
	if game.run == null or game.build == null:
		return "!no run state yet"
	if args.is_empty():
		return "!give <part_id> [count]"
	var all_rows: Dictionary = _parts_rows()
	var id := _resolve_id(args[0], all_rows.keys())
	if id == "":
		var near := all_rows.keys().filter(func(k: String): return String(k).begins_with(args[0]))
		return "!unknown part '%s'%s" % [args[0], (" (did you mean %s?)" % ", ".join(near.slice(0, 6))) if not near.is_empty() else ""]
	var count := clampi(DevCommands.whole(args, 1, 1), 1, 20)
	for i in count:
		game.run.add_part(id, "dev")
	game.build.recompute()
	game.build.sync_relics()
	return {"ok": true, "text": "gave %dx %s (%d parts)" % [count, id, game.run.parts.size()],
		"data": {"part": id, "count": count, "parts": game.run.parts.duplicate()}}


func _cmd_parts(args: Array[String]) -> Variant:
	if game.run == null or game.build == null:
		return "!no run state yet"
	var action := DevCommands.word(args, 0, "list").to_lower()
	if action == "clear":
		game.run.parts.clear()
		game.build.recompute()
		game.build.sync_relics()
		return {"ok": true, "text": "cleared parts", "data": {"parts": []}}
	if action != "list":
		return "!parts [list|clear]"
	var held: Array = game.run.parts.duplicate()
	return {"ok": true, "text": ("parts (%d): %s" % [held.size(), ", ".join(held)]) if not held.is_empty() else "no parts held",
		"data": {"count": held.size(), "parts": held}}


func _cmd_stress(args: Array[String]) -> Variant:
	if game.flow.state_name() in ["title", "class_select"]:
		return "!start a run first"
	# A new run starts with empty hands, which ends the last run's stress.
	var was_on := not _stress_items.is_empty() and _stress_items.all(func(id): return id in game.run.parts)
	var on := DevCommands.flag(args, 0, was_on)
	if on == was_on:
		return "!stress is already %s" % ("on" if on else "off")
	if on:
		var held: Array = game.run.parts.duplicate()
		var made := Synergies.all_evolutions_w52()
		var ids: Array = _parts_rows().keys().filter(func(id): return not id in held and not made.has(id))
		var count := clampi(DevCommands.whole(args, 1, STRESS_ITEMS), 1, ids.size())
		# Evenly through the whole catalogue, so every kind and rarity is among them, the same ones each time.
		for i in count:
			game.run.add_part(ids[floori(float(i) * ids.size() / count)], "dev")
		# Two of them can make a third and a maker's bonus copies one, so this keeps what came, not what was given.
		_stress_items.assign(game.run.parts)
		for id in held:
			_stress_items.erase(id)
	else:
		for id in _stress_items:
			game.run.remove_part(id)
		_stress_items.clear()
	game.build.recompute()
	game.build.sync_relics()
	return {"ok": true, "text": "stress %s (%d items held)" % ["on" if on else "off", game.run.parts.size()],
		"data": {"on": on, "parts": game.run.parts.duplicate()}}


func _cmd_panel(args: Array[String]) -> Variant:
	if game.run == null or game.build == null:
		return "!no run state yet"
	if args.is_empty():
		return "!panel <panel_id> [count] (%s)" % ", ".join(Panels.ROWS.keys())
	var id := _resolve_id(args[0], Panels.ROWS.keys())
	if id == "":
		return "!unknown panel '%s' (%s)" % [args[0], ", ".join(Panels.ROWS.keys())]
	var count := clampi(DevCommands.whole(args, 1, 1), 1, 20)
	for i in count:
		game.build.grant_panel(id)
	return {"ok": true, "text": "granted %dx panel %s" % [count, id],
		"data": {"panel": id, "count": count, "panel_counts": game.run.panel_counts()}}


func _cmd_drop_scale(args: Array[String]) -> Variant:
	if game.build == null or game.build.dropper == null:
		return "!no build dropper yet"
	if args.is_empty() or not args[0].is_valid_float():
		return "!drop_scale <mult>"
	game.build.dropper.scale = clampf(args[0].to_float(), 0.0, 50.0)
	return {"ok": true, "text": "drop_scale %.2f" % game.build.dropper.scale,
		"data": {"drop_scale": game.build.dropper.scale}}


func _cmd_relic(args: Array[String]) -> Variant:
	if game.run == null or game.build == null:
		return "!no run state yet"
	if args.is_empty():
		return "!relic <relic_id>"
	var id := args[0]
	if not Relics.has(id):
		id = _resolve_id(args[0], _relic_ids())
	if id == "" or not Relics.has(id):
		return "!unknown relic '%s'" % args[0]
	if not game.run.add_relic(id, "dev"):
		return "!relic '%s' cannot be held by pilot '%s' (slot '%s')" % [id, game.run.class_id(), Relics.slot_of(id)]
	game.build.sync_relics()
	return {"ok": true, "text": "added relic %s" % id,
		"data": {"relic": id, "slot": Relics.slot_of(id)}}


func _yard_gate() -> Variant:
	var gate = game.flow.get("gate") if game.flow != null else null
	return gate if gate != null and not gate.lock_row().is_empty() else null


func _yard_state(gate) -> Dictionary:
	var ot = gate.overtime
	return {"lock": gate.lock_state, "won": gate.lock_won, "crew": gate.crew_alive().size(), "auto": yard_auto,
		"overtime": ot.state if ot != null else "", "rings": ot.rings if ot != null else 0,
		"sluice": ot.sluice if ot != null else ""}


func _yard_go(gate) -> void:
	var c = ctx()
	var beacon: Vector3 = game.flow.beacon.global_position
	var spawn: Vector3 = c.terrain.spawn_point(c.run.stage)
	var back := Vector3(spawn.x - beacon.x, 0.0, spawn.z - beacon.z)
	back = back.normalized() if back.length() > 0.1 else Vector3.BACK
	var spot := beacon + back * maxf(float(gate.lock_row().get("within_m", 0.0)) - YARD_APPROACH_M, 0.0)
	c.player.reset_to(c.terrain.drop_point(spot.x, spot.z, 1.0), Vector3.ZERO)


func _yard_look(ot) -> bool:
	var bell: Vector3 = ot.prop_at("bell")
	var pot: Vector3 = ot.prop_at("pot")
	if not bell.is_finite() or not pot.is_finite():
		return false
	var c = ctx()
	var centre := (bell + pot) * 0.5
	var across := Vector3(bell.x - pot.x, 0.0, bell.z - pot.z).normalized()
	var back := across.cross(Vector3.UP)
	var ball: Vector3 = c.player.ball_position()
	if back.dot(Vector3(ball.x - centre.x, 0.0, ball.z - centre.z)) < 0.0:
		back = -back
	var spot := centre + back * YARD_LOOK_BACK_M
	c.player.reset_to(c.terrain.drop_point(spot.x, spot.z, 1.0), -back * 0.5)
	return true


func _step_yard_auto() -> void:
	var c = ctx()
	var gate = _yard_gate() if c != null and game.flow.in_play() else null
	if gate == null or gate.lock_state in ["spent", ""]:
		yard_auto = false
		return
	for enemy in gate.crew_alive():
		c.spawner.strike(enemy, "ram", YARD_STRIKE)


func _cmd_pinball(_args: Array[String]) -> Variant:
	var host: Node = game
	var _opened := host.get_tree().change_scene_to_file("res://src/dev/pinball_toybox.tscn")
	return "the pinball bowl opens"


func _cmd_yard(args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or game.flow == null or not game.flow.in_play():
		return "!start a run first"
	var gate = _yard_gate()
	if gate == null:
		return "!this stage has no yard crew"
	var ot = gate.overtime
	var sub := DevCommands.word(args, 0, "state").to_lower()
	var ok := true
	match sub:
		"state":
			pass
		"go":
			_yard_go(gate)
		"win":
			if gate.lock_state == "armed":
				_yard_go(gate)
			yard_auto = gate.lock_state != "spent"
		"look":
			ok = ot != null and _yard_look(ot)
		"ring":
			ok = ot != null and ot.ring()
		"cash":
			ok = ot != null and ot.cash()
		"sluice":
			ok = ot != null and ot.open_sluice()
		_:
			return "!yard [state | go | win | look | ring | cash | sluice]"
	var data := _yard_state(gate)
	var text := "yard %s: lock %s, crew %d, overtime %s (rings %d)" % [sub, data["lock"], data["crew"], data["overtime"], data["rings"]]
	return {"ok": ok, "text": text if ok else "!" + text, "data": data}


func _cmd_tune(args: Array[String]) -> Variant:
	if game.tuning == null:
		return "!no tuning yet"
	if args.is_empty():
		var keys: Array[String] = []
		for spec in Tuning.SPECS:
			keys.append(String(spec["key"]))
		return {"ok": true, "text": "tuning (%d keys): %s" % [keys.size(), ", ".join(keys.slice(0, 12))],
			"data": {"keys": keys, "interpolating": game.interpolating()}}
	var sub := args[0].to_lower()
	if sub == "reset":
		game.tuning.reset()
		return {"ok": true, "text": "tuning reset", "data": {}}
	if sub == "dump":
		var saved: String = game.dump_tuning()
		if saved == "":
			return "!tuning dump failed"
		return {"ok": true, "text": "tuning dumped -> %s" % saved, "data": {"path": saved}}
	if sub == "interp":
		var want := DevCommands.flag(args, 1, game.interpolating())
		if want != game.interpolating():
			game.toggle_interpolation()
		return {"ok": true, "text": "interpolation %s" % ("on" if game.interpolating() else "off"),
			"data": {"interpolating": game.interpolating()}}
	var found := false
	for spec in Tuning.SPECS:
		if String(spec["key"]) == args[0]:
			found = true
			break
	if not found:
		return "!unknown tuning key '%s'" % args[0]
	var key := args[0]
	var opts: Array = game.tuning.options_of(key)
	if args.size() == 1:
		var val = game.tuning.option(key) if not opts.is_empty() else game.tuning.base(key)
		return {"ok": true, "text": "%s = %s" % [key, str(val)], "data": {"key": key, "value": val}}
	var raw := args[1]
	if not opts.is_empty() and not raw.is_valid_float():
		if not game.tuning.set_option(key, raw):
			return "!invalid option '%s' for %s (%s)" % [raw, key, ", ".join(opts)]
		return {"ok": true, "text": "%s = %s" % [key, game.tuning.option(key)],
			"data": {"key": key, "value": game.tuning.option(key)}}
	if not raw.is_valid_float():
		return "!tune %s expects a number" % key
	game.tuning.set_value(key, raw.to_float())
	var after = game.tuning.option(key) if not opts.is_empty() else game.tuning.base(key)
	return {"ok": true, "text": "%s = %s" % [key, str(after)], "data": {"key": key, "value": after}}


func _cmd_quality(args: Array[String]) -> Variant:
	if args.is_empty():
		return {"ok": true, "text": "quality %s (%s)" % [GraphicsPreset.current, ", ".join(GraphicsPreset.PRESETS.keys())],
			"data": {"preset": GraphicsPreset.current}}
	var preset := args[0].to_lower()
	if not GraphicsPreset.apply(preset):
		return "!unknown quality preset '%s' (%s)" % [args[0], ", ".join(GraphicsPreset.PRESETS.keys())]
	return {"ok": true, "text": "quality %s" % GraphicsPreset.current, "data": {"preset": GraphicsPreset.current}}


func _cmd_hull(args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or c.run == null:
		return "!no run state yet"
	if args.is_empty() or not args[0].is_valid_float() or args[0].to_float() <= 0.0:
		return "!hull <amount above 0>"
	c.run.hp = minf(args[0].to_float(), c.run.max_hp)
	# As after a blow: it does not mend at once.
	c.run.since_damage = 0.0
	return {"ok": true, "text": "hull %.1f/%.1f" % [c.run.hp, c.run.max_hp], "data": {"hp": c.run.hp, "max_hp": c.run.max_hp}}


func _cmd_meter(_args: Array[String]) -> String:
	var player = game.get("player")
	var meter = player.abilities.meter if player != null else null
	if meter == null:
		return "!this pilot has no meter now"
	meter.value = meter.CAP
	return "meter full"


func _cmd_damage(args: Array[String]) -> Variant:
	var c = ctx()
	if c == null or c.run == null:
		return "!no run state yet"
	if args.is_empty() or not args[0].is_valid_float():
		return "!damage <amount>"
	var amount := args[0].to_float()
	if amount <= 0.0 or not is_finite(amount):
		return "!damage amount must be positive"
	c.run.damage(amount, "dev")
	return {"ok": true, "text": "damaged %.1f (hull %.1f/%.1f)" % [amount, c.run.hp, c.run.max_hp],
		"data": {"amount": amount, "hp": c.run.hp, "max_hp": c.run.max_hp, "alive": c.run.alive()}}


func _cmd_warden(args: Array[String]) -> Variant:
	if game.flow == null or not game.flow.in_play():
		return "!start a run first"
	var action := DevCommands.word(args, 0, "status").to_lower()
	var w = game.flow.warden
	if action == "engage":
		game.flow.force_warden = true
		if not is_instance_valid(w):
			return "!no warden active (force_warden armed)"
		if game.combat != null:
			game.combat.strike(w, "ram", 1.0)
		return {"ok": true, "text": "warden engaged",
			"data": {"engaged": game.flow.engaged(), "hp": float(w.hp) if "hp" in w else 0.0}}
	if not is_instance_valid(w):
		return "!no warden active"
	if action == "status":
		var info := {
			"engaged": game.flow.engaged(),
			"hp": float(w.hp) if "hp" in w else 0.0,
			"max_hp": float(w.max_hp) if "max_hp" in w else 0.0,
			"posture": float(w.posture()) if w.has_method("posture") else 0.0,
			"staggered": bool(w.staggered()) if w.has_method("staggered") else false,
			"chunks_left": int(w.chunks_left()) if w.has_method("chunks_left") else 0,
		}
		return {"ok": true, "text": "warden hp %.0f/%.0f posture %.0f staggered=%s chunks=%d" % [
			info.hp, info.max_hp, info.posture, str(info.staggered), info.chunks_left], "data": info}
	if action == "stagger":
		if w.has_method("apply_posture_hit"):
			w.apply_posture_hit({"gain": 100.0, "crack": false, "shatter": false, "dealt": 0.0})
		var is_stag := bool(w.staggered()) if w.has_method("staggered") else false
		return {"ok": is_stag, "text": "warden staggered" if is_stag else "!warden stagger gated",
			"data": {"staggered": is_stag, "posture": float(w.posture()) if w.has_method("posture") else 0.0}}
	if action == "skip":
		var driver = w.get("mount_driver")
		var pit = driver.get("pit") if driver != null else null
		if pit == null:
			return "!only the Pit's Warden has skips"
		var i := posmod(int(DevCommands.word(args, 1, "0")), pit.rig.skips.size())
		game.player.reset_to(pit.rig.skip_mark(i) + Vector3.UP * SKIP_UP, Vector3.ZERO)
		game.camera.snap(-pit.rig.bearings[i])
		return {"ok": true, "text": "over skip %d, %d free" % [i, driver.plate_targets(w).size()], "data": {"skip": i}}
	if action == "chip":
		if not w.has_method("posture_model") or not w.has_method("chunks_left") or int(w.chunks_left()) < 1:
			return "!this warden has no piece left to lose"
		w.posture_model().chunks -= 1
		return {"ok": true, "text": "warden pieces left: %d" % int(w.chunks_left()), "data": {"left": int(w.chunks_left())}}
	if action == "break":
		if w.has_method("apply_posture_hit"):
			if w.has_method("staggered") and not w.staggered():
				w.apply_posture_hit({"gain": 100.0, "crack": false, "shatter": false, "dealt": 0.0})
			var take: int = maxi(int(w.chunks_left()), 1) if w.has_method("chunks_left") else 4
			w.apply_posture_hit({"shatter": true, "take": take, "dealt": float(w.hp) + 1.0})
		if is_instance_valid(w) and w.has_method("take_damage") and "hp" in w:
			w.take_damage(float(w.hp) + 1.0)
		if game.flow.sealed:
			game.flow.unseal()
		return {"ok": true, "text": "warden broken; beacon unsealed", "data": {"sealed": game.flow.sealed}}
	return "!warden [engage|stagger|chip|break|skip [n]]"


func _cmd_beacon(args: Array[String]) -> Variant:
	if game.flow == null or not game.flow.in_stage() or game.beacon == null:
		return "!beacon works during a stage"
	var action := DevCommands.word(args, 0, "status").to_lower()
	if action == "status":
		var info := {
			"phase": int(game.beacon.phase),
			"progress": float(game.beacon.progress),
			"duration": float(game.beacon.duration),
			"fraction": float(game.beacon.fraction()),
			"sealed": bool(game.flow.sealed),
		}
		return {"ok": true, "text": "beacon %.0f%% sealed=%s" % [info.fraction * 100.0, str(info.sealed)], "data": info}
	if action == "unseal":
		if is_instance_valid(game.flow.warden):
			_cmd_warden(["break"])
		else:
			game.flow.unseal()
		return {"ok": true, "text": "beacon unsealed (%s)" % game.flow.state_name(),
			"data": {"state": game.flow.state_name(), "sealed": game.flow.sealed}}
	return "!beacon [unseal]"


func _cmd_flood(args: Array[String]) -> Variant:
	if game.world == null or game.world.flood == null:
		return "!no flood system yet"
	var f = game.world.flood
	if f.basin.is_empty() or f.cycle == null:
		return "!this stage has no flood"
	var action := DevCommands.word(args, 0, "status").to_lower()
	if action == "on":
		f.cycle.phase = FloodCycle.HIGH
		f.cycle.elapsed = 0.0
		f.render()
	elif action == "off":
		f.cycle.phase = FloodCycle.DRY
		f.cycle.elapsed = 0.0
		f.render()
	elif action != "status":
		return "!flood [on|off]"
	var phase_name: String = FloodCycle.PHASE_NAMES[clampi(int(f.cycle.phase), 0, FloodCycle.PHASE_NAMES.size() - 1)]
	var sy: float = f.surface_y()
	return {"ok": true, "text": "flood %s (surface_y=%.2f)" % [phase_name, sy],
		"data": {"phase": phase_name, "elapsed": float(f.cycle.elapsed), "surface_y": sy if is_finite(sy) else null, "visible": bool(f.visible)}}


func _find_bash_toy() -> Node3D:
	var c: GameContext = ctx()
	if c == null or c.root == null:
		return null
	for child: Node in c.root.get_children():
		if child is Node3D and child.has_method("bash_toy_id"):
			return child as Node3D
	return null


func _spawn_bash_toy_in_scene(id_or_alias: String, existing: Node3D) -> Dictionary:
	var c: GameContext = ctx()
	var def := BashToyDefs.row(id_or_alias)
	if def.is_empty():
		return {"ok": false, "text": "!unknown bash toy '%s'; try: %s" % [id_or_alias, ", ".join(BashToyDefs.all_ids())]}
	var pos := Vector3.ZERO
	var yaw := 0.0
	if is_instance_valid(existing):
		pos = existing.global_position
		yaw = existing.rotation.y
		existing.queue_free()
	else:
		var player: PlayerBall = game.player
		var camera: ChaseCamera = game.camera
		var ball: Vector3 = player.shown_position()
		var ahead: Vector3 = camera.aim_forward() if camera != null else Vector3.BACK
		var flat := Vector3(ahead.x, 0.0, ahead.z)
		flat = flat.normalized() if flat.length_squared() > 0.01 else Vector3.BACK
		var spot := ball + flat * 32.0
		pos = c.terrain.call("drop_point", spot.x, spot.z, 0.0)
		yaw = atan2(-flat.x, -flat.z)
	var toy := BashToyDefs.spawn(String(def["id"]))
	c.root.add_child(toy)
	toy.global_position = pos
	toy.rotation.y = yaw
	var combat: Combat = game.combat
	var fx: Variant = combat.effects if combat != null else null
	var host: Node = game
	toy.call("setup", {}, c, host.call("audio"), fx)
	if combat != null and combat.spatial_hash != null:
		for target: BossTarget in toy.call("all_targets"):
			target.track_movement(combat.spatial_hash)
	return {"ok": true, "text": "W%d %s (%s) spawned at %s" % [int(def["world"]), String(def["id"]), String(def["name"]), str(toy.global_position.round())], "data": toy.call("snapshot")}


func _cmd_bash_toy(args: Array[String]) -> Variant:
	var c: GameContext = ctx()
	if c == null or c.root == null or c.terrain == null:
		return "!bash_toy needs a live stage or yard"
	var action := DevCommands.word(args, 0, "info").to_lower()
	if action == "list":
		var rows: Array = []
		var labels: PackedStringArray = []
		for r: Dictionary in BashToyDefs.ROWS:
			rows.append({"id": r["id"], "world": r["world"], "world_name": r["world_name"], "name": r["name"], "yard_row": r["yard_row"]})
			var _more := labels.append("W%d %s (%s)" % [int(r["world"]), String(r["id"]), String(r["name"])])
		return {"ok": true, "text": "bash toys: " + ", ".join(labels), "data": {"toys": rows}}
	var toy := _find_bash_toy()
	if action == "spawn":
		var wanted_id := DevCommands.word(args, 1, "lockhouse")
		return _spawn_bash_toy_in_scene(wanted_id, toy)
	if action == "next":
		var current_id: String = toy.call("bash_toy_id") if is_instance_valid(toy) else ""
		return _spawn_bash_toy_in_scene(BashToyDefs.next_id(current_id), toy)
	if not is_instance_valid(toy):
		return "!no bash toy in scene; run 'bash_toy spawn <lockhouse|hoist_maw|gale_loom|kiln_heart>' or --yard=bash_showcase"
	var toy_id: String = toy.call("bash_toy_id")
	if action == "info":
		var snap: Dictionary = toy.call("snapshot")
		return {"ok": true, "text": "W%d %s %s (clip=%s, ramp=%.1f deg, chunks=%d)" % [int(snap["world"]), toy_id, snap["state"], snap["clip"], float(snap["ramp_deg"]), int(snap["chunks_left"])], "data": snap}
	if action == "reset":
		toy.call("reset_state")
		return {"ok": true, "text": "%s reset to idle" % toy_id, "data": toy.call("snapshot")}
	if action == "state":
		var wanted := DevCommands.word(args, 1, "next").to_lower()
		if wanted == "next":
			var now_state: String = toy.call("advance_preview_state")
			return {"ok": true, "text": "%s -> %s" % [toy_id, now_state], "data": toy.call("snapshot")}
		if not toy.call("force_state", wanted):
			return "!unknown state '%s'; try idle, damaged, core_exposed, jackpot_meltdown, rearm, collapsed" % wanted
		return {"ok": true, "text": "%s -> %s" % [toy_id, wanted], "data": toy.call("snapshot")}
	if action == "hit":
		var def := BashToyDefs.row(toy_id)
		var part := DevCommands.word(args, 1, String(def.get("default_hit_part", "hull")))
		var kind := DevCommands.word(args, 2, "ram")
		toy.call("queue_hit", part, kind, 140.0, kind == "slam", 2, kind == "harpoon")
		toy.call("flush_hits")
		return {"ok": true, "text": "%s hit %s (%s) -> %s" % [toy_id, part, kind, toy.call("state_name")], "data": toy.call("snapshot")}
	return "!bash_toy [list | spawn [id|w1..w4] | next | state <name|next> | hit [part] [kind] | reset | info]"


static func _resolve_id(raw: String, pool: Array) -> String:
	if raw in pool:
		return raw
	var near := pool.filter(func(k): return String(k).begins_with(raw))
	return String(near[0]) if near.size() == 1 else ""


static func _parts_rows() -> Dictionary:
	var script_ref: Script = Parts
	if script_ref.has_method("all_rows"):
		return script_ref.call("all_rows") as Dictionary
	var cat = script_ref.get("CATALOGUE")
	return cat as Dictionary if cat is Dictionary else {}


static func _relic_ids() -> Array:
	var script_ref: Script = Relics
	if script_ref.has_method("all_ids"):
		return script_ref.call("all_ids") as Array
	var rows = script_ref.get("ROWS")
	return (rows as Dictionary).keys() if rows is Dictionary else []
