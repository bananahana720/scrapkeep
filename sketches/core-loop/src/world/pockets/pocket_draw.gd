extends RefCounted

const Library := preload("res://src/world/pockets/pocket_library.gd")
const Graph := preload("res://src/world/park/park_graph.gd")
const Trade := preload("res://src/world/trade_pockets.gd")
const Placement := preload("res://src/world/park/park_placement.gd")
const Modifier := preload("res://src/world/events/stage_modifier.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const Secrets := preload("res://src/core/secrets.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const Stamps := preload("res://src/world/park/park_stamps.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const CREDITS := 150
const CHANCE := 0.25
const CACHE_HOOK_M := 12.0
const VERTICAL_CACHE_MIN_Y := 2.5
const VERTICAL_CACHE_GAP_M := 72.0
const CACHE_HALF := 8.0
const VERTICAL_CACHE_MIN_FROM_LINE_M := CACHE_HALF + Graph.STEP_M
const VERTICAL_CACHE_MAX_FROM_LINE_M := 42.0
const CREDITS_PER_SLOT := ceili(float(CREDITS) / Modifier.MIN_DRAWN)
const TIDY := ["park_dam", "park_flume"]
const LEVEL_M := 5.0
const TIDY_W2W3 := {
	"park_pit": 5.0,
	"park_sinkhole": 5.0,
	"park_islands": 8.5,
	"park_crown": 8.0,
}


static func _stages(stages = null) -> Variant:
	return stages if stages != null else load("res://src/core/park_defs.gd")


static func tidy_level_m(map_id: String, include_w2w3 := false) -> float:
	if map_id in TIDY:
		return LEVEL_M
	if include_w2w3 and TIDY_W2W3.has(map_id):
		return float(TIDY_W2W3[map_id])
	return -1.0


static func cost(entry: Dictionary) -> int:
	var side: float = Library.FOOTPRINTS[entry.footprint]
	return ceili(side * side / Library.FOOTPRINTS.small)

static func entries(map, world := 0) -> Array:
	var assigned := {}
	for spec in map.activity_sites:
		var entry := Library.for_site(map.park.map, spec.row)
		if not entry.is_empty():
			assigned[entry.id] = true
	var source: Array = Library.rows_for_world(world) if world > 0 else Library.rows()
	return source.filter(func(entry): return entry.kind != "trade" and not assigned.has(entry.id))


static func prepare_world(graph, map) -> Dictionary:
	return prepare(graph, map, true)

static func _path(graph, sources: PackedInt32Array, targets: PackedInt32Array) -> PackedInt32Array:
	var prev := PackedInt32Array()
	prev.resize(graph.node_count())
	prev.fill(-1)
	var end := {}
	for n in targets:
		end[n] = true
	var queue := sources.duplicate()
	for n in sources:
		prev[n] = n
	var head := 0
	while head < queue.size():
		var n := queue[head]
		head += 1
		if end.has(n):
			var out := PackedInt32Array([n])
			while prev[n] != n:
				n = prev[n]
				out.append(n)
			return out
		for e in range(graph.off[n], graph.off[n + 1]):
			var to: int = graph.to[e]
			if prev[to] < 0:
				prev[to] = n
				queue.append(to)
	return PackedInt32Array()

static func prepare(graph, map, include_w2w3 := false) -> Dictionary:
	var out := {"anchors": [], "fits": {}, "routes": PackedByteArray(), "from_line": PackedFloat32Array()}
	if not is_instance_valid(graph) or typeof(map) == TYPE_NIL or map.park.is_empty():
		return out
	var line := PackedInt32Array()
	var routes := PackedByteArray()
	routes.resize(graph.node_count())
	for n in graph.node_count():
		if int(graph.flags(n)) & Graph.LINE != 0:
			line.append(n)
			routes[n] = 1
	var index := Placement.Index.new(graph, map.park)
	var steps := {}
	for route in map.park.routes:
		var seq := Graph.route_sequence(route)
		for i in range(1, seq.size()):
			var key := [seq[i - 1], seq[i]]
			if not steps.has(key):
				steps[key] = _path(graph, index.place_nodes(seq[i - 1]), index.place_nodes(seq[i]))
			for n in steps[key]:
				routes[n] = 1
	out.routes = routes
	var from_line: PackedFloat32Array = graph.search(line)
	out.from_line = from_line
	var hazards := PackedInt32Array()
	for home in map.park.home_rows:
		hazards.append_array(index.row_nodes(home.site))
	for event in map.park.event_rows:
		if String(event.kind) in Placement.DESTRUCTIVE_EVENTS:
			hazards.append_array(index.row_nodes(event.site))
	for c in map.park.contraption_rows:
		if String(c.kind) in Placement.HAZARD_CONTRAPTIONS:
			hazards.append_array(graph.disc_nodes(Vector2(c.at[0], c.at[1]), float(c.get("radius", 0.0))))
	var hazard_out: PackedFloat32Array = graph.search(hazards, false, Placement.RING_M)
	var hazard_in: PackedFloat32Array = graph.search(hazards, true, Placement.RING_M)
	var doors := Trade.doors(map)
	var level_limit: float = tidy_level_m(String(map.park.map), include_w2w3)
	var tidy: bool = level_limit >= 0.0
	# A map can also be a plain Dictionary, without a trail.
	var scrap = map.get("scrap_trail")
	var trail: PackedVector2Array = scrap.get("points", PackedVector2Array()) if scrap is Dictionary else PackedVector2Array()
	var keep_out := []
	if tidy:
		for row in map.park.get("rescue_rows", []):
			keep_out.append({"at": Vector2(row.at[0], row.at[1]), "radius": Placement.RING_M})
		for at in secret_spots(String(map.park.map)):
			keep_out.append({"at": at, "radius": Placement.RING_M})
		for site in RogueDirector.read_sites(String(map.park.map)).get("miniboss_sites", []):
			keep_out.append({"at": Vector2(site.at[0], site.at[1]), "radius": float(site.radius_m)})  # gone-name-ok
	# A park without outer rooms seats its own only, also where its ground would have room for one more.
	for n in range(Graph.SIDE * Graph.SIDE if Modifier.has_far_rooms(map) else 0):
		var f: int = graph.flags(n)
		if f & Graph.DOOR_OK == 0 or f & (Graph.LINE | Graph.WARDEN | Graph.GUARDED | Graph.UNDER | Graph.DECK) != 0:
			continue
		if from_line[n] < Placement.DETOUR_MIN_M or from_line[n] > Placement.DETOUR_MAX_M:
			continue
		var p: Vector3 = graph.position(n)
		var at := Vector2(p.x, p.z)
		var sizes := {}
		var footprint_ok := {}
		for turn in 4:
			for size in Library.FOOTPRINTS:
				var half: float = float(Library.FOOTPRINTS[size]) * 0.5
				var door := at + Vector2(0, half).rotated(turn * PI * 0.5)
				var dn: int = graph.nearest(door)
				var df: int = graph.flags(dn)
				if df & (Graph.OPEN | Graph.DOOR_OK | Graph.SIGHT_OK) != (Graph.OPEN | Graph.DOOR_OK | Graph.SIGHT_OK) or df & (Graph.LINE | Graph.WARDEN | Graph.GUARDED | Graph.UNDER | Graph.DECK) != 0:
					continue
				var d_spawn: float = graph.d_spawn_node(dn)
				var d_landmark: float = graph.d_landmark_node(dn)
				if d_spawn < Placement.DOOR_SPAWN_M or d_landmark < Placement.DOOR_BEACON_M or d_spawn == INF or d_landmark == INF:
					continue
				if hazard_out[dn] <= Placement.RING_M or hazard_in[dn] <= Placement.RING_M:
					continue
				var box := Rect2(at - Vector2.ONE * half, Vector2.ONE * half * 2.0)
				if doors.any(func(d): return _box_distance(box, d.at) <= Placement.RING_M or door.distance_to(d.at) < float(d.get("apart", Placement.DOOR_DOOR_M))):
					continue
				if not footprint_ok.has(size):
					var fits: bool = map.play_rect.encloses(box)
					var low := INF
					var high := -INF
					for k in graph.box_nodes(box.position - Vector2.ONE * Graph.STEP_M, box.end + Vector2.ONE * Graph.STEP_M):
						var bits: int = graph.flags(k)
						if routes[k] == 1 or bits & Graph.OPEN == 0 or bits & (Graph.UNDER | Graph.DECK | Graph.GUARDED | Graph.WARDEN) != 0:
							fits = false
							break
						low = minf(low, graph.py[k])
						high = maxf(high, graph.py[k])
					if tidy:
						fits = fits and high - low <= level_limit and not keep_out.any(func(k): return _box_distance(box, k.at) <= float(k.radius))
					# Whoever follows the scrap must not run into a room.
					fits = fits and not _crossed(box.grow(Tuning.RADIUS * 2.0), trail)
					footprint_ok[size] = fits
				if footprint_ok[size]:
					sizes.get_or_add(size, []).append(turn)
		if not sizes.is_empty():
			out.anchors.append({"node": n, "at": at})
			out.fits[n] = sizes
	out.anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return from_line[int(a.node)] < from_line[int(b.node)])
	out["vertical_anchors"] = _cache_sites(graph, map, line, from_line, keep_out, doors)
	return out


