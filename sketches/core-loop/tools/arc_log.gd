extends RefCounted

# What a run is like from second to second: one row a second (health, armour,
# speed, machines near, blow strength, words on the screen) and one row for
# each thing that happens for the first time or matters to the shape of a run.
# danger_log.gd adds the blows, the marked attacks and the healing.
# self_play.gd writes it with --self-play-arc=<file>, scripts/run-arc.mjs starts it.

const DangerLog := preload("res://tools/danger_log.gd")
const NEAR_M := 45.0
const CROWD_M := 60.0
const CLOSE_M := 12.0
const STRIKE_M := 40.0
const SAY_EVERY_S := 1.0
const LATER := ["stage_entered", "stage_cleared", "world_entered", "warden_sighted", "warden_engaged", "boss_arena_entered",
	"boss_phase_changed", "fight_phase_changed", "boss_defeated", "player_died", "part_gained", "panel_gained", "evolution_fired",
	"synergy_discovered", "core_gained", "heft_class_changed", "heft_class_dropped", "tree_offered", "tree_picked",
	"reward_offered", "reward_chosen", "activity_done", "rescue_completed", "event_started", "event_ended", "beacon_unsealed",
	"pack_arrived", "player_hit", "ultimate_started", "trade_taken", "bet_resolved", "radio_take_found", "achievement_earned",
	"milestone_won", "world_fact", "interaction_found", "maker_set_completed", "mind_adapted", "launched", "run_ended",
	"ambush_ended", "interact_fired"]
const FIRSTS := ["enemy_spawned", "mounted", "grapple_fired", "slammed", "vault_kicked", "special_used", "active_fired"]

var _game
var _file: FileAccess
var _t := 0.0
var _due := 0.0
var _air := 0.0
var _kills := 0
var _hits := 0
var _taken := 0.0
var _fast := 0.0
var _far := 0.0
var _last := Vector3.INF
var _said := {}
var _seen := {}
var _danger := DangerLog.new()


func setup(game, path: String) -> void:
	_game = game
	_file = FileAccess.open(path, FileAccess.WRITE)
	for row in game.events.get_script().get_script_signal_list():
		var id := String(row.name)
		if id in LATER or id in FIRSTS:
			game.events.connect(id, Callable(self, "_heard%d" % row.args.size()).bind(id))
	game.events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int): _kills += 1)
	_danger.setup(game, _store, _place)


# `now` is the run's own clock, so the rows line up with what self_play prints.
func step(delta: float, now: float) -> void:
	_t = now
	var player = _game.player
	if player == null or _game.run == null:
		return
	var ball: Vector3 = player.ball_position()
	var speed: float = player.state.velocity.length()
	if not player.state.grounded:
		_air += delta
	_fast = maxf(_fast, speed)
	if _last.is_finite() and ball.distance_to(_last) < 8.0:
		_far += ball.distance_to(_last)
	_last = ball
	_danger.step(now)
	if _t < _due:
		return
	_due = _t + SAY_EVERY_S
	_write_second(ball, speed)
	_air = 0.0
	_fast = 0.0
	_far = 0.0
	_kills = 0
	_hits = 0
	_taken = 0.0


# `outcome` is the bot's own word for how it stopped and `code` its exit code;
# a run cut short has neither.
func close(outcome := "", code := -1) -> void:
	_danger.close()
	if _game.run != null:
		_store({"t": snappedf(_t, 0.1), "row": "end", "outcome": outcome, "code": code, "stage": _game.run.stage, "place": _place()})
	_file.close()


func note(row: Dictionary) -> void:
	_store(row)


func _store(row: Dictionary) -> void:
	_file.store_line(JSON.stringify(row))
	_file.flush()


# The park the ball is in, or the boss it is fighting.
func _place() -> String:
	var run = _game.run
	if _game.flow.state_name() == "boss" or _game.flow.in_arena:
		return String(_game.flow.boss_row(_game.ctx.stages.world_of(run.stage)).get("name", "boss")).trim_prefix("The ")
	return String(_game.ctx.stages.of(run.stage).get("map", "stage%d" % run.stage)).trim_prefix("park_").capitalize()


