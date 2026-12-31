extends SceneTree
# guards: src/build/reward_gates.gd step

# A ball that rolls between a reward arch's posts and under its crossbar takes that arch's part at any
# height, mid-jump included. Height is its own bound (the crossbar); it never counts as a sideways miss.
# Free-placed gates count a crossing from the near side only. A map's own gates count from both sides on every map: where
# the fight ends says nothing about the side the ball comes from.
# A ball that is put down beyond an arch, as after a fall, went through none.
# PLANT --plant-one-way -> [each map's gates choose from both sides]

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const MAPS: Array[String] = ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_kilns", "park_track", "park_crown"]

var t := T.new("reward_gate_crossing_test")


class StubTerrain:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0.0, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()

	var gates := RewardGates.new()
	holder.add_child(gates)
	gates.setup(StubTerrain.new())
	for h: float in [0.0, 1.2, 5.2, 6.5]:
		t.check("free gate: a pass %.1f m up between the posts chooses the part" % h, await _cross(gates, h, 0.0, false), "")
	t.check("free gate: a ball flying over the crossbar (9 m up) chooses nothing", not (await _cross(gates, 9.0, 0.0, false)), "")
	t.check("free gate: a ground pass 6 m to the side chooses nothing", not (await _cross(gates, 0.0, 6.0, false)), "")
	t.check("free gate: a high pass 6 m to the side chooses nothing", not (await _cross(gates, 5.2, 6.0, false)), "")
	t.check("free gate: a pass 4.5 m to the side, within the posts' margin, chooses", await _cross(gates, 5.2, 4.5, false), "")
	t.check("free gate: a crossing from the far side chooses nothing", not (await _cross(gates, 1.2, 0.0, true)), "")
	t.check("free gate: a pass just under the crossbar chooses", await _cross(gates, RewardGates.HEIGHT - 0.1, 0.0, false), "")
	t.check("free gate: a pass just over the crossbar chooses nothing", not (await _cross(gates, RewardGates.HEIGHT + 0.1, 0.0, false)), "")
	t.check("free gate: a pass on the slope just inside SLOPE_BELOW chooses", await _cross(gates, -RewardGates.SLOPE_BELOW + 0.1, 0.0, false), "")
	t.check("free gate: a pass just past SLOPE_BELOW chooses nothing", not (await _cross(gates, -RewardGates.SLOPE_BELOW - 0.1, 0.0, false)), "")
	t.check("free gate: a pass at the edge of the posts' margin chooses", await _cross(gates, 0.0, RewardGates.WIDTH * 0.5 + 0.9, false), "")
	t.check("free gate: a pass just past the posts' margin chooses nothing", not (await _cross(gates, 0.0, RewardGates.WIDTH * 0.5 + 1.1, false)), "")
	gates.close()
	for h: float in [-RewardGates.SLOPE_BELOW + 0.1, 0.0, 5.2, RewardGates.HEIGHT - 0.1]:
		for lateral: float in [0.0, 4.5, 6.0]:
			var rel := Vector3(lateral, h, 0.0)
			t.eq("inside_arch agrees with a crossing %.1f m up, %.1f m across" % [h, lateral],
				RewardGates.inside_arch(rel, Vector3.FORWARD), lateral < 5.0)
	t.near("sideways ignores height", RewardGates.sideways(Vector3(3.0, 5.2, -7.0), Vector3.FORWARD), 3.0)

	_on_map(holder, gates, "park_flume")
	t.check("slot gate: a near-side pass 5.2 m up chooses", await _cross(gates, 5.2, 0.0, false), "")
	t.check("slot gate: a crossing from the far side chooses", await _cross(gates, 1.2, 0.0, true), "")
	t.check("slot gate: a ball flying over the crossbar chooses nothing", not (await _cross(gates, 9.0, 0.0, true)), "")
	var silent := []
	for map_id: String in MAPS:
		var terrain = _on_map(holder, gates, map_id)
		if T.plant_active("--plant-one-way"):
			for slot: Dictionary in terrain.map().gate_slots:
				slot["one_way"] = true
		for from_far: bool in [false, true]:
			if not await _cross(gates, 1.2, 0.0, from_far):
				silent.append([map_id, "far" if from_far else "near"])
	t.check("slot gate: a ball put down 6 m beyond it chooses nothing", not (await _cross(gates, 1.2, 0.0, false, true)), "")
	t.eq("each map's gates choose from both sides", silent, [])

	holder.queue_free()
	await process_frame
	quit(t.verdict())


func _on_map(holder: Node3D, gates, map_id: String):
	var terrain = Terrain.new({"DEFS": [{"stage": 1, "world": 1, "map": map_id}]})
	terrain.build(holder)
	terrain.use(1)
	gates.setup(terrain)
	return terrain


# Opens one gate, then moves the ball through its plane at `height` over the gate's base and `lateral`
# metres across the way through; returns whether the part was chosen.
func _cross(gates, height: float, lateral: float, from_far: bool, put_down := false) -> bool:
	var picked := []
	var take := func(id: String) -> void: picked.append(id)
	gates.chosen.connect(take)
	gates.open(["impact_driver"], Vector3(0.0, 0.0, 500.0), Vector3.FORWARD)
	var offer: Dictionary = gates.offers[0]
	var at: Vector3 = offer["at"]
	var facing: Vector3 = offer["facing"]
	var across := Vector3.UP.cross(facing).normalized()
	var lead := 3.0 * (1.0 if from_far else -1.0)
	var base := at + across * lateral + Vector3.UP * height
	for _tick in ceili(RewardGates.READY_S * Engine.physics_ticks_per_second) + 2:
		await physics_frame
	gates.step(base + facing * lead * 4.0)
	gates.step(base + facing * lead)
	if put_down:
		gates.ball_put_down()
	gates.step(base - facing * lead)
	gates.chosen.disconnect(take)
	gates.close()
	return picked.size() == 1
