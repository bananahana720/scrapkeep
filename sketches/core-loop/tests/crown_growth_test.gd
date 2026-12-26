# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-yellow-trees -> [the Crown's leaves are charred]
extends SceneTree

# The trees of the Crown are charred, in the real game, and those of the Hanging Isles are as they grew.

const Continued := preload("res://tests/support/continued_run.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Flora := preload("res://src/world/flora.gd")
const ParkGrowth := preload("res://src/core/park_growth.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const T := preload("res://tests/support/t.gd")

const ISLES := 5
const CROWN := 6

var _t := T.new("crown_growth_test")
var _c


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "crown_growth_test")
	await _c.start(ISLES)
	var isles := _plants(ISLES)
	_t.check("the Isles are drawn with the ordinary grass", _turf(ISLES) == WorldSurface.TURF, str(_turf(ISLES)))
	_t.check("the Isles' leaves are as they grew", isles.leaves.size() > 0 and isles.leaves.all(func(by: Vector3) -> bool: return by.is_equal_approx(Vector3.ONE)), _seen(isles.leaves))
	_t.check("and so is their bark", isles.bark.all(func(by: Vector3) -> bool: return by.is_equal_approx(Vector3.ONE)), _seen(isles.bark))
	_c.close()
	await _c.ticks(3)
	_c = Continued.new(self, "crown_growth_test")
	await _c.start(CROWN)
	var row: Dictionary = ParkGrowth.of("park_crown")
	var crown := _plants(CROWN)
	_t.check("the Crown is drawn with its burnt grass", _turf(CROWN) == row.turf, str(_turf(CROWN)))
	if _t.plant_active("--plant-yellow-trees"):
		crown.leaves = isles.leaves
	_t.check("the Crown's leaves are charred", crown.leaves.size() > 0 and crown.leaves.all(func(by: Vector3) -> bool: return by.is_equal_approx(row.leaves)), _seen(crown.leaves))
	_t.check("and so is its bark", crown.bark.size() > 0 and crown.bark.all(func(by: Vector3) -> bool: return by.is_equal_approx(row.bark)), _seen(crown.bark))
	for park: Array in [["park_islands", Vector3.ONE, Vector3.ONE], ["park_crown", row.leaves, row.bark]]:
		var cliffs := CliffSkin.new()
		root.add_child(cliffs)
		cliffs.start(park[0], false)
		var hung := _factors(cliffs.get_node("Flora"))
		_t.check("%s: what grows on its cliffs is as the rest" % park[0], hung.leaves.size() > 0 and hung.leaves.all(func(by: Vector3) -> bool: return by.is_equal_approx(park[1]))
			and hung.bark.all(func(by: Vector3) -> bool: return by.is_equal_approx(park[2])), _seen(hung.leaves))
		cliffs.queue_free()
	quit(_t.verdict())


func _turf(stage: int) -> Array:
	return _c.game.ctx.terrain.park_ground(stage).turf()


func _seen(factors: Array) -> String:
	return "%d plants' paints, the first %s" % [factors.size(), factors.slice(0, 2)]


# How far each plant that stands in this park is from its own colours: { leaves, bark: [factor] }.
func _plants(stage: int) -> Dictionary:
	return _factors(_c.game.ctx.terrain.geometry_root(stage).get_node("Flora"))


func _factors(holder: Node) -> Dictionary:
	var found := {"leaves": [], "bark": []}
	for view: Node in holder.get_children():
		if not view is MultiMeshInstance3D or not view.has_meta("band"):
			continue
		var species := String(view.name).rsplit("_", true, 3)[0]
		var mesh: Mesh = (view as MultiMeshInstance3D).multimesh.mesh
		for i in mesh.get_surface_count():
			var paint := mesh.surface_get_material(i) as ShaderMaterial
			if paint.shader == Flora.BARK:
				var by = paint.get_shader_parameter("shade")
				found.bark.append(by if by is Vector3 else Vector3.ONE)
			else:
				var own: Color = Flora.Rows.SPECIES[species].tint
				found.leaves.append((paint.get_shader_parameter("tint") as Vector3) / Vector3(own.r, own.g, own.b))
	return found
