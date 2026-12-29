extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-slab -> [whoever stays off the climb is called every few seconds]
# PLANT --plant-on-foot -> [no slab lands on the foot of the climb]
# PLANT --plant-one-place -> [no ball comes back inside a mark that is lit in the lane]

# The last floor of the Waking does not leave a ball alone that stays off the climb. It stands still for a minute under
# the planks, in the middle, at the rim, in the lane, and in the hollow of a foot that is not closed. Slabs come, and
# after that it still gets up the climb by steering alone. Whoever steers for the climb when the mark appears is not hit.
# A ball that is about to get on is not attacked, and one that rides sees the three slabs of the climb and no other.
# A ball that left the arena is never set down inside a mark that is lit in the lane.
# Evidence limit: a player of one idea; the health of a fight is not judged.

const Waking := preload("res://src/boss/waking.gd")
const PLACES := {"under the high planks": [3.6, 21.5], "in the middle": [2.5, 5.0], "at the rim": [2.6, 31.0], "in the lane": [-0.8, 21.5],
	"inside the ring": [0.9, 12.0], "outside the foot": [0.7, 30.5]}
const QUIET := 8.0
# Two seconds were left. A ball that still gains is let finish that, and one that comes down is called at once.
const DRIFT := 3.0
const DOWN_AGAIN := 0.5

var told: Array[float] = []
var struck := 0
var on_foot: Array[String] = []


func _suite_name() -> String:
	return "waking_off_climb_test"


func _judge() -> void:
	game.events.boss_attack_telegraphed.connect(func(_id: String, _seconds: float) -> void:
		told.append(boss.clock)
		var at := Vector3(f.debris)
		if T.plant_active("--plant-on-foot"):
			at = f.ramp_line * Floors.ENTRY
		if at.y < 0.1 and _foot_gap(at) < Floors.CLIMB_REACH:
			on_foot.append("%.2f rad, r %.1f" % [f.ramp_angle(at), at.length()]))
	game.events.player_hit.connect(func(_amount: float, _source: String) -> void: struck += 1)
	var quiet: Array[String] = []
	var stuck: Array[String] = []
	for place: String in PLACES:
		await _stands(place, _at(PLACES[place][0], PLACES[place][1]), quiet, stuck)
	await _boards()
	await _drifts()
	var hit: Array[String] = []
	for place: String in PLACES:
		await _dodges(place, _at(PLACES[place][0], PLACES[place][1]), hit)
	t.check("whoever steers for the climb when the mark appears is not hit", hit.is_empty(), "; ".join(hit))
	await _rides()
	await _returns_beside()
	_no_foot()
	await _stands("in the open hollow", _at(1.037, 16.24), quiet, stuck)
	t.check("whoever stays off the climb is called every few seconds", quiet.is_empty(), "; ".join(quiet))
	t.check("after a minute off the climb it is reached by steering alone", stuck.is_empty(), "; ".join(stuck))
	t.check("no slab lands on the foot of the climb", on_foot.is_empty(), "; ".join(on_foot.slice(0, 8)))


# How far this is from the low edge of the climb.
func _foot_gap(at: Vector3) -> float:
	var edge := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), _flat(Floors.ENTRY - 6.5), _flat(Floors.ENTRY + 6.5))
	return edge.distance_to(Vector2(at.x, at.z))


func _flat(far: float) -> Vector2:
	return Vector2(f.ramp_line.x, f.ramp_line.z) * far


func _set_down(at: Vector3) -> void:
	_calm()
	hands.hold = {}
	f.stray = -INF
	while not boss.active_hazards().is_empty() or f.debris_left > 0.0:
		await physics_frame
	f.stray = -Floors.STRAY_READS
	told.clear()
	struck = 0
	ball.reset_to(boss.arena_center() + at + Vector3.UP * (boss.ground_height_at(boss.arena_center() + at) - boss.arena_center().y if at.length() > 29.0 else 0.0), Vector3.ZERO)


func _stands(place: String, at: Vector3, quiet: Array[String], stuck: Array[String]) -> void:
	await _set_down(at)
	var began: float = boss.clock
	for i in 60 * Engine.physics_ticks_per_second:
		if T.plant_active("--plant-no-slab"):
			f.stray = -INF
		await physics_frame
	var last := began + Floors.STRAY_READS
	var longest := 0.0
	for when: float in told + [boss.clock]:
		longest = maxf(longest, when - last)
		last = when
	print("off_climb: %s: %d slabs in a minute, longest quiet %.1f s, hit %d times" % [place, told.size(), longest, struck])
	if longest > QUIET or told.size() < 7:
		quiet.append("%s: %d, longest %.1f s" % [place, told.size(), longest])
	f.stray = -INF
	if not await _climbs(20.0):
		var here := _rel()
		stuck.append("%s: r %.1f, %.2f rad, %.1f m up" % [place, Vector2(here.x, here.z).length(), f.ramp_angle(here), here.y])


