extends PanelContainer

const Panels := preload("res://src/build/panels.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const BuildPager := preload("res://src/ui/build_pager.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Parts := preload("res://src/build/parts.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Gear := preload("res://src/core/field_tools.gd")
const Synergies := preload("res://src/build/synergies.gd")


const VIEW := Vector2i(300, 240)
const TURN := 0.6
const OPEN_ANGLE := deg_to_rad(175.0)
const MARGIN := float(UiTokens.GAP_XL)
const VIEW_MIN := 0.6

var reduced_motion := false
var shell
var lines: Array[String] = []
var _pivot: Node3D
var _pins := Control.new()
var _list: VBoxContainer
var _scroll: ScrollContainer
var _pager: BuildPager
var _ball: MeshInstance3D
var _frame: SubViewportContainer
var _worn := {}
var _screen := Vector2.ZERO
var _column_left := 0.0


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
	# The engine makes pipelines ahead of their first draw for the project's smoothing only. With any other, a player's
	# first pause waits over a second while they are made.
	view.msaa_3d = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")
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
	_pins.name = "FittedPanels"
	_pins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_pins)
	_pins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pins.resized.connect(_position_pins)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_pager = BuildPager.new(_scroll)
	box.add_child(_pager)
	box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UiTokens.GAP_XS)
	# The counts stand at the right edge, where the scroll bar comes: this keeps the two apart.
	var clear := MarginContainer.new()
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear.add_theme_constant_override("margin_right", UiTokens.GAP_S)
	clear.add_child(_list)
	_scroll.add_child(clear)
	_list.minimum_size_changed.connect(_fit_rows)


func refresh(run, overflow := 0, class_id := "", effective := {}) -> void:
	var held: Array = Array(run.panels) if run != null else []
	shell.show_panels(held, run.run_seed if run != null else 0)
	for child in _pins.get_children():
		child.free()
	for child in _list.get_children():
		_list.remove_child(child)
		child.free()
	lines.clear()
	_scroll.scroll_vertical = 0
	for id in Gear.active(run):
		var tool: Dictionary = Gear.ROWS[id]
		_entry(id, tool.action, "%s. %s" % [tool.name, tool.action])
	var counts := Panels.counts(held)
	var folded: Dictionary = effective if not effective.is_empty() else counts
	for id in Panels.ROWS:
		if int(folded.get(id, 0)) > 0:
			var number := int(folded[id])
			var row: Dictionary = Panels.ROWS[id]
			_entry(id, row.words, Panels.stat_line(id, number), Panels.amount_text(id, number), number)
		if counts.has(id):
			_pin(id, int(counts[id]))
	_position_pins()
	if overflow > 0:
		var to := Panels.overflow_of(class_id)
		var line := "Past the fire-rate cap, %d louvre%s became %s" % [overflow, "" if overflow == 1 else "s", String(Panels.ROWS[to]["words"]).to_lower()]
		_entry(to, line, line)
	if run != null:
		var run_parts: Array = Array(run.parts) if run.get("parts") != null else []
		if not run_parts.is_empty():
			var counts_m := Parts.maker_counts(run_parts)
			for bonus_id in MakerSets.live_bonuses(counts_m):
				var mid := MakerSets.maker_of_bonus(String(bonus_id))
				var info: Dictionary = MakerSets.SETS.get(mid, {})
				var mline := "Maker %s (%d pieces)" % [String(info.get("name", mid)), int(counts_m.get(mid, 0))]
				_entry("maker:" + mid, info.name, mline, "", int(counts_m.get(mid, 0)))
			for tid in Synergies.active(counts_m, run_parts):
				var sname := String(Synergies.row(String(tid)).get("name", tid))
				var sline := "Trick %s" % sname
				_entry(tid, sname, sline)
			var cross_ids := Synergies.cross_system_active(run_parts, func(pid: String) -> Dictionary:
				var d = Parts.def(pid)
				return {"tags": d.tags, "bits": d.bits} if d != null else {}
			)
			for cid in cross_ids:
				var crow := Synergies.cross_system_row_read(String(cid))
				var cline := "Cross %s" % String(crow.get("name", cid))
				_entry(cid, crow.name, cline)
			for evo in Synergies.all_evolutions_w52():
				if String(evo) in run_parts and Synergies.evolved_live(String(evo), run_parts):
					var eline := "Evolved %s" % Parts.display_name(String(evo))
					_entry(evo, eline, eline)
			var gmuts := Parts.active_grapple_mutations(run_parts)
			for slot in gmuts:
				var gm: Dictionary = gmuts[slot]
				var gline := "Tether %s" % String(gm.get("name", ""))
				_entry("grapple_mut:" + String(gm.id), gm.name, gline)
			for bond in Parts.active_pair_bonds(run_parts):
				var bline := "Paired %s" % String(bond.get("name", ""))
				_entry(bond.pair[0], bline, bline)
		if run.has_method("curse_summary"):
			var cs: Dictionary = run.curse_summary()
			if bool(cs.get("cursed", false)) or int(cs.get("total_stacks", 0)) > 0:
				var pct := roundi(float(cs.get("damage_bonus", 0.0)) * 100.0)
				var curse_line := "Curses %d (+%d%% hit bonus). A dark ball rolls your line behind you. Hit its back to break one." % [int(cs.get("total_stacks", 0)), pct]
				var count := int(cs.get("total_stacks", 0))
				_entry("curse_counter", "1 curse" if count == 1 else "%d curses" % count, curse_line, "+%d%% hit" % pct)

	if lines.is_empty():
		_entry("", "No panels yet. Machines drop them.", "No panels yet. Machines drop them.")


