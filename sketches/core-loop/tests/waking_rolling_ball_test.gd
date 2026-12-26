extends "res://tests/waking_last_floor_calls_test.gd"

# smoke: timeout=900s fixed-fps=60 args=--table=park (every wait is counted in physics frames)

# PLANT --plant-stays -> [a rolling ball that steers for the climb when the mark appears is never hit]
# PLANT --plant-turns -> [many balls that roll on away from the climb are hit]

# On the last floor of the Waking a ball that is already rolling, any way and at any pace, is not hit when it sees the
# mark and 0.45 s later only steers for the climb, without a jump and without a boost. One that rolls on away from
# the climb is hit about every second time, and one that stands still in every case. Three pilots at 60, 90 and 120 Hz.
# Evidence limit: a player of one idea. A ball that rolls on into the rim or into iron stops short of the slab.

const PACES := [4.0, 10.0, 18.0]
const WAYS := 5
const ROLLED_S := 0.25
const ON_SHARE := 0.45
const MARKED_SHARE := 0.7

var asked := 0
var marked := 0


func _run() -> void:
	var hit: Array[String] = []
	var missed: Array[String] = []
	var on := 0
	var on_hit := 0
	var nearest := INF
	var turn := 0
	for pilot in 3:
		await _boot(pilot)
		for hz: int in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _open(PLACES["in the middle"])
			for place: String in PLACES:
				var name_of := "%s, %s, %d Hz" % [game.flow.classes[pilot].id, place, hz]
				for pace: float in PACES:
					# Every way comes up at every pace, spread over pilots and rates.
					turn += 1
					var way := TAU * (turn % WAYS) / WAYS + 0.4
					if await _rolls(place, pace, way):
						nearest = minf(nearest, await _meets(true))
						if struck > 0:
							hit.append("%s, %.0f m/s, %.1f rad" % [name_of, pace, way])
					if await _rolls(place, pace, way):
						# Rolling on towards the climb is the right way too.
						var away: bool = ball.body().linear_velocity.dot(f.way_to_foot(_rel())) < 0.0
						await _meets(false)
						on += int(away)
						on_hit += int(away and struck > 0)
				if not await _rolls(place, 0.0, 0.0):
					missed.append(name_of + ": no mark")
					continue
				await _meets(false)
				if struck == 0:
					missed.append(name_of)
		game.free()
	Engine.physics_ticks_per_second = 90
	print("rolling ball: %d of %d rolls were marked; one that steers was %.2f m from the middle of the blow at the least; %d of %d that rolled on away from the climb were hit" % [marked, asked, nearest, on_hit, on])
	t.check("a rolling ball that steers for the climb when the mark appears is never hit", hit.is_empty(), "; ".join(hit.slice(0, 6)))
	t.check("most rolling balls are marked within three seconds", marked >= int(asked * MARKED_SHARE), "%d of %d" % [marked, asked])
	t.check("many balls that roll on away from the climb are hit", on_hit >= int(on * ON_SHARE), "%d of %d" % [on_hit, on])
	t.check("whoever stands still is hit", missed.is_empty(), "; ".join(missed.slice(0, 6)))
	quit(t.verdict())


# Sets the ball rolling and waits for the mark. Says whether one came while it was off the climb.
func _rolls(place: String, pace: float, turned: float) -> bool:
	hands.hold = {}
	f.stray = -INF
	while f.debris_left > 0.0 or not boss.active_hazards().is_empty():
		f.stray = -INF
		await physics_frame
	marks.clear()
	struck = 0
	f.landed = -INF
	f.riding = false
	f.on_deck = true
	f.stray = Floors.STRAY_AFTER - ROLLED_S
	var way := Vector3.FORWARD.rotated(Vector3.UP, turned)
	ball.reset_to(boss.arena_center() + _at(PLACES[place][0], PLACES[place][1]) + Vector3.UP * 0.05, way * pace)
	_look(way)
	hands.hold = {"move": Vector2(0, 1)} if pace > 0.0 else {}
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if not marks.is_empty() or f.riding:
			break
	asked += int(pace > 0.0)
	marked += int(pace > 0.0 and not marks.is_empty())
	return not marks.is_empty()


# Until the slab is down: steers for the climb, or goes on as it was. How near it was to the middle of the blow.
func _meets(steers: bool) -> float:
	if T.plant_active("--plant-stays"):
		steers = false
	if T.plant_active("--plant-turns"):
		steers = true
	var hz := Engine.physics_ticks_per_second
	var at := Vector3(f.debris)
	var near := INF
	for i in int((f.debris_left + 0.15) * hz):
		await physics_frame
		if f.debris_left <= 0.1:
			near = minf(near, ((_rel() - at) * Vector3(1, 0, 1)).length())
		if steers and i >= REACTS * hz:
			_look(f.way_to_foot(_rel()))
			hands.hold = {"move": Vector2(0, 1)}
	hands.hold = {}
	return near
