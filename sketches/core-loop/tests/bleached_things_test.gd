extends SceneTree

# In the Sinkhole the ground is as brown as rust and timber. There the machines' iron and wood are bleached, and the rock
# that breaks is paler than the solid rock beside it. Everywhere else all looks as before.
# `--plant` leaves the machines and the wall as they are elsewhere and must go red.

const WornPaint := preload("res://src/core/worn_paint.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const T := preload("res://tests/support/t.gd")

const HERE := "park_sinkhole"
const READ := ["paints", "dust_color", "dust_amount", "iron_bleach", "timber_bleach"]

var _t := T.new("bleached_things_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plant := T.plant_active("--plant")
	var usual := _looks()
	for row: Dictionary in ParkDefs.DEFS:
		WornPaint.stand_in("" if plant else String(row.map))
		if row.map == HERE:
			_t.check("the machines' iron is paler in %s" % row.map, _look("iron_bleach").y > 1.5, str(_look("iron_bleach")))
			_t.check("their timber too", _look("timber_bleach").y > 1.5, str(_look("timber_bleach")))
			_t.check("and it is colder, against the brown ground", _look("iron_bleach").z > _look("iron_bleach").x, "")
		else:
			_t.eq("%s keeps the usual paint" % row.map, _looks(), usual)
	EnemyCampBodies.set_surface_applier(CampSurfaces.apply_to_node)
	var wall := _stand("crust_wall")
	var solid := _stand("rock_jamb")
	if plant:
		wall = solid
	_t.check("the wall that breaks has rock to look at", not wall.is_empty() and not solid.is_empty(), "%d, %d" % [wall.size(), solid.size()])
	for pale: float in wall:
		_t.check("rock that breaks is much paler than solid rock", pale > 3.0 * solid.max(), "%.1f" % pale)
	_t.check("solid rock is not bleached", solid.max() == 1.0, str(solid.max()))
	quit(_t.verdict())


func _look(what: String) -> Variant:
	return WornPaint.material().get_shader_parameter(what)


func _looks() -> Array:
	return READ.map(_look)


# How bleached each rock surface of this piece is.
func _stand(kit: String) -> Array:
	var rows := SmashKits.rows([{"id": kit, "kit": kit, "at": [0.0, 0.0, 0.0]}], func(_x: float, _z: float) -> float: return 0.0, true)
	var out := []
	for view: MeshInstance3D in (rows[0].visual as Node3D).find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var rock := view.get_active_material(i) as ShaderMaterial
			if rock != null:
				var bleach: Variant = rock.get_shader_parameter("bleach")
				out.append(1.0 if bleach == null else (bleach as Vector3).y)
	rows[0].visual.free()
	rows[0].remains.free()
	return out
