extends Node3D

const ENDING_HOLE_PATH := "res://src/world/old_hole.gd"
const Shape := preload("res://src/world/old_hole_shape.gd")
const Crest := preload("res://src/core/crest_mark.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")


signal finished


static func reset_for_tests() -> void:
	PropMeshes.reset_for_tests()

const DEPTH := -Shape.FLOOR_Y
const VENT_R := Shape.VENT_R
const ENTRY_UP := 40.0
const ENTRY_R := 0.78 * Shape.RIM_R
const ENTRY_SPEED := 24.0
const LOST_R := Shape.RIM_R + Shape.BERM_W + 6.0
const LOST_Y := 8.0
const WALL_FROM := 0.45 * Shape.RIM_R
const WALL_TO := 1.05 * Shape.RIM_R
const AIR_WORD := 1.2
const VENT_COOL := 1.2
const LEAN_AFTER := 3
const SPEED_WORDS := [30.0, 45.0, 60.0, 80.0, 100.0, 130.0]
const FLARE_SECONDS := 2.2
const WORD_SECONDS := 1.6
const CAPTION_FIRST := 10.0
const CAPTION_EVERY := 10.0
const CAPTION_HOLD := 7.0
const HOME_R := 8.0
const HOME_Y := 7.0
const LEAVE_SECONDS := 2.4
const OPENER := "Meanwhile, at a very old hole."
const CRASH := "This is the sad part."
const LOG := [
	"Crew log: crater floor clear. Somebody left the vent on.",
	"Crew log: no machines down here. The hole is older than all of them.",
	"Crew log: the washer from the Highdraft deck is still rolling. Down here now.",
	"Crew log: told the lap does not count. Counting it anyway.",
]
const BANNER := "VICTORY LAP"

var ctx
var crater: Node3D
var clock := 0.0
var top_speed := 0.0
var best_air := 0.0
var rim_laps := 0
var records: Array = []
var captions: Array = []
var rescues := 0
var vent_shots := 0
# Throws in a row that nobody steered into or out of.
var _untouched := 0
var _touched := false
var _vent_cool := 0.0
var _turned := 0.0
var _bearing := INF
var _air := 0.0
var _speed_word := 0
var _heading := Vector3.BACK
var _done := false
var _leaving := -1.0
var _layer: CanvasLayer
var _fade: ColorRect
var _caption: Label
var _word: Label
var _seal: Control
var _shine_at := 0.0
var _word_left := 0.0
var _flares: Array = []


func build(ctx_ref) -> bool:
	ctx = ctx_ref
	name = "VictoryLap"
	var hole_script := load(ENDING_HOLE_PATH) as Script
	if hole_script == null:
		return false
	crater = hole_script.new()
	add_child(crater)
	if not crater.build():
		return false
	captions = _caption_rows()
	_build_vent()
	return true


func centre() -> Vector3:
	return global_position


func begin(carried: Vector3) -> void:
	var cruise: float = ctx.tuning.f("cruise") if ctx.tuning != null else 12.0
	var speed := clampf(Vector2(carried.x, carried.z).length(), cruise, ENTRY_SPEED)
	_build_overlay()
	_set_the_scene(true)
	_place(speed)
	_show_word(BANNER, Palette.AMBER, 2.4, 64)


func _place(speed: float) -> void:
	ctx.player.set_frozen(false)
	ctx.player.reset_to(entry_point(), Vector3.BACK * speed)
	ctx.camera.snap(Vector3.BACK)


# The hole has its own evening light and nothing to fight, so the fight's HUD and the lantern step out.
func _set_the_scene(on: bool) -> void:
	var presentation = ctx.root.get("presentation") if ctx.root != null else null
	if presentation != null and presentation.has_method("light_hole"):
		presentation.light_hole(self, on)
	for part in ["hud", "beacon"]:
		var node = ctx.root.get(part) if ctx.root != null else null
		if node != null:
			node.visible = not on


func _exit_tree() -> void:
	if ctx != null and _layer != null:
		_set_the_scene(false)


func vent_point() -> Vector3:
	return centre() + Shape.floor_point(Shape.VENT_AT.x, Shape.VENT_AT.y)


func entry_point() -> Vector3:
	return centre() + Vector3(0.0, ENTRY_UP, -ENTRY_R)