func _pin(id: String, copies: int) -> void:
	var pin := HBoxContainer.new()
	pin.add_theme_constant_override("separation", UiTokens.GAP_XS)
	pin.accessibility_name = "%s ×%d" % [String(Panels.ROWS[id].noun).capitalize(), copies]
	pin.tooltip_text = "%s   %s" % [pin.accessibility_name, Panels.stat_line(id, copies)]
	var icon := EquipmentMarks.chip(id, 22.0)
	var count := _line("×%d" % copies)
	count.autowrap_mode = TextServer.AUTOWRAP_OFF
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin.add_child(icon)
	pin.add_child(count)
	_pins.add_child(pin)


# Keep the actual panels in two rails outside the pilot's turning silhouette.
# The list below shows the effective totals, including converted overflow.
func _position_pins() -> void:
	var total := _pins.get_child_count()
	if total == 0 or _pins.size.y < 1.0:
		return
	var rows := ceili(total * 0.5)
	var pitch := minf(40.0, (_pins.size.y - 2.0 * UiTokens.GAP_XS) / rows)
	for i in total:
		var pin: HBoxContainer = _pins.get_child(i)
		var icon: TextureRect = pin.get_child(0)
		icon.custom_minimum_size = Vector2.ONE * clampf(floorf(pitch) - 1.0, 20.0, 32.0)
		pin.size = pin.get_combined_minimum_size()
		var x: float = UiTokens.GAP_XS if i % 2 == 0 else _pins.size.x - UiTokens.GAP_XS - pin.size.x
		var y := (_pins.size.y - pin.size.y) * 0.5 + (floorf(i * 0.5) - (rows - 1) * 0.5) * pitch
		pin.position = Vector2(x, y).round()


func _entry(id: String, title: String, description: String, amount := "", copies := 0) -> void:
	lines.append(description)
	var row := HBoxContainer.new()
	row.accessibility_name = description
	row.add_theme_constant_override("separation", UiTokens.GAP_XS)
	row.add_child(EquipmentMarks.chip(id, 26.0))
	var label := _line(title)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if not amount.is_empty():
		var value := _line(amount)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.add_theme_font_size_override("font_size", UiTokens.BODY)
		value.add_theme_color_override("font_color", Color("91f7dd"))
		row.add_child(value)
	if copies > 0:
		var number := _line("×%d" % copies)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.autowrap_mode = TextServer.AUTOWRAP_OFF
		number.custom_minimum_size.x = 31.0
		number.add_theme_color_override("font_color", Palette.SODIUM)
		row.add_child(number)
	_list.add_child(row)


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


func page(event: InputEvent) -> bool:
	return visible and _pager.handle(event)


func layout(screen: Vector2, column_left: float) -> void:
	_screen = screen
	_column_left = column_left
	_pager.use_pad(Glyphs.is_pad())
	_fit_rows()


func _fit_rows() -> void:
	# Wrapped captions only have a reliable height once their column has a width.
	if _screen == Vector2.ZERO:
		return
	var trim := get_theme_stylebox("panel").get_minimum_size()
	var chrome := trim.y + UiTokens.GAP_XS
	var room := _screen.y - MARGIN * 2.0 - chrome
	var list_h := _list.get_combined_minimum_size().y
	_pager.visible = room - list_h < VIEW.y * VIEW_MIN
	if _pager.visible:
		var pages := UiTokens.TARGET + UiTokens.GAP_XS
		chrome += pages
		room -= pages
	var view_h := clampf(room - list_h, VIEW.y * VIEW_MIN, VIEW.y)
	# On narrow screens the two plate borders take up more than the usual gutters.
	var width := clampf(_column_left - 2.0 * UiTokens.GAP_M, custom_minimum_size.x, VIEW.x + trim.x)
	_frame.custom_minimum_size = Vector2(width - trim.x, view_h)
	_scroll.custom_minimum_size.y = clampf(room - view_h, 0.0, list_h)
	var want := Vector2(width, view_h + chrome + _scroll.custom_minimum_size.y)
	size = want
	var x := maxf(0.0, floorf((_column_left - size.x) * 0.5))
	var centered_y := (_screen.y - want.y) * 0.5
	var max_y := maxf(0.0, _screen.y - want.y)
	var min_y := minf(MARGIN, max_y * 0.5)
	position = Vector2(x, clampf(maxf(MARGIN, centered_y), min_y, max_y) if max_y < MARGIN * 2.0 else maxf(MARGIN, centered_y))


func _line(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", UiTokens.CAPTION)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", UiTokens.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _process(delta: float) -> void:
	if is_visible_in_tree() and not reduced_motion and not HighdraftFx.preferred:
		_pivot.rotate_y(TURN * delta)
