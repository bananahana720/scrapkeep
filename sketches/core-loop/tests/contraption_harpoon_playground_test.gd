extends SceneTree

const T := preload("res://tests/support/t.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Augments := preload("res://src/movement/augments.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# Round 1: Harpoon-reactive contraptions & live sightline arcs.
# Verifies across 60 / 90 / 120 Hz:
#   1. Cables, launchers, valves, and cracked walls expose WORLD_ANCHOR_GROUP + ANCHOR_GROUP
#      bite bodies on the grapple layer so every pilot's harpoon can latch them natively.
#   2. Cable grapple-chaining fires a boosted RideRail.line zip ride (both on auto-approach
#      and on release-snap) and emits cable_grapple_chained.
#   3. Launcher ballistic preview arc & landing beacon are drawn as ArrayMesh nodes
#      (zero CylinderMesh/BoxMesh clash) and grapple-drop chains cleanly into launcher fire.
#   4. Harpoon-yanking a pressure valve spins it open, drops the line, disables the bite body,
#      and emits valve_yanked + valve_smashed + route_opened.
#   5. Harpoon-yanking a cracked shortcut wall breaks it cleanly, disables the bite body, and
#      emits wall_yanked + wall_crumbled + route_opened.
#   6. Reset restores all bite bodies, collars, valves, and walls deterministically.
#      A wall with a wreck of its own gets it back whole, a wall that leaves rubble loses it, twice over.
#   7. Harpoon.swing_arc_points uses 26.0 default gravity and Harpoon.chain_snap_hint finds
#      a reachable cable/launcher target along the swing arc.

var _t := T.new("contraption_harpoon_playground_test")


class FakeKit extends RefCounted:
	var hooked := false
	var winching := false
	var sprinting := false
	var gliding := false
	var anchor_body: Node3D = null
	var drop_reasons: Array[String] = []

	func drop_line(reason := "") -> void:
		hooked = false
		winching = false
		anchor_body = null
		drop_reasons.append(reason)


func _initialize() -> void:
	call_deferred("_run")


func _flat_ground(x: float, z: float, _lift := 0.0) -> Vector3:
	return Vector3(x, 0.0, z)


func _make_contraptions() -> Dictionary:
	var map = Gorge.new()
	map.contraptions = [
		{"kind": "cable", "id": "test_zip", "from": Vector3(0.0, 12.0, 0.0), "to": Vector3(0.0, 10.0, 80.0), "radius": 4.0, "floor": 18.0},
		{"kind": "launcher", "id": "test_cannon", "style": "cannon", "at": Vector2(40.0, 0.0), "radius": 4.0,
			"target": Vector3(40.0, 18.0, 90.0), "floor": 26.0, "min_flight": 2.4, "charge": 2.0},
		{"kind": "valve", "id": "test_valve", "at": Vector2(80.0, 0.0),
			"door": {"at": Vector2(80.0, 14.0), "size": Vector3(12.0, 6.0, 1.0), "turn": 0.0}},
		{"kind": "cracked_wall", "id": "test_wall", "at": Vector2(120.0, 0.0),
			"size": Vector3(10.0, 6.0, 1.2), "turn": 0.0, "break_at_cruise": true},
	]
	var c = Contraptions.new()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(c)
	c.setup(map, Callable(self, "_flat_ground"), 14.0, 26.0)
	return {"node": c, "holder": holder}


func _fact_names(facts: Array) -> Array[String]:
	var out: Array[String] = []
	for f in facts:
		if f is Dictionary and f.has("fact"):
			out.append(String(f["fact"]))
	return out


func _all_vc_enabled(root_node: Node) -> bool:
	var saw_vc := false
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.mesh is ArrayMesh):
			continue
		var am := mi.mesh as ArrayMesh
		for s in am.get_surface_count():
			if (am.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0:
				saw_vc = true
				if not _shows_vertex_colour(mi.get_active_material(s)):
					return false
	return saw_vc


# The see-through paint of props near the ball carries the same switch. Any other material does not show the colours.
func _shows_vertex_colour(mat: Material) -> bool:
	if mat is StandardMaterial3D:
		return mat.vertex_color_use_as_albedo
	return mat is ShaderMaterial and mat.shader == ClearViewProps.PAINT and mat.get_shader_parameter("vertex_paint") == true


# The paint of the ring's body, then that of the strip inside it.
func _hoop_paints(ring: Node) -> Array:
	var view := ring.find_child("ShackleRing", true, false) as MeshInstance3D
	return [view.get_active_material(0), view.get_active_material(1)]


# The same model with one coloured surface in a paint that hides its colours: the check has to see each of them.
func _finds_hidden_colour(root_node: Node) -> bool:
	for mi: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count() if mi.mesh is ArrayMesh else 0:
			if ((mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) == 0:
				continue
			var kept := mi.get_surface_override_material(s)
			var over := mi.material_override
			mi.material_override = null
			var found := true
			var see_through := ClearViewProps.material(StandardMaterial3D.new())
			for hiding: Material in [see_through, StandardMaterial3D.new(), ShaderMaterial.new()]:
				mi.set_surface_override_material(s, hiding)
				found = found and not _all_vc_enabled(root_node)
			mi.set_surface_override_material(s, kept)
			mi.material_override = over
			return found
	return false


func _run() -> void:
	await process_frame
	for hz in [60, 90, 120]:
		await _check_hz(hz)
	_check_broken_walls_come_back()
	_check_sightlines_and_harpoon_helpers()
	quit(_t.verdict())


func _check_hz(hz: int) -> void:
	var dt := 1.0 / float(hz)
	var tag := "[%dHz]" % hz
	var made := _make_contraptions()
	var c = made["node"]
	var holder: Node3D = made["holder"]

	await physics_frame
	var space := holder.get_world_3d().direct_space_state
	var bodies: Array = c.bite_bodies()
	_t.eq(tag + " four interactive bite bodies built", bodies.size(), 4)
	for b: Node3D in bodies:
		var co := b as CollisionObject3D
		_t.check(tag + " bite body %s is a grapple-only world anchor" % b.name,
			co != null and co.collision_layer == Augments.GRAPPLE_HANDLE_MASK and co.collision_mask == 0
			and b.is_in_group(Augments.WORLD_ANCHOR_GROUP)
			and b.is_in_group(Augments.ANCHOR_GROUP))

		var origin := b.global_position + Vector3.FORWARD * 6.0
		var aimed := Augments.grapple_target(space, origin, Vector3.BACK, origin, 10.0, 0.0)
		_t.check(tag + " harpoon hits %s" % b.name, aimed.get("body") == b, str(aimed))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, b.global_position, Augments.WORLD_MASK))
		_t.check(tag + " no phantom wall at %s" % b.name, hit.get("collider") != b, str(hit))

	# 1. Cable grapple-chain auto-latch with speed boost
	var kit := FakeKit.new()
	var cable: Dictionary = c.cables[0]
	kit.hooked = true
	kit.anchor_body = cable["bite_body"]
	var far_ball := Vector3(0.0, 12.0, -7.0)
	var facts: Array = c.step(dt, far_ball, Vector3(0.0, 0.0, 20.0), kit, false)
	var names := _fact_names(facts)
	_t.check(tag + " cable grapple-chain fires boosted ride",
		names.has("ride_grapple_line") and names.has("cable_grapple_chained")
		and not kit.hooked and kit.drop_reasons.has("ride"),
		str(names))
	var ride = null
	for f in facts:
		if f is Dictionary and f.get("kind") == "ride":
			ride = f["ride"]
	_t.check(tag + " cable grapple ride keeps >= 1.15x planar speed boost",
		ride != null and float(ride.release_speed) >= 20.0 * Contraptions.CABLE_GRAPPLE_BOOST - 0.01,
		"release=%.2f" % (float(ride.release_speed) if ride != null else -1.0))

	# 2. Cable release-snap (hook released right outside touch radius)
	c.reset()
	var kit_rel := FakeKit.new()
	kit_rel.hooked = true
	kit_rel.anchor_body = cable["bite_body"]
	c.step(dt, Vector3(0.0, 12.0, -10.0), Vector3(0.0, 0.0, 16.0), kit_rel, false)
	kit_rel.hooked = false
	kit_rel.anchor_body = null
	var rel_facts: Array = c.step(dt, Vector3(0.0, 12.0, -9.5), Vector3(0.0, 0.0, 18.0), kit_rel, false)
	_t.check(tag + " cable release-snap catches player on swing release",
		_fact_names(rel_facts).has("cable_grapple_chained"), str(_fact_names(rel_facts)))

	# 3. Launcher grapple-drop triggers cannon arc fire cleanly once charged
	var far_away := Vector3(500.0, 20.0, 500.0)
	for _i in ceili(2.1 / dt):
		c.step(dt, far_away, Vector3.ZERO, null, false)
	var kit_l := FakeKit.new()
	var launcher: Dictionary = c.launchers[0]
	kit_l.hooked = true
	kit_l.anchor_body = launcher["bite_body"]
	var l_facts: Array = c.step(dt, Vector3(40.0, 4.5, -5.0), Vector3(0.0, -8.0, 15.0), kit_l, false)
	_t.check(tag + " launcher grapple-drop chains straight into cannon fire",
		_fact_names(l_facts).has("cannon_fired") and _fact_names(l_facts).has("launcher_grapple_chained")
		and not kit_l.hooked, str(_fact_names(l_facts)))

	# 4. Pressure valve harpoon yank opens valve from distance
	var kit_v := FakeKit.new()
	var valve: Dictionary = c.valves[0]
	kit_v.hooked = true
	kit_v.winching = true
	kit_v.anchor_body = valve["bite_body"]
	var v_facts: Array = c.step(dt, Vector3(80.0, 4.0, -18.0), Vector3(0.0, 0.0, 4.0), kit_v, false)
	_t.check(tag + " valve harpoon yank opens valve & disables bite",
		bool(valve["open"]) and _fact_names(v_facts).has("valve_yanked")
		and _fact_names(v_facts).has("valve_smashed") and _fact_names(v_facts).has("route_opened")
		and (valve["bite_body"] as CollisionObject3D).collision_layer == 0,
		str(_fact_names(v_facts)))

	# 5. Cracked wall harpoon yank shatters barrier from distance
	var kit_w := FakeKit.new()
	var wall: Dictionary = c.walls[0]
	kit_w.hooked = true
	kit_w.winching = true
	kit_w.anchor_body = wall["bite_body"]
	var w_facts: Array = c.step(dt, Vector3(120.0, 5.0, -20.0), Vector3(0.0, 0.0, 5.0), kit_w, false)
	_t.check(tag + " cracked wall harpoon yank shatters barrier & disables bite",
		bool(wall["broken"]) and _fact_names(w_facts).has("wall_yanked")
		and _fact_names(w_facts).has("wall_crumbled") and _fact_names(w_facts).has("route_opened")
		and (wall["bite_body"] as CollisionObject3D).collision_layer == 0,
		str(_fact_names(w_facts)))

	# 6. Reset restores all bite bodies & collars cleanly
	c.reset()
	_t.check(tag + " reset restores valve & wall open/broken + bite layers",
		not bool(valve["open"]) and not bool(wall["broken"])
		and (valve["bite_body"] as CollisionObject3D).collision_layer == Augments.GRAPPLE_HANDLE_MASK
		and (wall["bite_body"] as CollisionObject3D).collision_layer == Augments.GRAPPLE_HANDLE_MASK
		and (valve["bite_collar"] as Node3D).visible
		and (wall["bite_collar"] as Node3D).visible)

	holder.free()


