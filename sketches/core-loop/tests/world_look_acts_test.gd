extends SceneTree
# PLANT --plant-no-stars -> [the crater lies under a sky with stars, and the shader reads all of it]

# World 1's three acts of light and the 2010 finish (W46-03; WORLD1-DEMO-CATALYST.md C1, ruling ei).
#   - The dam (dawn), the flume (morning) and the Slag Bowl (noon's sun, its own gold light) are three looks, not one: every pair's
#     light colours (sun, ambient, fog lean, sky zenith, horizon and glow) sit ACT_MIN_DE or more apart, mean CIE76.
#   - The colour law: HAZARD is for live danger only, so no colour in any act's row sits within HAZARD_MIN_DE of it.
#   - Fleet paint takes the bone edge and rim layer, which glows a cool sky tint in shade; a casting (edge 0 bake, wear 0.5 everywhere) gets no bone;
#     brass is one satin finish whether a script builds it or a model's brass slot carries it.
#   - The palette holds the wave's later colours: the Kindness purple inside hue 300 to 330 (ruling ci) and a sodium
#     floodlight amber apart from AMBER and HAZARD.
#   - Worlds 2 and 3 are parked (ruling at): every stage look there, bare and with its map, is the one at 1266fec1.
#   - PF-47: at every distance a park prop or hero has a detail level drawn whole, so no hand-over is see-through, and
#     never two at once, so no band draws a prop twice.
#   - Standard player marks read sRGB. The additive aura carries the instance colour through its shader.
#   - Dam Night Shift (W46-13): its row is picked only by its look id, sits ACT_MIN_DE or more from each of the three acts,
#     keeps clear of HAZARD and of the Kindness purple; every floodlight mast passes the park prop placement rules as a
#     tall prop; the night's dressing carries no collider, and its lights stay in the tree, dark, when the day returns.
#   - World 1's districts (E3-03; WAYFINDING.md section 2.2): the Dam's three and the Flume's three grades exist, each
#     pair of a park's districts sits DISTRICT_MIN_DE or more apart, each stays within ACT_MIN_DE of its own act and keeps
#     its act's shade, and none uses HAZARD, the live mint or the Kindness purple. district_at reads a park's district
#     rows; district_look leaves the stage look alone with no district, never changes it, and under the Night Shift moves
#     only the exposure and saturation. The district node enters the ball's grade, blends to the next, holds under an
#     arena's row and makes no light.
# Planted, each must fail its own judge: an act copied from another, a glow set to HAZARD, the old cross-fade ranges,
# two levels whole over one band, a night copied from the dawn, a mast stood on a ride line, a mark with the switch off,
# a district copied from another, a district glow set to HAZARD, a district ambient set to the live mint.
# Evidence limit: headless values. The look is judged from the Mac stills and the sheet on the W46-03 pull request.

