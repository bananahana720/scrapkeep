extends SceneTree
# smoke: timeout=240s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const RunState := preload("res://src/core/run_state.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const Util := preload("res://tools/alpha_gate/probe_util.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")

# A hunted pair (build/hunts.gd) is found, never dealt. Every pilot over 20 run seeds takes a
# starting card, picks up the first half, then takes everything the first park can deal: a rack hung
# before the pickup, one hung after it and every kind of roll. The run must reach the second park with
# the hole open and the pair asleep. No half hangs on a rack by chance. Once the guard is met the
# missing half takes the first part hook that still sells,
# on one rack of the park; a rack sold out stays so, the last hook keeps its repair or cell, Continue
# hangs it again, and when the pair closes the part it stood in for comes back. A rack changes only
# while the ball is far off, and never a piece that still swings. The gift may offer a first half and
# never the missing one, and what hangs there stays and is what one gets, a second gift rack or not. The other trick of the pair's maker still
# wakes on any two of its parts, but not on just the pair.
# Planted: with the guard already met the same rolls do deal the missing half.

const PAIR := "wrecking_ball"
const SEEDS := 20
const ROLLS := 12
const RACK_AT := Vector2(-62.0, -70.0)

var _t := T.new("hunt_rules_test")
var _game
var _run
var _build
var _ticks := 0
var _opened: Array = []
var _locked: Array = []
var _first := ""
var _second := ""


func _initialize() -> void:
	_first = Hunts.halves(PAIR)[0]
	_second = Hunts.halves(PAIR)[1]
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.flow.press_start()
		_game.flow.choose_class(0)
		_run = _game.run
		_build = _game.ctx.build
		_game.events.hunt_opened.connect(func(pair_id: String): _opened.append(pair_id))
		_game.events.hunt_locked.connect(func(pair_id: String): _locked.append(pair_id))
		return false
	if _ticks < 12:
		return false
	_table()
	_exact()
	_arrives_with_a_hole()
	_guard_met()
	_rack_follows()
	_rack_continues()
	_two_racks()
	_gift()
	_next_park()
	_game.free()
	quit(_t.verdict())
	return true


func _table() -> void:
	for pair_id in Hunts.ROWS:
		var pair := Hunts.halves(pair_id)
		_t.check("%s is two known parts only its own pair wakes" % pair_id, pair[0] != pair[1] and Synergies.pair_only(pair_id)
			and pair.all(func(id): return Parts.has(id) and Hunts.pair_of(id) == pair_id), "%s" % [pair])
		var twins: Array = Parts.ids().filter(func(id): return pair.any(func(half): return id != half and _build.racks.alike(id, half)))
		_t.eq("no other part looks like a half of %s on a rack" % pair_id, twins, [])
		for def in ClassDef.all():
			_t.check("%s starting card holds no half of %s" % [def.id, pair_id],
				not StartPicks.ids_for(def.id).any(func(id): return id in pair), "%s" % [StartPicks.ids_for(def.id)])


func _awake(held: Array) -> Array:
	return Synergies.active(Parts.maker_counts(held), held)


# Fleet Surplus makes fourteen parts of the default pool. All of them but one half leave the pair asleep.
func _exact() -> void:
	var maker: String = Synergies.ROWS[PAIR]["maker"]
	var others: Array = Parts.ids().filter(func(part_id): return Parts.maker_of(part_id) == maker and part_id != _second)
	_t.check("the pair sleeps on every other part of its maker", others.size() > 10 and _first in others and not PAIR in _awake(others), "%d parts" % others.size())
	_t.eq("its own two wake the pair and nothing else", _awake([_first, _second]), [PAIR])
	var plain: Array = others.filter(func(part_id): return part_id != _first)
	var two_plain: Array = []
	for i in plain.size():
		if _awake([plain[i], plain[(i + 1) % plain.size()]]) != ["glacier_hull"]:
			two_plain.append(plain[i])
	_t.eq("any two others of the maker wake its other trick", two_plain, [])
	_t.eq("one half and another part wake it too", [_awake([_first, plain[0]]), _awake([_second, plain[0]])], [["glacier_hull"], ["glacier_hull"]])
	_t.eq("the pair and a third part wake both", _awake([_first, _second, plain[0]]), [PAIR, "glacier_hull"])
	_t.eq("each part is named as the one that wakes them", [Parts.completed_by(_second, [_first]), Parts.completed_by(plain[0], [_first]),
		Parts.completed_by(plain[0], [_first, _second]), Parts.completed_by(plain[1], [_first, plain[0]])], [PAIR, "glacier_hull", "glacier_hull", ""])
	_t.check("another maker still wakes on any two of its parts", "shrapnel_bloom" in Synergies.active({"redjaw": 2}, ["cross_split", "spring_shims"]), "")
	_t.eq("the first half alone wakes nothing", _awake([_first]), [])


