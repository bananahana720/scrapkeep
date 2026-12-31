# smoke: timeout=120s
extends SceneTree

const Shape := preload("res://src/world/old_hole_shape.gd")
const OldHole := preload("res://src/world/old_hole.gd")
const CraterLand := preload("res://src/presentation/crater_land.gd")
const CraterScenery := preload("res://src/presentation/crater_scenery.gd")
const T := preload("res://tests/support/t.gd")

# What is drawn in the very old hole against what the ball can touch: the ground inside the lip
# follows the collider, the drawn hole is no wider than the reach that throws the ball, the vent
# sits on the slope it was modelled for, and nothing solid or tall was added where the ball rolls.
# PLANT --plant-wide-throat -> [the hole left in the ground is inside the vent's reach]
# PLANT --plant-proud-rubble -> [fallen rock lies past the lip, out of a rolling ball's way]

# How far drawn ground may stand from solid ground where the ball can reach.
const SLACK_M := 0.3

var _t := T.new("crater_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pack: Resource = load(CraterScenery.RIM)
	_t.check("the crater's baked ground and rock load", pack != null)
	if pack != null:
		_ground(pack.get_meta(&"ground"))
		_fallen(pack.get_meta(&"fallen"))
	_vent()
	_solid()
	quit(_t.verdict())


func _ground(mesh: ArrayMesh) -> void:
	var reach := Shape.RIM_R + Shape.BERM_W
	var worst := 0.0
	var seen := 0
	for at: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if Vector2(at.x, at.z).length() > reach:
			continue
		seen += 1
		worst = maxf(worst, absf(at.y - Shape.height(at.x, at.z)))
	_t.check("drawn ground follows the collider inside the lip", seen > 5000 and worst <= SLACK_M,
			"%d points, worst %.3f m" % [seen, worst])


func _fallen(fallen: Dictionary) -> void:
	var nearest := INF
	var count := 0
	for piece: String in fallen:
		for where: Transform3D in fallen[piece]:
			count += 1
			nearest = minf(nearest, Vector2(where.origin.x, where.origin.z).length())
	if T.plant_active("--plant-proud-rubble"):
		nearest = Shape.RIM_R * 0.5
	_t.check("fallen rock lies past the lip, out of a rolling ball's way",
			count > 0 and nearest >= CraterLand.WALL_FROM - 3.0, "%d pieces, nearest %.1f m" % [count, nearest])


func _vent() -> void:
	var throat := CraterScenery.THROAT_R + (1.0 if T.plant_active("--plant-wide-throat") else 0.0)
	_t.check("the hole left in the ground is inside the vent's reach", throat <= Shape.VENT_R,
			"%.1f of %.1f m" % [throat, Shape.VENT_R])
	var vent := (load(CraterScenery.VENT) as PackedScene).instantiate()
	var base := Shape.height(Shape.VENT_AT.x, Shape.VENT_AT.y)
	var worst := 0.0
	var seen := 0
	# The apron and collar lie on the slope; vent.py carries its own copy of the slope's formula.
	for label in ["Concrete", "Cast"]:
		var view := vent.find_child(label, true, false) as MeshInstance3D
		for surface in view.mesh.get_surface_count():
			for at: Vector3 in view.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var out := Vector2(at.x, at.z).length()
				if out < Shape.VENT_R or out > 12.5:
					continue
				seen += 1
				var lift := at.y - (Shape.height(Shape.VENT_AT.x + at.x, Shape.VENT_AT.y + at.z) - base)
				worst = maxf(worst, maxf(lift - 0.8, -0.6 - lift))
	vent.free()
	_t.check("the vent's apron and collar sit on the slope", seen > 200 and worst <= 0.0,
			"%d points, %.3f m outside the band" % [seen, worst])


func _solid() -> void:
	var hole := OldHole.new()
	root.add_child(hole)
	var built := hole.build()
	var solids := hole.find_children("*", "CollisionObject3D", true, false).filter(
			func(body: CollisionObject3D) -> bool: return body.collision_layer != 0)
	_t.check("the ground is the only thing in the hole that can be touched",
			built and solids.size() == 1 and solids[0] == hole.body, "%d solid" % solids.size())
	var lamps := hole.find_children("*_glass", "MeshInstance3D", true, false)
	_t.check("every lamp has its glass lit", lamps.size() > 14 and lamps.all(
			func(glass: MeshInstance3D) -> bool: return glass.material_override != null), "%d panes" % lamps.size())
	hole.free()
