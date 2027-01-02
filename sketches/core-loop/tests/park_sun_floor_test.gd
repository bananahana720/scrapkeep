extends SceneTree

# A low sun drew fine lines across the park floors: they shaded themselves. In the sun's shadow
# pass only, a floor is now drawn a little farther from the sun (assets/shaders/sun_floor.gdshaderinc).
# This reads the shader each park's floor really gets, and the cliff shader that makes the rims of
# the Islands and the Crown: both take the drop from that one file.
# Headless draws nothing and compiles no shader: after a change here, draw a park and search the
# log for SHADER ERROR.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const CRAG := preload("res://assets/park/crag_rock.gdshader")
const INCLUDE := "#include \"res://assets/shaders/sun_floor.gdshaderinc\""
const CALL := "sun_floor_drop(PROJECTION_MATRIX, INV_VIEW_MATRIX)"

var _t := T.new("park_sun_floor_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.reset_for_tests()
	SimClock.ticks = true
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	var terrain := Terrain.new(ParkDefs)
	terrain.build(world)
	await process_frame

	for stage in range(1, 7):
		if stage > 1:
			terrain.prepare(stage)
		terrain.use(stage)
		await process_frame
		var material: Object = terrain.park_ground(stage).terrain3d.material
		var named: Shader = material.shader_override
		var paint: Shader = named.get_meta(ParkTerrain.PAINTER)
		var code: String = paint.code if material.shader_override_enabled else ""
		_t.check("stage %d floor is drawn farther from the sun in its shadow pass only" % stage,
			code.count(INCLUDE) == 1 and code.count(CALL) == 1
			and code.contains(ParkTerrain.FLOOR_PLACED + "\n\tif (IN_SHADOW_PASS) VERTEX.z -= " + CALL + ";"),
			"override of %d bytes, %d calls" % [code.length(), code.count(CALL)])

	var rock := CRAG.code
	var vertex := rock.get_slice("void vertex()", 1).get_slice("void fragment()", 0)
	_t.check("the cliff rock takes the same drop, inside its shadow pass",
		rock.count(INCLUDE) == 1 and vertex.count(CALL) == 1
		and vertex.find("if (IN_SHADOW_PASS)") >= 0 and vertex.find("if (IN_SHADOW_PASS)") < vertex.find(CALL))
	_t.eq("the granite parks' cliffs are drawn with that rock", CliffSkin.PAINTS.granite, CRAG.resource_path)

	ParkTerrain.reset_for_tests()
	quit(_t.verdict())
