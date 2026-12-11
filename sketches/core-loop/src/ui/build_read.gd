extends PanelContainer

const Panels := preload("res://src/build/panels.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Synergies := preload("res://src/build/synergies.gd")


const VIEW := Vector2i(300, 240)
const TURN := 0.6
const OPEN_ANGLE := deg_to_rad(175.0)
const LABEL_LIFT := 1.75
const TAG_HEIGHT := 0.16
const MARGIN := float(UiTokens.GAP_XL)
const VIEW_MIN := 0.6

var reduced_motion := false
var shell
var lines: Array[String] = []
var _pivot: Node3D
var _labels: Node3D
var _list: VBoxContainer
var _ball: MeshInstance3D
var _frame: SubViewportContainer
var _worn := {}


func _init() -> void:
	name = "BuildRead"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	PageShell.dress_hand_panel(self, UiTokens.Hand.KEEPER, UiTokens.GAP_L, UiTokens.GAP_M)
	custom_minimum_size = Vector2(VIEW.x + UiTokens.GAP_XL, 0)
	set_process(false)
	ready.connect(func(): set_process(is_visible_in_tree()))
	visibility_changed.connect(func(): set_process(is_visible_in_tree() if is_inside_tree() else visible))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTokens.GAP_XS)
	add_child(box)
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = Vector2(VIEW)
	frame.stretch = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)
	_frame = frame
	var view := SubViewport.new()
	view.size = VIEW
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	frame.add_child(view)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.6, 4.6)
	cam.look_at_from_position(cam.position, Vector3.ZERO)
	cam.fov = 41.5
	view.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0.0)
	view.add_child(sun)
	_pivot = Node3D.new()
	view.add_child(_pivot)
	shell = PanelShell.new()
	_pivot.add_child(shell)
	_labels = Node3D.new()
	_pivot.add_child(_labels)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 0)
	box.add_child(_list)


func refresh(run, overflow := 0, class_id := "", effective := {}) -> void:
	var held: Array = Array(run.panels) if run != null else []
	shell.show_panels(held, run.run_seed if run != null else 0)
	for child in _labels.get_children():
		child.queue_free()
	for child in _list.get_children():
		_list.remove_child(child)
		child.free()
	lines.clear()
	var counts := Panels.counts(held)
	var folded: Dictionary = effective if not effective.is_empty() else counts
	for id in Panels.ROWS:
		if int(folded.get(id, 0)) > 0:
			var line := Panels.stat_line(id, int(folded[id]))
			lines.append(line)
			_list.add_child(_line(line))
		if not counts.has(id):
			continue
		var at: Vector3 = shell.centroid(id)
		if at != Vector3.ZERO:
			var tag := Label3D.new()
			tag.text = "%s x%d" % [String(Panels.ROWS[id]["noun"]).to_upper(), int(counts[id])]
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font_size = UiTokens.HEADING
			tag.pixel_size = TAG_HEIGHT / UiTokens.HEADING
			tag.outline_size = UiTokens.GAP_S
			tag.modulate = UiTokens.TEXT
			tag.position = at * LABEL_LIFT
			_labels.add_child(tag)
	if overflow > 0:
		var to := Panels.overflow_of(class_id)
		var line := "Past the fire-rate cap, %d louvre%s became %s" % [overflow, "" if overflow == 1 else "s", String(Panels.ROWS[to]["words"]).to_lower()]
		lines.append(line)
		_list.add_child(_line(line))
	if held.is_empty():
		var line := "No panels yet. Machines drop them."
		lines.append(line)
		_list.add_child(_line(line))
	if run != null:
		var run_parts: Array = Array(run.parts) if run.get("parts") != null else []
		if not run_parts.is_empty():
			var counts_m := Parts.maker_counts(run_parts)
			for bonus_id in MakerSets.live_bonuses(counts_m):
				var mid := MakerSets.maker_of_bonus(String(bonus_id))
				var info: Dictionary = MakerSets.SETS.get(mid, {})
				var mline := "Maker %s (%d pieces)" % [String(info.get("name", mid)), int(counts_m.get(mid, 0))]
				lines.append(mline)
				_list.add_child(_line(mline))
			for tid in Synergies.active(counts_m) + Synergies.active_w52(counts_m):
				var sname := String(Synergies.row_any(String(tid)).get("name", tid))
				var sline := "Trick %s" % sname
				lines.append(sline)
				_list.add_child(_line(sline))
			var cross_ids := Synergies.cross_system_active(run_parts, func(pid: String) -> Dictionary:
				var d = Parts.def(pid)
				return {"tags": d.tags, "bits": d.bits} if d != null else {}
			)
			for cid in cross_ids:
				var crow := Synergies.cross_system_row_read(String(cid))
				var cline := "Cross %s" % String(crow.get("name", cid))
				lines.append(cline)
				_list.add_child(_line(cline))
			for evo in Synergies.all_evolutions_w52():
				if String(evo) in run_parts and Synergies.evolved_live(String(evo), run_parts):
					var eline := "Evolved %s" % Parts.display_name(String(evo))
					lines.append(eline)
					_list.add_child(_line(eline))
			var gmuts := Parts.active_grapple_mutations(run_parts)
			for slot in gmuts:
				var gm: Dictionary = gmuts[slot]
				var gline := "Tether %s" % String(gm.get("name", ""))
				lines.append(gline)
				_list.add_child(_line(gline))
			for bond in Parts.active_pair_bonds(run_parts):
				var bline := "Paired %s" % String(bond.get("name", ""))
				lines.append(bline)
				_list.add_child(_line(bline))
		if run.has_method("curse_summary"):
			var cs: Dictionary = run.curse_summary()
			if bool(cs.get("cursed", false)) or int(cs.get("total_stacks", 0)) > 0:
				var pct := roundi(float(cs.get("damage_bonus", 0.0)) * 100.0)
				var curse_line := "Curses %d (+%d%% hit bonus)" % [int(cs.get("total_stacks", 0)), pct]
				lines.append(curse_line)
				_list.add_child(_line(curse_line))


