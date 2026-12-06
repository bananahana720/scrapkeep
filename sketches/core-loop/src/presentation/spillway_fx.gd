extends Node3D

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

const SEEK_EVERY := 0.25
const PLACER_READY := 3
const MIST_COLOR := Color("dbe7e4")

var stage_root: Node3D
var map_id := ""
var landmark_kind := ""
var placed: Array[Node3D] = []
var mist_veils: Array[Dictionary] = []
var _mist_clock := 0.0
var _rows: Node
var _wait := 0.0


static func place(parent: Node3D, stage_root_ref: Node3D, map, sites: ParkSites) -> Node3D:
	var fx: Node3D = load("res://src/presentation/spillway_fx.gd").new()
	fx.name = "SpillwayFx"
	fx.stage_root = stage_root_ref
	fx.map_id = String(map.park.get("map", ""))
	fx.landmark_kind = String(map.park.get("landmark", {}).get("kind", ""))
	parent.add_child(fx)
	var rows := {}
	for row in map.park["park_rows"]:
		rows[String(row["id"])] = row
	for row_place in Specs.places_for_park(fx.map_id):
		for id in row_place.get("rows", []):
			if rows.has(id):
				fx._stand(row_place, rows[id], sites)
	fx.set_process(fx._landmark_place() != {})
	return fx


func _stand(spot: Dictionary, row: Dictionary, sites: ParkSites) -> void:
	var f := ParkSites.frame(row)
	var at: Vector2 = f["at"]
	if spot.get("foot", false):
		at += f["run"] * float(f["half_length"])
	var base := float(row["y"]) if row.get("y") != null else sites.height(at)
	var top := base + (0.0 if spot.get("foot", false) else float(row["size"][1]))
	var a := Anchor.make(String(spot["set"]))
	a.name = "WorldFx_%s_%s" % [spot["set"], row["id"]]
	a.transform = Transform3D(Basis(Vector3.UP, ParkSites.yaw_toward(-f["run"])), Vector3(at.x, top + float(spot.get("lift", 0.0)), at.y))
	add_child(a)
	placed.append(a)
	_attach_mist_veil(self, a.transform.origin, Vector3(-f["run"].x, 0.0, -f["run"].y))


func _attach_mist_veil(parent_node: Node3D, origin: Vector3, flow_dir: Vector3) -> void:
	var veil := MeshInstance3D.new()
	veil.name = "SpillwayMistVeil_%d" % mist_veils.size()
	veil.mesh = PropMeshes.spillway_mist_veil()
	veil.scale = Vector3(4.2, 1.35, 2.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(MIST_COLOR, 0.14)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	veil.material_override = mat
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.position = origin + Vector3.UP * 1.6
	parent_node.add_child(veil)
	var dir := flow_dir.normalized() if flow_dir.length_squared() > 0.001 else Vector3.FORWARD
	mist_veils.append({"node": veil, "base": veil.position, "dir": dir, "mat": mat, "phase": float(mist_veils.size()) * 1.3})


func step_mist(delta: float, reduced_motion := false) -> void:
	if reduced_motion:
		for row in mist_veils:
			var n: MeshInstance3D = row["node"]
			if is_instance_valid(n):
				n.position = row["base"]
		return
	_mist_clock += delta
	for row in mist_veils:
		var n: MeshInstance3D = row["node"]
		if not is_instance_valid(n):
			continue
		var phase: float = float(row["phase"])
		var drift := sin(_mist_clock * 0.9 + phase) * 1.4
		var rise := (0.5 + 0.5 * sin(_mist_clock * 1.3 + phase * 0.7)) * 0.65
		n.position = (row["base"] as Vector3) + (row["dir"] as Vector3) * drift + Vector3.UP * rise
		var mat: StandardMaterial3D = row["mat"]
		mat.albedo_color.a = 0.16 + 0.10 * (0.5 + 0.5 * cos(_mist_clock * 1.1 + phase))


func _landmark_place() -> Dictionary:
	for spot in Specs.places_for_park(map_id):
		if String(spot.get("landmark", "")) == landmark_kind and landmark_kind != "":
			return spot
	return {}


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = SEEK_EVERY
	if not is_instance_valid(_rows):
		_rows = stage_root.get_node_or_null("ParkRows") if is_instance_valid(stage_root) else null
		if _rows == null:
			return
	var landmark = _rows.get("landmark")
	if landmark is Node3D and is_instance_valid(landmark):
		set_process(false)
		stand_on_landmark(landmark)
	elif int(_rows.get("phase")) == PLACER_READY:
		set_process(false)


func stand_on_landmark(landmark: Node3D) -> Node3D:
	var spot := _landmark_place()
	if spot.is_empty():
		return null
	var local: Vector3 = spot["local"]
	var nodes: Array = spot.get("nodes", [])
	var found := nodes.map(func(n): return landmark.get_node_or_null(String(n))).filter(func(n): return n is Node3D)
	if not nodes.is_empty() and found.size() == nodes.size():
		local = Vector3.ZERO
		for n: Node3D in found:
			local += n.position
		local /= float(found.size())
	var a := Anchor.make(String(spot["set"]))
	a.position = local + (spot["offset"] as Vector3)
	landmark.add_child(a)
	placed.append(a)
	return a
