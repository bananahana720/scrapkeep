extends SceneTree

# PLANT --plant-sun-ahead -> [pit sun behind left]
# The open cut and the dark Sinkhole keep separate keys and standing weather.

const T := preload("res://tests/support/t.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const EXPECTED_CHECKS := 41
# Fog per metre. A plain number, so that a thicker weather row or a changed CLEAR_AIR shows up here.
const PIT_FOG_MAX := 0.0002
var _t := T.new("park_day_light_test")


func _initialize() -> void:
	call_deferred("_run")


func _standing_fog(map: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map))
	for row in data.weather_rows:
		if row.trigger.on == "always":
			return row.fog
	return {}


func _run() -> void:
	var expected := {
		"park_pit": {"sun": 2.0, "ambient": 0.28, "exposure": 1.08},
		"park_sinkhole": {"sun": 3.4, "ambient": 1.15, "exposure": 1.12},
	}
	for stage in [3, 4]:
		var map: String = ParkDefs.of(stage).map
		var look := WorldLook.stage_look(stage, 2, map)
		var fog := _standing_fog(map)
		_t.eq(map + " sky is open", look.sky, "hdri")
		_t.check(map + " has no volumetric air", look.air.is_empty())
		_t.near(map + " sunlight", look.sun_energy, expected[map].sun)
		_t.near(map + " ambient", look.energy, expected[map].ambient)
		_t.near(map + " fog density is the standing weather's, cleared for the camera", look.fog.density, float(fog.density) * WorldLook.CLEAR_AIR, 0.000001)
		_t.eq(map + " fog colour is the standing weather's", look.fog.color, Color(String(fog.color)))
		_t.eq(map + " keeps the dig name", look.name, "dig")
		_t.near(map + " exposure", look.exposure, expected[map].exposure)
		var values := WorldLook.environment(look, true)
		_t.eq(map + " draws the sky", values.background_mode, Environment.BG_SKY)
		_t.eq(map + " has no volumetric fog", values.volumetric_fog_enabled, false)
		_t.check(map + " differs from the legacy dome look (planted negative)", WorldLook.stage_look(stage, 2).sky == "dome"
			and WorldLook.stage_look(stage, 2).fog.density != look.fog.density)
	var pit := WorldLook.stage_look(3, 2, "park_pit")
	var sink := WorldLook.stage_look(4, 2, "park_sinkhole")
	if T.plant_active("--plant-sun-ahead"):
		pit.sun_rotation = Vector3(-48, 45, 0)
	var toward: Vector3 = WorldLook.grade(pit)["shader_parameter/sun_dir"]
	_t.check("pit sun behind left", toward.x > 0.4 and toward.z < -0.4 and toward.y >= sin(deg_to_rad(45)) and toward.y <= sin(deg_to_rad(50)))
	_t.check("clear daylight stands over the Pit and over the holes in the Sinkhole's roof", pit.grade.energy >= 1.0 and sink.grade.energy == 1.1 and sink.grade.recolor <= 0.2)
	_t.eq("the ground under the roof does not mirror the sky", WorldLook.environment(sink, true).reflected_light_source, Environment.REFLECTION_SOURCE_DISABLED)
	_t.eq("the next park's ground mirrors its sky again", WorldLook.environment(WorldLook.stage_look(5, 3, "park_islands"), true).reflected_light_source, Environment.REFLECTION_SOURCE_BG)
	_t.check("the Sinkhole's rock throws warm light back", sink.ambient.r > sink.ambient.b * 1.3)
	_t.check("the light from its openings falls steeply and is never blue", sink.fill_pitch <= -70.0 and sink.fill_color.r >= sink.fill_color.b)
	_t.near("the Pit receives its own sky fill", WorldLook.environment(pit, true).ambient_light_energy, 0.28)
	_t.near("the Sinkhole keeps its underground bounce", WorldLook.environment(sink, true).ambient_light_energy, 1.15)
	_t.check("the Pit's air stays clear to the far rim", pit.fog.density <= PIT_FOG_MAX, "%.5f" % pit.fog.density)
	_t.check("Pit lamp pools stay at the fixture", pit.lamps.range <= 4.0 and pit.lamps.energy <= 0.2 and sink.lamps.range == 38.0)
	var legacy := WorldLook.stage_look(3, 2)
	_t.eq("legacy stage 3 keeps the dome", legacy.sky, "dome")
	_t.near("legacy sun is the dimmed key", legacy.sun_energy, 0.7)
	_t.near("legacy ambient is 0.12", legacy.energy, 0.12)
	_t.near("legacy fog is 0.018", legacy.fog.density, 0.018)
	for stage in [1, 2]:
		var def := ParkDefs.of(stage)
		_t.check("stage %d (%s) takes no override" % [stage, def.map], WorldLook.stage_look(stage, def.world, def.map) == WorldLook.stage_look(stage, def.world))
	for stage in [5, 6]:
		var def := ParkDefs.of(stage)
		var look3 := WorldLook.stage_look(stage, def.world, def.map)
		_t.check("stage %d (%s) applies W3 PARK_ROWS[3] windward HDRI" % [stage, def.map],
			look3.sky == "hdri" and is_equal_approx(float(look3.fill), float(WorldLook.PARK_ROWS[3].fill))
			and look3.cloud == WorldLook.PARK_ROWS[3].cloud)
	_t.check("a legacy map id takes no override", WorldLook.stage_look(3, 2, "dig_1") == legacy)
	_t.eq("every check ran", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())
