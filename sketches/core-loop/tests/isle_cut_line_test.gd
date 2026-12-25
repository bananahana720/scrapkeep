# smoke: fixed-fps=90 timeout=600s
extends "res://tests/island_moorings_test.gd"

# Whoever hits the rope they see cuts it. In every tick of a fight, with 0, 1 and 2 ropes cut, at rest and while the
# mountain leans, at every height from 90 to 139 m: a ball in the middle of a drawn rope is in the rope that parts, and one
# 3 m clear of its edge is not. Where the rope is drawn is read off its own paint. The ropes are cut in all six orders,
# the later ones at 118 m, and a real ball that flies beside a rope cuts nothing.
# The lump on the rope that is to be cut is hit as far out as it is drawn. A slow ball in a rope that pulls tight or goes
# slack flies as if no rope were there, at 60, 90 and 120 Hz.
# PLANT --plant-old-line -> [a ball in the middle of the drawn rope cuts it]
# PLANT --plant-thin -> [a ball in the edge of the drawn rope cuts it]
# PLANT --plant-shove -> [a slow ball flies on as if no rope were there]
# PLANT --plant-jump -> [the rope takes its time]
# PLANT --plant-taut-line -> [a ball in the middle of the drawn rope cuts it]
const HZ := 90
const ALL_ORDERS := [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
const HEIGHTS := [90.0, 115.0, 125.0, 139.0]
const BESIDE_M := 14.0
const HIGH_CUT_Y := 118.0

var _swollen := 1.0


# The first rope comes up out of the gap before the bowl. On flat ground its foot would be lifted onto it.
class Gap extends Bowl:
	func height(_x: float, z: float) -> float:
		return 46.0 if z > 300.0 else -60.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		for point in points:
			out.append(height(point.x, point.y))
		return out


# Asks the fight in every tick, after everything has moved.
class Asker extends Node:
	var driver
	var bowl
	var asked := {}
	var missed := {}
	var false_cuts := {}
	var farthest := 0.0
	var thin := {}
	var swollen := 1.0

	func _init() -> void:
		process_physics_priority = 1000

	func _physics_process(_delta: float) -> void:
		var view = driver.view()
		if not is_instance_valid(view) or not view.get_node("Braid1").visible or driver.cuts() > 2:
			return
		for i in 3:
			if driver.gone[i]:
				continue
			var level := (Islands.TOPS[i] - Islands.FEET[i]).slide(Vector3.UP).normalized()
			for height: float in HEIGHTS:
				var key := "rope %d, %d cut, %d m" % [i + 1, driver.cuts(), height]
				var at := drawn(view, i, height)
				farthest = maxf(farthest, at.distance_to(Islands.slice_at(i, height)))
				asked[key] = asked.get(key, 0) + 1
				if _parts(at) != i:
					missed[key] = missed.get(key, 0) + 1
				var swell := swell_drawn(view, i, height)
				swollen = maxf(swollen, swell)
				var edge: float = Islands.BRAID * swell
				for side: float in [-1.0, 1.0]:
					if _parts(at + level.cross(Vector3.UP) * (edge + BESIDE_M - Islands.BRAID) * side) == i:
						false_cuts[key] = false_cuts.get(key, 0) + 1
					var in_edge := at + level.cross(Vector3.UP) * edge * side
					if _parts(in_edge) != i or (T.plant_active("--plant-thin") and edge > Islands.BRAID + Tuning.RADIUS):
						thin[key] = thin.get(key, 0) + 1

	func _parts(at: Vector3) -> int:
		if not T.plant_active("--plant-old-line"):
			return driver.rope_at(bowl, at)
		for i in 3:
			if not driver.gone[i] and at.distance_to(Islands.slice_at(i, at.y)) <= Islands.BRAID + Tuning.RADIUS:
				return i
		return -1

	# How thick the lumps make it there, from the same paint.
	static func swell_drawn(view, i: int, height: float) -> float:
		var paint: ShaderMaterial = view.get_node("Braid%d/Cords" % (i + 1)).material_override
		var pull: Vector4 = paint.get_shader_parameter("pull")
		var foot: Vector3 = paint.get_shader_parameter("foot")
		var head: Vector3 = paint.get_shader_parameter("head")
		var swell := 0.0
		for since: float in [pull.x, pull.x - paint.get_shader_parameter("every_s")]:
			var past := (inverse_lerp(foot.y, head.y, height) - since / 2.2) * foot.distance_to(head) / 10.0
			swell += exp(-past * past) if since >= 0.0 else 0.0
		return 1.0 + 0.6 * pull.y * swell

	# By halving, from what the shader is told in this moment.
	static func drawn(view, i: int, height: float) -> Vector3:
		var paint: ShaderMaterial = view.get_node("Braid%d/Cords" % (i + 1)).material_override
		var foot: Vector3 = paint.get_shader_parameter("foot")
		var along: Vector3 = paint.get_shader_parameter("head") - foot
		var pulled: Vector3 = paint.get_shader_parameter("carried")
		var sag: Vector3 = paint.get_shader_parameter("sag")
		if T.plant_active("--plant-taut-line"):
			sag *= -1.0
		var on := func(share: float) -> Vector3: return foot + along * share + pulled * share * share * share + sag * 6.75 * share * (1.0 - share) * (1.0 - share)
		var low := 0.0
		var high := 1.0
		for k in 30:
			var share := (low + high) * 0.5
			if on.call(share).y < height:
				low = share
			else:
				high = share
		return on.call(low)


func _run() -> void:
	t.suite = "isle_cut_line_test"
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = HZ
	for order: Array in ALL_ORDERS:
		await _order(order)
	t.check("a lump ran through the heights that were asked", _swollen > 1.3, "%.2f" % _swollen)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _changes(hz)
	Engine.physics_ticks_per_second = rate
	t.eq("nothing went wrong on the way", _log.errors, [] as Array[String])
	OS.remove_logger(_log)
	quit(t.verdict())


func _order(order: Array) -> void:
	var fight := await _stand()
	var player: Player = fight.player
	var hand: Warden = fight.hand
	var asker: Asker = fight.asker
	for n in 3:
		await _flies_beside(order[n], n, player, hand.mount_driver)
		await _cut(order[n], n, player, hand, hand.mount_driver, fight.rig, HZ, 84.0 if n == 0 else HIGH_CUT_Y)
		if n < 2:
			for tick in HZ * 3:
				await physics_frame
	var what := " (order %s)" % str(order.map(func(i: int) -> int: return i + 1))
	_swollen = maxf(_swollen, asker.swollen)
	t.check("every rope is asked at every height" + what, asker.asked.size() == (3 + 2 + 1) * HEIGHTS.size(), str(asker.asked.size()))
	t.check("the rope is drawn far off its straight line meanwhile" + what, asker.farthest > 5.0, "%.1f m" % asker.farthest)
	t.eq("a ball in the middle of the drawn rope cuts it" + what, asker.missed, {})
	t.eq("a ball in the edge of the drawn rope cuts it" + what, asker.thin, {})
	t.eq("a ball 3 m clear of its edge does not" + what, asker.false_cuts, {})
	_clear(fight)


# A ball slower than a cut drifts in the rope by the wheel it has just come to: that rope pulls tight round it, and the
# one of the other wheel goes slack. The same flight far from every rope says how it has to go.
func _changes(hz: int) -> void:
	var fight := await _stand()
	var player: Player = fight.player
	var driver = fight.hand.mount_driver
	var view = driver.view()
	for i: int in [1, 2]:
		var wheel: int = 0 if i == 1 else 1
		var flights: Array = []
		var quickest := 0.0
		var moved := 0.0
		var cuts: int = driver.cuts()
		for near: bool in [false, true]:
			# First the other wheel is the nearer one, until its rope is taut and this one is slack.
			for tick in hz * 3:
				player.reset_to(Islands.WHEELS[1 - wheel].mouth + Vector3.UP * 4.0, Vector3.ZERO)
				await physics_frame
			var from: Vector3 = driver.rope_middle(i, 100.0) if near else Vector3(0, 300, 420)
			var slack: Vector3 = view.sag_of(i, 100.0)
			var was := slack
			player.reset_to(from, Vector3(2.0, 5.0, 0.0))
			var way: Array[Vector3] = []
			for tick in hz * 3:
				await physics_frame
				if near and T.plant_active("--plant-shove") and tick == hz / 4:
					player.state.velocity += Vector3.RIGHT * 2.0
					player.reset_to(player.shown_position(), player.state.velocity)
				if player.state.velocity.length() < Islands.RAM - 0.5 and way.size() == tick:
					way.append(player.shown_position() - from)
				elif near:
					# From here on it could cut. It waits high up on this side, and the rope goes on.
					player.reset_to(Islands.WHEELS[wheel].mouth + Vector3.UP * 4.0, Vector3.ZERO)
				if near:
					var now: Vector3 = view.sag_of(i, 100.0)
					quickest = maxf(quickest, now.distance_to(was) * hz * (4.0 if T.plant_active("--plant-jump") else 1.0))
					was = now
			flights.append(way)
			if near:
				moved = slack.distance_to(was)
		var apart := 0.0
		var ticks := mini(flights[0].size(), flights[1].size())
		for k in ticks:
			apart = maxf(apart, flights[0][k].distance_to(flights[1][k]))
		var what := " (rope %d, %d Hz)" % [i + 1, hz]
		t.check("the rope pulls tight meanwhile" + what, moved > 4.0, "%.1f m" % moved)
		t.check("the rope takes its time" + what, quickest < 12.0, "%.1f m/s" % quickest)
		t.check("a slow ball flies on as if no rope were there" + what, ticks > hz / 4 and apart < 0.02 and driver.cuts() == cuts, "%.3f m apart in %d ticks, %d cut" % [apart, ticks, driver.cuts()])
	_clear(fight)


func _clear(fight: Dictionary) -> void:
	fight.hand.fleet.ctx.flow.free()
	fight.hand.fleet.heard.free()
	fight.world.free()


func _stand() -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	world.add_child(island)
	var rig = IsleRig.attach(island, _tip_shape())
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(500, 2, 500)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var events := Events.new()
	var player := Player.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var hand := Warden.new()
	world.add_child(hand)
	hand.setup(player, Gap.new(), world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	hand.fleet = Fleet.new()
	hand.fleet.ctx.flow = Flow.new()
	var game := Game.new()
	world.add_child(game)
	hand.fleet.ctx.root = game
	await physics_frame
	await physics_frame
	var asker := Asker.new()
	asker.driver = hand.mount_driver
	asker.bowl = Gap.new()
	world.add_child(asker)
	return {"world": world, "player": player, "hand": hand, "rig": rig, "asker": asker}


# Along the rope and beside it, on both sides.
func _flies_beside(i: int, cut: int, player: Player, driver) -> void:
	var level := (Islands.TOPS[i] - Islands.FEET[i]).slide(Vector3.UP).normalized()
	for side: float in [-1.0, 1.0]:
		# As far as that from where the lump is thickest.
		player.reset_to(driver.rope_middle(i, 125.0) + level.cross(Vector3.UP) * (BESIDE_M + 0.6 * Islands.BRAID) * side - level * 6.0, level * SPEED)
		for tick in HZ / 3:
			await physics_frame
	t.eq("a real ball that flies beside rope %d cuts nothing" % (i + 1), driver.cuts(), cut)