# Where the way out of the bowl is, and whether it has opened yet.
func home_point() -> Vector3:
	return centre() + crater.home_point()


func way_home_open() -> bool:
	return vent_shots > 0


func leaving() -> bool:
	return _leaving >= 0.0


# The player's own choice to go: the gate calls it, and so does the pause menu's row.
func leave() -> void:
	if _leaving >= 0.0 or _done:
		return
	_leaving = 0.0
	if _caption != null:
		_caption.text = CRASH


func step(delta: float) -> bool:
	if _done:
		return true
	clock += delta
	crater.animate(delta)
	var ball: Vector3 = ctx.player.ball_position()
	var at := ball - centre()
	var flat := Vector2(at.x, at.z)
	if (flat.length() > LOST_R and at.y < LOST_Y) or at.y < Shape.FLOOR_Y - 30.0:
		rescues += 1
		_place(clampf(ctx.player.planar_velocity().length(), ctx.tuning.f("cruise") if ctx.tuning != null else 12.0, ENTRY_SPEED))
		_bearing = INF
		return false
	_note_touch()
	_vent(ball - vent_point(), delta)
	_count_speed()
	_count_air(delta)
	_count_laps(flat)
	_step_overlay(delta)
	_step_flares(delta)
	if way_home_open() and ball.distance_to(home_point()) < HOME_R + HOME_Y \
			and Vector2(ball.x - home_point().x, ball.z - home_point().z).length() < HOME_R and absf(ball.y - home_point().y) < HOME_Y:
		leave()
	if _leaving >= 0.0:
		_leaving += delta
		_fade.color.a = smoothstep(0.0, 1.0, _leaving / LEAVE_SECONDS)
		if _leaving >= LEAVE_SECONDS:
			_done = true
			finished.emit()
	return _done


func stats() -> Dictionary:
	return {"top_speed": top_speed, "best_air": best_air, "rim_laps": rim_laps, "vent_shots": vent_shots,
		"records": records.size(), "rescues": rescues}


func _vent(off: Vector3, delta: float) -> void:
	_vent_cool = maxf(0.0, _vent_cool - delta)
	var planar: Vector3 = ctx.player.planar_velocity()
	if Vector2(planar.x, planar.z).length() > 0.5:
		_heading = Vector3(planar.x, 0.0, planar.z).normalized()
	if _vent_cool > 0.0 or Vector2(off.x, off.z).length() > VENT_R or off.y > Shape.VENT_ABOVE:
		return
	_untouched = 0 if _touched else _untouched + 1
	_touched = false
	# Nobody has steered for a while, so the vent leans them home.
	if _untouched >= LEAN_AFTER:
		ctx.player.set_velocity_now(Shape.lean_velocity(ctx.player.ball_position(), home_point()))
	else:
		ctx.player.set_velocity_now(Shape.throw_velocity(planar, _heading))
	_vent_cool = VENT_COOL
	vent_shots += 1
	_air = 0.0
	if vent_shots == 1:
		crater.open_way_home()
	_show_word("FWOOM", Palette.AMBER, WORD_SECONDS, 56)
	_flare(Palette.AMBER, vent_point() + Vector3.UP * 4.0)


func _note_touch() -> void:
	var intent = ctx.player.intent
	if intent.move.length_squared() >= 0.02 or intent.jump_held or intent.shift_held or intent.brake_held or intent.movement_held:
		touch()


# A hand on the controls: the vent counts untouched throws from the next one.
func touch() -> void:
	_touched = true


func _count_speed() -> void:
	var speed: float = ctx.player.planar_velocity().length()
	top_speed = maxf(top_speed, speed)
	while _speed_word < SPEED_WORDS.size() and speed >= SPEED_WORDS[_speed_word]:
		_speed_word += 1
		if _speed_word > 1:
			_record("%d M/S" % int(SPEED_WORDS[_speed_word - 1]), Palette.ARC)


func _count_air(delta: float) -> void:
	if not ctx.player.state.grounded:
		_air += delta
		return
	if _air >= AIR_WORD and _air > best_air:
		_record("FWOOSH  %.1f S AIR" % _air, Palette.AMBER)
	if _air >= AIR_WORD:
		best_air = maxf(best_air, _air)
	_air = 0.0