func _begin(def: Resource, run_seed: int) -> void:
	_run.begin(def)
	_run.run_seed = run_seed
	_run.parts.clear()
	_run.enter_stage(1)
	_build.recompute()
	_build.racks.clear()
	_opened.clear()
	_locked.clear()


func _hang(stage: int):
	_build.racks.lay_out(null, stage)
	return _build.racks.hang_shop(_game.ctx.terrain.drop_point(RACK_AT.x, RACK_AT.y, 0.0), Vector3.BACK, stage)


# One tick of the racks with the ball `away` from this one. A whole ball keeps the cell on the last hook.
func _tick(rack, away: float) -> void:
	_run.hp = _run.max_hp
	_build.racks.step(rack.global_position + Vector3(0.0, 1.05, away), Vector3.ZERO, 0.0)


func _far(rack) -> void:
	_tick(rack, HookRacks.CHANGE_M + 5.0)


func _ids(rack) -> Array:
	return rack.hooks.map(func(hook) -> String: return hook.ware.id)


func _rows(rack) -> Array:
	return rack.hooks.map(func(hook: HookRacks.Hook) -> Dictionary: return hook.ware.to_doc())


func _buy(hook) -> bool:
	_run.cogs = 100000
	Util.ram_hook(_game, hook)
	return hook.part == null or hook.spent


