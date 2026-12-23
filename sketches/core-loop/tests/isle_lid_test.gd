# smoke: fixed-fps=60 timeout=300s
extends "res://tests/island_moorings_test.gd"

# A rope is cut from a cable's flight. Nobody jumps through it from the winch at its foot, however high he can jump.
# PLANT --plant-low -> [a hop off the lid cuts no rope: every case]
# PLANT --plant-high-floor -> [the lowest flight still cuts]
const Winch := preload("res://src/combat/island_winch.gd")
const SHIMS := 1.1
# Where a ball stands in the middle of the lid, and near its edge.
const LID_M := Winch.TOP + 0.3 + Tuning.RADIUS
const EDGE_M := Winch.TOP + 0.08 + Tuning.RADIUS
# The lowest flight of the 73 on record that met a rope: off the roost's cable, a tick before it is inside the rope.
const LOW_AT := Vector3(-106.33, 76.91, 421.18)
const LOW_V := Vector3(19.8, -6.0, 30.3)
# name, jumps, speed over the lid, jump speed
const HOPS := [["a standing jump", 1, 0.0, 1.0], ["a double jump", 2, 0.0, 1.0], ["a double jump with a run-up", 2, 20.0, 1.0],
		["three jumps on Spring Shims", 3, 0.0, SHIMS], ["three jumps on Spring Shims with a run-up", 3, 20.0, SHIMS]]


# The ground can be moved under the fight once it is built. That is what the planted faults do.
class Ground extends Bowl:
	var lower := 0.0

	func height(x: float, z: float) -> float:
		return super(x, z) - lower


func _run() -> void:
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _pass(hz)
	Engine.physics_ticks_per_second = rate
	t.eq("nothing went wrong on the way", _log.errors, [] as Array[String])
	OS.remove_logger(_log)
	quit(t.verdict())


func _pass(hz: int) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 2, 800)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var events := Events.new()
	var player := Player.new()
	var tuning := Tuning.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(tuning, events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var ground := Ground.new()
	var hand := Warden.new()
	world.add_child(hand)
	hand.setup(player, ground, world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	hand.fleet = Fleet.new()
	hand.fleet.ctx.flow = Flow.new()
	await physics_frame
	await physics_frame
	var driver = hand.mount_driver
	if T.plant_active("--plant-low"):
		ground.lower = Islands.OFF_THE_DECK - 7.0
	if T.plant_active("--plant-high-floor"):
		ground.lower = -15.0
	for i in [1, 2]:
		for row: Array in HOPS:
			await _hop(i, row, player, tuning, driver, hz)
	player.reset_to(LOW_AT, LOW_V)
	for tick in roundi(hz * 0.5):
		await physics_frame
	t.check("%d Hz: the lowest flight still cuts" % hz, driver.gone[2] and driver.cuts() == 1, str(driver.gone))
	world.free()


# Off the lid towards the mountain, where the rope goes. Each further jump comes at the top of the one before.
func _hop(i: int, row: Array, player: Player, tuning: Tuning, driver, hz: int) -> void:
	tuning.set_mod("jump_speed", row[3])
	var foot: Vector3 = Islands.FEET[i]
	var way: Vector3 = (Islands.TOPS[i] - foot).slide(Vector3.UP).normalized()
	var ran: bool = row[2] > 0.0
	player.reset_to(foot - way * (9.0 if ran else 0.0) + Vector3.UP * (EDGE_M if ran else LID_M), way * row[2])
	for tick in roundi(hz * (0.1 if ran else 0.4)):
		await physics_frame
	var stood := player.shown_position().y - foot.y
	var firm: bool = player.state.grounded
	var left: int = row[1]
	var top := 0.0
	var inside := 0.0
	for tick in hz * 3:
		if left > 0 and (left == row[1] or player.state.velocity.y <= 0.0):
			if left < row[1] and row[1] - left >= 2:
				player.bank_air_jump()
			player.source.press = {"jump_pressed": true}
			left -= 1
			await physics_frame
		await physics_frame
		var at := player.shown_position()
		top = maxf(top, at.y - foot.y)
		if at.distance_to(Islands.slice_at(i, at.y)) <= Islands.BRAID + Tuning.RADIUS:
			inside = maxf(inside, at.y - foot.y)
		if left == 0 and player.state.velocity.y < 0.0:
			break
	var what := "%d Hz, rope %d: %s off the lid" % [hz, i + 1, row[0]]
	t.check(what + " starts on the lid and is in the rope over 7 m", firm and stood > Winch.TOP and inside > 7.5, "on the lid %s, from %.1f m to %.1f m, in the rope to %.1f m" % [firm, stood, top, inside])
	t.check(what + " cuts no rope", driver.cuts() == 0, str(driver.gone))
	driver.gone.fill(false)
	tuning.clear_mods()
	player.reset_to(Vector3(0, 47, 450))
	await physics_frame
