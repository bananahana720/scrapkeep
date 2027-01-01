extends SceneTree

# Breathers (map audit unit 7, map points 2, 3 and 9; breather_rows.gd, ParkMap.breathers(), director.gd):
# 1. Data: park_dam has one breather and park_flume none (W1-31). Each stands on the riding lines (at least LINE_MIN line nodes
#    inside it) and its edge keeps CLEAR_M from every fight site, and its radius sits inside breather_rows.gd RADIUS.
#    Planted: a breather on the Warden's beacon fails the clearance line, a 400 m one the radius line.
# 2. Live wiring, on a director given each world 1 stage row as world.gd gives it (author, then use_row): it reads the
#    map's breathers, refuses a pack spot inside one, banks its ticks while the ball is inside one with no crew home in
#    the window, and does not bank where a crew home is in the window. Planted: with no breather the same spot places.
# 3. Pressure (ruling cu): while the ball is inside, ticks bank, not place and not drop. Once it leaves, the bank pays
#    out one tick every RELEASE_GAP, so a breather crossed in its BREATH_S places as many arrivals over the stretch as
#    no breather. A ball parked in one gets BREATH_S of quiet and then packs come as before. A tick the room cannot
#    take stays banked, and so does an authored pack the room is short of. Credit income keeps accruing inside.
#    Planted: with the breather gone, packs are placed inside.
#    That is a director without a horde rhythm. In a park the rhythm puts the ticks of a breather aside for the next horde
#    instead (crowd_rhythm.gd let_through). A horde has four groups in any case, so only the fifth tick makes it bigger.

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const BreatherRows := preload("res://src/world/breather_rows.gd")
const FightReach := preload("res://tests/support/fight_reach.gd")
const Breath := preload("res://tests/park_breath_test.gd")
const BrindleJobs := preload("res://src/core/brindle_jobs.gd")

const WANT := {"park_dam": 1, "park_flume": 0}
# Line nodes inside a breather with no crew home in the window: where the director's own packs would land.
const FREE_MIN := 10
const LINE_MIN := 10
const CLEAR_M := 25.0
# A ball that comes out of a rest pays the groups it held back within seconds. That must not happen in a beacon's yard.
const BEACON_M := 100.0
# No pack is placed this near the hut with the scales.
const HUT_M := 60.0
const ParkDefs := preload("res://src/core/park_defs.gd")

var t := T.new("director_breather_test")


func _initialize() -> void:
	_data()
	_far_from_beacons()
	_scales_hut_is_quiet()
	_refuses_spots()
	_live_wiring()
	_banks_and_pays_back()
	_parked_ball()
	_full_room_keeps_bank()
	_credit_keeps_accruing()
	_schema()
	quit(t.verdict())


static func clearance(sites: Array, b: Dictionary) -> float:
	return FightReach.nearest(sites, b["at"]) - float(b["radius_m"])


func _data() -> void:
	for map_id in WANT:
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		var g = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
		if not t.check("%s loads" % map_id, map.ok and g != null):
			continue
		var list := map.breathers()
		t.eq("%s breathers" % map_id, list.size(), int(WANT[map_id]))
		var sites := map.fight_sites()
		var points := Breath.line_points(g)
		for b in list:
			var inside := points.filter(func(p: Vector2) -> bool: return p.distance_to(b["at"]) <= float(b["radius_m"])).size()
			var clear := clearance(sites, b)
			print("[breather] %s %s: %d line nodes inside, edge %.0f m from the nearest fight site" % [map_id, b["id"], inside, clear])
			t.check("%s %s stands on the riding lines" % [map_id, b["id"]], inside >= LINE_MIN, "%d" % inside)
			t.check("%s %s keeps clear of every fight site" % [map_id, b["id"]], clear >= CLEAR_M, "%.0f" % clear)
		if map_id == "park_dam":
			var planted := {"id": "planted", "at": map.beacon, "radius_m": 60.0}
			t.check("planted: a breather on the Warden's beacon fails the clearance line", clearance(sites, planted) < CLEAR_M)


func _far_from_beacons() -> void:
	for map_id: String in BreatherRows.ROWS:
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		for b in map.breathers():
			var gap: float = map.beacon.distance_to(b["at"]) - float(b["radius_m"])
			t.check("%s %s ends far from the beacon" % [map_id, b["id"]], map.ok and gap >= BEACON_M, "%.0f m" % gap)
	var yard := ParkMap.new("res://src/world/park/park_kilns.json")
	t.check("planted: a rest at a yard's mouth is too near", yard.beacon.distance_to(Vector2(66.0, 386.0)) - 40.0 < BEACON_M)


static func covers(rows: Array, at: Vector2) -> bool:
	return rows.any(func(b: Dictionary) -> bool: return at.distance_to(b["at"]) + HUT_M <= float(b["radius_m"]))


