# PLANT --plant-empty-promise -> [a job to the outer rooms is offered only where the draw placed one]
extends SceneTree
# smoke: solo timeout=420s (six park graphs prepared, then a park game entering stages 1 to 6)

const T := preload("res://tests/support/t.gd")
const Modifier := preload("res://src/world/events/stage_modifier.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const Graph := preload("res://src/world/park/park_graph.gd")
const Map := preload("res://src/world/park/park_map.gd")
const Park := preload("res://src/core/park_defs.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const ActivityView := preload("res://src/world/activity_view.gd")
const LaunchCard := preload("res://src/ui/launch_card.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const BallState := preload("res://src/movement/ball_state.gd")

# The complete unmodified layout of run seeds 0..3 on each park's own graph and room library.
# The layout of each of the first four seeds, and the park's ground and road graph ("ground") they were drawn on.
# The Dam, the Sinkhole, the Islands and the Crown were rebuilt from 26 December to 1 January: with their files of
# 25 December the same rules still drew the layouts stored then. If a layout differs and the ground does not, the rules
# for drawing have changed. If the ground differs too and was meant to, take the values that the failed checks print.
const GOLDEN := {
	1: {"ground": "11f118498edc5d84", "seeds": ["2b3588bb86ec0b9e", "5eedd3ea6a859c9e", "98580c1b4c064c31", "1dcf44d220dc3908"]},
	2: {"ground": "52ea6a689e63b0ea", "seeds": ["f77034ed615be000", "dd92eefffaf69866", "09008e0c23d7870d", "4bb587c5de6357b2"]},
	3: {"ground": "8ed227e119cdb6fa", "seeds": ["5dfbc8bc76519cca", "25d4ffa1a052c6d3", "01ef9234b1b7f0db", "261123890fcb6410"]},
	4: {"ground": "bc191ec2c9ffefef", "seeds": ["a7fcffc45eca41cd", "f029b86f002eca6e", "c30d97e118f39491", "769e34bcf99aeb92"]},
	5: {"ground": "a628683955f4b92b", "seeds": ["50728196c8bbee7a", "cf1947b73f283bfa", "20e646ad84349647", "4d973df74d67a427"]},
	6: {"ground": "ea5e36d59848c081", "seeds": ["3b0d99577fa75d12", "7acbdfa3fc8345a8", "590aa8224a866a28", "1365ec762b3f314f"]},
}
const PICK_SEEDS := 2000
const DRAW_SEEDS := 16
const PROMISE_SEEDS := 400
# The Sinkhole, whose draw most often finds no room.
const FAR_STAGE := 4
const ALONE_SEEDS := 300
const RUN_SEEDS := [3, 11, 29]
const H := 0.05
const TICKS := 600

var t := T.new("stage_modifier_test")


## The parks, as the job's pick asks for them.
class Terrain extends RefCounted:
	var maps := []

	func map_for(stage: int):
		return maps[stage - 1]


class Intent extends RefCounted:
	var brake_held := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--runtime-only" in OS.get_cmdline_user_args():
		await _runtime()
		quit(t.verdict())
		return
	_rows()
	_picks()
	for stage in range(1, Park.COUNT + 1):
		_draws(stage)
	_promises()
	_handling()
	await _runtime()
	quit(t.verdict())


# Every park, every run seed whose roll points to the outer rooms: the offer stands with a room and falls without one.
# Audit Flare, which only lights up signs, also stands with a trading place off the road. The same holds
# after the draw went through a save, and nothing is offered before the rooms are drawn.
func _promises() -> void:
	var terrain := Terrain.new()
	for stage in range(1, Park.COUNT + 1):
		terrain.maps.append(Map.new("res://src/world/park/%s.json" % Park.of(stage).map))
	var Run = load("res://src/core/run_state.gd")
	var broken := []
	var changed := []
	var early := []
	var kept := 0
	var dropped := 0
	var by_trade := 0
	for stage in range(1, Park.COUNT + 1):
		var map = terrain.map_for(stage)
		if not Modifier.has_far_rooms(map):
			continue
		var graph = Graph.read("res://assets/park/%s/graph.bin" % map.park.map)
		var prepared: Dictionary = PocketDraw.prepare_world(graph, map)
		var trade_pool := Trade.candidates(graph, map)
		for s in PROMISE_SEEDS:
			var run = Run.new()
			run.stage = stage
			run.run_seed = s
			var row := Modifier.rolled(run, terrain, stage)
			if not row.get("far", false):
				continue
			if not Modifier.for_stage(run, terrain, stage).is_empty():
				early.append([stage, s])
			var trade := Trade.stage_site(graph, map, run, 78000, trade_pool)
			var rooms: Array = PocketDraw.stage_sites(graph, map, run, 78000, trade, prepared, row, true)
			var perches: Array = PocketDraw.stage_vertical_caches(run, stage).duplicate(true)
			# A trading place off the road has a sign of its own, and nothing else that such a job asks for.
			var off_road: bool = not trade.is_empty() and prepared.from_line[trade.node] > PocketDraw.VERTICAL_CACHE_MAX_FROM_LINE_M
			var stands: bool = not rooms.is_empty() or (off_road and String(row.id) == "audit_flare")
			var offered := row if T.plant_active("--plant-empty-promise") else Modifier.for_stage(run, terrain, stage)
			if offered != (row if stands else {}):
				broken.append([stage, s, row.id, rooms.size(), off_road])
			kept += int(stands)
			dropped += int(not stands)
			by_trade += int(stands and rooms.is_empty())
			run.pocket_draw_cache = PocketDraw.from_doc(JSON.parse_string(JSON.stringify(PocketDraw.to_doc(run.pocket_draw_cache))))
			var again: Array = PocketDraw.stage_sites(graph, map, run, 78000, trade, prepared, Modifier.rolled(run, terrain, stage), true)
			if again != rooms or PocketDraw.stage_vertical_caches(run, stage) != perches or (offered != Modifier.for_stage(run, terrain, stage) and not T.plant_active("--plant-empty-promise")):
				changed.append([stage, s, row.id])
	t.check("a job to the outer rooms is offered only where the draw placed one", broken.is_empty() and kept > 0 and dropped > 0,
		"%d kept, %d of them by a trading place alone, %d dropped, wrong %s" % [kept, by_trade, dropped, broken.slice(0, 6)])
	t.check("a trading place alone keeps the job that lights up its sign", by_trade > 0)
	t.check("the job, its rooms and its caches agree again after loading", changed.is_empty(), str(changed.slice(0, 6)))
	t.check("no job to the outer rooms is offered before they are drawn", early.is_empty(), str(early.slice(0, 6)))


func _rows() -> void:
	var ids := {}
	for row in Modifier.ROWS:
		ids[row.id] = true
		t.check("%s carries only allowed effect keys" % row.id, Modifier.valid(row))
		t.check("%s caption fits the card (at most 8 words in its line)" % row.id, String(row.line).split(" ", false).size() <= 8)
		# The memo voice never costs the read: the line still ends on what the stage does, the right way round.
		var effect := "edges."
		if row.has("count_scale"):
			effect = "More pockets." if float(row.count_scale) > 1.0 else "Fewer pockets."
		elif row.has("sight_scale"):
			effect = "Beacons read far." if float(row.sight_scale) > 1.0 else "Beacons read near."
		t.check("%s line ends on what the stage does" % row.id, String(row.line).ends_with(effect), String(row.line))
		# The card draws its line unwrapped, so the longest it can carry (a cursed run's line beside
		# the stage's) has to sit inside the 1600-wide view with a margin.
		var pair: String = Modifier.caption(Modifier.CURSE) + "  /  " + Modifier.caption(row)
		var pair_w: float = UiDraw.width(pair, LaunchCard.LINE_FONT)
		t.check("%s line fits the card beside the cursed line" % row.id, pair_w <= 1600.0 * 0.85, "%.0f px: %s" % [pair_w, pair])
	t.check("the cursed line fits the card too", String(Modifier.CURSE.line).split(" ", false).size() <= 8)
	# W1-75: a stage with no modifier carries a nominal Foreman memo, never a blank card. Each fits
	# beside the cursed line, names no condition (no "Word:" before it), and the seed picks it.
	var nominal := {}
	for line in Modifier.NOMINAL:
		t.check("nominal memo '%s' fits in 8 words" % line, String(line).split(" ", false).size() <= 8)
		t.check("nominal memo '%s' names no condition" % line, not Modifier.ROWS.any(func(r): return String(line).begins_with(String(r.word))))
		var with_curse: String = Modifier.caption(Modifier.CURSE) + "  /  " + String(line)
		t.check("nominal memo '%s' fits beside the cursed line" % line, UiDraw.width(with_curse, LaunchCard.LINE_FONT) <= 1600.0 * 0.85)
	for seed_n in 64:
		for stage in range(1, 7):
			nominal[Modifier.memo(seed_n, stage, {})] = true
	t.check("every nominal memo comes from the list", nominal.keys().all(func(m): return Modifier.NOMINAL.has(m)), str(nominal.keys()))
	t.eq("64 seeds over six stages show every nominal memo", nominal.size(), Modifier.NOMINAL.size())
	t.check("the same seed and stage keep the same memo", Modifier.memo(7, 2, {}) == Modifier.memo(7, 2, {}))
	t.check("a rolled modifier's memo is its caption", Modifier.memo(7, 2, Modifier.ROWS[0]) == Modifier.caption(Modifier.ROWS[0]))
	t.eq("row ids are unique", ids.size(), Modifier.ROWS.size())
	t.check("world-effect overlays name WORLD-FX.md kinds", Modifier.ROWS.all(func(row): return String(row.get("fx", "")) in ["", "plenty", "scarce", "hidden"]))
	var planted := {"id": "slick", "word": "Slick", "line": "x", "friction": 0.1}
	t.check("planted handling key is rejected", not Modifier.valid(planted))


# 2,000 run seeds per stage, three authored sites as every park map has.
func _picks() -> void:
	var seen := {}
	var hits := 0
	var rolls := 0
	var deterministic := true
	var in_cap := true
	var dam_hits := 0
	for stage in range(1, Park.COUNT + 1):
		for s in PICK_SEEDS:
			var row := Modifier.pick(s, stage, 3)
			deterministic = deterministic and row == Modifier.pick(s, stage, 3)
			# The dam has four authored sites, one over stage 1's count: it rolls all the same.
			if stage == 1 and not Modifier.pick(s, stage, 4).is_empty():
				dam_hits += 1
			rolls += 1
			if row.is_empty():
				continue
			hits += 1
			seen[row.id] = true
			var n := Modifier.slots(row, stage, 3)
			in_cap = in_cap and n >= 1 and n + 3 <= Modifier.CAP and n <= Modifier.max_slots(stage, 3)
			if row.has("count_scale"):
				in_cap = in_cap and n != Modifier.base_slots(stage, 3)
	t.eq("the first park keeps four drawn slots", Modifier.base_slots(1, 4), Modifier.MIN_DRAWN)
	t.check("the dam rolls a modifier at the same rate", absf(float(dam_hits) / PICK_SEEDS - Modifier.CHANCE) <= 0.04, "%d of %d" % [dam_hits, PICK_SEEDS])
	t.eq("normal routes have four slots until the crown adds a fifth", range(1, Park.COUNT + 1).map(func(stage): return Modifier.base_slots(stage, 3)), [4, 4, 4, 4, 4, 5])
	t.check("same seed and stage pick the same row", deterministic)
	t.check("authored and drawn rooms share the cap on every row", in_cap)
	var rate := float(hits) / rolls
	t.check("modifier rate near %.2f on stages 1 to 6" % Modifier.CHANCE, absf(rate - Modifier.CHANCE) <= 0.04, "rate %.3f over %d" % [rate, rolls])
	t.eq("every row is picked somewhere", seen.size(), Modifier.ROWS.size())


func _row(id: String) -> Dictionary:
	for row in Modifier.ROWS:
		if row.id == id:
			return row
	return {}


func _draw(prepared: Dictionary, map, stage: int, s: int, trade: Dictionary, modifier := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([78000, s, stage, "pocket_draw"])
	return PocketDraw.draw_for_world(prepared, map, stage, rng, trade, [], modifier)


func _draws(stage: int) -> void:
	var map = Map.new("res://src/world/park/%s.json" % Park.of(stage).map)
	var graph = Graph.read("res://assets/park/%s/graph.bin" % map.park.map)
	if not t.check(map.park.map + " graph loads", graph != null):
		return
	var prepared: Dictionary = PocketDraw.prepare_world(graph, map)
	var trade_pool := Trade.candidates(graph, map)
	var authored: int = Modifier.authored(map)
	var Run = load("res://src/core/run_state.gd")
	var identical := true
	var sight_same := true
	var counts := {"base": 0, "surplus": 0, "lean": 0}
	var cap_ok := true
	var far_ok := true
	var far_sum := 0.0
	var far_n := 0
	var base_sum := 0.0
	var base_n := 0
	var docs_ok := true
	var price_ok := true
	var ordered := true
	var reachable := true
	var far_set := {}
	for spot in Modifier.far_anchors(prepared):
		far_set[spot.node] = true
	var ground := (FileAccess.get_sha256("res://src/world/park/%s.json" % map.park.map)
		+ FileAccess.get_sha256("res://assets/park/%s/graph.bin" % map.park.map)).sha256_text().left(16)
	var told := "the same ground" if ground == GOLDEN[stage].ground else "new ground %s" % ground
	for s in 4:
		var run = Run.new()
		run.stage = stage
		run.run_seed = s
		var drawn := HashingContext.new()
		drawn.start(HashingContext.HASH_SHA256)
		drawn.update(var_to_bytes(_draw(prepared, map, stage, s, Trade.stage_site(graph, map, run, 78000, trade_pool))))
		t.eq("stage %d, seed %d, on %s: the complete layout is the stored one" % [stage, s, told], drawn.finish().hex_encode().left(16), GOLDEN[stage].seeds[s])
	for s in DRAW_SEEDS:
		var run = Run.new()
		run.stage = stage
		run.run_seed = s
		var trade := Trade.stage_site(graph, map, run, 78000, trade_pool)
		var before := _draw(prepared, map, stage, s, trade)
		var off := _draw(prepared, map, stage, s, trade, {})
		identical = identical and var_to_bytes(before) == var_to_bytes(off)
		for id in ["floodlit", "blackout"]:
			sight_same = sight_same and var_to_bytes(_draw(prepared, map, stage, s, trade, _row(id))) == var_to_bytes(before)
		var normal_count: int = before.sites.size() + before.vertical_caches.size()
		counts.base += normal_count
		cap_ok = cap_ok and normal_count == Modifier.base_slots(stage, authored) and normal_count + authored <= Modifier.CAP
		for spec in before.sites:
			base_sum += prepared.from_line[spec.node]
			base_n += 1
		for id in ["surplus", "lean"]:
			var row := _row(id)
			var drawn := _draw(prepared, map, stage, s, trade, row)
			var count: int = drawn.sites.size() + drawn.vertical_caches.size()
			counts[id] += count
			var richer := drawn if id == "surplus" else before
			var leaner := before if id == "surplus" else drawn
			ordered = ordered and (count > normal_count if id == "surplus" else count < normal_count)
			ordered = ordered and leaner.sites.all(func(room): return richer.sites.has(room))
			ordered = ordered and leaner.vertical_caches.all(func(v): return richer.vertical_caches.has(v))
			var spent := 0
			for site in drawn.sites:
				spent += PocketDraw.cost(site.interior)
			price_ok = price_ok and drawn.metrics.remaining_credits >= 0 and spent + drawn.metrics.remaining_credits == drawn.metrics.initial_credits
			for cache in drawn.vertical_caches:
				reachable = reachable and (graph.flags(cache.node) & Graph.LINE) == 0 and cache.from_line >= 16.0 and cache.from_line <= 42.0 and cache.hook.y > cache.at3.y
			cap_ok = cap_ok and count == Modifier.slots_in(map, row, stage) and count + authored <= Modifier.CAP
			var cached = Run.new()
			cached.stage = stage
			cached.run_seed = s
			PocketDraw.stage_sites(graph, map, cached, 78000, trade, prepared, row, true)
			var doc: Dictionary = JSON.parse_string(JSON.stringify(PocketDraw.to_doc(cached.pocket_draw_cache)))
			docs_ok = docs_ok and PocketDraw.validate_doc(doc, stage) == ""
			cached.pocket_draw_cache = PocketDraw.from_doc(doc)
			var rooms := PocketDraw.stage_sites(graph, map, cached, 78000, trade, prepared, row, true)
			docs_ok = docs_ok and rooms == drawn.sites and PocketDraw.stage_vertical_caches(cached, stage) == drawn.vertical_caches
		var far := _draw(prepared, map, stage, s, trade, _row("far_haul"))
		for spec in far.sites:
			far_ok = far_ok and far_set.has(spec.node)
			far_sum += prepared.from_line[spec.node]
			far_n += 1
	var label := "stage %d %s" % [stage, map.park.map]
	t.check(label + ": no modifier and an empty modifier produce identical bytes", identical)
	t.check(label + ": sight rows leave the draw byte-identical", sight_same)
	t.check(label + ": each slot holds one room or cache and the whole park respects the cap", cap_ok)
	t.check(label + ": every room and perch returns after a JSON save", docs_ok)
	t.check(label + ": only rooms that fit consume credit", price_ok)
	t.check(label + ": adding supplies keeps every room and cache and adds a destination", ordered)
	t.check(label + ": caches stand off the road within hook range", reachable)
	if Modifier.slots_in(map, _row("surplus"), stage) > Modifier.base_slots(stage, authored):
		t.check(label + ": Surplus Yard draws more pockets", counts.surplus > counts.base, "%d against %d over %d seeds" % [counts.surplus, counts.base, DRAW_SEEDS])
	if Modifier.slots_in(map, _row("lean"), stage) < Modifier.base_slots(stage, authored):
		t.check(label + ": Lean Haul draws fewer pockets", counts.lean < counts.base, "%d against %d" % [counts.lean, counts.base])
	if Modifier.has_far_rooms(map):
		t.check(label + ": Far Haul pockets sit only on the farthest anchors", far_ok and far_n > 0, "%d pockets, %d far anchors of %d" % [far_n, far_set.size(), prepared.anchors.size()])
	else:
		var promised := range(PICK_SEEDS).any(func(s): return Modifier.pick(s, stage, authored, true, null, false).get("far", false))
		t.check(label + ": a park without outer rooms never promises them", far_set.is_empty() and not promised, "%d far anchors" % far_set.size())
	if base_n > 0 and far_n > 0:
		t.check(label + ": Far Haul pockets sit farther off the line", far_sum / far_n > base_sum / base_n, "mean %.0f m against %.0f m" % [far_sum / far_n, base_sum / base_n])
	print("%s: pockets over %d seeds base %d, surplus %d, lean %d, far %d" % [label, DRAW_SEEDS, counts.base, counts.surplus, counts.lean, far_n])


func _snapshot(tuning) -> Dictionary:
	var out := {}
	for spec in Tuning.SPECS:
		out[spec.key] = tuning.f(spec.key)
	return out


# The ball stepped 600 ticks beside each row's application (a beacon view scaled and the dam's draw
# re-run with the row) matches the run with no row, and the movement tuning is unchanged.
func _handling() -> void:
	var map = Map.new("res://src/world/park/%s.json" % Park.of(2).map)
	var graph = Graph.read("res://assets/park/%s/graph.bin" % map.park.map)
	var prepared: Dictionary = PocketDraw.prepare(graph, map) if graph != null else {}
	var off := _step({}, map, prepared)
	for row in Modifier.ROWS:
		var on := _step(row, map, prepared)
		t.check("%s changes no handling over %d ticks" % [row.id, TICKS], on.trace == off.trace and on.tuning_same,
			"off %s on %s" % [str(off.trace.back()), str(on.trace.back())])


func _step(row: Dictionary, map, prepared: Dictionary) -> Dictionary:
	var tuning = Tuning.new()
	var before := _snapshot(tuning)
	var ball := BallState.new()
	ball.velocity = Vector3(12.0, 0.0, 4.0)
	ball.grounded = true
	var intent := Intent.new()
	var view := ActivityView.new()
	view.build("cracked_cache", 10.0)
	var pos := Vector3.ZERO
	var trace := []
	for i in TICKS:
		if i == 1 and not row.is_empty():
			view.set_sight(float(row.get("sight_scale", 1.0)))
			if not prepared.is_empty():
				_draw(prepared, map, 2, 0, {}, row)
		ball.velocity += Rules.resistance(ball, tuning, intent, H)
		pos += ball.velocity * H
		trace.append([ball.velocity, pos])
	view.free()
	return {"trace": trace, "tuning_same": _snapshot(tuning) == before}


func _expected(game, s: int, stage: int) -> Dictionary:
	var map = game.ctx.terrain.map_for(stage)
	return Modifier.pick(s, stage, Modifier.authored(map), true, null, Modifier.has_far_rooms(map))


# A park game enters stages 1 to 6 for three run seeds. On every entry the activities' applied row
# equals the pick, the stage's note says its memo (the caption, or a nominal Foreman line when none
# rolled), and no card comes up by itself, neither at the entry nor on the launch before it. A retry keeps the row.
func _runtime() -> void:
	var Game = load("res://src/game.gd")
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.run_store_path = "user://stage-modifier-test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.run_store_path))
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	game.world.set_physics_process(false)
	game.flow.set_physics_process(false)
	game.player.set_physics_process(false)
	game.player.set_frozen(true)
	game.camera.set_physics_process(false)
	game.presentation.process_mode = Node.PROCESS_MODE_DISABLED
	var acts = game.world.activities
	acts.set_physics_process(false)
	var hud = game.hud
	var entries := 0
	var shown_ok := 0
	var applied := 0
	var quiet_ok := true
	var drawn_ok := true
	var world_ok := true
	var world_cards := 0
	for s in RUN_SEEDS:
		game.run.run_seed = s
		game.run.pocket_draw_cache = {}
		for stage in range(1, Park.COUNT + 1):
			var expected := _expected(game, s, stage)
			hud.launch_card.visible = false
			game.flow.enter_stage(stage, Vector3.ZERO, false)
			await physics_frame
			quiet_ok = quiet_ok and not hud.launch_card.visible
			var here: Dictionary = game.run.pocket_draw_cache.get(str(stage), {})
			if expected.get("far", false) and here.sites.is_empty() and not (expected.id == "audit_flare" and here.trade_off_road):
				expected = {}
			hud.show_stage_note(stage)
			if stage == game.ctx.stages.first_of(game.ctx.stages.world_of(stage)):
				world_ok = world_ok and hud.launch_card.line == Modifier.memo(s, stage, expected)
				world_cards += 1
			entries += 1
			var card_line: String = hud.launch_card.line if hud.launch_card.showing() else "<no card>"
			var ok: bool = acts.stage_modifier == expected and card_line == Modifier.memo(s, stage, acts.stage_modifier)
			shown_ok += int(ok)
			if not ok:
				print("seed %d stage %d: applied %s, expected %s, card %s / %s" % [s, stage, str(acts.stage_modifier.get("id", "")), str(expected.get("id", "")), hud.launch_card.title, card_line])
			if not expected.is_empty():
				applied += 1
				if expected.has("sight_scale"):
					for site in acts.sites.filter(func(x): return x.drawn):
						drawn_ok = drawn_ok and is_equal_approx(site.view.word_reach, ActivityView.WORD_REACH * float(expected.sight_scale))
			var next := stage + 1
			if next <= game.ctx.stages.last_of(game.ctx.stages.world_of(stage)):
				hud.launch_card.visible = false
				hud._on_launched(Vector3.ZERO)
				quiet_ok = quiet_ok and not hud.launch_card.visible
	t.eq("every stage's note says the applied modifier", shown_ok, entries)
	t.check("the runtime saw modifiers applied", applied > 0, "%d of %d entries" % [applied, entries])
	t.check("no card comes up by itself on the way into a park or at its start (first_words_test has when)", quiet_ok)
	t.check("sight rows scale the drawn beacons", drawn_ok)
	t.check("a new world's note says its first stage's modifier from entry", world_ok and world_cards > 0, "%d world cards" % world_cards)
	await _far_jobs(game)
	await _trade_alone(game)
	# Seed 29 stage 5 draws Floodlit (printed by the loop above when it differs).
	game.run.run_seed = 29
	game.run.pocket_draw_cache = {}
	game.flow.enter_stage(5, Vector3.ZERO, false)
	await physics_frame
	var kept: Dictionary = acts.stage_modifier.duplicate(true)
	t.check("the retry case has a modifier", not kept.is_empty())
	game.flow.retry_stage()
	await physics_frame
	t.eq("a retry keeps the stage's modifier", acts.stage_modifier, kept)
	await _curse(game)
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://stage-modifier-test.json"))


# In the game: the launch before the park says nothing about the outer rooms, and the park's note offers the job when a
# room stands, or never names it when the draw placed none. Continue draws from the save and offers the same.
func _far_jobs(game) -> void:
	var acts = game.world.activities
	var hud = game.hud
	var s: int = range(PROMISE_SEEDS).filter(func(n): return _expected(game, n, FAR_STAGE).get("far", false))[0]
	game.run.run_seed = s
	for stands in [true, false]:
		# A draw without a room is rare, so it comes as a save holds it.
		game.run.pocket_draw_cache = {} if stands else PocketDraw.from_doc({str(FAR_STAGE): {"sites": []}})
		game.run.stage = FAR_STAGE - 1
		hud.launch_card.visible = false
		game.events.launched.emit(Vector3.ZERO)
		var quiet: bool = not hud.launch_card.visible
		game.flow.enter_stage(FAR_STAGE, Vector3.ZERO, false)
		await physics_frame
		var row := _expected(game, s, FAR_STAGE) if stands else {}
		var label := "seed %d, %s" % [s, "a room stands" if stands else "no room stands"]
		t.eq(label + ": so it is in the park", not game.run.pocket_draw_cache[str(FAR_STAGE)].sites.is_empty(), stands)
		t.check(label + ": the park carries the job only with its room", acts.stage_modifier == row, str(acts.stage_modifier.get("id", "none")))
		hud.show_stage_note(FAR_STAGE)
		t.eq(label + ": the stage's note says the same", hud.launch_card.line, Modifier.memo(s, FAR_STAGE, row))
		t.check(label + ": nothing at launch promised it", quiet)
		game.run.pocket_draw_cache = PocketDraw.from_doc(JSON.parse_string(JSON.stringify(PocketDraw.to_doc(game.run.pocket_draw_cache))))
		game.flow.enter_stage(FAR_STAGE, Vector3.ZERO, false)
		await physics_frame
		t.check(label + ": the same after loading", acts.stage_modifier == row)


# In a few games the trading place takes the only outer spot. A line that speaks of beacons is then about its sign.
func _trade_alone(game) -> void:
	var acts = game.world.activities
	var found := 0
	for stage in range(1, Park.COUNT + 1):
		var map = game.ctx.terrain.map_for(stage)
		if not Modifier.has_far_rooms(map) or found > 0:
			continue
		var graph = Graph.read("res://assets/park/%s/graph.bin" % map.park.map)
		var prepared: Dictionary = PocketDraw.prepare_world(graph, map)
		var pool := Trade.candidates(graph, map)
		for s in range(100, 100 + ALONE_SEEDS):
			var row := _expected(game, s, stage)
			if found > 0 or not row.has("sight_scale"):
				continue
			game.run.run_seed = s
			game.run.pocket_draw_cache = {}
			game.run.stage = stage
			game.run.trade_memory = Trade.memory()
			var trade := Trade.stage_site(graph, map, game.run, game.ctx.rng.seed, pool)
			if trade.is_empty() or not PocketDraw.stage_sites(graph, map, game.run, game.ctx.rng.seed, trade, prepared, row, true).is_empty():
				continue
			# Beside the road it is no outer place, and a job that points there falls away.
			if row.get("far", false) and prepared.from_line[trade.node] <= PocketDraw.VERTICAL_CACHE_MAX_FROM_LINE_M:
				continue
			game.run.pocket_draw_cache = {}
			game.run.trade_memory = Trade.memory()
			game.flow.enter_stage(stage, Vector3.ZERO, false)
			await physics_frame
			var trades: Array = acts.sites.filter(func(site): return site.rule.finishes == "trade")
			found = trades.size()
			t.check("with no drawn room, %s still changes how far a sign is read" % row.word, found > 0 and acts.sites.all(func(site): return not site.drawn)
				and trades.all(func(site): return is_equal_approx(site.view.word_reach, ActivityView.WORD_REACH * float(row.sight_scale))),
				"stage %d seed %d, %s" % [stage, s, trades.map(func(site): return site.view.word_reach)])
	t.check("a game without a drawn room was tried", found > 0)


# Taking a curse pocket's deal turns the run cursed: its card goes up at once, the build clock's
# tags carry "curse" for the music, and later stages' notes carry the cursed line. A retry rewinds
# the stage's trade memory, so a curse taken in the retried stage is undone with it.
func _curse(game) -> void:
	var run = game.run
	var hud = game.hud
	t.check("a fresh run is not cursed", not run.cursed() and not game.build.clock.tags().has(Modifier.CURSE.id))
	var offer := {"stage": run.stage, "family": "risk", "interior_id": "curse_counter", "curse": true, "sacrifice": false}
	run.trade_memory.seen.append(offer)
	t.check("seeing a curse offer does not curse the run", not run.cursed())
	run.trade_memory.decisions[str(run.stage)] = true
	hud.launch_card.visible = false
	await process_frame
	await physics_frame
	t.check("taking the deal curses the run", run.cursed())
	t.check("the Cursed Run card goes up when the deal is taken", hud.launch_card.showing() and hud.launch_card.title == Modifier.CURSE.word,
		"card '%s'" % hud.launch_card.title)
	t.check("the build clock's tags carry curse for the music", game.build.clock.tags().has(Modifier.CURSE.id), str(game.build.clock.tags()))
	hud.launch_card.visible = false
	hud.show_stage_note(6)
	t.check("a later stage's note carries the cursed line", hud.launch_card.line.begins_with(Modifier.caption(Modifier.CURSE)), "line '%s'" % hud.launch_card.line)
	game.flow.retry_stage()
	await physics_frame
	t.check("a retry rewinds a curse taken in that stage", not run.cursed() and not game.build.clock.tags().has(Modifier.CURSE.id))
