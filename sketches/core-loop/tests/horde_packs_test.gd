extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_packs_test.gd
# A horde as the director sends it: never more machines in the park than CROWD_STOPS, HORDE_COUNT in all, each group
# 6 to 8 with one leader, standing as a column ahead of the ball, moving aside where it can't stand, the ordinary groups
# near a beacon, and room still asked for when the park is full of machines the ball has left.
# guards: src/world/director.gd _timer_pack
# guards: src/world/director.gd _send_wave
# guards: src/world/director.gd _column_spot
# guards: src/world/director.gd _horde_pack
# guards: src/world/director.gd _horde_spot
# guards: src/world/director.gd needs_room

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Cards := preload("res://src/world/director_cards.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const STEP := 1.0 / 60.0
const SEEDS := 6
const AHEAD := Vector2(0.0, 1.0)

var _t := T.new("horde_packs_test")
var told := true


func _initialize() -> void:
	_on_free_ground()
	_in_the_parks()
	_aside()
	_by_the_beacon()
	_left_behind()
	quit(_t.verdict())


# A director with the park's own packs. Without `map` it stands on open ground: no park, no walls, no beacon.
func _director(row: Dictionary, seed_value: int, map: bool) -> Director:
	var director := Director.new(seed_value)
	director.author(row, ParkDefs)
	if map:
		director.use_row(row)
		director.threat = row.threat
		director.breathers = []
		director.play_rect = Director.read_park(row.map).map.play_rect
	else:
		director.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	director.rhythm = Rhythm.new(seed_value)
	return director


# One horde from its sign to its rest, the ball standing still. The director is told 0 near machines every step, and
# the living in all truly. With `killed` whoever lands falls at once. Answers the groups in the order sent, how many
# machines that was, and the most that stood or were on their way at any step.
func _horde(director: Director, ball: Vector2, killed: bool) -> Dictionary:
	var seen := {}
	var out := {"groups": [], "sent": 0, "most": 0}
	var living := 0
	var begun := false
	for _i in 200 * 60:
		director.tell_pack(ball + Vector2(10.0, 0.0), ball)
		var due := director.advance(STEP, 0, ball, Vector2.ZERO, AHEAD)
		var phase := director.rhythm.phase
		begun = begun or phase == Rhythm.Phase.SIGN
		var fresh := {}
		for arrival: Dictionary in director.arrivals + due:
			if not seen.has(arrival.pack):
				fresh.get_or_add(arrival.pack, []).append(arrival.duplicate())
		for pack: int in fresh:
			seen[pack] = true
			if begun:
				out.groups.append(fresh[pack])
				out.sent += fresh[pack].size()
		living = 0 if killed else living + due.size()
		director.alive_in_all = living
		out.most = maxi(out.most, living + director.arrivals.size())
		if begun and phase in [Rhythm.Phase.REST, Rhythm.Phase.BUILD]:
			break
	return out


func _sizes(groups: Array) -> Array:
	return groups.map(func(group: Array) -> int: return group.size())


func _leads(group: Array) -> int:
	return group.filter(func(a: Dictionary) -> bool: return bool(a.get("rank", {}).get("lead", false))).size()


func _length(group: Array) -> float:
	return (group[0].at as Vector2).distance_to(group.back().at)


func _nearest_two(group: Array) -> float:
	var least := INF
	for i in group.size():
		for j in range(i + 1, group.size()):
			least = minf(least, (group[i].at as Vector2).distance_to(group[j].at))
	return least


func _on_free_ground() -> void:
	var most := 0
	var sent := []
	var wrong_size := []
	var wrong_lead := 0
	var closest := INF
	var length := Vector2(INF, 0.0)
	var first := Vector2(INF, 0.0)
	var behind := 0
	var groups := 0
	for row: Dictionary in ParkDefs.DEFS:
		for seed_value in SEEDS:
			var standing := _horde(_director(row, seed_value, false), Vector2.ZERO, false)
			most = maxi(most, standing.most)
			var falling := _horde(_director(row, seed_value, false), Vector2.ZERO, true)
			most = maxi(most, falling.most)
			sent.append(falling.sent)
			for group: Array in falling.groups:
				groups += 1
				if group.size() < 6 or group.size() > 8:
					wrong_size.append(group.size())
				wrong_lead += int(_leads(group) != 1)
				closest = minf(closest, _nearest_two(group))
				length = Vector2(minf(length.x, _length(group)), maxf(length.y, _length(group)))
				var at: Vector2 = group[0].at
				first = Vector2(minf(first.x, at.length()), maxf(first.y, at.length()))
				behind += int(at.dot(AHEAD) <= 0.0)
	told = _t.check("never more than %d alive and on the way" % Cards.CROWD_STOPS, most <= Cards.CROWD_STOPS and most >= Cards.CROWD_STOPS - 8, "%d at most" % most)
	var least: int = sent.min()
	var top: int = sent.max()
	told = _t.check("%d come in all, not more than one group over" % Director.HORDE_COUNT, least >= Director.HORDE_COUNT and top <= Director.HORDE_COUNT + 8, "%d to %d" % [least, top])
	told = _t.check("every group is 6 to 8", groups > 100 and wrong_size.is_empty(), "%d groups, wrong %s" % [groups, wrong_size.slice(0, 8)])
	told = _t.check("every group has one leader", wrong_lead == 0, "%d without one" % wrong_lead)
	told = _t.check("nobody in a group is nearer than PACK_SPREAD to another", closest >= Director.PACK_SPREAD - 0.001, "%.2f m" % closest)
	told = _t.check("a group is 18 to 28 m from its first to its last", length.x >= 18.0 and length.y <= 28.0, "%.1f to %.1f m" % [length.x, length.y])
	told = _t.check("its first stands 45 to 85 m from the ball, in front of it", first.x >= 45.0 and first.y <= 85.0 and behind == 0, "%.1f to %.1f m, %d behind" % [first.x, first.y, behind])


# The same with each park's map: its breathers aside, what can't be stood on is the park's own.
func _in_the_parks() -> void:
	for row: Dictionary in ParkDefs.DEFS:
		var short := []
		var groups := 0
		var most := 0
		var sent := []
		for seed_value in SEEDS:
			var director := _director(row, seed_value, true)
			var ball := _open_ball(director)
			var seen := _horde(director, ball, true)
			sent.append(seen.sent)
			most = maxi(most, seen.most)
			for group: Array in seen.groups:
				groups += 1
				if group.size() < 6 or group.size() > 8 or _leads(group) != 1:
					short.append(group.size())
		var least: int = sent.min()
		told = _t.check("%s: groups of 6 to 8 with a leader, %d in all, %d at most there" % [row.map, Director.HORDE_COUNT, Cards.CROWD_STOPS], groups > 0 and short.is_empty() and least >= Director.HORDE_COUNT and most <= Cards.CROWD_STOPS,
			"%d of %d groups wrong %s, sent %s, %d at most" % [short.size(), groups, short.slice(0, 8), sent, most])


# A place away from the beacon with the park ahead of it.
func _open_ball(director: Director) -> Vector2:
	var rect := director.play_rect
	for share: float in [0.3, 0.2, 0.4, 0.5, 0.1]:
		var ball := rect.position + rect.size * Vector2(0.5, share)
		if not director.limits_at(ball):
			return ball
	return rect.get_center()


# A breather laid where the fourth of a group would stand: it stands beside it, as deep as before.
func _aside() -> void:
	var row: Dictionary = ParkDefs.DEFS[0]
	var director := _director(row, 1, true)
	var ball := _open_ball(director)
	var before: Array = _horde(director, ball, true).groups[0]
	var there: Vector2 = before[3].at
	director = _director(row, 1, true)
	director.breathers = [{"id": "here", "at": there, "radius_m": 2.0}]
	var after: Array = _horde(director, ball, true).groups[0]
	var way: Vector2 = ((before[0].at as Vector2) - ball).normalized()
	var moved := INF
	var deeper := INF
	if after.size() > 3:
		var by: Vector2 = (after[3].at as Vector2) - there
		moved = by.length()
		deeper = absf(by.dot(way))
	told = _t.check("a place that can't be stood on moves aside", after.size() == before.size() and moved >= 2.0 and deeper < 1.0, "%d of %d stand, the fourth %.1f m off, %.1f m of that along the column" % [after.size(), before.size(), moved, deeper])


func _by_the_beacon() -> void:
	var groups := []
	var parks := []
	# Only stages that no run reaches yet have a limit of their own round the beacon.
	for row: Dictionary in ParkDefs.ALL:
		var director := _director(row, 1, true)
		var beacon: Vector2 = Director.read_park(row.map).map.beacon
		if not director.limits_at(beacon):
			continue
		parks.append(row.map)
		groups.append_array(_horde(director, beacon, true).groups)
	var most := 0
	var longest := 0.0
	for group: Array in groups:
		most = maxi(most, group.size())
		longest = maxf(longest, _length(group))
	var columns := groups.filter(func(group: Array) -> bool: return group.size() >= 6 and _length(group) >= 18.0).size()
	told = _t.check("near a beacon the ordinary groups stay", not groups.is_empty() and most <= PackMuster.MAX_PACK and columns == 0, "%s: %d groups, %d at most in one, %d columns, longest %.1f m" % [parks, groups.size(), most, columns, longest])


# Every place in the park is taken by machines the ball has rolled away from: none is near, so none holds a slot.
func _left_behind() -> void:
	var director := _director(ParkDefs.DEFS[0], 3, true)
	director.rhythm = null
	director.stage_time = 600.0
	var ball := _open_ball(director)
	director.alive_in_all = Cards.CROWD_STOPS
	var asked := false
	var came := 0
	for _i in 30 * 60:
		came += director.advance(STEP, 0, ball, Vector2.ZERO, AHEAD).size() + director.arrivals.size()
		asked = asked or director.needs_room(0)
	told = _t.check("a park full of machines left far behind asks for room", asked or came > 0, "%d alive, 0 near: room asked %s, %d sent in 30 s" % [Cards.CROWD_STOPS, asked, came])
