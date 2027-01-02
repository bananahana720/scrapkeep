extends SceneTree

# PLANT --plant-no-limit -> [while the beacon charges no more groups stand there than the row says]
# PLANT --plant-no-side -> [no machine is placed on the free side]
# PLANT --plant-drop -> [the group that had to wait comes as soon as there is room]
# PLANT --plant-late -> [on the way up it holds already]
# PLANT --plant-far -> [while it charges a group starts as near the beacon as the row says]
# PLANT --plant-wide-berth -> [with a crew at work beside it a group starts as near the beacon]
# PLANT --plant-in-the-line -> [nor where its cart goes to and fro, nor on one of them wherever they stand]
# PLANT --plant-everywhere -> [park_dam: without the field the arrivals are the same, charge or not]
# A park's own limit on the crowd round its beacon (world/beacon_crowd_rows.gd): so many groups at once,
# each of another kind, and a side where none is placed. A row without it plays as if the limit did not exist.
const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const Rows := preload("res://src/world/beacon_crowd_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const STEP := 1.0 / 60.0
const SEEDS := 6
const GROUPS := 4

var _t := T.new("director_beacon_crowd_test")


class Yard:
	var d
	var ball := Vector2.ZERO
	var beacon := Vector2.ZERO
	# Pack number -> the machines of it that came: kind, place and second.
	var packs := {}
	var gone := {}
	var clock := 0.0
	var most := 0

	func run(seconds: float, tell := true) -> void:
		for _i in roundi(seconds / STEP):
			clock += STEP
			if tell:
				var there: Array[int] = []
				for seq in packs:
					if not gone.has(seq):
						there.append(seq)
				d.yard_packs = there
			for s in d.advance(STEP, 0, ball, Vector2.ZERO, Vector2(0.0, 1.0)):
				if not packs.has(s.pack):
					packs[s.pack] = []
				packs[s.pack].append([Director.KIND_NAMES[s.kind], s.at, clock])
			most = maxi(most, packs.size() - gone.size())

	func ids() -> Array:
		return d.packs.map(func(p: Dictionary) -> String: return p.id)


func _initialize() -> void:
	var with := ParkDefs.ALL.filter(func(row: Dictionary) -> bool: return Rows.ROWS.has(row.map))
	_t.check("a park asks for a limit", not with.is_empty())
	for row: Dictionary in ParkDefs.ALL:
		if not Rows.ROWS.has(row.map):
			_as_before(row)
	for row: Dictionary in with:
		_limit(row)
		_waits(row)
		_on_the_way(row)
		_never_quiet(row)
		if Rows.row(row.map).has("free"):
			_free_side(row)
		if Rows.row(row.map).has("start_m"):
			_starts_near(row)
			if not CrewDefs.at_work(row.map).is_empty():
				_beside_a_crew(row)
	quit(_t.verdict())


func _yard(row: Dictionary, seed_value: int, charging := true) -> Yard:
	var y := Yard.new()
	y.d = Director.new(seed_value)
	y.d.author(row, ParkDefs)
	y.d.use_row(row)
	# The rhythm that gathers the crowd for a horde keeps its own times, and a charge holds it: not what is asked here.
	y.d.rhythm = null
	y.d.threat = row.threat
	y.d.stage_time = 120.0
	y.d.spike = true
	y.d.charging = charging
	var map = Director.read_park(row.map).map
	y.d.play_rect = map.play_rect
	y.beacon = map.beacon
	y.ball = y.beacon
	return y


func _planted(flag: String) -> bool:
	return "--plant-" + flag in OS.get_cmdline_user_args()


func _as_before(row: Dictionary) -> void:
	var same := true
	var came := 0
	for seed_value in SEEDS:
		var told := _yard(row, seed_value)
		if _planted("everywhere"):
			told.d.beacon_crowd = {"groups": GROUPS}
		var plain := _yard(row, seed_value, false)
		# The case is about the field. A horde comes on the rhythm's own time and stands still under a charge.
		told.d.rhythm = null
		plain.d.rhythm = null
		told.run(20.0)
		plain.run(20.0, false)
		same = same and told.packs == plain.packs
		came += plain.packs.size()
	_t.check("%s: without the field the arrivals are the same, charge or not" % row.map, same and came > 0, "%d groups" % came)


func _limit(row: Dictionary) -> void:
	var most := 0
	var twice := 0
	for seed_value in SEEDS:
		var y := _yard(row, seed_value)
		y.d.strike_near = true
		if _planted("no-limit"):
			y.d.beacon_crowd = {}
		y.run(20.0)
		most = maxi(most, y.most)
		var ids := y.ids()
		for id in ids:
			twice += int(ids.count(id) > 1)
	_t.check("while the beacon charges no more groups stand there than the row says", most > 0 and most <= int(Rows.row(row.map).groups), "%d" % most)
	_t.check("and no two of them are of a kind", twice == 0, "%d" % twice)


func _waits(row: Dictionary) -> void:
	var late := 0.0
	var gap := INF
	for seed_value in SEEDS:
		var y := _yard(row, seed_value)
		y.d.strike_near = true
		y.run(30.0)
		var before := y.packs.size()
		var beaten := y.packs.keys().slice(0, 2)
		for seq in beaten:
			y.gone[seq] = true
		var from := y.clock
		if _planted("drop"):
			y.d.paused = true
			y.run(5.0)
			y.d.paused = false
		y.run(8.0)
		var fresh := y.packs.values().slice(before)
		if fresh.size() < 2:
			late = INF
			continue
		late = maxf(late, float(fresh[0][0][2]) - from)
		gap = minf(gap, float(fresh[1][0][2]) - float(fresh[0][0][2]))
	_t.check("the group that had to wait comes as soon as there is room", late <= Director.ARRIVAL + 0.1, "after %.2f s" % late)
	_t.check("the next one comes a whole gap later, not in a burst", gap >= Director.MIN_INTERVAL - 0.05, "%.2f s" % gap)


func _on_the_way(row: Dictionary) -> void:
	var from: float = Rows.row(row.map).from_m
	var most := 0
	var beyond := 0
	for seed_value in SEEDS:
		for off: float in [from - 20.0, from + 20.0]:
			var y := _yard(row, seed_value, false)
			y.ball = y.beacon + Vector2(0.0, -off)
			if _planted("late"):
				y.d.beacon_crowd = {"groups": GROUPS}
			y.run(25.0)
			if off < from:
				most = maxi(most, y.most)
			else:
				beyond = maxi(beyond, y.most)
	_t.check("on the way up it holds already", most > 0 and most <= int(Rows.row(row.map).groups), "%d" % most)
	_t.check("further off it does not", beyond > int(Rows.row(row.map).groups), "%d" % beyond)
	var d = _yard(row, 1, false).d
	var ball := Vector2(200.0, 0.0)
	_t.check("whoever walks near the ball counts, wherever that is", d.counts_at("chaser", Vector2(300.0, 0.0), ball)
		and not d.counts_at("chaser", Vector2(400.0, 0.0), ball))
	_t.check("one that cannot walk counts only within its reach", d.counts_at("lobber", Vector2(250.0, 0.0), ball)
		and not d.counts_at("lobber", Vector2(300.0, 0.0), ball) and not d.counts_at("lobber", Director.read_park(row.map).map.beacon, ball))


func _never_quiet(row: Dictionary) -> void:
	var y := _yard(row, 1)
	y.d.strike_near = true
	y.run(30.0)
	var full := y.packs.size()
	y.d.strike_near = false
	y.run(Director.LULL_S - 0.5)
	_t.check("a short lull brings nobody", y.packs.size() == full, "%d" % y.packs.size())
	y.run(2.0)
	_t.check("a long one brings one group more", y.packs.size() == full + 1, "%d" % y.packs.size())
	y.run(2.0)
	_t.check("and only one", y.packs.size() == full + 1, "%d" % y.packs.size())
	var pressed := _yard(row, 1)
	pressed.d.close_packs.assign(range(int(Rows.row(row.map).groups)))
	pressed.run(40.0)
	_t.check("none while that many are close to the ball", pressed.packs.size() <= int(Rows.row(row.map).groups), "%d" % pressed.packs.size())


func _free_side(row: Dictionary) -> void:
	var free: Dictionary = Rows.row(row.map).free
	var placed := 0
	var inside := 0
	var would := 0
	for seed_value in SEEDS:
		for charging in [true, false]:
			var y := _yard(row, seed_value, charging)
			var way: Vector2 = free.dir if free.has("dir") else free.toward - y.beacon
			if _planted("no-side"):
				y.d.beacon_crowd = {}
			y.run(30.0, false)
			var open := _yard(row, seed_value, charging)
			open.d.beacon_crowd = {}
			open.run(30.0, false)
			placed += y.packs.size()
			inside += _on_side(y, way, free.open_deg)
			would += _on_side(open, way, free.open_deg)
	_t.check("no machine is placed on the free side", placed > 0 and inside == 0, "%d of %d groups" % [inside, placed])
	_t.check("without the field some are", would > 0, "%d" % would)
	var turned := _yard(row, 1)
	turned.d.beacon_crowd = {"free": {"dir": Vector2.RIGHT, "open_deg": 60.0}}
	_t.check("a direction works like a point", turned.d.on_free_side(turned.beacon + Vector2(50.0, 5.0))
		and not turned.d.on_free_side(turned.beacon + Vector2(-50.0, 0.0)) and not turned.d.on_free_side(turned.beacon + Vector2(Director.YARD_M + 5.0, 0.0)))


func _starts_near(row: Dictionary) -> void:
	var near: Vector2 = Rows.row(row.map).start_m
	var groups := 0
	var far := 0
	var close := INF
	for seed_value in SEEDS:
		for turn in 4:
			var y := _yard(row, seed_value)
			y.ball += Vector2(24.0, 0.0).rotated(turn * PI / 2.0)
			if _planted("far"):
				y.d.beacon_crowd = y.d.beacon_crowd.duplicate()
				y.d.beacon_crowd.erase("start_m")
			y.run(20.0)
			for pack in y.packs.values():
				groups += 1
				var first := INF
				for m in pack:
					first = minf(first, y.beacon.distance_to(m[1]))
					close = minf(close, y.ball.distance_to(m[1]))
				# The one in the middle may have found no room; the others stand round it.
				far += int(first > near.y + Director.PACK_SPREAD)
	_t.check("while it charges a group starts as near the beacon as the row says", groups > 0 and far == 0, "%d of %d further off" % [far, groups])
	_t.check("but never on top of the ball", close >= Director.MIN_GAP, "%.1f m" % close)
	var full := _yard(row, 1)
	full.run(30.0)
	_t.check("and there is room for all of them", full.most >= int(Rows.row(row.map).groups), "%d" % full.most)


func _beside_a_crew(row: Dictionary) -> void:
	var near: Vector2 = Rows.row(row.map).start_m
	var groups := 0
	var far := 0
	var close := INF
	var line_m := INF
	var folk_m := INF
	for id: String in CrewDefs.at_work(row.map):
		var place: Dictionary = CrewDefs.PLACES[id]
		for share: float in [0.0, 0.5, 1.0]:
			var from: Vector2 = place.from
			var at: Vector2 = from.lerp(place.to, share)
			for turn in 4:
				var y := _yard(row, turn)
				if at.distance_to(y.beacon) > near.y + place.crew.calm_m.out:
					continue
				y.ball += Vector2(24.0, 0.0).rotated(turn * PI / 2.0)
				if _planted("wide-berth"):
					y.d.crew_beside_m = place.crew.calm_m.in
				# One of them has run off towards the beacon, where the groups start.
				var ran := at.lerp(y.beacon + Vector2(near.x, 0.0).rotated(turn * PI / 2.0 + PI), 0.6)
				var told := {"id": id, "at": at, "calm_m": place.crew.calm_m}
				if not _planted("in-the-line"):
					told.merge({"line": [place.from, place.to], "folk": [at, ran]})
				var director: Director = y.d
				director.mind_the_crews(STEP, [told], y.ball, true)
				y.run(20.0)
				for pack in y.packs.values():
					groups += 1
					var first := INF
					for m in pack:
						first = minf(first, y.beacon.distance_to(m[1]))
						close = minf(close, at.distance_to(m[1]))
						line_m = minf(line_m, Geometry2D.get_closest_point_to_segment(m[1], place.from, place.to).distance_to(m[1]))
						folk_m = minf(folk_m, ran.distance_to(m[1]))
					far += int(first > near.y + Director.PACK_SPREAD)
	var _r1 := _t.check("with a crew at work beside it a group starts as near the beacon", groups > 0 and far * 10 <= groups, "%d of %d further off" % [far, groups])
	var _r2 := _t.check("and not among the crew", close >= Director.CREW_BESIDE_M, "%.1f m" % close)
	var _r3 := _t.check("nor where its cart goes to and fro, nor on one of them wherever they stand", line_m >= Director.CREW_LINE_M and folk_m >= Director.CREW_FOLK_M, "%.1f and %.1f m" % [line_m, folk_m])


func _on_side(y: Yard, way: Vector2, open_deg: float) -> int:
	var n := 0
	for pack: Array in y.packs.values():
		for m: Array in pack:
			var off: Vector2 = m[1] - y.beacon
			n += int(off.length() <= Director.YARD_M and absf(way.angle_to(off)) <= deg_to_rad(open_deg) * 0.5)
	return n