static func _cache_sites(graph, map, line: PackedInt32Array, from_line: PackedFloat32Array, keep_out: Array, doors: Array) -> Array:
	# A deck node describes a route across a structure. It need not have any floor.
	# Set the loot on open ground and hang the grapple point above it.
	var occupied := PackedByteArray()
	occupied.resize(Graph.SIDE * Graph.SIDE)
	for row: Dictionary in Recipes.placed_rows(map.park):
		# Edge kits dress the boundary, leaving the landform open for caches.
		if row.has("edge_kit"):
			continue
		var patch := Stamps.frame(row)
		patch.length = float(patch.length) + CACHE_HALF * 2.0
		patch.width = float(patch.width) + CACHE_HALF * 2.0
		for n in graph.inside_nodes(patch):
			occupied[n] = 1
	var out := []
	var reach: float = Tuning.new().f("rope_range")
	for n in occupied.size():
		var dist := from_line[n]
		if occupied[n] or dist < VERTICAL_CACHE_MIN_FROM_LINE_M or dist > VERTICAL_CACHE_MAX_FROM_LINE_M:
			continue
		var spawn: float = graph.d_spawn_node(n)
		if not is_finite(spawn) or spawn < Placement.DOOR_SPAWN_M:
			continue
		var p: Vector3 = graph.position(n)
		var at := Vector2(p.x, p.z)
		var box := Rect2(at - Vector2.ONE * CACHE_HALF, Vector2.ONE * CACHE_HALF * 2.0)
		if not bool(map.play_rect.encloses(box)) or not _on_ground(graph, box):
			continue
		if keep_out.any(func(k): return _box_distance(box, k.at) <= float(k.radius)):
			continue
		if doors.any(func(d): return _box_distance(box, d.at if d is Dictionary else d) <= Placement.RING_M):
			continue
		var route: Vector3 = graph.position(graph.nearest_in(line, p))
		var approach := Vector2(route.x, route.z) - at
		var hook := p + Vector3.UP * CACHE_HOOK_M
		if approach.length() < VERTICAL_CACHE_MIN_FROM_LINE_M or hook.y - route.y < VERTICAL_CACHE_MIN_Y:
			continue
		if (route + Vector3.UP * Tuning.RADIUS).distance_to(hook) > reach:
			continue
		out.append({"node": n, "at": at, "at3": p, "from_line": dist, "face": approach.normalized(),
			"hook": hook})
	return out


