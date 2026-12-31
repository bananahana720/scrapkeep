extends SceneTree

# guards: src/combat/ground_light.gd show_zone
# A danger's mark on the ground reads without its colour (ground_paint.gdshaderinc): red is as bright as sand, so the dark
# of its rim and between its bars has to carry it, near the ball and at 30 m, on sand, on dark and on pale ground. Harmless
# marks and the ball's own keep their look.
# Drawn, it counts the pixels of each mark that differ from the bare ground in brightness. Headless nothing is drawn, and
# only the paint's numbers are read. With the plant all eight drawn checks on sand are red as well.
# PLANT --plant-wide-rim -> [the dark rim never takes most of a small mark]
# PLANT --plant-red-only -> [far off the dark rim is three pixels wide or more], [the dark between a danger's bars is strong], [and it is there from the first moment, weaker]

const GroundLight := preload("res://src/combat/ground_light.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")
const PAINT := "res://assets/shaders/ground_paint.gdshaderinc"
const RED_ONLY := {"danger_rim_px": 1.6, "danger_rim_m": 0.1, "danger_gap_alpha": 0.0, "danger_wait_alpha": 0.0}
# As bright as the danger's red, then darker and paler.
const GROUNDS := {"sand": Color(0.70, 0.49, 0.31), "dark ground": Color(0.16, 0.15, 0.14), "pale ground": Color(0.80, 0.78, 0.72)}
const VIEW := Vector2i(960, 540)
const EYE := Vector3(0.0, 4.2, 9.0)
const APART := 0.1
const FAR_M := 30.0
const RADIUS := 5.0

var _t := T.new("ground_mark_grey_test")
var _light: GroundLight
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source := FileAccess.get_file_as_string(PAINT)
	var number := func(name: String) -> float:
		if RED_ONLY.has(name) and T.plant_active("--plant-red-only"):
			return RED_ONLY[name]
		if name == "danger_rim_share" and T.plant_active("--plant-wide-rim"):
			return 9.0
		var found := RegEx.create_from_string("uniform float " + name + " = ([0-9.]+);").search(source)
		return found.get_string(1).to_float() if found != null else -1.0
	var _rim_held := _t.check("far off the dark rim is three pixels wide or more", number.call("danger_rim_px") >= 3.0, str(number.call("danger_rim_px")))
	var _gap_held := _t.check("the dark between a danger's bars is strong", number.call("danger_gap_alpha") >= 0.7, str(number.call("danger_gap_alpha")))
	var wait: float = number.call("danger_wait_alpha")
	var _wait_held := _t.check("and it is there from the first moment, weaker", wait >= 0.3 and wait < 0.5, str(wait))
	var share_held: float = number.call("danger_rim_share")
	var _share_held := _t.check("the dark rim never takes most of a small mark", share_held > 0.0 and share_held < 0.5, str(share_held))
	if DisplayServer.get_name() == "headless":
		print("headless: nothing is drawn, the pixels are not counted")
	else:
		await _drawn()
	quit(_t.verdict())


func _drawn() -> void:
	root.size = VIEW
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var slab := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(200.0, 200.0)
	slab.mesh = sheet
	slab.material_override = paint
	root.add_child(slab)
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.look_at_from_position(EYE, Vector3(0.0, 0.0, -8.0))
	_light = GroundLight.new()
	root.add_child(_light)
	if T.plant_active("--plant-red-only"):
		for name: String in RED_ONLY:
			GroundLight.shared_material().set_shader_parameter(name, RED_ONLY[name])
	for ground: String in GROUNDS:
		paint.albedo_color = GROUNDS[ground]
		_light.visible = false
		var bare := await _shot()
		_light.visible = true
		for away: float in [0.0, FAR_M - EYE.z]:
			var at := Vector3(0.0, 0.0, -away)
			for row: Array in [["a shell's landing", Threat.Type.PROJECTILE, {"progress": 0.6}], ["a blow", Threat.Type.INSTANT, {"progress": 0.6}],
					["a blow that begins", Threat.Type.INSTANT, {"progress": 0.02}], ["a wave", Threat.Type.WAVE, {"front": 3.0, "live": true}]]:
				var zone := {"type": row[1], "form": "radial", "tone": Palette.HAZARD, "centre": at, "reach": 3.5, "r_in": 0.0, "r_out": RADIUS, "a0": 0.0, "a1": TAU}
				zone.merge(row[2])
				_light.show_zone(zone, func(_p: Vector3) -> float: return 0.0)
				var share := _apart(await _shot(), bare, at)
				var _read_held := _t.check("%s, %s, %d m off: it reads without colour" % [ground, row[0], EYE.z + away], share > (0.12 if away == 0.0 else 0.25), "%.2f of its pixels" % share)
	await _small(paint)
	await _arm(paint)