func _check_broken_walls_come_back() -> void:
	var map = Gorge.new()
	map.contraptions = [
		{"kind": "cracked_wall", "id": "slot_bulkhead", "at": Vector2.ZERO, "size": Vector3(10.0, 8.0, 1.4), "turn": 0.0,
			"break_at_cruise": true, "model": "world_one/slot_bulkhead", "wreck": "world_one/slot_bulkhead_broken", "stays": ["BulkheadFrame"]},
		{"kind": "cracked_wall", "id": "crust", "at": Vector2(60.0, 0.0), "size": Vector3(10.0, 8.0, 1.4), "turn": 0.0,
			"break_at_cruise": true, "kit": "crust_wall"},
	]
	var c = Contraptions.new()
	root.add_child(c)
	c.setup(map, Callable(self, "_flat_ground"), 14.0, 26.0)
	var whole := c.get_child_count()
	for time in 2:
		for wall: Dictionary in c.walls:
			var kit := FakeKit.new()
			kit.hooked = true
			kit.winching = true
			kit.anchor_body = wall["bite_body"]
			c.step(1.0 / Engine.physics_ticks_per_second, wall["home"] + Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, 5.0), kit, false)
			_t.check("%s breaks, time %d" % [wall["spec"]["id"], time + 1], bool(wall["broken"]))
		_t.check("the bulkhead's wreck shows, time %d" % (time + 1), is_instance_valid(c.walls[0]["wreck"]) and c.walls[0]["wreck"].visible)
		_t.check("the crust leaves rubble, time %d" % (time + 1), c.get_node_or_null("crust_rubble") != null)
		c.reset()
		_t.check("the bulkhead's wreck waits hidden, time %d" % (time + 1), is_instance_valid(c.walls[0]["wreck"]) and not c.walls[0]["wreck"].visible)
		_t.check("the crust's rubble is gone, time %d" % (time + 1), c.get_node_or_null("crust_rubble") == null)
		_t.check("both walls stand again, time %d" % (time + 1), c.walls.all(func(w: Dictionary) -> bool: return not w["broken"] and w["body"].visible))
	_t.check("nothing is left over", c.get_child_count() <= whole, "%d, then %d" % [whole, c.get_child_count()])
	c.free()