static func _on_ground(graph, box: Rect2) -> bool:
	var low := INF
	var high := -INF
	for k in graph.box_nodes(box.position, box.end):
		var bits: int = graph.flags(k)
		if (bits & Graph.OPEN) == 0 or bits & (Graph.LINE | Graph.UNDER | Graph.GUARDED | Graph.WARDEN):
			return false
		low = minf(low, graph.py[k])
		high = maxf(high, graph.py[k])
	return high - low <= 2.0


static func _perches(prepared: Dictionary, seed_value: int, placed_sites: Array, trade: Dictionary, slots: int, stage: int, map) -> Array:
	# A tight terrace must fit the surplus set before we choose its
	# ordinary subset. Otherwise a centre hook can strand both ends.
	var needed := maxi(0, slots - placed_sites.size())
	var capacity := maxi(needed, Modifier.max_slots(stage, Modifier.authored(map)) - placed_sites.size())
	return _pick_perches(prepared, seed_value, placed_sites, trade, capacity).slice(0, needed)


static func _pick_perches(prepared: Dictionary, seed_value: int, placed_sites: Array, trade: Dictionary, slots: int) -> Array:
	var order: Array = prepared.get("vertical_anchors", []).duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "vertical"])
	var rooms: Array[Rect2] = []
	var taken := placed_sites.duplicate()
	if trade.has("at"):
		taken.append(trade)
	for site in taken:
		var size: float = Library.FOOTPRINTS[site.get("interior", {}).get("footprint", "small")]
		rooms.append(Rect2(site.at - Vector2.ONE * size * 0.5, Vector2.ONE * size))
	var out := []
	var nearby := []
	while not order.is_empty() and out.size() < slots:
		var index := rng.randi_range(0, order.size() - 1)
		var c: Dictionary = order[index]
		order[index] = order.back()
		order.pop_back()
		if rooms.any(func(room): return _box_distance(room, c.at) <= Placement.RING_M + CACHE_HALF):
			continue
		if out.any(func(p): return p.at.distance_to(c.at) < VERTICAL_CACHE_GAP_M):
			nearby.append(c)
			continue
		out.append(c)
	# Even a park with room anchors can run out of space after a trade.
	# Fill spare slots from safe hooks without overlapping cache footprints.
	for gap in [VERTICAL_CACHE_GAP_M * 0.5, CACHE_HALF * 2.0]:
		for candidate in nearby:
			if out.size() >= slots:
				return out
			if out.all(func(p): return p.at.distance_to(candidate.at) >= gap):
				out.append(candidate)
	if not nearby.is_empty() and out.size() < slots:
		# Replace one late pick with a pair of free neighbours.
		for i in range(out.size() - 1, -1, -1):
			var trial := out.duplicate()
			trial.remove_at(i)
			var free := nearby.filter(func(c):
				return c != out[i] and trial.all(func(p): return p.at.distance_to(c.at) >= CACHE_HALF * 2.0))
			for first in free:
				for second in free:
					if first.at.distance_to(second.at) >= CACHE_HALF * 2.0:
						out[i] = first
						out.append(second)
						return out
	return out