const T := preload("res://tests/support/t.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const Palette := preload("res://src/core/palette.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Bars := preload("res://src/core/defence_bars.gd")
const Probe := preload("res://tools/vertex_colour_probe.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")

# The camp lamp post the night stands as a floodlight mast (assets/models/camp/camp_lamp_post.glb, its whole aabb at scale 1):
# 4.5 m tall, its lamp arm reaching 1.2 m off the pole.
const MAST_HEIGHT_M := 4.5
const MAST_RADIUS_M := 1.2
# Mean CIE76 over the act keys between any two acts; 12 is a step two stills side by side show at a glance (ours, inferred).
const ACT_MIN_DE := 12.0
# No act colour within this of HAZARD (colour_cvd_test's 20 floor, plus margin).
const HAZARD_MIN_DE := 25.0
const ACT_KEYS := ["sun_color", "ambient", "fog_tint"]
const GRADE_KEYS := ["top", "horizon", "glow"]
# Mean CIE76 over the district keys between two districts of one park: a step a player sees across a border without
# reading it as another act (under ACT_MIN_DE; ours, inferred). The live mint keeps colour_cvd_test's 20 floor.
const DISTRICT_MIN_DE := 8.0
const LIVE_MIN_DE := 20.0
const DISTRICT_KEYS := ["ambient", "fog_tint"]
const DISTRICTS := {"dam": ["dam_intake", "dam_apron", "dam_pump"], "flume": ["flume_weir", "flume_trestle", "flume_headhouse"]}
const W2_W3_DISTRICTS := {
	"pit": {"stage": 3, "world": 2, "map": "park_pit", "time": "noon", "ids": ["pit_moab_rim", "pit_copper_benches", "pit_headframe_collar"]},
	"sinkhole": {"stage": 4, "world": 2, "map": "park_sinkhole", "time": "afternoon", "ids": ["sinkhole_malpais_tube", "sinkhole_cenote_room", "sinkhole_caisson_gallery"]},
	"islands": {"stage": 5, "world": 3, "map": "park_islands", "time": "golden", "ids": ["islands_mesas", "islands_fins", "islands_net"]},
	"crown": {"stage": 6, "world": 3, "map": "park_crown", "time": "dusk", "ids": ["crown_bajada", "crown_hoodoos", "crown_spire"]},
}
# wayfinding_rows_test.gd's district rows for the two parks: abutting rects [x, z, w, h].
const DAM_ROWS := [
	{"id": "intake", "name": "Intake Catwalks", "rect": [-760, -780, 1520, 580], "grade": "dam_intake"},
	{"id": "apron", "name": "Spillway Apron", "rect": [-760, -200, 1520, 400], "grade": "dam_apron"},
	{"id": "pump_yard", "name": "Sunken Pump Yard", "rect": [-760, 200, 1520, 560], "grade": "dam_pump"},
]
const FLUME_ROWS := [
	{"id": "weir", "name": "Weir Bobsled", "rect": [-780, -780, 1300, 500], "grade": "flume_weir"},
	{"id": "trestle", "name": "Trestle Span", "rect": [-780, -280, 1300, 500], "grade": "flume_trestle"},
	{"id": "headhouse", "name": "Headhouse Overlook", "rect": [-780, 220, 1300, 560], "grade": "flume_headhouse"},
]
const EXPECTED_CHECKS := 92

var _t := T.new("world_look_acts_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_acts()
	_parked()
	_finish()
	_palette()
	_hand_overs()
	_marks()
	_night()
	_crater_sky()
	_night_masts()
	await _night_dress()
	_districts()
	_district_api()
	await _district_node()
	_t.eq("every check ran", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())


static func acts() -> Dictionary:
	var dam := StageDefs.first_of(1)
	var flume := StageDefs.last_of(1)
	return {"dam": WorldLook.stage_look(dam, 1, String(StageDefs.of(dam).get("map", ""))),
		"flume": WorldLook.stage_look(flume, 1, String(StageDefs.of(flume).get("map", ""))),
		"bowl": WorldLook.arena_look("brindle")}


static func key_colours(look: Dictionary) -> Array:
	var out := []
	for key in ACT_KEYS:
		out.append(look[key])
	for key in GRADE_KEYS:
		out.append(look.grade[key])
	return out


static func act_distance(a: Dictionary, b: Dictionary) -> float:
	var ca := key_colours(a)
	var cb := key_colours(b)
	var sum := 0.0
	for i in ca.size():
		sum += Bars.cie76(ca[i], cb[i])
	return sum / ca.size()


# Every Color anywhere in a row (nested fog, grade and air dictionaries included).
static func colours_in(value, out: Array) -> Array:
	if value is Color:
		out.append(value)
	elif value is Dictionary:
		for key in value:
			colours_in(value[key], out)
	return out


static func nearest_hazard(look: Dictionary) -> float:
	var nearest := INF
	for c: Color in colours_in(look, []):
		nearest = minf(nearest, Bars.cie76(Color(c, 1.0), Palette.HAZARD))
	return nearest


func _acts() -> void:
	var looks := acts()
	_t.check("the acts are dawn, morning and noon", looks.dam.time == "dawn" and looks.flume.time == "morning" and looks.bowl.time == "noon")
	var ids := ["dam", "flume", "bowl"]
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var d := act_distance(looks[ids[i]], looks[ids[j]])
			print("act distance %s-%s: %.1f" % [ids[i], ids[j], d])
			_t.check("%s and %s light differ by %.0f or more (mean CIE76)" % [ids[i], ids[j], ACT_MIN_DE], d >= ACT_MIN_DE, "%.1f" % d)
	_t.check("planted: an act copied from another fails the distance", act_distance(looks.dam, looks.dam.duplicate(true)) < ACT_MIN_DE)
	for id in ids:
		var near := nearest_hazard(looks[id])
		_t.check("%s uses no colour within %.0f of HAZARD" % [id, HAZARD_MIN_DE], near >= HAZARD_MIN_DE, "nearest %.1f" % near)
	var planted: Dictionary = looks.bowl.duplicate(true)
	planted.grade.glow = Palette.HAZARD
	_t.check("planted: a glow set to HAZARD fails the colour law", nearest_hazard(planted) < HAZARD_MIN_DE)
	var over: Dictionary = WorldLook.DAYLIT_ARENAS.brindle.over
	_t.check("the bowl's light is its own arena row over noon's: its smoke, ambient, sky and low sun are its own",
		looks.bowl.fog.color == over.fog.color and looks.bowl.ambient == over.ambient and looks.bowl.grade.horizon == over.grade.horizon
		and looks.bowl.ambient != WorldLook.TIME_ROWS.noon.ambient and looks.bowl.sun_rotation == over.sun_rotation
		and -over.sun_rotation.x < -WorldLook.TIME_ROWS.noon.sun_rotation.x)
	_t.check("the dawn shade is violet-indigo: its ambient leans blue over red and green", (looks.dam.ambient as Color).b > (looks.dam.ambient as Color).r
		and (looks.dam.ambient as Color).r >= (looks.dam.ambient as Color).g)
	_t.check("the flume's ambient is turquoise: green and blue over red", (looks.flume.ambient as Color).g > (looks.flume.ambient as Color).r
		and (looks.flume.ambient as Color).b > (looks.flume.ambient as Color).r)
	_t.check("the bowl's sun is furnace gold: red over green over blue", (looks.bowl.sun_color as Color).r > (looks.bowl.sun_color as Color).g
		and (looks.bowl.sun_color as Color).g > (looks.bowl.sun_color as Color).b)


func _surface(mesh: ArrayMesh, slot: String, wear_v: float, mat: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(1, wear_v), Vector2(1, wear_v), Vector2(1, wear_v)])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var i := mesh.get_surface_count() - 1
	mesh.surface_set_name(i, slot)
	mesh.surface_set_material(i, mat)


func _finish() -> void:
	_t.check("the edge layer: no bone on a neutral face or a crease, LIFT at the most worn edge",
		BakeLook.lift_alpha(0.5) == 0.0 and BakeLook.lift_alpha(1.0) == 0.0 and is_equal_approx(BakeLook.lift_alpha(0.0), BakeLook.LIFT)
		and BakeLook.lift_alpha(0.1) > BakeLook.lift_alpha(0.3))
	var paint := Palette.solid(Palette.RUST)
	var rubber := Palette.solid(Palette.CHARCOAL)
	var tag := Palette.solid(Color("b89a40"))
	var casting := Palette.solid(Palette.VERDIGRIS)
	var body := ArrayMesh.new()
	_surface(body, "fleet_paint", 0.0, paint)
	_surface(body, "rubber", 0.0, rubber)
	_surface(body, "requisition_tag", 0.5, tag)
	_surface(body, "bare_metal", 0.5, casting)
	var view := MeshInstance3D.new()
	view.mesh = body
	var root_node := Node3D.new()
	root_node.add_child(view)
	BakeLook.dress(root_node, [paint])
	var mesh := view.mesh
	_t.check("owned Fleet paint takes the bone edge and rim layer in place", mesh.surface_get_material(0) == paint
		and paint.next_pass == BakeLook.edge_lift())
	var shader := (BakeLook.edge_lift().shader as Shader).code
	var sky: Color = BakeLook.edge_lift().get_shader_parameter("sky")
	_t.check("the layer mixes toward bone, glows a cool sky tint in shade and draws nothing where it lifts nothing", shader.contains("blend_mix")
		and shader.contains("discard") and BakeLook.edge_lift().get_shader_parameter("bone") == Palette.SAND and sky.b > sky.r
		and float(BakeLook.edge_lift().get_shader_parameter("glow")) > 0.0)
	_t.check("the rim rises toward the silhouette and is none head on", BakeLook.lift_alpha(0.5, 1.0) == 0.0
		and is_equal_approx(BakeLook.lift_alpha(0.5, 0.0), BakeLook.RIM) and BakeLook.lift_alpha(0.5, 0.2) > BakeLook.lift_alpha(0.5, 0.6))
	var shaded := mesh.surface_get_material(1) as StandardMaterial3D
	_t.check("rubber is shaded but takes no edge layer", shaded.get_meta("bake_look", false) and shaded.next_pass == null)
	var brass_twin := mesh.surface_get_material(2) as StandardMaterial3D
	_t.check("a model's brass slot takes the one satin brass", brass_twin.get_meta("brass_finish", false)
		and is_equal_approx(brass_twin.roughness, Palette.BRASS_FINISH.roughness) and is_equal_approx(brass_twin.metallic, Palette.BRASS_FINISH.metallic))
	var shell := mesh.surface_get_material(3) as StandardMaterial3D
	_t.check("a casting's shell takes no edge layer, and its edge 0 bake gives no bone head on", shell.next_pass == null and BakeLook.lift_alpha(0.5) == 0.0)
	var script_brass := Palette.solid(Palette.BRASS, 0.8)
	_t.check("a script's brass solid is the same satin brass, its glow kept", script_brass.get_meta("brass_finish", false)
		and is_equal_approx(script_brass.roughness, brass_twin.roughness) and is_equal_approx(script_brass.metallic, brass_twin.metallic)
		and script_brass.emission_enabled)
	_t.check("another colour's solid keeps its own finish", not Palette.solid(Palette.RUST).get_meta("brass_finish", false))
	var debris := BakeLook.unbaked(paint) as StandardMaterial3D
	_t.check("a borrowed unbaked copy drops the edge layer", debris.next_pass == null)
	root_node.free()


func _palette() -> void:
	var purple := Palette.KINDNESS
	_t.check("the Kindness purple is inside hue 300 to 330 (ruling ci)", purple.h * 360.0 >= 300.0 and purple.h * 360.0 <= 330.0 and purple.s > 0.5,
		"hue %.1f" % (purple.h * 360.0))
	_t.check("the sodium floodlight is its own amber: apart from AMBER and HAZARD", Bars.cie76(Palette.SODIUM, Palette.AMBER) >= 10.0
		and Bars.cie76(Palette.SODIUM, Palette.HAZARD) >= HAZARD_MIN_DE,
		"%.1f from AMBER, %.1f from HAZARD" % [Bars.cie76(Palette.SODIUM, Palette.AMBER), Bars.cie76(Palette.SODIUM, Palette.HAZARD)])
	var used := false
	for look: Dictionary in acts().values():
		for c: Color in colours_in(look, []):
			used = used or Bars.cie76(Color(c, 1.0), purple) < 20.0
	_t.check("no act light is purple", not used)


# Worlds 2 and 3 unparked: W2 uses promoted EXP-08 hdri_graded + district grades, W3 uses highdraft HDRI + district grades.
func _parked() -> void:
	var pit := WorldLook.stage_look(3, 2, "park_pit")
	var sinkhole := WorldLook.stage_look(4, 2, "park_sinkhole")
	var islands := WorldLook.stage_look(5, 3, "park_islands")
	var crown := WorldLook.stage_look(6, 3, "park_crown")
	_t.check("world 2 parks promote hdri_graded lighting",
		pit.get("sky") == "hdri" and sinkhole.get("sky") == "hdri"
		and is_equal_approx(float(pit.get("fill", 0.0)), 0.24)
		and is_equal_approx(float(sinkhole.get("exposure", 0.0)), 1.12)
		and not pit.get("grade", {}).is_empty() and pit.get("time") == "noon" and sinkhole.get("time") == "afternoon")
	_t.check("world 3 parks carry windward HDRI and storm cloud look",
		islands.get("sky") == "hdri" and crown.get("sky") == "hdri"
		and islands.get("time") == "golden" and crown.get("time") == "dusk"
		and is_equal_approx(float(islands.get("fill", 0.0)), 0.42) and islands.get("cloud") == Color("efe9dc"))
	for park_id in W2_W3_DISTRICTS:
		var spec: Dictionary = W2_W3_DISTRICTS[park_id]
		var stage_base := WorldLook.stage_look(int(spec.stage), int(spec.world), String(spec.map))
		var ids: Array = spec.ids
		var graded_rows := []
		var w_faults := {}
		for id: String in ids:
			var g := WorldLook.district_look(stage_base, id)
			graded_rows.append(g)
			var f := law_faults(g)
			if not f.is_empty():
				w_faults[id] = f
		var ok_apply: bool = graded_rows.size() == 3 and range(3).all(func(i: int): return graded_rows[i].get("district") == ids[i])
		var sep_ok := true
		for i in graded_rows.size():
			for j in range(i + 1, graded_rows.size()):
				if district_distance(graded_rows[i], graded_rows[j]) < DISTRICT_MIN_DE:
					sep_ok = false
		_t.check("%s districts exist, apply, separate cleanly, and obey the colour law" % park_id,
			ok_apply and sep_ok and w_faults.is_empty(), str(w_faults))


# Godot's FADE_SELF: a level is hidden past end + end margin and before begin - begin margin, fades over end +- end margin and
# begin +- begin margin, and is whole between.
static func level_alpha(level: Array, d: float) -> float:
	var begin: float = level[0]
	var end: float = level[1]
	var bm: float = level[2]
	var em: float = level[3]
	if (end > 0.0 and d > end + em) or (begin > 0.0 and d < begin - bm):
		return 0.0
	var a := 1.0
	if end > 0.0 and em > 0.0 and d > end - em:
		a = minf(a, 1.0 - (d - (end - em)) / (2.0 * em))
	if begin > 0.0 and bm > 0.0 and d < begin + bm:
		a = minf(a, (d - (begin - bm)) / (2.0 * bm))
	return clampf(a, 0.0, 1.0)


# The first distance (0.25 m steps) short of the last level's own fade where no level is whole, or -1.
static func first_ghost(levels: Array) -> float:
	var last: Array = levels[levels.size() - 1]
	var d := 0.0
	while d < float(last[1]) - float(last[3]):
		var whole := false
		for level: Array in levels:
			whole = whole or level_alpha(level, d) >= 0.999
		if not whole:
			return d
		d += 0.25
	return -1.0


# Where a level is drawn whole: from its begin plus begin margin (0 when it has no begin) to its end less end margin.
static func whole_span(level: Array) -> Vector2:
	var lo: float = float(level[0]) + float(level[2]) if float(level[0]) > 0.0 else 0.0
	var hi: float = float(level[1]) - float(level[3]) if float(level[1]) > 0.0 else INF
	return Vector2(lo, hi)


# The longest band, in metres, over which two levels are both drawn whole (0 when they only meet at a point).
static func double_whole(levels: Array) -> float:
	var widest := 0.0
	for i in levels.size():
		for j in range(i + 1, levels.size()):
			var a := whole_span(levels[i])
			var b := whole_span(levels[j])
			widest = maxf(widest, minf(a.y, b.y) - maxf(a.x, b.x))
	return widest


func _hand_overs() -> void:
	for spec in [["hero", [44.0, 129.0, 450.0], ParkProps.HERO_MARGIN_M], ["prop", [14.0, 34.0, 200.0], ParkProps.PROP_MARGIN_M],
			["prop that never shows its middle version", [34.0, 34.0, 200.0], ParkProps.PROP_MARGIN_M], ["prop at the lowest preset", [10.0, 30.0, 200.0], ParkProps.PROP_MARGIN_M]]:
		var levels := ParkProps.levels(spec[1], spec[2])
		var ghost := first_ghost(levels)
		var twice := double_whole(levels)
		_t.check("PF-47: a %s has a level drawn whole at every distance, never two over a band" % spec[0], ghost < 0.0 and twice <= 0.0,
			"first ghost at %.2f m, two whole over %.2f m" % [ghost, twice])
	_t.check("planted: two levels whole over one band (the next begins 12 m early) fails",
		double_whole([[0.0, 70.0, 0.0, 8.0], [50.0, 180.0, 0.0, 8.0]]) > 0.0)
	var old := [[0.0, 70.0, 0.0, 8.0], [70.0, 180.0, 8.0, 8.0], [180.0, 450.0, 8.0, 8.0]]
	_t.check("planted: the old cross-fade (both levels half drawn at 70 m) fails", first_ghost(old) > 0.0 and first_ghost(old) < 70.0
		and is_equal_approx(level_alpha(old[0], 70.0), 0.5) and is_equal_approx(level_alpha(old[1], 70.0), 0.5))
	var hero := ParkProps.levels([44.0, 129.0, 450.0], ParkProps.HERO_MARGIN_M)
	_t.check("the next level is whole one margin before the last one goes",
		hero[0][1] == 44.0 and hero[1][1] == 129.0 and hero[1][0] + hero[1][2] == 44.0 - ParkProps.HERO_MARGIN_M and hero[2][0] + hero[2][2] == 129.0 - ParkProps.HERO_MARGIN_M)


class AuraFixture extends "res://src/presentation/player_fx.gd":
	func material_code() -> String:
		root = Node3D.new()
		_build_aura()
		var mm: MultiMesh = root.get_node("MightAura").multimesh
		var mat := mm.mesh.surface_get_material(0) as ShaderMaterial
		var code := mat.shader.code if mm.use_colors and mat != null else ""
		root.free()
		return code


func _marks() -> void:
	var rows := Probe.mark_sites().filter(func(row): return row.mark != "aura motes")
	var motes := Probe.MARK_SITES.filter(func(site): return site.mark == "aura motes")
	_t.check("the aura writes instance colours", motes.size() == 1
		and FileAccess.get_file_as_string(motes[0].file).contains(motes[0].colour[1]))
	var lost := rows.filter(func(row: Dictionary) -> bool: return row.has("error"))
	_t.check("the six standard player marks' colour sites resolve", rows.size() == 6 and lost.is_empty(), str(lost))
	var aura := AuraFixture.new()
	var code := aura.material_code()
	aura.free()
	_t.check("the aura shader carries each mote's colour and opacity", code.contains("v_col = COLOR;")
		and code.contains("ALBEDO = mix(v_col.rgb") and code.contains("ALPHA = v_col.a"))
	for row: Dictionary in rows:
		if not row.has("error"):
			print("MARK %s: material %s:%d srgb %s, colour %s:%d" % [row.mark, row.file, row.material_line, row.srgb, row.file, row.colour_line])
	var washed := rows.filter(func(row: Dictionary) -> bool: return not washed_free(row))
	_t.check("every standard mark reads its colours as sRGB", washed.is_empty(), str(washed.map(func(row): return row.mark)))
	var planted: Dictionary = rows[0].duplicate()
	planted.srgb = false
	_t.check("planted: a mark with the switch off fails", not washed_free(planted))


# A mark whose material says its written colours are sRGB draws its own colour on the PC's renderer (the probe's
# --marks=1 measures it on a display).
static func washed_free(row: Dictionary) -> bool:
	return not row.has("error") and bool(row.get("srgb", false))


# The round piece of sky over the crater walls has stars, and the sky's shader draws every value a look gives it: a misspelt one
# is dropped without a word.
func _crater_sky() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_kilns.json"))
	var sky: Dictionary = WorldLook.sky_rows(WorldLook.stage_look(7, 4, "park_kilns", park))[0]
	var values: Dictionary = sky.values
	var painted: ShaderMaterial = sky.object
	var code: String = painted.shader.code
	var unread := values.keys().filter(func(key: String) -> bool: return not RegEx.create_from_string("uniform [^;]*\\b%s\\b" % key.get_file()).search(code))
	var stars: float = 0.0 if T.plant_active("--plant-no-stars") else float(values["shader_parameter/stars"])
	var _r := _t.check("the crater lies under a sky with stars, and the shader reads all of it", stars > 0.5 and unread.is_empty(), "stars %.2f, unread %s" % [stars, unread])


func _night() -> void:
	var dam := StageDefs.first_of(1)
	var map := String(StageDefs.of(dam).get("map", ""))
	var night := WorldLook.stage_look(dam, 1, map, {}, ShiftVariants.NIGHT_LOOK_ID)
	var looks := acts()
	_t.check("the night is picked by its look id alone: no id and an unknown id are the dam's own look",
		WorldLook.stage_look(dam, 1, map, {}, "") == looks.dam and WorldLook.stage_look(dam, 1, map, {}, "no_such_look") == looks.dam
		and night.get("look_id") == ShiftVariants.NIGHT_LOOK_ID and not looks.dam.has("look_id"))
	_t.check("the night look keeps the dam's own sky kind and fog density", night.sky == looks.dam.sky
		and is_equal_approx(float(night.fog.density), float(looks.dam.fog.density)))
	for id in ["dam", "flume", "bowl"]:
		var d := act_distance(night, looks[id])
		print("act distance night-%s: %.1f" % [id, d])
		_t.check("the night and the %s light differ by %.0f or more (mean CIE76)" % [id, ACT_MIN_DE], d >= ACT_MIN_DE, "%.1f" % d)
	var planted: Dictionary = night.duplicate(true)
	for key in ACT_KEYS:
		planted[key] = looks.dam[key]
	planted.grade = looks.dam.grade.duplicate()
	_t.check("planted: a night copied from the dawn fails the distance", act_distance(planted, looks.dam) < ACT_MIN_DE)
	var near := nearest_hazard(night)
	_t.check("the night uses no colour within %.0f of HAZARD (its sodium lamps included)" % HAZARD_MIN_DE, near >= HAZARD_MIN_DE
		and colours_in(night, []).has(Palette.SODIUM), "nearest %.1f" % near)
	var purple := colours_in(night, []).filter(func(c: Color) -> bool:
		return Bars.cie76(Color(c, 1.0), Palette.KINDNESS) < 20.0 or (c.s > 0.2 and c.h * 360.0 >= 300.0 and c.h * 360.0 <= 330.0))
	_t.check("the night has no purple: hue 300 to 330 is the Foreman's Kindness alone (ruling ci)", purple.is_empty(), str(purple))
	_t.check("the night's sky is darker than the dawn's: its zenith and horizon both fall in lightness",
		(night.grade.top as Color).get_luminance() < (looks.dam.grade.top as Color).get_luminance()
		and (night.grade.horizon as Color).get_luminance() < (looks.dam.grade.horizon as Color).get_luminance())


# A floodlight mast as the park prop rules see it: a tall prop of the mast's own footprint, seated on the ground.
static func mast_instance(at: Vector2, ground: Callable, floods: Dictionary) -> Dictionary:
	var radius := MAST_RADIUS_M * float(floods.scale)
	var y: float = (ground.call(at.x, at.y, 0.0) as Vector3).y
	var floating := 0.0
	var steepest := 0.0
	for k in 8:
		var rim := at + Vector2.from_angle(k * TAU / 8.0) * radius
		var rim_y: float = (ground.call(rim.x, rim.y, 0.0) as Vector3).y
		floating = maxf(floating, y - rim_y)
		steepest = maxf(steepest, rad_to_deg(atan(absf(rim_y - y) / radius)))
	return {"vignette": "night_flood", "kind": "night_flood", "class": ParkProps.PROP, "tags": ["tall"], "pos": Vector3(at.x, y, at.y),
		"radius": radius, "height": MAST_HEIGHT_M * float(floods.scale), "float_m": floating, "slope_deg": steepest, "line_clear_m": 0.0,
		"litter": false}


func _night_masts() -> void:
	var floods: Dictionary = WorldLook.LOOK_ROWS[ShiftVariants.NIGHT_LOOK_ID].floods
	var world := ParkProps.world_for("park_dam")
	var c := ParkProps.context(world["map"], world["ground"], world["stage"])
	var bad := []
	for row: Array in floods.at:
		var fails := ParkProps.check_one(mast_instance(Vector2(row[0], row[1]), world["ground"], floods), c)
		if not fails.is_empty():
			bad.append([row, fails.map(func(f): return f.rule)])
	_t.check("every night floodlight mast passes the park prop placement rules as a tall prop", bad.is_empty() and floods.at.size() >= 10,
		str(bad))
	var on_line: Vector2 = Vector2(128, -450)
	_t.check("planted: a mast stood on the run's spawn fails the placement rules",
		not ParkProps.check_one(mast_instance(on_line, world["ground"], floods), c).is_empty())


# A ground at height 0 and a terrain double for the night's dressing.
class FlatTerrain:
	var environment := Environment.new()
	func height(_x: float, _z: float) -> float:
		return 0.0


class StillBall:
	func shown_position() -> Vector3:
		return Vector3(-30.0, 0.0, -560.0)


func _night_dress() -> void:
	var host := Node3D.new()
	var stage := Node3D.new()
	host.add_child(stage)
	root.add_child(host)
	var holder := Node3D.new()
	holder.name = WorldLook.NODE
	stage.add_child(holder)
	var terrain := FlatTerrain.new()
	var night := WorldLook.stage_look(1, 1, "park_dam", {}, ShiftVariants.NIGHT_LOOK_ID)
	WorldLook.NightShift.enter(stage, terrain, night, StillBall.new())
	var dress := holder.get_node_or_null(WorldLook.NightShift.DRESS)
	var lights := host.get_node_or_null(WorldLook.NightShift.LIGHTS)
	var masts: int = night.floods.at.size()
	_t.check("the night dresses the stage with its masts and their lamp glows", dress != null
		and dress.find_children("Glow*", "MeshInstance3D", false, false).size() == masts and dress.heads().size() == masts)
	var solid := dress.find_children("*", "CollisionObject3D", true, false) + dress.find_children("*", "CollisionShape3D", true, false) if dress != null else [null]
	_t.check("the night's dressing carries no collider (the camp lamp post's own is dropped)", solid.is_empty(), str(solid))
	var lamps: Array = lights.find_children("*", "Light3D", false, false) if lights != null else []
	_t.check("the night's lights hang on the stage roots' parent, sodium, shadowless", lamps.size() == int(night.floods.lamps.count)
		+ night.floods.dam.at.size() and lamps.all(func(l: Light3D) -> bool: return l.light_color == Palette.SODIUM and not l.shadow_enabled))
	var ids := lamps.map(func(l): return l.get_instance_id())
	WorldLook.NightShift.enter(stage, terrain, WorldLook.stage_look(1, 1, "park_dam"), StillBall.new())
	await process_frame
	await process_frame
	var kept := ids.filter(func(id): return instance_from_id(id) != null)
	_t.check("the day takes the dressing away but keeps every night light, dark", holder.get_node_or_null(WorldLook.NightShift.DRESS) == null
		and kept.size() == ids.size() and kept.all(func(id): return not (instance_from_id(id) as Light3D).visible))
	host.free()


static func district_colours(look: Dictionary) -> Array:
	var out := []
	for key in DISTRICT_KEYS:
		out.append(look[key])
	for key in GRADE_KEYS:
		out.append(look.grade[key])
	return out


static func district_distance(a: Dictionary, b: Dictionary) -> float:
	var ca := district_colours(a)
	var cb := district_colours(b)
	var sum := 0.0
	for i in ca.size():
		sum += Bars.cie76(ca[i], cb[i])
	return sum / ca.size()


# Every colour of a look that breaks the colour law: within HAZARD_MIN_DE of HAZARD, within LIVE_MIN_DE of the live mint,
# or the Kindness purple (hue 300 to 330, or within 20 of KINDNESS).
static func law_faults(look: Dictionary) -> Array:
	var out := []
	for c: Color in colours_in(look, []):
		var solid := Color(c, 1.0)
		if Bars.cie76(solid, Palette.HAZARD) < HAZARD_MIN_DE:
			out.append("%s near HAZARD" % c.to_html(false))
		if Bars.cie76(solid, Palette.live()) < LIVE_MIN_DE:
			out.append("%s near the live mint" % c.to_html(false))
		if Bars.cie76(solid, Palette.KINDNESS) < 20.0 or (c.s > 0.2 and c.h * 360.0 >= 300.0 and c.h * 360.0 <= 330.0):
			out.append("%s is the Kindness purple" % c.to_html(false))
	return out


static func district_looks() -> Dictionary:
	var looks := acts()
	var out := {}
	for park in DISTRICTS:
		for id: String in DISTRICTS[park]:
			out[id] = WorldLook.district_look(looks[park], id)
	return out


func _districts() -> void:
	var looks := acts()
	var graded := district_looks()
	var all_ids: Array = DISTRICTS.dam + DISTRICTS.flume
	var times := all_ids.map(func(id: String) -> String: return String(WorldLook.DISTRICT_GRADES.get(id, {}).get("time", "")))
	_t.check("all 18 W1-W3 district grades exist and W1 keeps dawn/morning",
		WorldLook.DISTRICT_GRADES.size() == 18 and times == ["dawn", "dawn", "dawn", "morning", "morning", "morning"]
		and all_ids.all(func(id: String) -> bool: return graded[id].get("district") == id), str(times))
	for park in DISTRICTS:
		var ids: Array = DISTRICTS[park]
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				var d := district_distance(graded[ids[i]], graded[ids[j]])
				print("district distance %s-%s: %.1f" % [ids[i], ids[j], d])
				_t.check("%s and %s differ by %.0f or more (mean CIE76)" % [ids[i], ids[j], DISTRICT_MIN_DE], d >= DISTRICT_MIN_DE, "%.1f" % d)
	for park in DISTRICTS:
		var other := "flume" if park == "dam" else "dam"
		for id: String in DISTRICTS[park]:
			var own := act_distance(graded[id], looks[park])
			var away := act_distance(graded[id], looks[other])
			print("district %s: %.1f from its act, %.1f from the %s" % [id, own, away, other])
			_t.check("%s stays its act's: within %.0f of the %s, nearer it than the %s, the same sun" % [id, ACT_MIN_DE, park, other],
				own < ACT_MIN_DE and own < away and graded[id].sun_color == looks[park].sun_color
				and graded[id].sun_rotation == looks[park].sun_rotation and graded[id].sun_energy == looks[park].sun_energy,
				"%.1f own, %.1f away" % [own, away])
	_t.check("every Dam district keeps the dawn shade violet-indigo: its ambient leans blue over red and green",
		DISTRICTS.dam.all(func(id: String) -> bool:
			var a: Color = graded[id].ambient
			return a.b > a.r and a.r >= a.g))
	_t.check("every Flume district keeps the ambient turquoise: green and blue over red",
		DISTRICTS.flume.all(func(id: String) -> bool:
			var a: Color = graded[id].ambient
			return a.g > a.r and a.b > a.r))
	var faults := {}
	for id in all_ids:
		var found := law_faults(graded[id])
		if not found.is_empty():
			faults[id] = found
	_t.check("no district uses a colour within %.0f of HAZARD, within %.0f of the live mint, or the Kindness purple" % [HAZARD_MIN_DE, LIVE_MIN_DE],
		faults.is_empty(), str(faults))
	var copied := WorldLook.district_look(looks.dam, "dam_apron")
	_t.check("planted: a district given another's grade fails the separation", district_distance(copied, graded.dam_apron) < DISTRICT_MIN_DE)
	var hot: Dictionary = graded.flume_trestle.duplicate(true)
	hot.grade.glow = Palette.HAZARD
	_t.check("planted: a district glow set to HAZARD fails the colour law", law_faults(hot).any(func(line: String) -> bool: return line.ends_with("near HAZARD")))
	var minted: Dictionary = graded.flume_weir.duplicate(true)
	minted.ambient = Palette.live()
	_t.check("planted: a district ambient set to the live mint fails the colour law",
		law_faults(minted).any(func(line: String) -> bool: return line.ends_with("near the live mint")))


func _district_api() -> void:
	var looks := acts()
	var dam: Dictionary = looks.dam
	var before := var_to_str(dam)
	var none := WorldLook.district_look(dam, "")
	var unknown := WorldLook.district_look(dam, "no_such_district")
	var foreign := WorldLook.district_look(dam, "flume_weir")
	_t.check("no district, an unknown one or another act's leaves the stage look itself, with no district key",
		is_same(none, dam) and is_same(unknown, dam) and is_same(foreign, dam) and not dam.has("district"))
	var graded := WorldLook.district_look(dam, "dam_pump")
	var spec: Dictionary = WorldLook.DISTRICT_GRADES.dam_pump
	_t.check("a district lays its grade over the stage look and changes nothing of the look it was given",
		var_to_str(dam) == before and graded.ambient == spec.ambient and graded.grade.top == spec.grade.top
		and graded.grade.recolor == dam.grade.recolor and is_equal_approx(graded.exposure, dam.exposure + spec.exposure_add)
		and dam.grade.top != spec.grade.top)
	var stage := StageDefs.first_of(1)
	var night := WorldLook.stage_look(stage, 1, String(StageDefs.of(stage).get("map", "")), {}, ShiftVariants.NIGHT_LOOK_ID)
	var night_pump := WorldLook.district_look(night, "dam_pump")
	var kept: bool = colours_in(night, []) == colours_in(night_pump, []) and night_pump.grade == night.grade
	_t.check("under the Night Shift a district keeps every night colour and steps only the exposure and saturation",
		kept and is_equal_approx(night_pump.exposure, night.exposure + spec.exposure_add)
		and is_equal_approx(night_pump.saturation, night.saturation + spec.saturation_add) and night_pump.floods == night.floods)
	var resolved := []
	for rows: Array in [DAM_ROWS, FLUME_ROWS]:
		for row: Dictionary in rows:
			var r: Array = row.rect
			var centre := Vector3(r[0] + r[2] * 0.5, 40.0, r[1] + r[3] * 0.5)
			resolved.append(WorldLook.district_at({"district_rows": rows}, centre) == row.grade)
	_t.check("district_at finds each of the six districts from a point inside it", resolved.size() == 6 and resolved.all(func(ok: bool) -> bool: return ok),
		str(resolved))
	var dam_park := {"district_rows": DAM_ROWS}
	_t.check("a point on a shared border belongs to one district: the one it opens", WorldLook.district_at(dam_park, Vector3(0.0, 0.0, -200.0)) == "dam_apron"
		and WorldLook.district_at(dam_park, Vector3(0.0, 0.0, -200.001)) == "dam_intake")
	_t.check("outside every district, and in a park with none, district_at is empty", WorldLook.district_at(dam_park, Vector3(900.0, 0.0, 0.0)) == ""
		and WorldLook.district_at(dam_park, Vector3(0.0, 0.0, 800.0)) == "" and WorldLook.district_at({}, Vector3.ZERO) == ""
		and WorldLook.district_at({"district_rows": []}, Vector3.ZERO) == ""
		and WorldLook.district_at(park_file("park_pit"), Vector3(900.0, 0.0, 0.0)) == "")


# A park file as World ships it (read-only).
static func park_file(map: String) -> Dictionary:
	var file := FileAccess.open(WorldLook.PARK_DIR + map + ".json", FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text()) if file != null else null
	return data if data is Dictionary else {}


class MovingBall:
	var at := Vector3.ZERO
	func shown_position() -> Vector3:
		return at


class FakeCtx:
	var terrain
	var player
	var root = null


func _district_node() -> void:
	const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
	var host := Node3D.new()
	var stage := Node3D.new()
	host.add_child(stage)
	root.add_child(host)
	var terrain := FlatTerrain.new()
	var env: Environment = terrain.environment
	var ball := MovingBall.new()
	var ctx := FakeCtx.new()
	ctx.terrain = terrain
	ctx.player = ball
	var base: Dictionary = acts().dam
	GraphicsPreset.enter_world(stage, env, base)
	var holder := stage.get_node(WorldLook.NODE)
	WorldLook.DistrictGrade.attach(stage, {}, base, ctx)
	_t.check("a park with no districts gets no district node", holder.get_node_or_null(WorldLook.DistrictGrade.NAME) == null)
	WorldLook.DistrictGrade.attach(stage, {"district_rows": DAM_ROWS}, base, ctx)
	var grade := holder.get_node_or_null(WorldLook.DistrictGrade.NAME) as WorldLook.DistrictGrade
	ball.at = Vector3(0.0, 0.0, -500.0)
	if grade != null:
		grade.step()
	var intake: Dictionary = WorldLook.DISTRICT_GRADES.dam_intake
	var pump: Dictionary = WorldLook.DISTRICT_GRADES.dam_pump
	_t.check("the first read enters the ball's district at once", grade != null and grade.grade_id() == "dam_intake"
		and env.ambient_light_color == intake.ambient)
	ball.at = Vector3(0.0, 0.0, 500.0)
	var steps := int(ceil(WorldLook.DISTRICT_BLEND_S / WorldLook.DISTRICT_EVERY_S))
	var midway := false
	for i in steps:
		grade.step()
		if i == 0:
			midway = env.ambient_light_color != intake.ambient and env.ambient_light_color != pump.ambient
	_t.check("a new district blends in over the blend time and lands on its own grade", midway and grade.grade_id() == "dam_pump"
		and env.ambient_light_color == pump.ambient and is_equal_approx(env.tonemap_exposure, base.exposure + pump.exposure_add))
	var arena := Node3D.new()
	host.add_child(arena)
	GraphicsPreset.enter_world(arena, env, WorldLook.arena_look("brindle"), "arena")
	var bowl: Color = env.ambient_light_color
	ball.at = Vector3(0.0, 0.0, 0.0)
	for i in steps:
		grade.step()
	_t.check("under an arena's row the district holds: the arena's light stays on", env.ambient_light_color == bowl and bowl != pump.ambient)
	arena.free()
	for i in steps + 1:
		grade.step()
	var apron: Dictionary = WorldLook.DISTRICT_GRADES.dam_apron
	_t.check("when the arena leaves, the district follows the ball again", grade.grade_id() == "dam_apron" and env.ambient_light_color == apron.ambient)
	var night := WorldLook.stage_look(1, 1, "park_dam", {}, ShiftVariants.NIGHT_LOOK_ID)
	GraphicsPreset.enter_world(stage, env, night)
	WorldLook.DistrictGrade.attach(stage, {"district_rows": DAM_ROWS}, night, ctx)
	grade.step()
	_t.check("under the Night Shift the district keeps the night's ambient", env.ambient_light_color == night.ambient
		and is_equal_approx(env.tonemap_exposure, night.exposure + apron.exposure_add))
	var lights := host.find_children("*", "Light3D", true, false)
	_t.check("the district grade makes no light", lights.is_empty(), str(lights))
	GraphicsPreset.clear_lighting(env, "world")
	host.free()
	await process_frame
