extends "res://tests/support/stay_company_rig.gd"
# smoke: timeout=300s

# Every secret that the camp and the results plate count for the Dig is there to be found, in one run of its two parks:
# it is built, the road network comes to it, and a real ball at speed opens it and files it.
# PLANT --plant-off-road -> [pit_sealed_portal_cache: the way from the drop-in comes to it]: the place is moved half a kilometre away

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "untyped_declaration")

const Secrets := preload("res://src/core/secrets.gd")
const Codex := preload("res://src/core/codex.gd")
const CampMenu := preload("res://src/ui/camp_menu.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const WORLD := 2
const STAGES := [3, 4]
const NEAR_ROAD_M := 20.0
const SPEED := 34.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("dig_secrets_test")
	var counted: Array = Secrets.WORLD_CODEX[WORLD]
	var opened := []
	for stage: int in STAGES:
		await _enter(stage, true)
		var map_id := String(g.ctx.stages.of(stage)["map"])
		var graph = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
		for spot: Dictionary in _spots(stage):
			var id: String = spot["id"]
			t.check("%s is counted" % id, counted.has(id))
			var foot: Vector3 = spot["at"] + (Vector3(500.0, 0.0, 0.0) if T.plant_active("--plant-off-road") else Vector3.ZERO)
			var node: int = graph.nearest(foot)
			var road: Vector3 = graph.position(node)
			t.check("%s: the way from the drop-in comes to it" % id, is_finite(graph.d_spawn_node(node))
				and Vector2(road.x - foot.x, road.z - foot.z).length() <= NEAR_ROAD_M, "%.1f m off" % Vector2(road.x - foot.x, road.z - foot.z).length())
			t.check("%s is not known before" % id, not g.ctx.codex.known(id))
			await _ram(spot, graph)
			t.check("%s: a ball at speed opens it and files it" % id, g.ctx.codex.known(id))
			opened.append(id)
	var want := counted.duplicate()
	want.sort()
	opened.sort()
	t.eq("the two parks hold every counted secret", opened, want)
	var read: Dictionary = CampMenu.reading(g)["secrets"].filter(func(row): return row["world"] == WORLD)[0]
	t.eq("the camp says all of them are found", [read["found"], read["total"]], [counted.size(), counted.size()])
	var disk := Codex.new()
	root.add_child(disk)
	disk.setup(g.events, g.run, g.flow, g.storage_dir)
	t.eq("and the next sitting knows it", Secrets.world_count(WORLD, disk.known)["found"], counted.size())
	disk.free()
	g.free()
	quit(t.verdict())


# What files a secret on this stage: where it is hit, and the ways to come at it.
func _spots(stage: int) -> Array:
	var out := []
	for site in g.world.activities.sites:
		if is_instance_valid(site) and site.has_meta("find"):
			var codex: Dictionary = Secrets.find_entry(String(site.get_meta("find")))["codex"]
			var face: Vector3 = site.wall.global_position - site.pedestal
			out.append({"id": codex["id"], "at": site.wall.global_position, "ways": [-Vector3(face.x, 0.0, face.z).normalized()]})
	var works = g.world.contraptions[stage]
	for thing: Dictionary in works.valves + works.walls:
		if not thing["spec"].has("codex"):
			continue
		var ways := []
		var at: Vector3
		if thing.has("wheel"):
			at = thing["at"]
			ways = range(8).map(func(i: int) -> Vector3: return Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0))
		else:
			at = thing["body"].global_position
			var through: Vector3 = thing["body"].global_basis.z.normalized()
			ways = [through, -through]
		out.append({"id": thing["spec"]["codex"]["id"], "at": at, "ways": ways})
	return out


# At each way in turn, and then from the places of the road round it that see it: a rock can hang in front of a door.
func _ram(spot: Dictionary, graph) -> void:
	var at: Vector3 = spot["at"]
	var starts: Array = spot["ways"].map(func(way: Vector3) -> Vector3: return _over(at - way * 12.0))
	starts.append_array(_sights(at, graph))
	for from: Vector3 in starts:
		g.player.reset_to(from, Vector3(at.x - from.x, 0.0, at.z - from.z).normalized() * SPEED)
		for i in int(0.8 * Engine.physics_ticks_per_second):
			await physics_frame
			if g.ctx.codex.known(spot["id"]):
				return


func _over(at: Vector3) -> Vector3:
	return Vector3(at.x, g.ctx.terrain.height(at.x, at.z) + 1.05, at.z)


func _sights(at: Vector3, graph) -> Array:
	var out := []
	for node: int in graph.node_count():
		var from: Vector3 = graph.position(node) + Vector3.UP * 1.05
		var off := Vector2(from.x - at.x, from.z - at.z).length()
		if off < 5.0 or off > 30.0 or absf(from.y - at.y) > 6.0 or not is_finite(graph.d_spawn_node(node)):
			continue
		var ray := PhysicsRayQueryParameters3D.create(from, Vector3(at.x, from.y, at.z))
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or Vector2(hit["position"].x - at.x, hit["position"].z - at.z).length() < 8.0:
			out.append(from)
	return out
