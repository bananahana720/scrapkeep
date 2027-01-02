extends SceneTree
# guards: src/presentation/dam_winch.gd build _skin

# PLANT --plant-no-tangents -> [every painted part has a place on the picture and tangents]
# PLANT --plant-off-picture -> [paint lies on the picture and bare iron beside it]
# PLANT --plant-built-alone -> [what a blow left in place keeps its paint]
# PLANT --plant-plain-paint -> [the whole and the torn drum wear the one baked skin]

# The first park's Warden has one baked skin, which his whole and his torn model have to lay on alike.

const Winch := preload("res://src/presentation/dam_winch.gd")
const T := preload("res://tests/support/t.gd")
const WHOLE := "res://assets/models/world_one/dw_eye_drum.glb"
const TORN := "res://assets/models/world_one/dw_eye_drum_torn.glb"
const PARTS := {WHOLE: ["Drum", "Dial_Front", "Dial_Back"],
	TORN: ["Hull_1", "Hull_2", "Dial_1", "Dial_2", "Cheek_1", "Cheek_2", "Face_1", "Face_2"]}
# Two pixels of the relief, and the least share of a torn hull or dial that the blow leaves in place.
const UV_OFF := 0.001
const LEAST_KEPT := 0.4
var t := T.new("dam_skin_test")


class Flat extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Machine extends RefCounted:
	var terrain := Flat.new()
	var home := Vector3.ZERO
	var fleet: Object
	var mount_driver: Object


class Still extends Winch:
	func pose(_w: Variant, _driver: Variant, _dt: float) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bald: Array = []
	var astray: Array = []
	var jumps: Array = []
	var plain: Array = []
	# Place, way out and UV of the whole drum's corners, by the centimetre they lie in.
	var places := {}
	var view := Still.new()
	root.add_child(view)
	view.build(Machine.new())
	if T.plant_active("--plant-plain-paint"):
		(view.find_child("Hull_1", true, false) as MeshInstance3D).material_override = StandardMaterial3D.new()
	for path: String in PARTS:
		var model := (load(path) as PackedScene).instantiate()
		for part: String in PARTS[path]:
			var paint := (view.find_child(part, true, false) as MeshInstance3D).material_override as ShaderMaterial
			if paint == null or paint.shader != Winch.BakedEnamel or paint.get_shader_parameter("relief") != Winch.EyeRelief or paint.get_shader_parameter("skin") != Winch.EyeSkin:
				plain.append(part)
			var data := (model.find_child(part, true, false) as MeshInstance3D).mesh.surface_get_arrays(0)
			if data[Mesh.ARRAY_TEX_UV] == null or data[Mesh.ARRAY_TANGENT] == null or T.plant_active("--plant-no-tangents"):
				bald.append(part)
			var at: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var tally := Vector3i.ZERO
			for i in at.size():
				var uv: Vector2 = data[Mesh.ARRAY_TEX_UV][i] if data[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO
				uv.x += 1.5 if T.plant_active("--plant-off-picture") else 0.0
				tally.x += int(absf(uv.x + 1.0) > UV_OFF and not Rect2(0.0, 0.0, 1.0, 1.0).grow(UV_OFF).has_point(uv))
				var out: Vector3 = data[Mesh.ARRAY_NORMAL][i]
				var there: Array = places.get_or_add(Vector3i((at[i] * 100.0).round()), [])
				if path == WHOLE:
					there.append([at[i], out, uv])
					continue
				uv.x = 1.0 - uv.x if T.plant_active("--plant-built-alone") else uv.x
				there = there.filter(func(c: Array) -> bool: return at[i].distance_to(c[0]) < 0.001 and out.dot(c[1]) > 0.999)
				tally.y += int(not there.is_empty())
				tally.z += int(there.any(func(c: Array) -> bool: return uv.distance_to(c[2]) < UV_OFF))
			astray.append_array([[part, tally.x]] if tally.x > 0 else [])
			if path == TORN and (part.begins_with("Hull") or part.begins_with("Dial")) and (tally.y < at.size() * LEAST_KEPT or tally.z < tally.y * 0.95):
				jumps.append([part, "in place %d of %d, alike %d" % [tally.y, at.size(), tally.z]])
		model.free()
	view.free()
	var _ok_1 := t.check("every painted part has a place on the picture and tangents", bald.is_empty(), str(bald))
	var _ok_2 := t.check("paint lies on the picture and bare iron beside it", astray.is_empty(), str(astray))
	var _ok_3 := t.check("what a blow left in place keeps its paint", jumps.is_empty(), str(jumps))
	var _ok_4 := t.check("the whole and the torn drum wear the one baked skin", plain.is_empty(), str(plain))
	quit(t.verdict())
