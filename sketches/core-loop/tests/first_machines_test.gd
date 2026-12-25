extends SceneTree

# The first machines of the third world. The ball rides the opening of the islands as a pilot who holds straight on rode
# it, and the park's own director sends whom it sends: a group must come within reach soon after the landing, beside the way
# and not on it. `--plant-usual-time` gives the islands the time all the other parks have.
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const FirstGroupRows := preload("res://src/world/first_group_rows.gd")
const T := preload("res://tests/support/t.gd")

# Where the ball was on the way (z, with x = 0), one row a second from the landing on.
const RIDE := [-694.0, -694.0, -694.0, -688.0, -668.0, -640.0, -606.0, -572.0, -538.0, -500.0, -459.0, -418.0, -378.0,
		-339.0, -301.0]
const REACH_M := 45.0
const MET_S := Vector2(9.5, 14.0)
# Half the width of the ball's way over the station.
const WAY_HALF_M := 6.0
const SEEDS := 12

var t := T.new("first_machines_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var usual := T.plant_active("--plant-usual-time")
	for hz: int in [60, 90, 120]:
		var early := 0
		var met := 0
		var on_way := 0
		var latest := 0.0
		for run in SEEDS:
			var got := _ride(run + 1, hz, usual)
			early += int(got.first_s < 8.0)
			met += int(got.met_s >= MET_S.x and got.met_s <= MET_S.y)
			on_way += int(got.beside_m < WAY_HALF_M)
			latest = maxf(latest, got.met_s)
		t.eq("%d Hz: nobody lands in the first 8 s" % hz, early, 0)
		t.check("%d Hz: the ball meets the first ones 10 to 14 s after the landing" % hz, met == SEEDS,
				"%d of %d, the last at %.1f s" % [met, SEEDS, latest])
		t.eq("%d Hz: none of them lands on the way" % hz, on_way, 0)
	quit(t.verdict())


func _ride(start: int, hz: int, usual: bool) -> Dictionary:
	var d := Director.new(start)
	var row := _row("park_islands")
	d.author(row, ParkDefs)
	d.use_row(row)
	d.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	# A crew steps out of its camp's door, as in the game.
	var crew: Dictionary = d.homes.filter(func(home: Dictionary) -> bool: return home.id == "tram_cutters")[0]
	d.set_home_doors({"tram_cutters": {"at": d.home_post(crew).at, "dir": Vector2.DOWN}})
	if usual:
		# As if the landing had been that much earlier.
		d.advance(FirstGroupRows.seconds("park_islands", 0.0) - Director.FIRST_SPAWN, 0, Vector2(0.0, RIDE[0]))
	var out := {"first_s": INF, "met_s": INF, "beside_m": INF}
	var there: Array[Vector2] = []
	for i in (RIDE.size() - 1) * hz:
		var now := float(i) / hz
		var ball := Vector2(0.0, lerpf(RIDE[int(now)], RIDE[int(now) + 1], fmod(now, 1.0)))
		var velocity := Vector2(0.0, RIDE[int(now) + 1] - RIDE[int(now)])
		for spawn in d.advance(1.0 / hz, there.size(), ball, velocity):
			out.first_s = minf(out.first_s, now)
			there.append(spawn.at)
			if now < MET_S.y:
				out.beside_m = minf(out.beside_m, absf(spawn.at.x))
		d.warn_home_crews()
		for at in there:
			# Before it, not behind it: the ball can still turn to it.
			if out.met_s == INF and at.distance_to(ball) <= REACH_M and at.y > ball.y:
				out.met_s = now
	return out


func _row(map_id: String) -> Dictionary:
	for row: Dictionary in ParkDefs.DEFS:
		if String(row.get("map", "")) == map_id:
			return row
	return {}