func _count_laps(flat: Vector2) -> void:
	var r := flat.length()
	if r < WALL_FROM or r > WALL_TO:
		_bearing = INF
		return
	var bearing := atan2(flat.x, flat.y)
	if _bearing != INF:
		_turned += wrapf(bearing - _bearing, -PI, PI)
	_bearing = bearing
	if absf(_turned) >= TAU * (rim_laps + 1):
		rim_laps += 1
		_record("RIM LAP x%d" % rim_laps, Palette.BRASS)


func pin_trophy(trophy: String) -> void:
	if _seal != null or not Crest.PORTRAITS.has(trophy):
		return
	_seal = Control.new()
	_seal.name = "LapSeal"
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_word.add_child(_seal)
	_seal.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_seal.size = Crest.SPAN * 0.18
	_seal.position = Vector2((_word.size.x - _seal.size.x) * 0.5, -84.0)
	_seal.draw.connect(_draw_seal.bind(trophy))


func _draw_seal(trophy: String) -> void:
	var shine := -1.0 if MotionPrefs.reduced_motion else clock - _shine_at
	Crest.seal(_seal, Rect2(Vector2.ZERO, _seal.size), shine, trophy)


func _record(word: String, color: Color) -> void:
	records.append({"word": word, "at": clock})
	_show_word(word, color, WORD_SECONDS, 46, true)
	_flare(color, _over_rim())


func _caption_rows() -> Array:
	var rows: Array = [{"at": 0.6, "text": OPENER}]
	for k in LOG.size():
		rows.append({"at": CAPTION_FIRST + CAPTION_EVERY * k, "text": LOG[k]})
	return rows


const CLOCK_TOP := 140.0
const CAPTION_UP := 280.0
const CAPTION_HEIGHT := 80.0


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_word = _label(64, Palette.AMBER, Control.PRESET_CENTER_TOP, 90.0)
	# Below the radio chip, and the crew's lines above the skill slots.
	_clock_label = _label(34, Palette.SAND, Control.PRESET_TOP_RIGHT, CLOCK_TOP)
	_clock_label.offset_left = -220.0
	_clock_label.offset_right = -32.0
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_caption = _label(26, Palette.SAND, Control.PRESET_BOTTOM_WIDE, -CAPTION_UP)
	_caption.offset_left = 120.0
	_caption.offset_right = -120.0
	_caption.offset_bottom = -CAPTION_UP + CAPTION_HEIGHT
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fade = ColorRect.new()
	_fade.color = Color(Palette.CHARCOAL, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.move_child(_fade, _caption.get_index())


func _label(size_px: int, color: Color, preset: int, top: float) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Palette.CHARCOAL)
	label.add_theme_constant_override("outline_size", maxi(6, size_px / 6))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(label)
	label.set_anchors_and_offsets_preset(preset)
	if preset == Control.PRESET_CENTER_TOP:
		label.offset_left = -700.0
		label.offset_right = 700.0
	label.offset_top = top
	label.offset_bottom = top + size_px * 1.4
	return label


func _show_word(word: String, color: Color, seconds: float, size_px: int, record := false) -> void:
	if _seal != null:
		_seal.visible = record
		_shine_at = clock
	_word.text = word
	_word.add_theme_color_override("font_color", color)
	_word.add_theme_font_size_override("font_size", size_px)
	_word.modulate.a = 1.0
	_word_left = seconds


func _step_overlay(delta: float) -> void:
	_word_left = maxf(0.0, _word_left - delta)
	_word.modulate.a = clampf(_word_left / 0.4, 0.0, 1.0)
	if _seal != null and _seal.visible and not MotionPrefs.reduced_motion and clock - _shine_at <= Crest.SHINE_SECONDS + delta:
		_seal.queue_redraw()
	if _leaving >= 0.0:
		return
	var line := ""
	for row in captions:
		if clock >= float(row["at"]) and clock < float(row["at"]) + CAPTION_HOLD:
			line = String(row["text"])
	_caption.text = line


func _over_rim() -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var out := Vector2(ball.x - centre().x, ball.z - centre().z)
	out = out.normalized() if out.length() > 1.0 else Vector2(0.0, 1.0)
	return centre() + Vector3(out.x * Shape.RIM_R, 18.0, out.y * Shape.RIM_R)