func _write_second(ball: Vector3, speed: float) -> void:
	var run = _game.run
	var flow = _game.flow
	var near := 0
	var close := 0
	var within := 0
	var kinds := {}
	for enemy in _game.get_tree().get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy.is_inside_tree() and enemy.global_position.distance_to(ball) < NEAR_M:
			near += 1
			if enemy.global_position.distance_to(ball) < CLOSE_M:
				close += 1
			if enemy.global_position.distance_to(ball) < STRIKE_M:
				within += 1
			var kind := String(enemy.get("kind")) if enemy.get("kind") != null else ""
			if kind != "":
				kinds[kind] = int(kinds.get(kind, 0)) + 1
	var row := {"t": snappedf(_t, 0.1), "row": "s", "stage": run.stage, "flow": flow.state_name(), "st": snappedf(run.stage_time, 0.1),
		"hp": snappedf(run.hp, 0.1), "max": snappedf(run.max_hp, 0.1), "armour": snappedf(run.mass / run.scrap_per_hp, 0.1),
		"speed": snappedf(speed, 0.1), "top": snappedf(_fast, 0.1), "m": snappedf(_far, 0.1), "air": snappedf(_air, 0.01),
		"at": [snappedf(ball.x, 0.1), snappedf(ball.y, 0.1), snappedf(ball.z, 0.1)], "near": near, "close": close, "within": within, "kinds": kinds,
		"kills": _kills, "hits": _hits, "taken": snappedf(_taken, 0.1), "heft": snappedf(run.heft(), 0.01), "class": run.heft_class(),
		"parts": run.parts.size(), "panels": run.panels.size(), "scrap": run.scrap, "cogs": run.cogs,
		"tree": _game.player.tree.picks.size(), "fight": flow.big_fight_on(), "paused": _game.get_tree().paused,
		"place": _place()}
	row.merge(_danger.second())
	if flow.in_play():
		row["punch"] = snappedf(flow.punch_now(), 0.1)
		if is_instance_valid(flow.warden):
			row["left"] = snappedf(flow.warden_integrity(), 0.01)
	if flow.big_fight_on():
		row["crowd"] = _crowd(ball, flow.warden)
	_words(row)
	_store(row)


# One entry for each machine within CROWD_M of the ball in a big fight: how far it stands from the Warden.
func _crowd(ball: Vector3, warden) -> Array:
	var heart: Vector3 = warden.global_position if is_instance_valid(warden) else ball
	var out := []
	for enemy in _game.get_tree().get_nodes_in_group("enemy"):
		if enemy != warden and enemy is Node3D and enemy.is_inside_tree() and enemy.global_position.distance_to(ball) < CROWD_M:
			var off: Vector3 = enemy.global_position - heart
			out.append(roundi(Vector2(off.x, off.z).length()))
	return out


# Words the player could read this second: lines not seen in the second before.
func _words(row: Dictionary) -> void:
	var now := {}
	_collect(_game, now)
	if _game.hud != null:
		var reading: Dictionary = _game.hud.objective_reading()
		if String(reading.get("words", "")) != "":
			row["goal"] = String(reading["words"])
		var toast := String(_game.hud.toast_on_screen())
		if toast != "":
			now[toast] = true
	var fresh := []
	for text in now:
		if not _said.has(text):
			fresh.append(text)
	_said = now
	row["lines"] = now.size()
	if not fresh.is_empty():
		row["new"] = fresh


func _collect(node: Node, out: Dictionary) -> void:
	for child in node.get_children():
		if child is CanvasLayer and not child.visible:
			continue
		if child is CanvasItem and not child.visible:
			continue
		if child is Label or child is RichTextLabel:
			var text: String = (child.get_parsed_text() if child is RichTextLabel else child.text).strip_edges()
			if text.count(" ") >= 1 and child.modulate.a > 0.1:
				out[text] = true
		if child is Node3D and not (child is Label3D) and child.get_child_count() > 400:
			continue
		_collect(child, out)


func _note(id: String, args: Array) -> void:
	if id == "player_hit":
		_hits += 1
		_taken += float(args[0])
	if id in FIRSTS or id == "world_fact":
		var what: String = id if args.is_empty() or id in ["slammed", "mounted", "grapple_fired", "vault_kicked"] else id + ":" + String(args[0] if id == "world_fact" else args[args.size() - 1] if id == "enemy_spawned" else args[0])
		if _seen.has(what):
			return
		_seen[what] = true
	var kept := []
	for value in args:
		if value is Object:
			continue
		kept.append([snappedf(value.x, 0.1), snappedf(value.y, 0.1), snappedf(value.z, 0.1)] if value is Vector3 else value)
	_file.store_line(JSON.stringify({"t": snappedf(_t, 0.1), "row": id, "stage": _game.run.stage, "args": kept}))


func _heard0(id: String) -> void:
	_note(id, [])


func _heard1(a, id: String) -> void:
	_note(id, [a])


func _heard2(a, b, id: String) -> void:
	_note(id, [a, b])


func _heard3(a, b, c, id: String) -> void:
	_note(id, [a, b, c])


func _heard4(a, b, c, d, id: String) -> void:
	_note(id, [a, b, c, d])


func _heard5(a, b, c, d, e, id: String) -> void:
	_note(id, [a, b, c, d, e])


func _heard6(a, b, c, d, e, f, id: String) -> void:
	_note(id, [a, b, c, d, e, f])