static func secret_spots(map_id: String) -> Array:
	var out := []
	for find in Secrets.FINDS.values():
		if String(find.map) == map_id:
			for spot in find.spots:
				out.append(Vector2(spot.at[0], spot.at[1]))
	for row in Secrets.all_rooms().values() + [Secrets.DOOR]:
		if String(row.map) == map_id:
			out.append(Vector2(row.at[0], row.at[1]))
	return out

static func _crossed(box: Rect2, line: PackedVector2Array) -> bool:
	var room := AABB(Vector3(box.position.x, -1.0, box.position.y), Vector3(box.size.x, 2.0, box.size.y))
	for i in range(1, line.size()):
		if room.intersects_segment(Vector3(line[i - 1].x, 0.0, line[i - 1].y), Vector3(line[i].x, 0.0, line[i].y)) is Vector3:
			return true
	return false

static func _box_distance(box: Rect2, at: Vector2) -> float:
	var nearest := Vector2(clampf(at.x, box.position.x, box.end.x), clampf(at.y, box.position.y, box.end.y))
	return nearest.distance_to(at)

static func _fits(prepared: Dictionary, entry: Dictionary, spot: Dictionary, placed: Array, trade: Dictionary) -> bool:
	if not spot.get("turn", 0) in prepared.fits.get(spot.node, {}).get(entry.footprint, []):
		return false
	var half: float = Library.FOOTPRINTS[entry.footprint] * 0.5
	var door: Vector2 = spot.at + Vector2(0, half).rotated(spot.get("turn", 0) * PI * 0.5)
	var box := Rect2(spot.at - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	if not trade.is_empty():
		var trade_half: float = Library.FOOTPRINTS[trade.interior.footprint] * 0.5
		var other := Rect2(trade.at - Vector2.ONE * trade_half, Vector2.ONE * trade_half * 2.0)
		if spot.node == trade.node or box.grow(Placement.RING_M).intersects(other, true) or door.distance_to(trade.at) < Placement.DOOR_DOOR_M + trade_half:
			return false
	for spec in placed:
		var other_door: Vector2 = spec.at + Vector2(spec.interior.entrances[0].at[0], spec.interior.entrances[0].at[1]).rotated(spec.get("turn", 0) * PI * 0.5)
		if door.distance_to(other_door) < Placement.DOOR_DOOR_M or _box_distance(box, other_door) <= Placement.RING_M:
			return false
	return true

static func _owned_pay(entry: Dictionary) -> Dictionary:
	var pay: Dictionary = load("res://src/world/activities.gd").RULES[entry.activity].pay.duplicate(true)
	if not pay.has("named") and not Placement._within(pay.rarities, Placement.PAY_ONLINE):
		pay.rarities = pay.rarities.filter(func(r): return r in Placement.PAY_FAR)
	return pay

static func _common_pay(entry: Dictionary) -> bool:
	var pay := _owned_pay(entry)
	return not Placement._within(Placement._pay(pay).rarities, Placement.PAY_FAR)


static func credits(slots: int) -> int:
	return CREDITS + maxi(0, slots - Modifier.MIN_DRAWN) * CREDITS_PER_SLOT


static func _choose(pool: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for entry in pool:
		total += float(entry.weight)
	var roll := rng.randf() * total
	for entry in pool:
		roll -= float(entry.weight)
		if roll < 0.0:
			return entry
	return pool.back()


static func draw(prepared: Dictionary, map, stage: int, rng: RandomNumberGenerator, trade := {}, anchors: Array = [], modifier := {}, world := 0, stages = null) -> Dictionary:
	var table = _stages(stages)
	var valid: bool = stage >= 1 and stage <= table.COUNT and map.park.map == table.of(stage).map
	var slots := Modifier.slots_in(map, modifier, stage) if valid else 0
	var budget := credits(slots)
	var metrics := {"initial_credits": budget, "remaining_credits": budget, "failed_placements": 0, "refunded_credits": 0, "chance_opportunities": 0, "chance_hits": 0, "anchors": prepared.anchors.size()}
	var placed := []
	var result := {"sites": placed, "metrics": metrics, "vertical_caches": []}
	if slots == 0:
		return result
	var pool := entries(map, world)
	var far_haul: bool = anchors.is_empty() and modifier.get("far", false)
	var chance := 1.0 if far_haul else CHANCE
	var candidates: Array = anchors if not anchors.is_empty() else prepared.anchors.duplicate()
	if far_haul:
		candidates = Modifier.far_anchors(prepared)
	elif anchors.is_empty() and rng.randi_range(0, 1) == 1:
		candidates.reverse()
	var far := -INF
	var perches: bool = modifier.get("vertical_caches", true) and not prepared.get("vertical_anchors", []).is_empty()
	var room_limit := maxi(1, slots - 1) if perches else slots
	while placed.size() < room_limit:
		var choices := pool.filter(func(e): return cost(e) <= metrics.remaining_credits and (not placed.is_empty() or not _common_pay(e)))
		if choices.is_empty():
			break
		# A richer shift keeps the ordinary route, then spends the surplus.
		var base_credit: int = metrics.remaining_credits - (budget - CREDITS)
		var standard := choices.filter(func(e): return cost(e) <= base_credit)
		var entry := _choose(standard if not standard.is_empty() else choices, rng)
		pool.erase(entry)
		var common := _common_pay(entry)
		var seeking := false
		for spot in candidates:
			var dist: float = prepared.from_line[spot.node]
			if common and dist >= far:
				continue
			if not seeking:
				metrics.chance_opportunities += 1
				if rng.randf() >= chance:
					continue
				metrics.chance_hits += 1
				seeking = true
			for turn in prepared.fits.get(spot.node, {}).get(entry.footprint, []):
				var candidate: Dictionary = spot.merged({"turn": turn})
				if not _fits(prepared, entry, candidate, placed, trade):
					continue
				placed.append(Library.site_spec(entry).merged(candidate).merged({"id": entry.activity, "drawn": true, "pay": _owned_pay(entry)}))
				metrics.remaining_credits -= cost(entry)
				far = maxf(far, dist)
				seeking = false
				break
			if not seeking:
				break
			metrics.failed_placements += 1
			metrics.refunded_credits += cost(entry)

	result.sites.sort_custom(func(a, b): return cost(a.interior) > cost(b.interior) or (cost(a.interior) == cost(b.interior) and a.interior.id < b.interior.id))
	if perches:
		result["vertical_caches"] = _perches(prepared, rng.seed, placed, trade, slots, stage, map)
	return result


static func draw_for_world(prepared: Dictionary, map, stage: int, rng: RandomNumberGenerator, trade := {}, anchors: Array = [], modifier := {}, stages = null) -> Dictionary:
	var table = _stages(stages)
	return draw(prepared, map, stage, rng, trade, anchors, modifier, table.world_of(stage), table)


static func stage_sites(graph, map, run, layout_seed: int, trade := {}, prepared := {}, modifier := {}, world_aware := false, stages = null) -> Array:
	var table = _stages(stages)
	if graph == null or map == null or map.park.is_empty() or run.stage < 1 or run.stage > table.COUNT or map.park.map != table.of(run.stage).map:
		return []
	var key := str(run.stage)
	var cached: Dictionary = run.pocket_draw_cache.get(key, {})
	if cached.has("vertical_caches"):
		return cached.sites.duplicate(true)
	var layout: Dictionary = prepared
	if layout.is_empty():
		layout = prepare_world(graph, map) if world_aware else prepare(graph, map)
	var draw_seed := hash([layout_seed, run.run_seed, run.stage, "pocket_draw"])
	# Farther from the road than any cache that hangs beside it.
	var trade_off_road: bool = not trade.is_empty() and layout.from_line[trade.node] > VERTICAL_CACHE_MAX_FROM_LINE_M
	# A saved entrance can predate a terrain rebuild. Keep the old roll only
	# if each room and its door still fit, otherwise draw from the same seed.
	if cached.has("sites") and cached.sites.all(func(site): return _fits(layout, site.interior, site, [], {})):
		# The perch stream never consumes a room roll.
		var slots := Modifier.slots_in(map, modifier, run.stage)
		cached["trade_off_road"] = trade_off_road
		cached["vertical_caches"] = _perches(layout, draw_seed, cached.sites, trade, slots, run.stage, map) if modifier.get("vertical_caches", true) else []
		return cached.sites.duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = draw_seed
	var world := int(table.world_of(run.stage)) if world_aware else 0
	var result := draw(layout, map, run.stage, rng, trade, [], modifier, world, table)
	run.pocket_draw_cache[key] = {"sites": result.sites, "vertical_caches": result.get("vertical_caches", []), "trade_off_road": trade_off_road}
	return result.sites.duplicate(true)


static func stage_vertical_caches(run, stage: int) -> Array:
	if run == null or not "pocket_draw_cache" in run:
		return []
	var key := str(stage)
	if not run.pocket_draw_cache.has(key):
		return []
	var entry = run.pocket_draw_cache[key]
	if entry is Dictionary:
		return (entry.get("vertical_caches", []) as Array).duplicate(true)
	return []

static func to_doc(cache: Dictionary) -> Dictionary:
	var doc := {}
	for key in cache:
		var sites := []
		for spec in cache[key].sites:
			sites.append({"interior": spec.interior.id, "node": spec.node, "at": [spec.at.x, spec.at.y], "turn": spec.get("turn", 0)})
		doc[key] = {"sites": sites}
	return doc

static func from_doc(doc: Dictionary) -> Dictionary:
	var cache := {}
	var library := {}
	for entry in Library.all_rows():
		library[entry.id] = entry
	for key in doc:
		if key == "1" and doc[key].sites.is_empty():
			continue
		var sites := []
		for saved in doc[key].sites:
			var entry: Dictionary = library[saved.interior]
			sites.append(Library.site_spec(entry).merged({"id": entry.activity, "drawn": true, "node": int(saved.node), "turn": int(saved.get("turn", 0)), "at": Vector2(saved.at[0], saved.at[1]), "pay": _owned_pay(entry)}))
		cache[key] = {"sites": sites}
	return cache

static func _integer(value) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(value) and value == floorf(value)

static func validate_doc(doc, entrance: int, stages = null) -> String:
	if not doc is Dictionary:
		return "invalid pocket draw cache"
	var table = _stages(stages)
	var library := {}
	for entry in Library.all_rows():
		if entry.kind != "trade":
			library[entry.id] = entry
	for key in doc:
		if not key is String or not key.is_valid_int() or key != str(int(key)) or int(key) < 1 or int(key) > mini(entrance, table.COUNT):
			return "invalid pocket draw stage"
		var row = doc[key]
		if not row is Dictionary or not row.get("sites") is Array or row.sites.size() > Modifier.max_slots(int(key), 3):
			return "invalid pocket draw sites"
		var seen := {}
		var spent := 0
		for spec in row.sites:
			if not spec is Dictionary or not spec.get("interior") is String or not library.has(spec.interior) or seen.has(spec.interior):
				return "invalid pocket draw interior"
			var entry: Dictionary = library[spec.interior]
			if entry.get("assigned", {}).get("map", "") == table.of(int(key)).map:
				return "assigned pocket draw interior"
			seen[spec.interior] = true
			spent += cost(entry)
			if not _integer(spec.get("turn", 0)) or spec.get("turn", 0) < 0 or spec.get("turn", 0) > 3:
				return "invalid pocket draw orientation"
			if not _integer(spec.get("node")) or spec.node < 0 or spec.node >= Graph.SIDE * Graph.SIDE:
				return "invalid pocket draw node"
			if not spec.get("at") is Array or spec.at.size() != 2:
				return "invalid pocket draw position"
			for value in spec.at:
				if not (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) or not is_finite(value) or absf(value) > Graph.HALF_M:
					return "invalid pocket draw position"
			if Graph.lattice_index(spec.at[0], spec.at[1]) != int(spec.node):
				return "pocket draw position differs from node"
		if spent > credits(Modifier.max_slots(int(key), 3)):
			return "pocket draw credit exceeded"
	return ""