func _scales_hut_is_quiet() -> void:
	var huts := 0
	for map_id: String in BrindleJobs.ROWS:
		var job: Dictionary = BrindleJobs.ROWS[map_id]
		if job["job"] != "scales":
			continue
		huts += 1
		t.check("%s: no pack is placed within %.0f m of the hut" % [map_id, HUT_M], covers(BreatherRows.rows(map_id), job["at"]))
		var map := ParkMap.new("res://src/world/park/%s.json" % map_id)
		for b in BreatherRows.rows(map_id).filter(func(b: Dictionary) -> bool: return b.get("hut", false)):
			t.check("%s %s reaches into no fight site" % [map_id, b["id"]], map.ok and clearance(map.fight_sites(), b) > 0.0, "%.1f m" % clearance(map.fight_sites(), b))
		t.check("planted: a hut a metre off its row is not covered", not covers(BreatherRows.rows(map_id), job["at"] + Vector2.RIGHT))
	t.check("there is a hut with scales to look at", huts > 0)


static func _director(with_breather: bool) -> Director:
	var d := Director.new(7)
	d.play_rect = Rect2(-2000.0, -2000.0, 4000.0, 4000.0)
	if with_breather:
		d.breathers = [{"id": "test", "at": Vector2.ZERO, "radius_m": 60.0}]
	return d


func _refuses_spots() -> void:
	var d := _director(true)
	t.check("a spot inside a breather is in it", d.in_breather(Vector2(30.0, 0.0)))
	t.check("a spot on its edge is in it", d.in_breather(Vector2(60.0, 0.0)))
	t.check("a spot past it is not", not d.in_breather(Vector2(61.0, 0.0)))
	t.check("no breathers, nothing is in one", not _director(false).in_breather(Vector2.ZERO))


# Advances d for seconds with the ball at ball, in physics ticks; returns how many arrivals it queued (those that fell
# due in the stretch and those still showing their ring).
static func _run(d: Director, seconds: float, ball: Vector2) -> int:
	var before := d.arrivals.size()
	var landed := 0
	var steps := maxi(1, int(round(seconds * 60.0)))
	for i in steps:
		landed += d.advance(1.0 / 60.0, 0, ball, Vector2(0.0, 10.0), Vector2(0.0, 1.0)).size()
	return landed + d.arrivals.size() - before


# A director given a park stage row as world.gd gives it: its authored packs, then the row.
static func _staged(row: Dictionary) -> Director:
	var d := Director.new(7)
	d.author(row, ParkDefs)
	d.use_row(row)
	return d


# The beats that wait: in the bank of the clock, or with the horde that is to come, which takes them over in a park.
static func _put_aside(d: Director) -> int:
	return d.banked + (d.rhythm.owed if d.rhythm != null else 0)


func _live_wiring() -> void:
	for i in [0, 1]:
		var row: Dictionary = ParkDefs.DEFS[i]
		var d := _staged(row)
		t.eq("%s's stage row gives the director its breather" % row.map, d.breathers.size(), int(WANT[row.map]))
		if d.breathers.is_empty():
			continue
		var b: Dictionary = d.breathers[0]
		t.check("%s: the director refuses a pack spot inside it" % row.map, not d._park_safe(b["at"], b["at"]))
		var points := Breath.line_points(ParkGraph.read("res://assets/park/%s/graph.bin" % row.map))
		var in_view := func(at_director: Director, p: Vector2, heading: Vector2) -> bool:
			return not at_director._window_homes(p, heading).is_empty()
		var free := func(c: Vector2, r: float) -> int:
			return points.filter(func(p: Vector2) -> bool: return p.distance_to(c) <= r and not in_view.call(d, p, Vector2.ZERO)).size()
		var n: int = free.call(b["at"], float(b["radius_m"]))
		print("[breather] %s %s: %d line nodes inside with no crew home in the window" % [row.map, b["id"], n])
		t.check("%s: it covers line nodes where the director's own packs land" % row.map, n >= FREE_MIN, "%d" % n)
		var placed := _run(d, Director.BREATH_S - 0.5, b["at"])
		t.check("%s: with the ball at its centre, ticks bank and none place" % row.map, _put_aside(d) > 0 and placed == 0, "%d put aside, %d placed" % [_put_aside(d), placed])
		var open := _staged(row)
		open.breathers = []
		t.check("planted: %s with no breather places packs from the same spot" % row.map, _run(open, Director.BREATH_S - 0.5, b["at"]) > 0)
		if i == 0:
			# A circle on the line where a crew home is in view keeps that home's fight, so it banks nothing.
			var heading := Vector2(0.0, 1.0)
			var d2 := _staged(row)
			var held: Array = Array(points).filter(func(p: Vector2) -> bool: return in_view.call(d2, p, heading))
			t.check("some line node has a crew home in view", not held.is_empty())
			if held.is_empty():
				continue
			d2.breathers = [{"id": "held", "at": held[0], "radius_m": 60.0}]
			_run(d2, Director.BREATH_S - 0.5, held[0])
			t.eq("and a ball there banks nothing: the crew home keeps its fight", _put_aside(d2), 0)
			var d3 := _staged(row)
			d3.breathers = d2.breathers
			d3.homes.clear()
			_run(d3, Director.BREATH_S - 0.5, held[0])
			t.check("planted: the same circle with no crew home banks its beats", _put_aside(d3) > 0, "%d" % _put_aside(d3))