func wear(painter, player) -> void:
	if painter != null and player != null:
		_worn = painter.fit_worn_into(_pivot, shell, player, _worn)
		_pivot.rotation.y = OPEN_ANGLE
	_stand_in(_worn.is_empty())


func _stand_in(wanted: bool) -> void:
	if not wanted:
		if _ball != null:
			_pivot.remove_child(_ball)
			_ball.queue_free()
			_ball = null
		return
	if _ball != null:
		return
	_ball = MeshInstance3D.new()
	_ball.name = "InspectionCore"
	_ball.mesh = _craft_inspection_core()
	_ball.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.SLATE, 0.4), 0.72, 0.28, 0.0, "build_core", true, 2.2)
	_pivot.add_child(_ball)
	_pivot.move_child(_ball, 0)


static func _craft_inspection_core() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.94, 0.94, 1.74, 16, 0.34, 0.55)
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 1.04, 1.04, 0.24, 16, 0.05, 0.75)
	for sy in [-0.82, 0.82]:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, sy, 0.0), 0.48, 0.42, 0.18, 12, 0.035, 0.9)
	for i in 4:
		var a := PI * 0.5 * float(i)
		var xf := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 0.94, 0.0, sin(a) * 0.94))
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.18, 0.34, 0.26), 0.035, 1.0, xf)
	st.generate_tangents()
	return st.commit()


func layout(screen: Vector2, column_left: float) -> void:
	_frame.custom_minimum_size = Vector2(VIEW)
	var room := screen.y - MARGIN * 2.0
	var over := get_combined_minimum_size().y - room
	if over > 0.0:
		_frame.custom_minimum_size.y = maxf(VIEW.y * VIEW_MIN, VIEW.y - over)
	var want := get_combined_minimum_size()
	size = want
	var x := clampf((column_left - want.x) * 0.5, MARGIN, maxf(MARGIN, column_left - MARGIN - want.x))
	var centered_y := (screen.y - want.y) * 0.5
	var max_y := maxf(0.0, screen.y - want.y)
	var min_y := minf(MARGIN, max_y * 0.5)
	position = Vector2(x, clampf(maxf(MARGIN, centered_y), min_y, max_y) if max_y < MARGIN * 2.0 else maxf(MARGIN, centered_y))


func _line(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTokens.BODY)
	label.add_theme_color_override("font_color", UiTokens.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = VIEW.x
	return label


func _process(delta: float) -> void:
	if is_visible_in_tree() and not reduced_motion and not HighdraftFx.preferred:
		_pivot.rotate_y(TURN * delta)