func _check_sightlines_and_harpoon_helpers() -> void:
	var made := _make_contraptions()
	var c = made["node"]
	var holder: Node3D = made["holder"]

	var runway: Node = c.find_child("test_zip_CableRunway", true, false)
	var mast_from: Node = c.find_child("test_zip_MastFrom", true, false)
	var mast_to: Node = c.find_child("test_zip_MastTo", true, false)
	var shackle_ring: Node = c.find_child("test_zip_ShackleRing", true, false)
	var arrival_fitting: Node = c.find_child("CableArrivalFitting", true, false)
	var arc: Node = c.find_child("test_cannon_ArcGuide", true, false)
	var mouth_mark: Node = c.find_child("test_cannon_MouthMark", true, false)
	var landing: Node = c.find_child("LandingMark_test_cannon", true, false)
	var lamp_mmi := runway.find_child("CableWorkLamps", true, false) as MultiMeshInstance3D if runway != null else null
	_t.check("cable work lamps batched into single MultiMesh draw",
		lamp_mmi != null and lamp_mmi.multimesh != null and lamp_mmi.multimesh.instance_count >= 7 and arrival_fitting != null)
	_t.check("grounded steel masts and arrival fitting built for zip cable",
		mast_from != null and mast_to != null and arrival_fitting != null)
	_t.check("zip_shackle_ring GLB loads with vertex_color_use_as_albedo on color surfaces",
		shackle_ring != null and _all_vc_enabled(shackle_ring) and _all_vc_enabled(mast_from))
	_t.check("planted: a ring or a mast whose paint hides its vertex colours is found",
		shackle_ring != null and _finds_hidden_colour(shackle_ring) and _finds_hidden_colour(mast_from))
	_t.check("launcher has ground-conformed mouth & landing marks",
		mouth_mark != null and landing != null)
	var bad_prims: Array = arc.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return m.mesh is CylinderMesh or m.mesh is BoxMesh)
	_t.check("launcher guide uses ArrayMesh (zero Cylinder/Box clash)", bad_prims.is_empty())
	var rails := [{"id": "trestle_1", "kind": "trestle", "from": Vector3(0.0, 12.0, 0.0), "to": Vector3(0.0, 12.0, 40.0), "floor": 18.0, "width": 3.0}]
	var rolling := Vector3(0.0, 0.0, 22.0)
	var caught := RideRail.find_nearest_rail(rails, Vector3(1.5, 12.2, 6.0), rolling, RideRail.RAIL_SNAP_RADIUS)
	var _caught: bool = _t.check("a rail near the ball catches it", String(caught.get("id", "")) == "trestle_1", str(caught))
	var _faster: bool = _t.near("and sends it off a fifth faster than it came", float(RideRail.rivet_grind(caught, Vector3(1.5, 12.2, 6.0), rolling.length(), 14.0).get("release_speed")),
		rolling.length() * 1.2, 0.01)
	var _missed: bool = _t.check("a rail out of reach does not", RideRail.find_nearest_rail(rails, Vector3(40.0, 12.0, 6.0), rolling, RideRail.RAIL_SNAP_RADIUS).is_empty())
	var targets: Array = c.grapple_targets()
	_t.eq("grapple_targets exposes all 4 active contraptions", targets.size(), 4)
	var arc_26 := Harpoon.swing_arc_points(Vector3(0.0, 12.0, -10.0), Vector3(0.0, 0.0, 22.0), Vector3(0.0, 22.0, 0.0), 14.5, 10)
	var arc_18 := Harpoon.swing_arc_points(Vector3(0.0, 12.0, -10.0), Vector3(0.0, 0.0, 22.0), Vector3(0.0, 22.0, 0.0), 14.5, 10, 18.0)
	_t.check("swing_arc_points defaults to real 26.0 gravity", arc_26[-1] != arc_18[-1],
		"y26=%.2f y18=%.2f" % [arc_26[-1].y, arc_18[-1].y])
	var hint := Harpoon.chain_snap_hint(Vector3(0.0, 12.0, -10.0), Vector3(0.0, 0.0, 22.0), Vector3(0.0, 22.0, 0.0), 14.5, targets, 6.5)
	_t.check("chain_snap_hint detects zip cable along swing arc",
		String(hint.get("id", "")) == "test_zip" and String(hint.get("kind", "")) == "cable", str(hint))

	# High-drop cable ends (> MAST_MAX_H) skip the ground mast instead of floating a 55m stick tower.
	var sky_map = Gorge.new()
	sky_map.contraptions = [
		{"kind": "cable", "id": "sky_drop_zip", "from": Vector3(0.0, Contraptions.MAST_MAX_H + 52.0, 0.0),
			"to": Vector3(0.0, 10.0, 80.0), "radius": 4.0, "floor": 18.0},
		{"kind": "cable", "id": "hung_zip", "from": Vector3(30.0, 12.0, 0.0), "to": Vector3(30.0, 10.0, 80.0), "radius": 4.0,
			"floor": 18.0, "hung": true, "hoop": "ash"},
	]
	var sky_c = Contraptions.new()
	holder.add_child(sky_c)
	sky_c.setup(sky_map, Callable(self, "_flat_ground"), 14.0, 26.0)
	_t.check("high-drop zip (> MAST_MAX_H) skips floating from-mast while grounding to-mast",
		sky_c.find_child("sky_drop_zip_MastFrom", true, false) == null
		and sky_c.find_child("sky_drop_zip_MastTo", true, false) != null)
	_t.check("a hung ring has no mast under it, and its cable still ends on one",
		sky_c.find_child("hung_zip_MastFrom", true, false) == null
		and sky_c.find_child("hung_zip_MastTo", true, false) != null)

	var ash := _hoop_paints(sky_c.find_child("hung_zip_ShackleRing", true, false))
	var plain := _hoop_paints(sky_c.find_child("sky_drop_zip_ShackleRing", true, false))
	_t.check("a row with a hoop has its ring in that paint, and the lit strip as on every other ring",
		ash[0] == load(Contraptions.HOOP_PAINTS["ash"]) and plain[0] != ash[0] and ash[1] == plain[1], "%s, %s" % [ash, plain])

	# The cable lamps' chase respects MotionPrefs.reduced_motion and runs in motion.
	var chase := lamp_mmi.material_override as ShaderMaterial
	var prev_rm: bool = MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	var frozen_p := float(chase.get_shader_parameter("run_phase"))
	c.step_sightline_motion(0.35)
	_t.check("sightline lamp chase respects MotionPrefs.reduced_motion",
		is_equal_approx(float(chase.get_shader_parameter("run_phase")), frozen_p))
	MotionPrefs.reduced_motion = false
	var saw_change := false
	for _k in 8:
		c.step_sightline_motion(0.18)
		if not is_equal_approx(float(chase.get_shader_parameter("run_phase")), frozen_p):
			saw_change = true
	_t.check("sightline motion runs the cable lamps", saw_change,
		"frozen=%.3f after=%.3f" % [frozen_p, float(chase.get_shader_parameter("run_phase"))])
	MotionPrefs.reduced_motion = prev_rm

	holder.free()