# Of a small or narrow mark far off the dark may not take the red. With --plant-wide-rim all four fail.
func _small(paint: StandardMaterial3D) -> void:
	paint.albedo_color = GROUNDS["sand"]
	if T.plant_active("--plant-wide-rim"):
		GroundLight.shared_material().set_shader_parameter("danger_rim_share", 9.0)
	var at := Vector3(0.0, 0.0, EYE.z - FAR_M)
	var disc := {"form": "radial", "centre": at, "r_in": 0.0, "r_out": 2.2, "a0": 0.0, "a1": TAU}
	var lane := {"form": "lane", "centre": at, "dir": Vector3.RIGHT, "back": 4.0, "length": 4.0, "half_width": 1.5}
	var wedge := {"form": "radial", "centre": at + Vector3(-3.5, 0.0, 0.0), "r_in": 0.0, "r_out": 7.0, "a0": -0.41, "a1": 0.41}
	for row: Array in [["a small disc", disc, {"type": Threat.Type.INSTANT, "progress": 1.0}, 0.35], ["a narrow lane", lane, {"type": Threat.Type.LANE, "progress": 1.0}, 0.35],
			["a narrow wedge", wedge, {"type": Threat.Type.INSTANT, "progress": 1.0}, 0.35], ["a lamp strip that burns", lane, {"type": Threat.Type.LANE, "lamplit": true, "live": true, "front": 1.0}, 0.2]]:
		var form: Dictionary = row[1]
		var zone: Dictionary = form.merged(row[2]).merged({"tone": Palette.HAZARD, "reach": 3.5})
		_light.forget()
		_light.show_zone(zone, func(_p: Vector3) -> float: return 0.0)
		var shot := await _shot()
		var red := 0
		var all := 0
		for y in shot.get_height():
			for x in shot.get_width():
				var spot := _ground_at(x, y, shot) - at
				if _in_zone(form, spot):
					all += 1
					var colour := shot.get_pixel(x, y)
					red += int(colour.r - colour.g > 0.4)
		var _red_held := _t.check("%s, %d m off: it stays red" % [row[0], FAR_M], float(red) / maxi(all, 1) > row[3], "%d of %d pixels" % [red, all])


# A sweeping arm stays a red bar, and a metre beside its middle lies no dark.
func _arm(paint: StandardMaterial3D) -> void:
	paint.albedo_color = GROUNDS["sand"]
	var at := Vector3(0.0, 0.0, EYE.z - 40.0)
	var front := 0.7
	_light.forget()
	_light.show_zone({"form": "radial", "type": Threat.Type.WAVE, "tone": Palette.HAZARD, "reach": 3.5, "centre": at, "r_in": 6.0, "r_out": 23.0,
			"a0": PI / 2.0 + front, "a1": PI / 2.0 - front, "front": front, "live": true}, func(_p: Vector3) -> float: return 0.0)
	var shot := await _shot()
	_light.visible = false
	var bare := await _shot()
	_light.visible = true
	var red := 0
	var arm := 0
	var left := 0
	for y in shot.get_height():
		for x in shot.get_width():
			var spot := _ground_at(x, y, shot) - at
			if spot.z < 8.0 or spot.z > 21.0:
				continue
			var colour := shot.get_pixel(x, y)
			if absf(spot.x) < 0.5:
				arm += 1
				red += int(colour.r - colour.g > 0.4)
			elif absf(spot.x) > 1.0 and absf(spot.x) < 3.0:
				left += int(absf(_grey(colour) - _grey(bare.get_pixel(x, y))) > APART)
	var _arm_held := _t.check("a sweeping arm stays red", arm > 0 and red > 0.5 * arm, "%d of %d pixels" % [red, arm])
	var _left_held := _t.check("the dark keeps close to the arm on both sides", left == 0, "%d pixels" % left)


# Whether a spot, counted from the middle of the picture's mark, lies in the zone.
func _in_zone(form: Dictionary, spot: Vector3) -> bool:
	if form.has("half_width"):
		return absf(spot.x) < 4.0 and absf(spot.z) < 1.5
	if form["r_out"] < 3.0:
		return spot.length() < 2.2
	var from := Vector2(spot.x + 3.5, spot.z)
	return from.length() < 7.0 and absf(from.angle()) < 0.41


# The point of the ground a pixel shows, far away where it shows none.
func _ground_at(x: int, y: int, shot: Image) -> Vector3:
	# The picture is smaller than the view the camera counts in.
	var scale_px := root.get_visible_rect().size / Vector2(shot.get_size())
	var ray := _cam.project_ray_normal(Vector2(x + 0.5, y + 0.5) * scale_px)
	return EYE + ray * (EYE.y / -ray.y) if ray.y < -0.001 else Vector3.INF


func _shot() -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# The share of the mark's pixels whose brightness is not that of the bare ground.
func _apart(shot: Image, bare: Image, at: Vector3) -> float:
	var all := 0
	var off := 0
	for y in range(0, shot.get_height()):
		for x in range(0, shot.get_width()):
			var spot := _ground_at(x, y, shot)
			if Vector2(spot.x - at.x, spot.z - at.z).length() > RADIUS:
				continue
			all += 1
			off += int(absf(_grey(shot.get_pixel(x, y)) - _grey(bare.get_pixel(x, y))) > APART)
	return float(off) / maxi(all, 1)


# How bright an eye finds it, 0 to 1.
func _grey(colour: Color) -> float:
	return pow(colour.srgb_to_linear().get_luminance(), 1.0 / 2.2)