# Everything a park rolls once the first half is on the ball, by every road into the pool.
func _rolls(def: Resource, run_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var out: Array = []
	var held: Array = _run.parts
	for i in ROLLS:
		out.append_array(Parts.roll(rng, ["common"], def.id, held, 3))
		out.append_array(Parts.roll(rng, ["common", "rare"], def.id, held, 3))
		out.append_array(Parts.roll_for_stage(rng, ["common", "rare"], def.id, held, 3, 1))
		out.append_array(Parts.roll_high_impact(rng, ["common", "rare"], def.id, held, 2))
		out.append_array(Parts.floor_gate(rng, Parts.roll_gate(rng, Parts.gate_rarities(0), def.id, held, 2, 1), def.id, held))
		out.append(StakeDevices.make_offer("trade_chest", 1, "cogs", _run, rng)["win"])
	out.append_array(Parts.offer_pool(def.id, ItemGen.RARITIES))
	return out


func _arrives_with_a_hole() -> void:
	var dealt: Array = []
	var awake: Array = []
	var shut: Array = []
	var hung: Array = []
	var leaks_when_met := 0
	var runs := 0
	for def in ClassDef.all():
		for s in SEEDS:
			_begin(def, hash(["hunt", s]))
			_run.start_pick = {"options": StartPicks.draw(def.id, _run.run_seed, 0), "rerolls_left": 0, "taken": ""}
			_run.take_start_pick(s % StartPicks.OFFERED)
			hung.append_array(_ids(_hang(1)) + _ids(_hang(2)))
			_run.add_part(_first, "test")
			hung.append_array(_ids(_build.racks.racks[0]) + _ids(_hang(1)))
			var got := _rolls(def, _run.run_seed)
			got.append(Parts.without_withheld([_second], def.id, _run.parts, s)[0])
			if _second in got or "" in got:
				dealt.append("%s seed %d" % [def.id, s])
			for part_id in got:
				if not part_id in _run.parts and part_id != "":
					_run.parts.append(part_id)
			_build.recompute()
			if PAIR in _build.active_synergies() or _build.has_transformer(PAIR):
				awake.append("%s seed %d" % [def.id, s])
			if Hunts.missing(PAIR, _run.parts) != _second or _opened != [PAIR] or not _locked.is_empty():
				shut.append("%s seed %d: %s %s" % [def.id, s, _opened, _locked])
			_run.parts.assign([_first])
			_run.hunts_met[PAIR] = true
			leaks_when_met += 1 if _second in _rolls(def, _run.run_seed) else 0
			_run.hunts_met.clear()
			runs += 1
	_t.eq("seven pilots over %d seeds" % SEEDS, runs, 7 * SEEDS)
	_t.check("no rack hangs a half by chance", hung.size() == runs * 12 and not _first in hung and not _second in hung,
		"%d hooks, %d and %d halves" % [hung.size(), hung.count(_first), hung.count(_second)])
	_t.check("nothing in the first park deals the missing half", dealt.is_empty(), "%d runs dealt it %s" % [dealt.size(), dealt.slice(0, 3)])
	_t.check("the ball reaches the second park without waves", awake.is_empty(), "%s" % [awake.slice(0, 3)])
	_t.check("the hole is open, once, in every run", shut.is_empty(), "%s" % [shut.slice(0, 3)])
	_t.eq("planted: with the guard met the same rolls do deal it", leaks_when_met, runs)
	_begin(ClassDef.all()[0], 3)
	_t.check("a run with neither half is dealt both", _first in Parts.offer_pool("pylon_engineer", ["common"]) and _second in Parts.offer_pool("pylon_engineer", ["common"]), "")


func _guard_met() -> void:
	_begin(ClassDef.all()[0], 11)
	_run.add_part(_first, "test")
	_run.enter_stage(2)
	_t.eq("the guard's park still withholds it", Parts.withheld(), [_second])
	_run.enter_stage(3)
	_t.check("the next park sells it whether or not the guard was met", Parts.withheld().is_empty() and _second in _ids(_hang(3)), "%s" % [_ids(_build.racks.racks[0])])
	_run.enter_stage(2)
	_run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	_run.meet_guard(PAIR)
	_run.add_part(_second, "test")
	_t.check("both halves wake the pair, and lock once", _build.has_transformer(PAIR) and _locked == [PAIR] and _opened == [PAIR], "%s %s" % [_opened, _locked])
	_run.add_part(_second, "test")
	_t.eq("a second copy locks nothing", _locked, [PAIR])
	_run.restore()
	_build.recompute()
	_t.check("the park begun again: hole open, guard back, no waves", Hunts.missing(PAIR, _run.parts) == _second and Parts.withheld() == [_second]
		and not _build.has_transformer(PAIR), "%s" % [_run.parts])


# The second park's rack, hung with the hole open and the guard ahead.
func _rack_with_a_hole(run_seed: int):
	_begin(ClassDef.all()[0], run_seed)
	_run.add_part(_first, "test")
	_run.enter_stage(2)
	return _hang(2)


func _rack_follows() -> void:
	var rack = _rack_with_a_hole(13)
	var before := _rows(rack)
	_far(rack)
	_t.eq("a hole alone changes nothing", _rows(rack), before)
	_run.meet_guard(PAIR)
	_tick(rack, HookRacks.CHANGE_M - 5.0)
	_t.eq("nor does the guard, while the ball is near the rack", _rows(rack), before)
	rack.hooks[0].spin = Vector2(1.0, 0.0)
	_far(rack)
	_t.eq("nor while the piece still swings", _rows(rack), before)
	rack.hooks[0].spin = Vector2.ZERO
	_far(rack)
	_t.eq("then the missing half takes the first hook", _ids(rack), [_second, before[1]["id"], before[2]["id"]])
	_t.eq("it costs what its tier costs", rack.price(rack.hooks[0].ware), rack.price(HookRacks.Ware.new(HookRacks.Ware.Kind.PART, _second)))
	_run.add_part(_second, "guard")
	_tick(rack, HookRacks.CHANGE_M - 5.0)
	_t.eq("the pair closes, and near the ball it still hangs", _ids(rack)[0], _second)
	_far(rack)
	_t.eq("from afar the rack is as before", _rows(rack), before)

	rack = _rack_with_a_hole(13)
	_t.check("the first piece is bought", _buy(rack.hooks[0]), "%s" % [_run.parts])
	_run.meet_guard(PAIR)
	_far(rack)
	_t.check("a sold hook stays sold, and the next one takes the half", _ids(rack) == [before[0]["id"], _second, before[2]["id"]]
		and (rack.hooks[0].part == null or rack.hooks[0].spent), "%s" % [_ids(rack)])
	_t.check("bought from the rack, it closes the pair and its hook is sold", _buy(rack.hooks[1]) and Hunts.missing(PAIR, _run.parts) == ""
		and rack.hooks[1].part == null and _locked == [PAIR], "%s %s" % [_run.parts, _locked])
	_far(rack)
	_t.check("and stays sold", rack.hooks[1].part == null and _ids(rack)[1] == _second, "%s" % [_ids(rack)])

	rack = _rack_with_a_hole(13)
	_t.check("both pieces are bought", _buy(rack.hooks[0]) and _buy(rack.hooks[1]), "%s" % [_run.parts])
	_run.meet_guard(PAIR)
	_far(rack)
	_t.eq("a rack sold out stays sold out, and its last hook as it was", _rows(rack), before)


func _rack_continues() -> void:
	var rack = _rack_with_a_hole(13)
	var before := _ids(rack)
	_run.meet_guard(PAIR)
	_far(rack)
	var kept = JSON.parse_string(JSON.stringify(_build.racks.as_it_stands()))
	var run: RunState = _run
	# An older save holds more in a row, and the whole row of the part it stands in for.
	var old := {"kind": "part", "id": _second, "tier": 1, "fits": "", "instead_of": {"kind": "part", "id": before[0], "tier": 1, "fits": ""}}
	for row: Dictionary in [kept["racks"][0]["hooks"][0]["row"], old]:
		var _gone := run.remove_part(_second)
		kept["racks"][0]["hooks"][0]["row"] = row
		_build.racks.lay_out(null, 2)
		_build.racks.stand_as_left(kept)
		_t.eq("Continue hangs the half again", _ids(_build.racks.racks[0]), [_second] + before.slice(1))
		_run.add_part(_second, "guard")
		_far(_build.racks.racks[0])
		_t.eq("and the part it stood in for still comes back", _ids(_build.racks.racks[0]), before)
	kept["racks"][0]["hooks"][0]["row"]["instead_of"] = {"id": "nothing"}
	_build.racks.lay_out(null, 2)
	_build.racks.stand_as_left(kept)
	_t.eq("a rack kept with a broken row is not hung", _build.racks.racks.size(), 0)


# A park may have a second selling rack. The two never show the same piece.
func _two_racks() -> void:
	var one = _rack_with_a_hole(13)
	var two = _build.racks.hang_shop(one.global_position + Vector3(40.0, 0.0, 0.0), Vector3.BACK, 2)
	_run.meet_guard(PAIR)
	_far(one)
	_far(two)
	_t.eq("the half hangs on one of two racks", (_ids(one) + _ids(two)).count(_second), 1)
	var kept_out: String = one.hooks[0].ware.instead_of
	var three = _build.racks.hang_shop(one.global_position + Vector3(80.0, 0.0, 0.0), Vector3.BACK, 2)
	_t.check("and nobody sells the part it stands in for", kept_out != "" and not kept_out in _ids(two) + _ids(three), "%s of %s" % [kept_out, _ids(three)])


func _gift() -> void:
	var def: Resource = ClassDef.all()[0]
	for held: String in ["", _second, _first]:
		_begin(def, 17)
		var offered := [_first, "cogs", _second]
		_run.start_pick = {"options": offered.duplicate(), "rerolls_left": 0, "taken": ""}
		if held != "":
			_run.add_part(held, "test")
		var missing := Hunts.missing(PAIR, _run.parts)
		var rack = _build.racks.hang_gift(_game.ctx.terrain.drop_point(RACK_AT.x, RACK_AT.y, 0.0), Vector3.BACK, 1)
		var hung := _ids(rack)
		_t.check("the gift with %s held: three different things, never the missing half, the rest as drawn" % (held if held != "" else "neither"),
			hung.size() == 3 and hung.all(func(id): return hung.count(id) == 1 and not StartPicks.row(def.id, id).is_empty())
			and (missing == "" or not missing in hung) and hung == _run.start_pick_options()
			and offered.all(func(id): return id == missing or id in hung), "%s" % [hung])
	_begin(def, 17)
	_run.start_pick = {"options": [_first, "cogs", "core"], "rerolls_left": 0, "taken": ""}
	var standing = _build.racks.hang_gift(_game.ctx.terrain.drop_point(RACK_AT.x, RACK_AT.y, 0.0), Vector3.BACK, 1)
	_run.add_part(_second, "test")
	_far(standing)
	_t.eq("a gift that hangs already stays as it is", _ids(standing), [_first, "cogs", "core"])
	var second = _build.racks.hang_gift(standing.global_position + Vector3(40.0, 0.0, 0.0), Vector3.BACK, 1)
	_t.check("a second gift rack, hung after the other half was found, does without the missing one",
		not _first in _ids(second) and _ids(second).size() == 3 and _ids(standing)[0] == _first, "%s beside %s" % [_ids(second), _ids(standing)])
	Util.ram_hook(_game, standing.hooks[0])
	_t.eq("the first rack still gives what hangs on it", [_run.start_pick["taken"], _run.part_count(_first)], [_first, 1])
	Util.ram_hook(_game, second.hooks[0])
	_t.eq("and the run has had its one gift", _run.parts.size(), 2)


func _next_park() -> void:
	_begin(ClassDef.all()[0], 21)
	_run.add_part(_first, "test")
	_run.add_part(_second, "test")
	var grown: String = Synergies.evolutions_ready(_run.parts)[0]
	_t.check("the lock grants nothing else", not grown in _run.parts and _run.parts.size() == 2, "%s" % [_run.parts])
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	_t.eq("the next park brings what the pair grows into, once", _run.part_count(grown), 1)
	_game.flow.retry_stage()
	_t.eq("and again when that park begins again, still once", _run.part_count(grown), 1)
