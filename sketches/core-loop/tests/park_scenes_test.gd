extends SceneTree

# The Dam's four storytelling scenes, at every distance: each mesh is one draw, the part that is hit or
# turns is there under its own name on the same pivot, the gauge needle turns and the stoplog lamp is lit.

const ParkScenes := preload("res://src/presentation/park_scenes.gd")
const ROWS := "res://src/world/park/props/park_dam.json"

# Where each Hit_ part turns, in its scene's own space. These are the hinges; a rebuild may not move them.
const PIVOTS := {
	"dam_gate_crew_break": Vector3(-1.88, 2.32, -0.36),
	"dam_stoplog_rack": Vector3(0.0, 0.90, 0.13),
	"dam_gauge_board": Vector3(0.04, 1.68, 0.155),
	"dam_wash_line": Vector3(-3.60, 3.12, 0.0),
}
# A farther level may leave out small pieces of a Hit_ part, never the piece that makes its shape.
const KEEPS_OF_LENGTH := 0.85

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	ParkScenes.reset_cache()
	var rows: Array = (JSON.parse_string(FileAccess.get_file_as_string(ROWS)) as Dictionary).get("scenes", [])
	var parent := Node3D.new()
	root.add_child(parent)
	var holders := ParkScenes.attach_for_map(parent, "park_dam", rows, func(x: float, z: float, _y: float) -> Vector3:
		return Vector3(x, 0.0, z))
	_check(holders.size() == PIVOTS.size(), "%d scenes built of %d" % [holders.size(), PIVOTS.size()])
	for holder in holders:
		_scene(holder)
	_needle(holders)
	_lamp(parent, holders)
	# The light of the first park hangs on that park, so it goes with it.
	parent.free()
	_light_outlasts_the_park(rows)
	ParkScenes.reset_cache()
	print("park_scenes_test: %s %d/%d" % ["PASS" if failures == 0 else "FAIL", checks - failures, checks])
	quit(0 if failures == 0 else 1)


func _scene(holder: Node3D) -> void:
	var id := String(holder.get_meta("scene_id"))
	var hit_name := String(holder.get_meta("hit_node"))
	var near_length := 0.0
	for lod in 3:
		var inst := holder.get_node_or_null("%s_lod%d" % [id, lod])
		_check(inst != null, "%s has level %d" % [id, lod])
		if inst == null:
			continue
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() == 2, "%s level %d is two meshes (%d)" % [id, lod, meshes.size()])
		for view: MeshInstance3D in meshes:
			var surfaces := view.mesh.get_surface_count()
			var worn := view.get_active_material(0) if surfaces > 0 else null
			_check(surfaces == 1 and worn != null and worn.resource_name == ParkScenes.ATLAS_SLOT,
				"%s level %d %s is one draw in the scenes' own material" % [id, lod, view.name])
		var hit := inst.find_child(hit_name, true, false) as MeshInstance3D
		_check(hit != null, "%s level %d has %s" % [id, lod, hit_name])
		if hit == null:
			continue
		var at: Vector3 = holder.global_transform.affine_inverse() * hit.global_position
		_check(at.distance_to(PIVOTS[id]) < 0.002, "%s level %d %s turns at %s" % [id, lod, hit_name, at])
		var length := hit.mesh.get_aabb().get_longest_axis_size()
		if lod == 0:
			near_length = length
		_check(length >= near_length * KEEPS_OF_LENGTH and length > 0.0,
			"%s level %d %s keeps its length (%.2f of %.2f m)" % [id, lod, hit_name, length, near_length])


func _needle(holders: Array[Node3D]) -> void:
	for holder in holders:
		if String(holder.get_meta("scene_id")) != "dam_gauge_board":
			continue
		for level: float in [0.0, 1.0]:
			var turned := ParkScenes.set_needle_level(holder, level)
			var want := deg_to_rad(float(holder.get_meta("needle_full_deg" if level > 0.5 else "needle_empty_deg")))
			var at_want := 0
			for node: Node3D in holder.find_children("Hit_needle", "MeshInstance3D", true, false):
				at_want += int(absf(angle_difference(node.rotation.z, want)) < 0.001)
			_check(turned and at_want == 3, "gauge at %.0f turns the needle on %d of 3 levels" % [level, at_want])
		return
	_check(false, "a gauge board to turn")


func _lamp(parent: Node3D, holders: Array[Node3D]) -> void:
	for holder in holders:
		if String(holder.get_meta("scene_id")) != "dam_stoplog_rack":
			continue
		_check(holder.get_node_or_null("SceneLampBulb") != null, "the stoplog rack has its bulb")
		var light := parent.find_child("SceneLampLight_dam_stoplog_rack", true, false) as OmniLight3D
		_check(light != null and light.visible and light.light_energy > 0.0, "the stoplog rack's lamp is lit")
		return
	_check(false, "a stoplog rack to light")


# A light freed with its park crashes the renderer. It stays, dark, and the next park's lamp takes it over.
func _light_outlasts_the_park(rows: Array) -> void:
	var stays := Node3D.new()
	root.add_child(stays)
	var first: OmniLight3D = null
	for turn in 3:
		var park := Node3D.new()
		park.position = Vector3(10.0 * turn, 0.0, 0.0)
		root.add_child(park)
		ParkScenes.attach_for_map(park, "park_dam", rows, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z), stays)
		var lights := stays.find_children("*", "OmniLight3D", true, false)
		_check(lights.size() == 1 and park.find_children("*", "Light3D", true, false).is_empty(), "park %d: one light, outside the park" % turn)
		first = lights[0] if turn == 0 else first
		var bulb := park.find_child("SceneLampBulb", true, false) as Node3D
		_check(first == lights[0] and first.visible and first.global_position.distance_to(bulb.global_position) < 0.07, "park %d: the same light burns at the bulb" % turn)
		park.visible = false
		_check(not first.visible, "park %d: a hidden park's lamp is dark" % turn)
		park.visible = true
		_check(first.visible, "park %d: and burns when the park is shown again" % turn)
		park.free()
		_check(is_instance_valid(first) and not first.visible, "park %d: the light stays, dark, when the park goes" % turn)
