extends Node

# Puts one pack on the yard's flat ground and writes down what happens. Hold R to start it again.
# Everything else is the real game: ball, camera, tools, combat, display.

const YardTable := preload("res://src/dev/yard_table.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Lockhouse := preload("res://src/boss/lockhouse_bash_toy.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")
const GameContext := preload("res://src/core/context.gd")
const Combat := preload("res://src/combat/combat.gd")

const WAIT := &"yard_wait"
const ARRIVE_S := 0.5
const AGAIN_S := 1.5
const CLEARANCE := 2.4
const JOLT := 12.0

var game
var row_id := ""
var row := {}
var run_seed := 1
var lines: Array[String] = []
var tally := {}
var pack: Array[Node3D] = []
var bash_toy: Lockhouse

var _clock := 0.0
var _due := -1.0
var _again := -1.0
var _names := {}
var _states := {}
var _speed := Vector3.ZERO
var _key_was := {}


static func hook(game_ref, id: String, seed_value := 1) -> Node:
	var yard: Node = load("res://src/dev/yard.gd").new()
	yard.name = "Yard"
	yard.row_id = id
	yard.row = YardTable.row(id)
	yard.run_seed = seed_value
	game_ref.add_child(yard)
	yard._start(game_ref)
	return yard


# For runs without a picture: the yard once the game can be played, null until then.
static func open(game_ref) -> Node:
	if game_ref == null or game_ref.flow == null or game_ref.camera == null or game_ref.presentation == null:
		return null
	return hook(game_ref, game_ref.yard_row(), int(AppShell.flag_value("--yard-seed=", "1", true)))


func _start(game_ref) -> void:
	game = game_ref
	if row.is_empty():
		push_error("yard: no row '%s'. There are: %s" % [row_id, ", ".join(YardTable.ROWS.keys())])
		get_tree().quit(2)
		return
	# No offers, no lessons, no saved run: the pack is all there is.
	game.bot_driven = true
	game.ctx.calm = true
	game.flow.store = null
	var host: Node = game_ref
	var shop: Node = host.call("workshop")
	shop.set("armed", false)
	_listen(game.events)
	game.ctx.run.run_seed_override = run_seed
	game.ctx.rng.seed = run_seed
	game.flow.launch_from_title(ClassDef.by_id(String(row["pilot"])))
	game.cover_park(false)


func _listen(events) -> void:
	events.stage_entered.connect(func(_stage: int, _retry: bool): _clear())
	events.flow_changed.connect(func(state: String):
		if state == "dead":
			_again = _clock + AGAIN_S)
	events.player_hit.connect(func(amount: float, source: String): _note("ball hit", "for %.0f by %s" % [amount, source]))
	events.player_died.connect(func(): _note("ball beaten"))
	events.enemy_struck.connect(func(enemy: Node3D, kind: String, force: float):
		_note("struck", "%s, %s at %.0f m/s" % [_who(enemy), kind, force]))
	events.enemy_walled.connect(func(enemy: Node3D, _at: Vector3, _n: Vector3, speed: float):
		_note("into a wall", "%s at %.0f m/s" % [_who(enemy), speed]))
	events.enemy_pinned.connect(func(enemy: Node3D, _damage: float): _note("bowled over", _who(enemy)))
	events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int): _note("beaten", kind))
	events.enemy_ringed_out.connect(func(kind: String, _at: Vector3): _note("over the edge", kind))
	events.near_miss.connect(func(kind: String, _at: Vector3): _note("blow missed", kind))
	events.harpoon_bit.connect(func(enemy: Node3D, _at: Vector3): _note("hooked", _who(enemy)))
	events.harpoon_smashed.connect(func(enemy: Node3D, _at: Vector3, speed: float):
		_note("hook into smash", "%s at %.0f m/s" % [_who(enemy), speed]))
	events.hold_started.connect(func(kind: String, _at: Vector3): _note("ball caught", kind))
	events.hold_ended.connect(func(kind: String, reason: String): _note("let go", "%s, %s" % [kind, reason]))
	events.slammed.connect(func(_at: Vector3, strength: float, _flat: float): _note("slam", "%.1f" % strength))


func _clear() -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	if is_instance_valid(bash_toy):
		bash_toy.queue_free()
	bash_toy = null
	pack.clear()
	_names.clear()
	_states.clear()
	_again = -1.0
	_due = _clock + ARRIVE_S


func _physics_process(delta: float) -> void:
	_clock += delta
	if game == null or not game.flow.in_play() and _again < 0.0:
		return
	if _again >= 0.0 and _clock >= _again:
		game.flow.retry_stage()
	if _due >= 0.0 and _clock >= _due:
		_due = -1.0
		_arrive()
	_step_bash_toy_keys()
	_watch()