# Stands until a mark appears, and then only goes where the climb is.
func _dodges(place: String, at: Vector3, hit: Array[String]) -> void:
	await _set_down(at)
	f.stray = Floors.STRAY_AFTER - 0.5
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if not told.is_empty():
			_look(f.way_to_foot(_rel()))
			hands.hold = {"move": Vector2(0, 1)}
	if told.is_empty() or struck > 0:
		hit.append("%s: %d marks, %d hits" % [place, told.size(), struck])


# A ball that a blow set rolling drifts up the first planks and comes off again. That is no ride, so its time counts.
func _drifts() -> void:
	var late: Array[String] = []
	for way: Array in [[4.0, false], [5.0, false], [5.5, false], [7.0, false], [9.0, false], [9.0, true], [30.0, true]]:
		var speed: float = way[0]
		await _set_down(_at(-0.5, Floors.ENTRY))
		while f.riding:
			await physics_frame
		ball.reset_to(boss.arena_center() + f.ramp_at(0.03) + Vector3.UP, _out(0.03 + PI * 0.5) * speed)
		f.stray = Floors.STRAY_AFTER - 2.0
		if way[1]:
			f.thrown = f.age
		var began: float = boss.clock
		var highest := 0.0
		var down := 0.0
		while told.is_empty() and boss.clock - began < 12.0:
			await physics_frame
			down = 0.0 if f.riding and f.ride_angle * Floors.RAMP_HEIGHT / Floors.RAMP_ARC > Floors.RIDE_UP else down + 1.0 / Engine.physics_ticks_per_second
			highest = maxf(highest, wrapf(f.ramp_angle(_rel()), -PI, PI) if f.riding else 0.0)
		var took: float = boss.clock - began
		print("off_climb: drifting at %.1f m/s up to %.2f rad: a slab after %.1f s, low again for %.1f s, thrown %s" % [speed, highest, took, down, way[1]])
		if took > DRIFT and down > DOWN_AGAIN:
			late.append("%.1f m/s: %.1f s, low again for %.1f s" % [speed, took, down])
	t.check("a drift up the first planks does not hold the next slab back", late.is_empty(), "; ".join(late))


func _boards() -> void:
	var early := 0
	for speed: float in [6.0, 12.0, 25.0]:
		await _set_down(_at(-0.5, Floors.ENTRY))
		var on := _out(-0.5 + PI * 0.5)
		ball.reset_to(boss.arena_center() + _at(-0.3, Floors.ENTRY), on * speed)
		f.stray = Floors.STRAY_AFTER
		_look(on)
		hands.hold = {"move": Vector2(0, 1)}
		for i in 2 * Engine.physics_ticks_per_second:
			await physics_frame
			if f.riding:
				break
		early += told.size()
	t.check("a ball that is about to get on is not attacked", early == 0, str(early))


# Up the planks along their middle until just before the bolt.
func _rides() -> void:
	await _set_down(_at(-0.3, Floors.ENTRY))
	f.climb_slabs = 0
	for i in 20 * Engine.physics_ticks_per_second:
		var angle := f.ramp_angle(_rel()) if f.riding else 0.0
		if angle > Floors.RAMP_ARC - 0.6:
			break
		_look((f.ramp_at(angle + 0.25) - _rel()) * Vector3(1, 0, 1))
		hands.hold = {"move": Vector2(0, 1)}
		await physics_frame
	t.eq("a clean ride sees the three slabs of the climb and no other", told.size(), Floors.CLIMB_SLABS.size())


# A slab is called at every place of the lane. As long as its mark is there, asked on each tick, the place for a ball that
# comes back lies outside of it with the whole ball.
func _returns_beside() -> void:
	var asked := 0
	var in_mark := 0
	var plain_in_mark := 0
	for angle: float in [-0.9, -0.75, -0.6, -0.5, -0.4, -0.3]:
		for far: float in [18.0, 21.5, 25.0]:
			await _set_down(_at(angle, far))
			f.stray = Floors.STRAY_AFTER
			for i in 2 * Engine.physics_ticks_per_second:
				await physics_frame
				for mark in boss.active_hazards():
					asked += 1
					var plain: Vector3 = boss.arena_center() + _at(-Waking.BEFORE_FOOT, Floors.ENTRY)
					plain_in_mark += int(_touches(mark, plain))
					in_mark += int(_touches(mark, plain if T.plant_active("--plant-one-place") else boss.rescue_point()))
	print("off_climb: returns asked %d times beside a lit mark; the middle of the lane was in it %d times, the place chosen %d times" % [asked, plain_in_mark, in_mark])
	t.check("no ball comes back inside a mark that is lit in the lane", asked > 500 and plain_in_mark > 100 and in_mark == 0, "%d of %d" % [in_mark, asked])


func _touches(mark, at: Vector3) -> bool:
	var ground := Vector3(at.x, boss.arena_center().y + 1.0, at.z)
	for beside: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if mark.contains(ground + beside):
			return true
	return false
