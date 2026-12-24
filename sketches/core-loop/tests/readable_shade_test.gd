extends SceneTree

# PLANT --plant-dim -> [camp]
# PLANT --plant-flat -> [spillway]

const Card := preload("res://tools/shade_card.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("readable_shade_test")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var card := Card.new()
	root.add_child(card)
	var rows := Card.looks()
	if T.plant_active("--plant-dim"):
		rows.camp = rows.camp.duplicate()
		rows.camp.exposure = 0.01
	if T.plant_active("--plant-flat"):
		rows.spillway = rows.spillway.duplicate()
		rows.spillway.sun_energy = 0.1
	for time in Card.Look.TIME_ROWS:
		t.check(time, rows.has("legacy/" + time), "time has a test exposure")
	for time in Card.Look.NIGHT_ROWS:
		t.check(time, rows.has(time) and rows[time].get("time", "") == time, "a park sets this hour itself")
	var ground := card.sun.get_node_or_null("GroundBounce") as DirectionalLight3D
	t.check("one diffuse bounce", ground != null and card.sun.get_child_count() == 1 and not ground.shadow_enabled
		and ground.light_specular == 0 and ground.light_volumetric_fog_energy == 0 and ground.sky_mode == DirectionalLight3D.SKY_MODE_LIGHT_ONLY)
	for id in rows:
		card.apply(rows[id])
		var m := card.predict()
		# The Waking has no sun. Its core spotlight and pools are local.
		var ratio_ok: bool = is_equal_approx(m.ratio, 1.0) if id == "waking" else m.ratio >= 4 and m.ratio <= 8
		var reverse := card.predict(card.normal.rotated(Vector3.UP, PI))
		var upright := Vector3(card.normal.x, 0, card.normal.z).normalized()
		var wall := minf(card.predict(upright).shade, card.predict(-upright).shade)
		var model_ok := card.env.tonemap_mode == Environment.TONE_MAPPER_AGX and card.env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
		t.check(id, model_ok and m.shade >= 45 and reverse.shade >= 45 and wall >= 45 and ratio_ok,
			"shade %.1f Y %.4f lit %.4f ratio %.2f reverse %.1f wall %.1f model %s" % [m.shade, m.shade_y, m.sun_y, m.ratio, reverse.shade, wall, model_ok])
	card.free()
	Card.Preset.reset_for_tests()
	Card.Look.reset_for_tests()
	quit(t.verdict())
