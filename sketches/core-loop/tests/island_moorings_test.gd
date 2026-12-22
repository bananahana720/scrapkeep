extends SceneTree

const T := preload("res://tests/support/t.gd")
const Warden := preload("res://src/combat/warden.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")

class Bowl:
	func height(_x: float, _z: float) -> float:
		return 46.0

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		out.fill(46.0)
		return out

var t := T.new("island_moorings_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _pass(hz)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _pass(hz: int) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	world.add_child(island)
	var rig = IsleRig.attach(island)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(360, 2, 360)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var still := deck.global_transform
	var player := Player.new()
	var events := Events.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var hand := Warden.new()
	world.add_child(hand)
	hand.setup(player, Bowl.new(), world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	await physics_frame
	await physics_frame
	var driver = hand.mount_driver
	if not t.check("park uses the braid fight", driver is Islands):
		world.free()
		return
	var moorings := hand.get_node("Moorings")
	if T.plant_active("--plant-rope"):
		moorings.get_node("Braid3").hide()
	var iris := moorings.get_node("Eye/Iris") as MeshInstance3D
	t.check("the forged eye keeps its vertex paint", iris.mesh is ArrayMesh and iris.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR)
	var tooth := moorings.find_child("Tooth2", true, false) as Node3D
	t.check("the winch carries the top tooth", tooth != null and is_equal_approx(tooth.position.y, 1.75))
	var seen := moorings.find_children("Braid*", "Node3D", false, false).filter(func(rope): return rope.visible)
	t.eq("three distinct ropes are visible", seen.size(), 3)
	player.reset_to(Vector3(-68, 78, 56), Vector3.BACK * 30.0)
	for tick in 3:
		await physics_frame
	t.eq("high deck calls for the tram", driver.plate_reading(hand).rope_goal, "ride_tram")
	player.reset_to(Vector3(-47, 104, 178), Vector3.BACK * 30.0)
	for tick in 3:
		await physics_frame
	t.eq("approach calls for the sail", driver.plate_reading(hand).rope_goal, "cut_rope")
	player.reset_to(Vector3(-47, 96, 205), Vector3.FORWARD * 30.0)
	for tick in 3:
		await physics_frame
	t.eq("turning back drops the sail cue", driver.plate_reading(hand).rope_goal, "ride_tram")
	await _climb(player, hz)
	hand.apply_posture_hit({"gain": 999.0, "shatter": true, "dealt": hand.max_hp})
	hand.take_damage(hand.max_hp)
	t.eq("a closed eye cannot be skipped", hand.chunks_left(), 3)
	var roll := Vector3.BACK * 24.0
	for i in 3:
		if i == 1:
			var foot: Vector3 = Islands.FEET[i] + Vector3.UP
			player.reset_to(foot, roll)
			for tick in 5:
				await physics_frame
			t.eq("return for the second tooth", driver.plate_reading(hand).rope_goal, "ram_winch")
			t.check("one pass takes one tooth", driver.turns == 1 and not driver.open)
			player.reset_to(foot - Vector3.BACK * 25.0, roll)
			await physics_frame
			await physics_frame
			player.reset_to(foot, roll)
		else:
			player.reset_to(Islands.slice_at(i, 85.0), roll)
		for tick in 3:
			await physics_frame
		var lash = moorings.get_node("WhipLane")
		var path: Vector3 = (hand.home - Islands.FEET[i]).slide(Vector3.UP).normalized()
		t.eq("only a broken drum clears the line to the eye", lash.contains(Islands.FEET[i] + path * 18.0 + Vector3.UP), i != 1)
		var cords := moorings.get_node("Braid%d/Cords" % (i + 1))
		var piece := cords.get_child(0) as MeshInstance3D
		var mat := piece.material_override as ShaderMaterial
		var seam: float = mat.get_shader_parameter("cut_m")
		var span: float = mat.get_shader_parameter("rope_length")
		t.eq("three complete cords", cords.get_child_count(), 3 * roundi(span / 24.0))
		t.check("cut meets an internal 24 m seam", seam > 0.0 and seam < span and is_zero_approx(fmod(seam, 24.0)))
		var torn := cords.get_child(int(seam / 24.0)) as MeshInstance3D
		t.check("the upper end turns its fray down to the seam", torn.get_instance_shader_parameter("section").z == 1.0 and torn.mesh.get_aabb().size.x > 25.0)
		t.eq("a cut switches to the eye", driver.plate_reading(hand).rope_goal, "smash_core")
		t.check("rope %d exposes the eye at %d Hz" % [i + 1, hz], driver.open)
		for tick in hz:
			await physics_frame
		t.near("all six free ends have opened", mat.get_shader_parameter("open"), 1.0, 0.001)
		if T.plant_active("--plant-bowl"):
			deck.rotation.x = 0.03
		t.check("bowl stays still while island tilts", deck.global_transform == still and rig.tilt_deg > 0.0)
		player.reset_to(hand.global_position, roll)
		for tick in 3:
			await physics_frame
		t.check("contact keeps the roll", player.state.velocity.dot(roll.normalized()) > 20.0)
		if i == 0:
			t.eq("first core takes one strike", driver.cleared, 1)
			await _phrase(player, moorings, hz, 1)
		else:
			t.eq("first strike leaves the same eye open", driver.cleared, i)
			t.eq("no extra mending on the backswing", hand.chunks_left(), 3 - i)
			t.eq("call for a turn while the core is out of reach", driver.plate_reading(hand).rope_goal, "turn_core")
			player.reset_to(Vector3(0, 47, 520))
			if i == 1:
				await _phrase(player, moorings, hz, 2)
			else:
				for tick in 2 * hz:
					await physics_frame
				t.check("the hand swings high", hand.global_position.y > 90.0)
				for tick in 2 * hz:
					await physics_frame
			t.check("a low return across the bowl", absf(hand.global_position.x) > 65.0 and hand.global_position.y < 55.0)
			t.eq("return requires another contact", driver.cleared, i)
			t.eq("return calls for the core", driver.plate_reading(hand).rope_goal, "smash_core")
			player.reset_to(hand.global_position, roll)
			for tick in 3:
				await physics_frame
			t.eq("second contact clears the phase", driver.cleared, i + 1)
			t.check("the return keeps the roll", player.state.velocity.dot(roll.normalized()) > 20.0)
	t.eq("last eye switches to the exit", driver.plate_reading(hand).rope_goal, "roll_gate")
	t.eq("the hand plucks once for each of six notes", driver.plucks, 6)
	player.reset_to(Vector3(-55, 47, 520))
	for tick in hz:
		await physics_frame
	t.check("the broken hand goes ahead of the pilot", is_instance_valid(hand) and hand.global_position.z > 565.0)
	for tick in hz * 6:
		await physics_frame
	t.check("released hand leaves the stage", not is_instance_valid(hand))
	t.check("stationary deck after release", deck.global_transform == still)
	t.near("keel meets the road", rig.tip_point().y, 52.0, 0.1)
	t.check("the road lands toward the gate", rig.tip_point().z > 560.0 and rig.tip_point().z < 665.0)
	var road := island.get_node_or_null("KeelRoad")
	if t.check("road has a collision surface", road is StaticBody3D):
		if T.plant_active("--plant-road"):
			road.collision_layer = 0
		await _roll_out(player, hz)
	world.free()
	await physics_frame


func _phrase(player: Player, moorings: Node, hz: int, cut: int) -> void:
	player.reset_to(Vector3(0, 47, 500))
	var notes := []
	var ticks := []
	var moving := false
	var previous: Node
	for tick in 5 * hz:
		await physics_frame
		var marks := moorings.find_children("Pluck*", "Node3D", false, false)
		if marks.is_empty():
			continue
		var mark = marks[0]
		var index := int(String(mark.name).right(1))
		if mark != previous:
			notes.append(index)
			ticks.append(tick)
			previous = mark
			var middle: Vector3 = mark.center.lerp(mark.end_point(), 0.5)
			t.check("line can be jumped", mark.contains(middle + Vector3.UP) and not mark.contains(middle + Vector3.UP * 6.0))
		var piece = moorings.get_node("Braid%d/Cords/Strand1_1" % index)
		var offset: Vector3 = piece.material_override.get_shader_parameter("pluck")
		moving = moving or offset.length() > 5.0
	t.check("the lower braid moves with the note", moving)
	t.eq("three plucks on tied ropes", notes, [2, 3, 2] if cut == 1 else [3, 3, 3])
	for i in range(1, ticks.size()):
		t.near("the interval follows the cut", float(ticks[i] - ticks[i - 1]) / hz, 1.6 if cut == 1 else 1.1, 1.0 / hz)


func _climb(player: Player, hz: int) -> void:
	for point in [Vector3(-135, 47, 490), Vector3(85, 47, 645), Vector3(0, 47, 420)]:
		player.reset_to(point)
		for tick in 6:
			await physics_frame
		player.source.press = {"jump_pressed": true}
		player.source.hold = {"jump_held": not T.plant_active("--plant-lift")}
		var high := 0.0
		for tick in hz * 4:
			await physics_frame
			high = maxf(high, player.shown_position().y)
			if high >= 76.0:
				break
		t.check("a way up within four seconds", high >= 76.0, "%s peaked at %.2f" % [point, high])
		player.source.hold = {}


func _roll_out(player: Player, hz: int) -> void:
	player.reset_to(Vector3(0, 47.1, 450), Vector3.BACK * 18.0)
	player.drive_basis = Basis.looking_at(Vector3.BACK)
	player.source.hold = {"move": Vector2(0, 1)}
	var high := 0.0
	var slowest := INF
	var at := player.shown_position()
	for tick in hz * 18:
		await physics_frame
		at = player.shown_position()
		high = maxf(high, at.y)
		slowest = minf(slowest, player.state.velocity.z)
		if at.z >= 660.0 or at.z < 430.0:
			break
	t.check("roll over the crest to the gate without a stop", high >= 52.6 and at.z >= 660.0 and absf(at.x) < 10.0 and slowest > 0.0,
			"peak %.2f, low speed %.2f, exit %s" % [high, slowest, at])