func _arrive() -> void:
	var ranks := PackMuster.ranks(row["kinds"])
	var counts := {}
	for i in ranks.size():
		var at := _place(i, ranks.size())
		var enemy := PackMuster.send(game.ctx.spawner, ranks[i], game.ctx.terrain.drop_point(at.x, at.y, CLEARANCE))
		if enemy == null:
			continue
		enemy.set_meta("pack_seq", 0)
		var kind := String(ranks[i]["kind"])
		counts[kind] = int(counts.get(kind, 0)) + 1
		_names[enemy.get_instance_id()] = "%s %d" % [kind, counts[kind]]
		pack.append(enemy)
	if not _names.is_empty():
		_note("pack stands", ", ".join(_names.values()))
	if row.has("bash_toy"):
		_arrive_bash_toy()
	game.remove_meta(WAIT)


func _arrive_bash_toy() -> void:
	var at: Vector2 = row["at"]
	var ctx: GameContext = game.ctx
	var foot: Vector3 = ctx.terrain.call("drop_point", at.x, at.y, 0.0)
	bash_toy = stand_bash_toy(game, foot, deg_to_rad(float(row["facing_yaw_deg"])), row)
	for target: BossTarget in bash_toy.all_targets():
		_names[target.get_instance_id()] = String(target.name)
	var _h0 := bash_toy.state_changed.connect(func(from_s: String, to_s: String) -> void: _note("bash state", "%s -> %s" % [from_s, to_s]))
	var _h1 := bash_toy.jackpot_triggered.connect(func(cyc: int, chunks: int, _kick: Vector3) -> void:
		_note("jackpot", "cycle %d (-%d chunk)" % [cyc, chunks]))
	var _h2 := bash_toy.bridge_dropped.connect(func(early: bool) -> void: _note("drawbridge", "early shortcut" if early else "locks opened"))
	var _h3 := bash_toy.lock_notched.connect(func(side: String, notches: int, req: int) -> void: _note("lock notch", "%s %d/%d" % [side, notches, req]))
	var _h4 := bash_toy.plate_changed.connect(func(pid: String, pst: String) -> void: _note("armor plate", "%s %s" % [pid, pst]))
	var _h5 := bash_toy.turret_fired.connect(func(tid: String, _o: Vector3, _t: Vector3, stalled: bool) -> void:
		_note("turret shot", "%s%s" % [tid, " (stalled)" if stalled else ""]))
	_note("bash toy stands", "at %.0f, %.0f (7: state, 0: reset)" % [at.x, at.y])


static func stand_bash_toy(game_ref: Node, foot: Vector3, yaw: float, spec: Dictionary) -> Lockhouse:
	var ctx: GameContext = game_ref.get("ctx")
	var combat: Combat = game_ref.get("combat")
	var toy := Lockhouse.new()
	toy.name = "LockhouseBashToy"
	ctx.root.add_child(toy)
	toy.global_position = foot
	toy.rotation.y = yaw
	toy.setup(spec, ctx, game_ref.call("audio"), combat.effects)
	for target: BossTarget in toy.all_targets():
		target.track_movement(combat.spatial_hash)
	return toy


func _step_bash_toy_keys() -> void:
	if not is_instance_valid(bash_toy):
		return
	for key: Key in [KEY_7, KEY_0]:
		var down := Input.is_physical_key_pressed(key)
		var fresh := down and not bool(_key_was.get(key, false))
		_key_was[key] = down
		if fresh:
			if key == KEY_7:
				var _now := bash_toy.advance_preview_state()
			else:
				bash_toy.reset_state()


# Side by side across the way in, those at the ends a step further back.
func _place(i: int, count: int) -> Vector2:
	var places: Array = row["places"]
	if i < places.size():
		return places[i]
	var beside := float(i) - float(count - 1) * 0.5
	return Vector2(row["at"]) + Vector2(beside * float(row["spread"]), absf(beside) * float(row["spread"]) * 0.5)


func _watch() -> void:
	for enemy in pack:
		if not is_instance_valid(enemy) or enemy.is_dead() or not enemy.has_method("state_name"):
			continue
		var id := enemy.get_instance_id()
		var state: String = enemy.state_name()
		if _states.get(id, "") != state:
			_states[id] = state
			_note(state, _who(enemy))
	var v: Vector3 = game.player.planar_velocity()
	if _due < 0.0 and (v - _speed).length() > JOLT:
		_note("ball jolted", "%.0f to %.0f m/s" % [_speed.length(), v.length()])
	_speed = v


func _who(enemy: Node3D) -> String:
	return String(_names.get(enemy.get_instance_id(), "someone")) if is_instance_valid(enemy) else "someone"


func _note(what: String, more := "") -> void:
	tally[what] = int(tally.get(what, 0)) + 1
	var at: Vector3 = game.player.ball_position()
	var line := "yard %6.2f  %-16s %-34s ball %.0f, %.0f at %.0f m/s" % [_clock, what, more, at.x, at.z,
		game.player.planar_velocity().length()]
	lines.append(line)
	print(line)