func _build_vent() -> void:
	var vent := Node3D.new()
	vent.name = "Vent"
	add_child(vent)
	vent.position = Shape.floor_point(Shape.VENT_AT.x, Shape.VENT_AT.y) + Vector3.UP * 0.9
	var ring := MeshInstance3D.new()
	ring.name = "VentExhaustRing"
	ring.mesh = _vent_ring_mesh()
	ring.material_override = _glow(Palette.AMBER, 3.0, 1.0)
	vent.add_child(ring)
	var column := MeshInstance3D.new()
	column.name = "VentPlume"
	column.mesh = _vent_plume_mesh()
	column.material_override = _glow(Palette.AMBER, 1.2, 0.16)
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	column.position.y = DEPTH * 0.3
	vent.add_child(column)


static func _vent_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 24
	var r_mid := VENT_R - 0.9
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var am := (a0 + a1) * 0.5
		var arc_len := (a1 - a0) * r_mid
		var xf := Transform3D(Basis(Vector3.UP, -am), Vector3(cos(am) * r_mid, 0.0, sin(am) * r_mid))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.85, 0.95, arc_len * 0.92), 0.16, 0.25, xf)
		var inner_r := VENT_R - 3.0
		var inner_xf := Transform3D(Basis(Vector3.UP, -am), Vector3(cos(am) * inner_r, 0.55, sin(am) * inner_r))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.75, 0.48, (a1 - a0) * inner_r * 0.86), 0.08, 0.25, inner_xf)
	for k in 16:
		var a := TAU * float(k) / 16.0
		var vane_r := VENT_R - 1.95
		var xf := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, 0.35), Vector3(cos(a) * vane_r, 0.38, sin(a) * vane_r))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(2.1, 0.22, 0.52), 0.04, 0.3, xf)
	st.generate_tangents()
	return st.commit()


static func _vent_plume_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := DEPTH * 0.6
	var hh := h * 0.5
	for k in 12:
		var a := TAU * float(k) / 12.0
		var r_mid := VENT_R * 0.8
		var xf := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, 0.08), Vector3(cos(a) * r_mid, 0.0, sin(a) * r_mid))
		PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.42, h, 1.35), 0.06, 0.15, xf)
	for band in [-0.65, -0.2, 0.25, 0.7]:
		var y := hh * float(band)
		var r := lerpf(VENT_R * 0.9, VENT_R * 0.7, (float(band) + 1.0) * 0.5)
		var segs := 16
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var am := (a0 + a1) * 0.5
			var xf := Transform3D(Basis(Vector3.UP, -am), Vector3(cos(am) * r, y, sin(am) * r))
			PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.6, 0.55, (a1 - a0) * r * 0.88), 0.08, 0.2, xf)
	st.generate_tangents()
	return st.commit()


static func _add_star_spike(st: SurfaceTool, dir: Vector3, length: float, base_r: float) -> void:
	var n_dir := dir.normalized()
	var up := Vector3.UP if absf(n_dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u := n_dir.cross(up).normalized()
	var v := n_dir.cross(u).normalized()
	var tip := n_dir * length
	var ring := [u * base_r, v * base_r, -u * base_r, -v * base_r]
	for k in 4:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % 4]
		var fn := (a - tip).cross(b - tip).normalized()
		for p in [tip, a, b]:
			st.set_normal(fn)
			st.add_vertex(p)


static func _star_flare_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in [Vector3.UP, Vector3.DOWN, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		_add_star_spike(st, axis, 3.2, 0.68)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_add_star_spike(st, Vector3(sx, sy, sz), 2.15, 0.38)
	return st.commit()


func _glow(color: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color, alpha)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = FlashGuard.emit(energy)
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _flare(color: Color, at: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = "StarBurstFlare"
	mesh.mesh = _star_flare_mesh()
	var material := _glow(color, FlashGuard.spike(1.0, 6.0), 0.99)
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	mesh.global_position = at
	_flares.append({"node": mesh, "material": material, "left": FLARE_SECONDS})


func _step_flares(delta: float) -> void:
	for flare in _flares.duplicate():
		flare["left"] -= delta
		var node: MeshInstance3D = flare["node"]
		if flare["left"] <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_flares.erase(flare)
			continue
		var p: float = float(flare["left"]) / FLARE_SECONDS
		node.position.y += 18.0 * delta
		if not FlashGuard.on:
			node.rotation.y += 1.6 * delta
		node.scale = Vector3.ONE * (1.0 + (1.0 - p) * 2.0)
		flare["material"].albedo_color.a = p
