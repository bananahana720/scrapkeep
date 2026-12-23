extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const RunState := preload("res://src/core/run_state.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const T := preload("res://tests/support/t.gd")

# A hunted pair (build/hunts.gd) is found, never dealt. Every pilot over 20 run seeds takes a
# starting card, picks up the first half, then takes everything the first park can deal: stock laid
# out before the pickup and every kind of roll after it. The run must reach the second park with
# the hole open and the pair asleep. Once the guard is met the next shelf sells the missing half,
# both halves wake the pair, and what the pair grows into waits for the next park. The missing half
# takes no sold place on the shelf, and leaves it when the pair closes. The other trick of the
# pair's maker still wakes on any two of its parts, but not on just the pair.
# Planted: with the guard already met the same sweep does deal the missing half, and stock that
# holds it before the pickup is caught.
# smoke: timeout=240s

const PAIR := "wrecking_ball"
const SEEDS := 20
const ROLLS := 12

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
	_shelf_follows()
	_saved_cards()
	_next_park()
	_game.free()
	quit(_t.verdict())
	return true


func _table() -> void:
	for pair_id in Hunts.ROWS:
		var pair := Hunts.halves(pair_id)
		_t.check("%s is two known parts only its own pair wakes" % pair_id, pair[0] != pair[1] and Synergies.pair_only(pair_id)
			and pair.all(func(id): return Parts.has(id) and Hunts.pair_of(id) == pair_id), "%s" % [pair])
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
	_build.shop.stocked_for = []
	_opened.clear()
	_locked.clear()


func _stock() -> Array:
	var shop = _build.shop
	var out: Array = []
	for entry in shop.shelf + shop.tri_terminal + ([shop.top] if not shop.top.is_empty() else []):
		out.append(entry["part_id"])
	for key in _build.economy.stock:
		out.append_array(_build.economy.stock[key])
	for fab in _build.fabricators.records():
		out.append(fab["part_id"])
	return out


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
		out.append(_build.fabricators.add_at(Vector3.ZERO, Vector3.FORWARD, "")["part_id"])
		out.append(_build.fabricators.roll_press_target(held, 1))
	out.append_array(Parts.offer_pool(def.id, ItemGen.RARITIES))
	return out


func _arrives_with_a_hole() -> void:
	var dealt: Array = []
	var awake: Array = []
	var shut: Array = []
	var stocked_before := 0
	var leaks_when_met := 0
	var runs := 0
	for def in ClassDef.all():
		for s in SEEDS:
			_begin(def, hash(["hunt", s]))
			_run.start_pick = {"options": StartPicks.draw(def.id, _run.run_seed, 0), "rerolls_left": 0, "taken": ""}
			_run.take_start_pick(s % StartPicks.OFFERED)
			_build.shop.enter()
			# Planted in every kind of stock, as a deal made before the pickup may hold it.
			_build.shop.shelf[0]["part_id"] = _second
			_build.shop.tri_terminal[0]["part_id"] = _second
			_build.economy.stock["planted"] = [_second, "long_barrel"]
			_build.fabricators.clear()
			_build.fabricators.add_at(Vector3.ZERO, Vector3.FORWARD, _second)
			stocked_before += _stock().count(_second)
			_run.add_part(_first, "test")
			var got := _stock() + _rolls(def, _run.run_seed)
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
	_t.check("planted: the stock did hold the missing half before the pickup", stocked_before >= runs * 4, "%d in %d runs" % [stocked_before, runs])
	_t.check("nothing in the first park deals the missing half", dealt.is_empty(), "%d runs dealt it %s" % [dealt.size(), dealt.slice(0, 3)])
	_t.check("the ball reaches the second park without waves", awake.is_empty(), "%s" % [awake.slice(0, 3)])
	_t.check("the hole is open, once, in every run", shut.is_empty(), "%s" % [shut.slice(0, 3)])
	_t.eq("planted: with the guard met the same rolls do deal it", leaks_when_met, runs)
	_begin(ClassDef.all()[0], 3)
	_t.check("a run with neither half is dealt both", _first in Parts.offer_pool("pylon_engineer", ["common"]) and _second in Parts.offer_pool("pylon_engineer", ["common"]), "")


func _guard_met() -> void:
	_begin(ClassDef.all()[0], 11)
	_build.shop.enter()
	_run.add_part(_first, "test")
	_run.enter_stage(2)
	_t.eq("the guard's park still withholds it", Parts.withheld(), [_second])
	_run.meet_guard(PAIR)
	_run.meet_guard(PAIR)
	_t.check("the shelf already laid out sells the missing half", _build.shop.shelf.any(func(entry): return entry["part_id"] == _second and not entry["sold"]), "%s" % [_build.shop.shelf])
	_run.enter_stage(3)
	_run.hunts_met.clear()
	_build.shop.enter()
	_t.check("the next park sells it whether or not the guard was met", Parts.withheld().is_empty()
		and _build.shop.shelf.any(func(entry): return entry["part_id"] == _second), "%s" % [_build.shop.shelf])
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


# The second park's shelf, laid out with the hole open and one thing on it bought.
func _shelf_with_a_gap() -> Array:
	_begin(ClassDef.all()[0], 13)
	_run.add_part(_first, "test")
	_run.enter_stage(2)
	_build.shop.enter()
	_run.cogs = 100000
	_t.check("something is bought from the shelf", _build.shop.buy(0)["ok"], "%s" % [_build.shop.shelf])
	return _build.shop.shelf.duplicate(true)


func _shelf_follows() -> void:
	var before := _shelf_with_a_gap()
	_run.meet_guard(PAIR)
	var shelf: Array = _build.shop.shelf
	_t.check("the missing half takes the first place still for sale", shelf[0] == before[0] and before[0]["sold"]
		and shelf[1]["part_id"] == _second and not shelf[1]["sold"], "%s" % [shelf])
	_run.add_part(_second, "guard")
	_t.eq("the pair closes, and the shelf is as before", _build.shop.shelf, before)
	_shelf_with_a_gap()
	for entry in _build.shop.shelf:
		entry["sold"] = true
	before = _build.shop.shelf.duplicate(true)
	_run.meet_guard(PAIR)
	_t.eq("a shelf sold out stays sold out", _build.shop.shelf, before)
	_shelf_with_a_gap()
	_run.meet_guard(PAIR)
	_t.check("bought from the shelf, it closes the pair and its place is sold", _build.shop.buy(1)["ok"] and _build.shop.shelf[1]["part_id"] == _second
		and _build.shop.shelf[1]["sold"] and Hunts.missing(PAIR, _run.parts) == "", "%s" % [_build.shop.shelf])


# A card saved with a part its list has lost must still show three things that can be taken.
func _saved_cards() -> void:
	for def in ClassDef.all():
		_begin(def, 5)
		_run.start_pick = {"options": [_second, "cogs", "core"], "rerolls_left": 1, "taken": ""}
		_run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
		_run.restore()
		_t.check("%s is dealt a fresh starting card" % def.id, _run.start_pick_options().size() == StartPicks.OFFERED
			and _run.start_pick_options().all(func(id): return not StartPicks.row(def.id, id).is_empty()), "%s" % [_run.start_pick_options()])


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
