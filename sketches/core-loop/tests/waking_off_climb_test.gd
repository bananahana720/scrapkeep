extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-slab -> [whoever stays off the climb is called every few seconds]
# PLANT --plant-on-foot -> [no slab lands on the foot of the climb]

# The last floor of the Waking does not leave a ball alone that stays off the climb. It stands still for a minute under
# the planks, in the middle, at the rim, in the lane, and in the hollow of a foot that is not closed. Slabs come, and
# after that it still gets up the climb by steering alone. Whoever steers for the climb when the mark appears is not hit.
# A ball that is about to get on is not attacked, and one that rides sees the three slabs of the climb and no other.
# Evidence limit: a player of one idea; the health of a fight is not judged.

const PLACES := {"under the high planks": [3.6, 21.5], "in the middle": [2.5, 5.0], "at the rim": [2.6, 31.0], "in the lane": [-0.8, 21.5],
	"inside the ring": [0.9, 12.0], "outside the foot": [0.7, 30.5]}
const QUIET := 10.0

var told: Array[float] = []
var struck := 0
var on_foot: Array[String] = []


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
	var hit: Array[String] = []
	for place: String in PLACES:
		await _dodges(place, _at(PLACES[place][0], PLACES[place][1]), hit)
	t.check("whoever steers for the climb when the mark appears is not hit", hit.is_empty(), "; ".join(hit))
	await _rides()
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
