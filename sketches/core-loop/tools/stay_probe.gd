extends "res://tools/bot_run.gd"

# One bot run through one park with a set number of steps raised at its place to stay (stay_place.gd), for a side by
# side of what a step costs and pays. Writes stay.ndjson into --out.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/stay_probe.gd -- \
#     --out=<dir> --seeds=1 --policy=completionist --from-stage=5 --stages=5 --stay=3

const StayPlace := preload("res://src/world/stay_place.gd")
const FIRST_S := 8.0
const GAP_S := 6.0
const NEAR_M := 45.0
const SAMPLE_TICKS := 30

var _row := {}
var _last_hp := 0.0
var _stage := 0


func _physics_process(delta: float) -> bool:
	var over: bool = super(delta)
	if _game == null or _driver == null or _game.run == null:
		return over
	if _row.is_empty():
		_begin()
	if _game.flow.in_stage() and _game.run.stage == _stage:
		_watch(delta)
	return over


func _begin() -> void:
	_stage = int(_settings.get("from-stage", "1"))
	_last_hp = _game.run.hp
	_row = {"stage": _stage, "seed": _seeds[_index], "asked": int(_settings.get("stay", "0")), "steps": 0, "seconds": 0.0,
		"hp_max": _game.run.max_hp, "hp_low": _game.run.hp, "hp_lost": 0.0, "near_sum": 0.0, "near_max": 0, "samples": 0,
		"kills": 0, "jobs": 0, "pot": 0, "parts": {}, "panels": 0, "cores": 0, "warden_s": null, "died": false}
	var bus = _game.events
	bus.part_gained.connect(func(_id: String, source: String):
		if _here():
			_row.parts[source] = int(_row.parts.get(source, 0)) + 1)
	bus.panel_gained.connect(func(_id, _count, _at, _jackpot):
		if _here():
			_row.panels += 1)
	bus.core_gained.connect(func(_source, _at, _count):
		if _here():
			_row.cores += 1)
	bus.enemy_killed.connect(func(_kind, _at, _scrap):
		if _here():
			_row.kills += 1)
	bus.activity_done.connect(func(_id, _at):
		if _here():
			_row.jobs += 1)
	bus.player_died.connect(func(): _row.died = true)
	bus.beacon_unsealed.connect(func(_n):
		if _here():
			_row.warden_s = snappedf(_row.seconds, 0.1))


func _here() -> bool:
	return _game != null and _game.run.stage == _stage


func _place() -> Node3D:
	for child in _game.world.get_children():
		if child is StayPlace:
			return child
	return null


func _watch(delta: float) -> void:
	if _row.warden_s != null:
		return
	_row.seconds += delta
	var place = _place()
	if place != null and place.step < _row.asked and _row.seconds >= FIRST_S + GAP_S * place.step:
		place.raise()
	if place != null:
		_row.steps = maxi(_row.steps, place.step)
		_row.pot = maxi(_row.pot, place.pot.size())
	var hp: float = _game.run.hp
	_row.hp_lost += maxf(0.0, _last_hp - hp)
	_row.hp_low = minf(_row.hp_low, hp)
	_last_hp = hp
	if _ticks % SAMPLE_TICKS == 0:
		var ball: Vector3 = _game.player.shown_position()
		var near := 0
		for enemy in get_nodes_in_group("enemy"):
			if enemy is Node3D and enemy.get("kind") != "warden" and enemy.global_position.distance_to(ball) <= NEAR_M:
				near += 1
		_row.near_sum += near
		_row.near_max = maxi(_row.near_max, near)
		_row.samples += 1


func _before_game_free() -> void:
	_row.near_mean = snappedf(_row.near_sum / maxf(1.0, _row.samples), 0.01)
	_row.erase("near_sum")
	_row.erase("samples")
	for key in ["seconds", "hp_low", "hp_lost"]:
		_row[key] = snappedf(_row[key], 0.1)
	_row.outcome = _results[-1].outcome
	_game.codex.append_line(_out.path_join("stay.ndjson"), JSON.stringify(_row))
	print("stay_probe: ", JSON.stringify(_row))