func _banks_and_pays_back() -> void:
	var out := Vector2(500.0, 0.0)
	# A crossing inside BREATH_S, then the stretch after it: the bank pays out and the stretch places as many as none.
	var held := _director(true)
	var inside := _run(held, 6.0, Vector2.ZERO)
	t.eq("no pack is placed while the ball is inside", inside, 0)
	t.check("the timer's ticks are banked", held.banked > 0, "%d" % held.banked)
	var banked := held.banked
	var first := _run(held, 1.0 / 60.0, out)
	t.check("the first tick out pays a banked tick", first >= 1 and held.banked == banked - 1, "%d arrivals, %d left" % [first, held.banked])
	var paid := inside + first + _run(held, 20.0, out)
	t.eq("the bank is empty after", held.banked, 0)
	var plain := _director(false)
	var plain_made := _run(plain, 6.0, Vector2.ZERO) + _run(plain, 1.0 / 60.0, out) + _run(plain, 20.0, out)
	print("[breather] 6 s inside then 20 s out: %d arrivals with a breather, %d without" % [paid, plain_made])
	t.check("a breather crossed in BREATH_S places as many over the stretch as none, within two arrivals", absi(plain_made - paid) <= 2, "%d vs %d" % [paid, plain_made])
	var planted := _director(true)
	planted.breathers = []
	t.check("planted: with the breather gone, packs are placed inside", _run(planted, 40.0, Vector2.ZERO) > 0)


func _parked_ball() -> void:
	var d := _director(true)
	_run(d, Director.BREATH_S - 0.1, Vector2.ZERO)
	t.eq("quiet for BREATH_S", d.arrivals.size(), 0)
	var later := _run(d, 30.0, Vector2.ZERO)
	t.check("a ball parked past BREATH_S meets packs again", later > 0, "%d" % later)
	t.near("its breather's quiet is spent", float(d.breath_used["test"]), Director.BREATH_S, 0.05)


func _full_room_keeps_bank() -> void:
	var d := _director(true)
	_run(d, 6.0, Vector2.ZERO)
	var banked := d.banked
	for i in 30:
		d.advance(1.0 / 60.0, d.cap(), Vector2(500.0, 0.0), Vector2(0.0, 10.0), Vector2(0.0, 1.0))
	t.eq("a full room keeps the bank", d.banked, banked)
	# An authored pack waits for room for all of it: a room one short keeps the bank too.
	var a := _director(true)
	a.author(ParkDefs.DEFS[0], ParkDefs)
	_run(a, 6.0, Vector2.ZERO)
	var held := a.banked
	if a._next_pack.is_empty():
		a._next_pack = a._draw_authored()
	var size: int = a._next_pack["kinds"].size()
	for i in 30:
		a.advance(1.0 / 60.0, a.cap() - size + 1, Vector2(500.0, 0.0), Vector2(0.0, 10.0), Vector2(0.0, 1.0))
	t.check("an authored pack the room is short of keeps the bank", held > 0 and a.banked >= held, "%d then %d" % [held, a.banked])


func _credit_keeps_accruing() -> void:
	var d := _director(true)
	d.mode = "credit"
	_run(d, Director.BREATH_S - 1.0, Vector2.ZERO)
	t.eq("credit path: no pack placed inside", d.arrivals.size(), 0)
	t.check("credit path: income keeps accruing inside", d.credits > 0.0 and is_equal_approx(d.credits, d.credits_accrued), "%.2f" % d.credits)


static func radius_ok(r: float) -> bool:
	return r >= BreatherRows.RADIUS.x and r <= BreatherRows.RADIUS.y


func _schema() -> void:
	for map_id in BreatherRows.ROWS:
		for b in BreatherRows.rows(map_id):
			t.check("%s %s radius inside RADIUS" % [map_id, b["id"]], radius_ok(float(b["radius_m"])), "%.0f" % float(b["radius_m"]))
	t.check("planted: a 400 m breather fails the radius line", not radius_ok(400.0))
	t.eq("a map with no row has no breathers", BreatherRows.rows("park_crown"), [])
