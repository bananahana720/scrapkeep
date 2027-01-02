extends SceneTree
@warning_ignore_start("unsafe_method_access", "untyped_declaration", "return_value_discarded", "unsafe_cast", "unused_parameter", "shadowed_variable")

# Run: godot --headless --path sketches/core-loop --script res://tests/horde_packs_test.gd
# A horde as the director sends it: never more machines in the park than HORDE_ROOM, HORDE_COUNT in all, each group
# 5 to 7 with one leader, standing as a column ahead of the ball, moving aside where it can't stand, the ordinary groups
# near a beacon, room asked for and used when the park is full of machines the ball has left, a second horde for a ball
# that beats the first, one called in a full park that waits until there is room, a horde that goes on while
# its groups are still to come, one group of it before a lit shot, only its first out of a camp, and no more elites in
# a group than the park's elite row has. Between hordes those far off take none of the clock's places, and a ball that
# stands facing a wall or a rim gets its groups whole, from another side.
# guards: src/world/director.gd _timer_pack
# guards: src/world/director.gd _send_wave
# guards: src/world/director.gd _column_spot
# guards: src/world/director.gd _place_pack
# guards: src/world/director.gd _horde_pack
# guards: src/world/director.gd _horde_spot
# guards: src/world/director.gd needs_room
# guards: src/world/director.gd _step_rhythm
# guards: src/world/director.gd _spot_before_a_shot
# guards: src/world/director.gd _room_in_all
# guards: src/world/director.gd _standing
# PLANT --plant-far-counts -> [three stuck far off keep nobody from coming]: those far off take the clock's places
# PLANT --plant-no-top -> [with many far off the clock fills the park to its most and no further]: only those near are counted
# PLANT --plant-ahead-only -> [a ball that faces a wall or a rim gets every group whole]: a group looks only ahead
# PLANT --plant-first-fit -> [a ball that faces a wall or a rim gets every group whole]: only its first must find a place

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Cards := preload("res://src/world/director_cards.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const STEP := 1.0 / 60.0
const SEEDS := 6
const AHEAD := Vector2(0.0, 1.0)
const COARSE := 1.0 / 15.0
const KILL_S := 3.0
const NEXT_S := 240.0
const STUCK := 3
# Places where a ball that stands still once saw only ones and twos of a horde, as [park, ball].
const WALLED_IN := [["park_islands", Vector2(0.0, -60.0)]]


# Each fault as [what the director says, what it says with the fault].
const FAULTS := {
	"--plant-far-counts": [["CLOCK_ROOM - (alive_in_all - far_off)", "CLOCK_ROOM - alive_in_all"]],
	"--plant-no-top": [["mini(HORDE_ROOM - alive_in_all, CLOCK_ROOM - (alive_in_all - far_off))", "CLOCK_ROOM - (alive_in_all - far_off)"]],
	"--plant-ahead-only": [["for i in TRIES * 12:", "for i in TRIES * 6:"], ["var stand := _standing(spot, ball, many)", "var stand := many"]],
	"--plant-first-fit": [["var stand := _standing(spot, ball, many)", "var stand := many"]],
}

var _t := T.new("horde_packs_test")
var told := true


func _initialize() -> void:
	for flag: String in FAULTS:
		if T.plant_active(flag):
			_plant(FAULTS[flag])
	_on_free_ground()
	_in_the_parks()
	_aside()
	_by_the_beacon()
	_left_behind()
	_all_left_behind()
	_the_next_one()
	_called_when_full()
	_called_when_nearly_full()
	_before_a_shot()
	_out_of_camps()
	_stuck_far_off()
	_facing_a_wall()
	quit(_t.verdict())


func _plant(faults: Array) -> void:
	var code: GDScript = Director
	for fault: Array in faults:
		told = _t.check("the fault is planted", code.source_code.contains(fault[0]))
		code.source_code = code.source_code.replace(fault[0], fault[1])
	code.reload()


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
# machines that was, and the most that stood or were on their way whenever a group of it was sent.
func _horde(director: Director, ball: Vector2, killed: bool) -> Dictionary:
	var seen := {}
	var out := {"groups": [], "sent": 0, "most": 0}
	var living := 0
	var begun := false
	for _i in 200 * 60:
		director.packs_near = 0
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
		if begun and not fresh.is_empty():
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
				if group.size() < 5 or group.size() > 7:
					wrong_size.append(group.size())
				wrong_lead += int(_leads(group) != 1)
				closest = minf(closest, _nearest_two(group))
				length = Vector2(minf(length.x, _length(group)), maxf(length.y, _length(group)))
				var at: Vector2 = group[0].at
				first = Vector2(minf(first.x, at.length()), maxf(first.y, at.length()))
				behind += int(at.dot(AHEAD) <= 0.0)
	told = _t.check("never more than %d alive and on the way" % Director.HORDE_ROOM, most <= Director.HORDE_ROOM and most >= Director.HORDE_ROOM - 8, "%d at most" % most)
	var least: int = sent.min()
	var top: int = sent.max()
	told = _t.check("%d come in all, not more than one group over" % Director.HORDE_COUNT, least >= Director.HORDE_COUNT and top <= Director.HORDE_COUNT + 8, "%d to %d" % [least, top])
	told = _t.check("every group is 5 to 7", groups > 100 and wrong_size.is_empty(), "%d groups, wrong %s" % [groups, wrong_size.slice(0, 8)])
	told = _t.check("every group has one leader", wrong_lead == 0, "%d without one" % wrong_lead)
	told = _t.check("nobody in a group is nearer than PACK_SPREAD to another", closest >= Director.PACK_SPREAD - 0.001, "%.2f m" % closest)
	told = _t.check("a group is 14 to 28 m from its first to its last", length.x >= 14.0 and length.y <= 28.0, "%.1f to %.1f m" % [length.x, length.y])
	told = _t.check("its first stands 45 to 85 m from the ball, in front of it", first.x >= 45.0 and first.y <= 85.0 and behind == 0, "%.1f to %.1f m, %d behind" % [first.x, first.y, behind])


# The same with each park's map: its breathers aside, what can't be stood on is the park's own.
func _in_the_parks() -> void:
	var too_many := []
	var strangers := []
	var elite_groups := 0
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
				if group.size() < 5 or group.size() > 7 or _leads(group) != 1:
					short.append(group.size())
				var elites := group.filter(func(a: Dictionary) -> bool: return a.has("elite") or a.has("affix"))
				elite_groups += int(not elites.is_empty())
				var own: Array = director.elite.get("kinds", [])
				if director.dial_stage > 0:
					own = PackMuster.cast(own, director.world, director.dial_stage)
				if elites.size() > own.size():
					too_many.append([row.map, seed_value, elites.size(), group.size()])
				for a: Dictionary in elites:
					if not own.has(Director.KIND_NAMES[a.kind]):
						strangers.append([row.map, seed_value, Director.KIND_NAMES[a.kind]])
		var least: int = sent.min()
		told = _t.check("%s: groups of 5 to 7 with a leader, %d in all, %d at most there" % [row.map, Director.HORDE_COUNT, Director.HORDE_ROOM], groups > 0 and short.is_empty() and least >= Director.HORDE_COUNT and most <= Director.HORDE_ROOM,
			"%d of %d groups wrong %s, sent %s, %d at most" % [short.size(), groups, short.slice(0, 8), sent, most])
	told = _t.check("a group of a horde has no more elites than the park's elite row", elite_groups > 0 and too_many.is_empty(),
		"%d groups with elites, %d with too many, as [park, seed, elites, machines]: %s" % [elite_groups, too_many.size(), too_many.slice(0, 4)])
	told = _t.check("every elite of a horde is of a kind in the park's elite row", elite_groups > 0 and strangers.is_empty(),
		"%d are not, as [park, seed, kind]: %s" % [strangers.size(), strangers.slice(0, 4)])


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
	var columns := groups.filter(func(group: Array) -> bool: return group.size() >= 5 and _length(group) >= 14.0).size()
	told = _t.check("near a beacon the ordinary groups stay", not groups.is_empty() and most <= PackMuster.MAX_PACK and columns == 0, "%s: %d groups, %d at most in one, %d columns, longest %.1f m" % [parks, groups.size(), most, columns, longest])


# Every place in the park is taken by machines the ball has rolled away from: none is near, so none holds a slot. Once
# room is asked for, one far pack goes, as the world would send it, and somebody new must come.
func _left_behind() -> void:
	var director := _director(ParkDefs.DEFS[0], 3, true)
	director.rhythm = null
	director.stage_time = 600.0
	var ball := _open_ball(director)
	var far := Cards.CROWD_STOPS
	director.alive_in_all = far
	var asked := false
	var came := 0
	var most := 0
	var living := 0
	for _i in 30 * 60:
		var due := director.advance(STEP, living, ball, Vector2.ZERO, AHEAD)
		came += due.size()
		living += due.size()
		if not asked and director.needs_room(living):
			asked = true
			far -= PackMuster.MAX_PACK
		director.alive_in_all = far + living
		most = maxi(most, far + living + director.arrivals.size())
	told = _t.check("a park full of machines left far behind asks for room, and somebody new comes", asked and came > 0 and most <= Cards.CROWD_STOPS,
		"room asked %s, %d came in 30 s, %d at most" % [asked, came, most])


# A director on open ground, in the first seconds of a horde: its sign is over and the groups sent with it have landed.
func _in_horde(seed_value: int) -> Director:
	var director := _director(ParkDefs.DEFS[0], seed_value, false)
	for _i in 100 * 60:
		var _due := director.advance(STEP, 0, Vector2.ZERO, Vector2.ZERO, AHEAD)
		if director.rhythm.phase == Rhythm.Phase.HORDE and director.arrivals.is_empty():
			break
	return director


# Steps with no machine of the horde near the ball or striking at it. Answers how many more were sent, and the second at
# which the horde came to its rest, INF if it did not.
func _alone(director: Director, living: int, seconds: float) -> Dictionary:
	var out := {"sent": 0, "rest_s": INF}
	director.alive_in_all = living
	for i in roundi(seconds * 60):
		var before := director.arrivals.size()
		var due := director.advance(STEP, 0, Vector2.ZERO, Vector2.ZERO, AHEAD)
		out.sent += director.arrivals.size() + due.size() - before
		if director.rhythm.phase in [Rhythm.Phase.REST, Rhythm.Phase.BUILD]:
			out.rest_s = (i + 1) * STEP
			break
	return out


func _all_left_behind() -> void:
	var director := _in_horde(2)
	var held := _alone(director, Director.HORDE_ROOM, 20.0)
	told = _t.check("a horde whose groups are all far behind goes on while more are to come", held.rest_s == INF and held.sent == 0 and director.horde_wants_room(),
		"rest after %.1f s, %d sent, room wanted %s" % [held.rest_s, held.sent, director.horde_wants_room()])
	var freed := _alone(director, 0, 25.0)
	told = _t.check("with room again the rest of it comes, and then it ends", freed.sent >= 30 and freed.rest_s < 25.0, "%d sent, rest after %.1f s" % [freed.sent, freed.rest_s])
	director = _in_horde(2)
	var _before := _alone(director, Director.HORDE_ROOM, 2.0)
	director.rhythm.hurt(1.0)
	var spent := _alone(director, Director.HORDE_ROOM, 20.0)
	told = _t.check("a horde that has cost too much ends, though groups were to come", director.rhythm.spent and spent.rest_s < 20.0 and not director.horde_wants_room(),
		"spent %s, rest after %.1f s" % [director.rhythm.spent, spent.rest_s])


# The ball beats one machine every KILL_S, none sooner than KILL_S after it landed. Answers when the second horde stood,
# INF if it did not within `seconds`, and the most alive and on their way while the clock sent them after the first.
func _second_horde(row: Dictionary, seed_value: int, seconds: float) -> Dictionary:
	var out := {"at_s": INF, "most": 0}
	var director := _director(row, seed_value, true)
	var ball := _open_ball(director)
	var landed: Array[float] = []
	var next_kill := 0.0
	var now := 0.0
	while now < seconds:
		now += COARSE
		director.packs_near = 0
		director.tell_pack(ball + Vector2(10.0, 0.0) if not landed.is_empty() else Vector2.INF, ball)
		var coming := director.arrivals.size()
		var due := director.advance(COARSE, landed.size(), ball, Vector2.ZERO, AHEAD)
		var sent := director.arrivals.size() + due.size() > coming
		for _spawn in due:
			landed.append(now)
		if now >= next_kill and not landed.is_empty() and now - landed[0] >= KILL_S:
			landed.pop_front()
			next_kill = now + KILL_S
		director.alive_in_all = landed.size()
		# What is left of the first horde may be more. Only a step in which the clock sends somebody counts.
		if sent and director.rhythm.hordes == 1 and director.rhythm.phase == Rhythm.Phase.BUILD:
			out.most = maxi(out.most, landed.size() + director.arrivals.size())
		if director.rhythm.hordes == 2 and director.rhythm.phase == Rhythm.Phase.SIGN:
			out.at_s = now
			break
	return out


func _the_next_one() -> void:
	var times := []
	var most := 0
	for row: Dictionary in ParkDefs.DEFS:
		for seed_value in 2:
			var seen := _second_horde(row, seed_value, NEXT_S)
			times.append(snappedf(seen.at_s, 1.0))
			most = maxi(most, seen.most)
	told = _t.check("with a machine beaten every %d s a second horde comes within %d s" % [int(KILL_S), int(NEXT_S)], times.max() < INF, "at %s s, %d at most before it" % [times, most])
	told = _t.check("and before it the clock leaves room for its first group", most > 0 and most <= Director.HORDE_ROOM - Director.HORDE_PACK.x, "%d at most" % most)


# As many as a horde may have are alive far away when one is called. It asks for room, the clock sends nobody, and it
# comes once some of them have gone.
func _called_when_full() -> void:
	var director := _director(ParkDefs.DEFS[0], 1, false)
	director.stage_time = 600.0
	director.alive_in_all = Director.HORDE_ROOM
	var called := director.call_horde(Vector2(0.0, 60.0))
	var asked := false
	var early := 0
	for _i in roundi(10.0 / STEP):
		early += director.advance(STEP, 0, Vector2.ZERO, Vector2.ZERO, AHEAD).size() + director.arrivals.size()
		asked = asked or director.horde_wants_room()
	director.alive_in_all -= 7
	var clock := 0
	var came := INF
	for i in roundi(10.0 / STEP):
		var due := director.advance(STEP, 0, Vector2.ZERO, Vector2.ZERO, AHEAD)
		if director.rhythm.phase == Rhythm.Phase.SIGN:
			came = (i + 1) * STEP
			break
		clock += due.size() + director.arrivals.size()
	told = _t.check("a horde called in a full park asks for room, and comes once it has it, nobody else before it", called and asked and early + clock == 0 and came <= Rhythm.WAIT_S + 0.1 and director.arrivals.size() >= Director.HORDE_PACK.x,
		"called %s, asked %s, others %d and %d, came after %.1f s with %d" % [called, asked, early, clock, came, director.arrivals.size()])


# With room for only the smallest group a called horde comes too, though nobody is beaten and nobody leaves.
func _called_when_nearly_full() -> void:
	var never := []
	for far: int in [Director.CLOCK_ROOM - 1, Director.CLOCK_ROOM]:
		for row: Dictionary in ParkDefs.DEFS:
			for seed_value in SEEDS:
				var director := _director(row, seed_value, false)
				director.stage_time = 600.0
				director.alive_in_all = far
				var _called := director.call_horde(Vector2(0.0, 60.0))
				for _i in roundi(10.0 / STEP):
					var _due := director.advance(STEP, 0, Vector2.ZERO, Vector2.ZERO, AHEAD)
					if director.rhythm.phase == Rhythm.Phase.SIGN:
						break
				if director.rhythm.phase != Rhythm.Phase.SIGN or director.arrivals.size() < Director.HORDE_PACK.x or far + director.arrivals.size() > Director.HORDE_ROOM:
					never.append([row.map, seed_value, far, director.arrivals.size()])
	told = _t.check("a called horde comes with %d and with %d alive far away" % [Director.CLOCK_ROOM - 1, Director.CLOCK_ROOM], never.is_empty(),
		"%d of %d did not, as [park, seed, alive, sent]: %s" % [never.size(), 2 * SEEDS * ParkDefs.DEFS.size(), never.slice(0, 4)])


# How many groups of one horde stand before `mouth`, and in the first of them how many are nearer to it than its first.
func _before(director: Director, mouth: Vector2, groups: Array) -> Dictionary:
	# The first of a column stands half a zigzag beside its spot.
	var spot := mouth + mouth.direction_to(Vector2.ZERO) * Director.SHOT_BEFORE_M
	var stands := spot + mouth.normalized().orthogonal() * Director.HORDE_ZIGZAG_M * 0.5
	var found := groups.filter(func(group: Array) -> bool: return (group[0].at as Vector2).distance_to(stands) < 0.05)
	var nearer := 0
	var size := 0
	if not found.is_empty():
		var far := (found[0][0].at as Vector2).distance_to(mouth)
		size = found[0].size()
		nearer = (found[0] as Array).filter(func(a: Dictionary) -> bool: return (a.at as Vector2).distance_to(mouth) < far).size()
	return {"groups": found.size(), "nearer": nearer, "size": size}


func _before_a_shot() -> void:
	var wrong := []
	var hordes := 0
	for mouth: Vector2 in [Vector2(0.0, 65.0), Vector2(0.0, 90.0), Vector2(0.0, 115.0), Vector2(60.0, 60.0)]:
		for seed_value in SEEDS:
			var director := _director(ParkDefs.DEFS[0], seed_value, false)
			director.lit_shots = func() -> Array[Vector2]: return [mouth]
			# Two hordes, one after the other: each has its own.
			for horde in 2:
				var seen := _before(director, mouth, _horde(director, Vector2.ZERO, true).groups)
				hordes += 1
				if seen.groups != 1 or seen.nearer != seen.size - 1:
					wrong.append([mouth, seed_value, horde, seen.groups, seen.nearer, seen.size])
	told = _t.check("one group of each horde stands %d m before a lit shot ahead, the others of it nearer the mouth" % int(Director.SHOT_BEFORE_M),
		wrong.is_empty(), "%d hordes, wrong %s" % [hordes, wrong.slice(0, 4)])
	var without := {"behind": Vector2(0.0, -90.0), "too near": Vector2(0.0, 50.0), "too far": Vector2(0.0, 130.0), "out of the way": Vector2(90.0, 20.0), "not lit": Vector2(0.0, 90.0)}
	for why: String in without:
		var mouth: Vector2 = without[why]
		var found := 0
		for seed_value in SEEDS:
			var director := _director(ParkDefs.DEFS[0], seed_value, false)
			director.lit_shots = func() -> Array[Vector2]:
				var lit: Array[Vector2] = []
				if why != "not lit":
					lit.append(mouth)
				return lit
			found += int(_before(director, mouth, _horde(director, Vector2.ZERO, true).groups).groups)
		told = _t.check("none stands before a shot that is %s" % why, found == 0, "%d groups" % found)


# Every camp's crew is due all the time. Only the first group of a horde may be one of them.
func _out_of_camps() -> void:
	var first := 0
	var later := []
	for row: Dictionary in ParkDefs.DEFS:
		var director := _director(row, 5, true)
		director.stage_time = 600.0
		director.rhythm.phase = Rhythm.Phase.SIGN
		director.rhythm.called = 4
		for home: Dictionary in director.homes:
			var post: Vector2 = director.home_post(home)["at"]
			for side: float in [60.0, -60.0]:
				var tried := _director(row, 5, true)
				tried.stage_time = 600.0
				tried.rhythm.phase = Rhythm.Phase.SIGN
				tried.rhythm.called = 4
				var seen := {}
				var order := []
				for i in 30 * 60:
					for id: String in tried.home_timer_ids():
						tried.set_home_timer(id, 0.0)
					tried.tell_pack(post + Vector2(10.0, side), post + Vector2(0.0, side))
					var due := tried.advance(STEP, 0, post + Vector2(0.0, side), Vector2.ZERO, Vector2(0.0, -signf(side)))
					for arrival: Dictionary in tried.arrivals + due:
						if not seen.has(arrival.pack):
							seen[arrival.pack] = true
							order.append(arrival.has("home"))
				for k in order.size():
					if order[k] and k == 0:
						first += 1
					elif order[k]:
						later.append([row.map, String(home.id), k, order.size()])
	told = _t.check("the first group of a horde may come out of a camp", first > 0, "%d did" % first)
	told = _t.check("no later group does", later.is_empty(), "%d did: %s" % [later.size(), later.slice(0, 4)])


# The clock before the first horde, with `near` machines by the ball and `far` that never come to it. Answers when its
# first group was sent, INF if none was, and the most that lived or were on their way, near and in all.
func _clock(row: Dictionary, seed_value: int, near: int, far: int) -> Dictionary:
	var out := {"at_s": INF, "near": near, "all": near + far}
	var director := _director(row, seed_value, false)
	director.stage_time = 600.0
	# By name: without the count of those far off this must turn red at its check, not at a script error.
	director.set("far_off", far)
	for i in roundi(Rhythm.FIRST_S.y / COARSE):
		director.alive_in_all = near + far
		near += director.advance(COARSE, near, Vector2.ZERO, Vector2.ZERO, AHEAD).size()
		if director.rhythm.phase != Rhythm.Phase.BUILD:
			break
		var coming := director.arrivals.size()
		if coming > 0:
			out.at_s = minf(out.at_s, (i + 1) * COARSE)
		out.near = maxi(out.near, near + coming)
		out.all = maxi(out.all, near + far + coming)
	return out


func _stuck_far_off() -> void:
	var near: int = Director.CLOCK_ROOM - STUCK
	var came := 0
	var unlike := []
	var wrong := []
	var fullest := 0
	for row: Dictionary in ParkDefs.DEFS:
		for seed_value in SEEDS:
			var alone := _clock(row, seed_value, near, 0)
			var stuck := _clock(row, seed_value, near, STUCK)
			came += int(alone.at_s < INF)
			if stuck.at_s != alone.at_s:
				unlike.append([row.map, seed_value, alone.at_s, stuck.at_s])
			for far: int in [6, 10, Director.HORDE_ROOM]:
				var seen := _clock(row, seed_value, 0, far)
				fullest = maxi(fullest, seen.all)
				if seen.all > Director.HORDE_ROOM or seen.near > Director.CLOCK_ROOM:
					wrong.append([row.map, seed_value, far, seen.near, seen.all])
	told = _t.check("three stuck far off keep nobody from coming", came > 0 and unlike.is_empty(),
		"with %d near somebody came in %d of %d, other with them in %d, as [park, seed, without, with]: %s" % [near, came, SEEDS * ParkDefs.DEFS.size(), unlike.size(), unlike.slice(0, 3)])
	told = _t.check("with many far off the clock fills the park to its most and no further", fullest == Director.HORDE_ROOM and wrong.is_empty(),
		"%d at most, %d wrong, as [park, seed, far, near, all]: %s" % [fullest, wrong.size(), wrong.slice(0, 3)])


func _facing_a_wall() -> void:
	var wrong := []
	for place: Array in WALLED_IN:
		var row: Dictionary = ParkDefs.DEFS.filter(func(def: Dictionary) -> bool: return def.map == place[0])[0]
		for seed_value in SEEDS:
			var seen := _horde(_director(row, seed_value, true), place[1], true)
			var sizes := _sizes(seen.groups)
			if sizes.is_empty() or sizes.min() < Director.HORDE_PACK.x or seen.sent < Director.HORDE_COUNT:
				wrong.append([place[0], seed_value, seen.sent, sizes])
	told = _t.check("a ball that faces a wall or a rim gets every group whole", wrong.is_empty(),
		"%d of %d hordes wrong, as [park, seed, sent, groups]: %s" % [wrong.size(), SEEDS * WALLED_IN.size(), wrong.slice(0, 3)])
