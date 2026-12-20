extends "res://tools/bot_run.gd"


var _hooked: Object = null
var _ledger: FileAccess = null
var _last := {}
var _econ := ""
var _emitted := 0
var _pick_rng := RandomNumberGenerator.new()
var _snap := {}
var _healed := 0.0
var _max_grown := 0.0


func _row(kind: String, extra := {}) -> void:
	if _ledger == null or _game == null:
		return
	var r: Dictionary = _state()
	r["kind"] = kind
	r.merge(extra)
	_ledger.store_line(JSON.stringify(r))


func _state() -> Dictionary:
	var run = _game.run
	return {"t": snappedf(run.run_time, 0.01), "stage": run.stage,
		"cogs": run.cogs, "scrap": run.scrap, "mass": snappedf(run.mass, 0.1), "hp": snappedf(run.hp, 0.1),
		"max_hp": snappedf(run.max_hp, 0.1), "cores": run.bonus_cores, "parts": run.parts.size(),
		"panels": run.panels.size(), "tree": run.tree_picks.size(), "relics": run.relics.size(),
		"heft": run.heft_class(), "hp_healed": snappedf(_healed, 0.1), "max_hp_grown": snappedf(_max_grown, 0.1)}


func _physics_process(delta: float) -> bool:
	var over := super(delta)
	if _game != null and _game != _hooked and _game.events != null:
		_hook()
	if _game != null and _game == _hooked and _game.run != null:
		_watch()
		if _econ == "minmax":
			_choose()
			if _driver.policy != "completionist":
				_use_station()
	if _game == null and _ledger != null:
		_snap["kind"] = "end"
		_ledger.store_line(JSON.stringify(_snap))
		_ledger.close()
		_ledger = null
	return over


func _hook() -> void:
	_hooked = _game
	_last = {}
	_healed = 0.0
	_max_grown = 0.0
	_econ = String(_settings.get("econ", "none"))
	_pick_rng.seed = hash(["econ", _seeds[_index]])
	_ledger = FileAccess.open(_out.path_join("econ-%d.ndjson" % _seeds[_index]), FileAccess.WRITE)
	var ev = _game.events
	ev.cogs_collected.connect(func(a, _t): _emitted += a; _row("cogs+", {"amount": a}))
	ev.part_gained.connect(func(p, s): _row("part+", {"part": p, "source": s}))
	ev.core_gained.connect(func(s, _at, c): _row("core+", {"source": s, "count": c}))
	ev.panel_gained.connect(func(p, _c, _at, j): _row("panel+", {"panel": p, "jackpot": j}))
	ev.scrap_lost.connect(func(a, _at, _t, c): _row("scrap-", {"amount": a, "cause": c}))
	ev.stage_entered.connect(func(i, retry): _row("stage", {"index": i, "retry": retry}))
	ev.tree_offered.connect(_on_tree_offered)


func _watch() -> void:
	var run = _game.run
	var now := {"cogs": run.cogs, "hp": run.hp, "max_hp": run.max_hp}
	if not _last.is_empty():
		var gained: int = now["cogs"] - _last["cogs"]
		if gained > _emitted:
			_row("cogs+", {"amount": gained - _emitted, "source": "unsignalled"})
		elif gained < 0 and _emitted == 0:
			_row("cogs-", {"amount": -gained})
		var grown: float = maxf(0.0, now["max_hp"] - _last["max_hp"])
		var hp_gain: float = now["hp"] - _last["hp"]
		_max_grown += grown
		if hp_gain > 0.0:
			_healed += maxf(0.0, hp_gain - grown)
	_emitted = 0
	_last = now
	_snap = _state()


func _on_tree_offered(_class_id: String, depth: int, choices: Array) -> void:
	if _econ != "minmax" or choices.is_empty():
		return
	var choice: String = choices[_pick_rng.randi() % choices.size()]
	if _game.player.tree.pick(choice):
		_row("tree+", {"node": choice, "depth": depth})


func _choose() -> void:
	var run = _game.run
	if run.stage == 1 and run.has_method("start_pick_options") and run._start_pick_open() and run._stage_entered:
		var options: Array = run.start_pick_options()
		var pick := -1
		for want in ["core", "part"]:
			for i in options.size():
				var is_part: bool = String(options[i]) not in ["cogs", "core"]
				if pick < 0 and ((want == "core" and options[i] == "core") or (want == "part" and is_part)):
					pick = i
		if pick < 0:
			pick = 0
		var id := String(options[pick])
		if run.take_start_pick(pick):
			_row("start_pick", {"id": id, "options": options})
