extends SceneTree

# How long a new pilot's ball lives when it only stands. "--where=yard": beside a yard pack, from one of six places
# (--yard-seed). "--where=start": where a fresh game puts it, until what the park sends has beaten it, 240 s at most.
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const RING_M := 9.0
const LONGEST_S := 240.0

var _game
var _t := 0.0
var _dead := -1.0
var _hits: Array = []
var _near_at := -1.0
var _seen := {}
var _where := "yard"
var _place := 1
var _held := {}
var _shown := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--where="):
			_where = arg.trim_prefix("--where=")
		elif arg.begins_with("--place="):
			_place = int(arg.trim_prefix("--place="))
	SimClock.ticks = true
	seed(_place)
	_game = Game.new()
	_game.test_mode = true
	if _where == "start":
		_game.table = "park"
	root.add_child(_game)
	_run()


func _run() -> void:
	var player
	if _where == "yard":
		var yard = null
		while yard == null:
			await physics_frame
			yard = Yard.open(_game)
		_game.player.source = Intent.Scripted.new()
		while yard.pack.is_empty():
			await physics_frame
		player = _game.player
		var turn := deg_to_rad(60.0 * (_place - 1))
		player.reset_to(_game.ctx.terrain.drop_point(YardMap.MIDDLE.x + cos(turn) * RING_M, YardMap.MIDDLE.y + sin(turn) * RING_M, 1.0))
	else:
		while _game.flow == null or _game.camera == null:
			await physics_frame
		player = _game.player
		player.source = Intent.Scripted.new()
		_game.ctx.run.run_seed_override = _place
		_game.ctx.rng.seed = _place
		_game.flow.press_start()
		_game.flow.choose_class(0)
	player.source.hold = {"brake_held": true}
	var run = _game.run
	run.events.player_blow.connect(func(blow: Dictionary): _hits.append([_t, float(blow.hull), float(blow.armoured), String(blow.source)]))
	run.events.player_died.connect(func(): _dead = _t if _dead < 0.0 else _dead)
	var hz := Engine.physics_ticks_per_second
	var full: float = run.hp
	print("LIFE %s %d begins with hull %.0f of %.0f, state %s, stage %s" % [_where, _place, run.hp, run.max_hp, _game.flow.state, _game.flow.stage_def().get("map", "?")])
	for i in roundi(LONGEST_S * hz):
		_t = float(i) / hz
		await physics_frame
		for enemy in get_nodes_in_group("enemy"):
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			var off: float = (enemy.global_position - player.ball_position()).length()
			if not _seen.has(enemy.get_instance_id()) and off < 100.0:
				_seen[enemy.get_instance_id()] = true
				print("LIFE ARRIVES %.1f %s pack %s at %.0f m" % [_t, enemy.kind, enemy.get_meta("pack_seq", -1), off])
			if off < 25.0 and _near_at < 0.0:
				_near_at = _t
			_watch_states(enemy, hz)
		if _dead >= 0.0:
			break
	for hit in _hits:
		print("LIFE HIT %.1f hull -%.0f armour -%.0f by %s" % hit)
	var first: float = _hits[0][0] if not _hits.is_empty() else -1.0
	print("LIFE END %s %d hull %.0f, dead at %.1f, first hit at %.1f, first machine within 25 m at %.1f, hits %d" % [_where, _place, full, _dead, first, _near_at, _hits.size()])
	for key in _shown:
		print("LIFE STATE %s longest %.2f s, warning on the ground %d of %d ticks" % [key, _shown[key][0], _shown[key][1], _shown[key][2]])
	quit(0)


# The longest unbroken stay in each state, and how often a warning of this machine lay on the ground meanwhile.
func _watch_states(enemy, hz: int) -> void:
	if not enemy.has_method("state_name"):
		return
	var id: int = enemy.get_instance_id()
	var now := "%s %s" % [enemy.kind, enemy.state_name()]
	var was: Array = _held.get(id, ["", 0])
	_held[id] = [now, int(was[1]) + 1 if was[0] == now else 1]
	var row: Array = _shown.get_or_add(now, [0.0, 0, 0])
	row[0] = maxf(row[0], float(_held[id][1]) / hz)
	row[1] += int(enemy.has_method("telegraph") and enemy.telegraph() != null)
	row[2] += 1

