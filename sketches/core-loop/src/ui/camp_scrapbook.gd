extends Control


const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const ComicPage := preload("res://src/ui/comic_page.gd")
const CampLines := preload("res://src/core/camp_lines.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const CreditsHint := preload("res://src/ui/credits_hint.gd")
const PageShell := preload("res://src/ui/page_shell.gd")

const STATION_ID := "scrapbook"
const STATION_KEY := "key_b"
const STATION_LABEL := "Scrapbook"
const STATION_RADIUS := 4.0
const FIRE_PIT := "camp_fire_pit"
const LECTERN_PATH := "res://assets/models/camp/camp_scrapbook_lectern.glb"
const LECTERN_OFFSET := Vector3(6.8, 0.0, 13.0)
const LECTERN_SCALE := 1.42
const LECTERN_COL_RADIUS := 0.72
const LECTERN_COL_HEIGHT := 2.0
const LECTERN_AO_RADIUS := 0.92
const LECTERN_GLOW_COLOR := Color("ffd48a")
const EMPTY_LINE := "Nothing pasted in yet. The paste pot is full and has been waiting."
const LINE_SECONDS := 5.0
const LINE_GROUP := "camp_line"
const LINE_FADE := 1.2
const PAGE_H := 560.0
const HINT_PARTS := [{"cap": "key_q", "say": "Q"}, {"cap": "key_e", "say": "E"}, {"say": "turn"}, {"cap": "key_esc", "say": "Esc"}, {"say": "back"}]

var pages: Array = []
var index := 0
var store

var _view: Control
var _count: Label
var _empty: Label
var _hint: Control
var _holder: Control


func _init() -> void:
	name = "CampScrapbook"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2(0.0, PAGE_H)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder = Control.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.offset_top = 70.0
	_holder.offset_bottom = -64.0
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	_count = UiDraw.label(UiTokens.LABEL, Palette.AMBER)
	_count.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_count.offset_top = 22.0
	add_child(_count)
	_hint = CreditsHint.new()
	_hint.name = "Keys"
	_hint.setup(HINT_PARTS)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -52.0
	add_child(_hint)
	_empty = UiDraw.label(UiTokens.LABEL, Palette.SAND, EMPTY_LINE)
	_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_empty)


func show_pages(list: Array) -> void:
	pages = list
	index = 0
	_rebuild()


func turn(step: int) -> bool:
	var next := clampi(index + step, 0, maxi(0, pages.size() - 1))
	if next == index:
		return false
	index = next
	_rebuild()
	return true


func _page_view(page: Dictionary) -> Control:
	var view := ComicPage.new()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.show_page(page)
	return view


func _draw() -> void:
	var count := mini(pages.size(), 15)
	var first := clampi(index - count / 2, 0, pages.size() - count)
	for i in count:
		var pos := Vector2(size.x * 0.5 + (i - (count - 1) * 0.5) * 17.0, 59.0)
		if i + first == index:
			draw_rect(Rect2(pos - Vector2(5, 5), Vector2(10, 10)), Palette.AMBER)
		else:
			draw_arc(pos, 3.5, 0, TAU, 16, Palette.SAND, 1.5, true)


func _rebuild() -> void:
	queue_redraw()
	if is_instance_valid(_view):
		_holder.remove_child(_view)
		_view.queue_free()
	_view = null
	_empty.visible = pages.is_empty()
	_hint.visible = not pages.is_empty()
	if pages.is_empty():
		_count.text = ""
		return
	if store != null:
		store.load_shots(pages[index])
	_view = _page_view(pages[index])
	_holder.add_child(_view)
	_count.text = "%d / %d" % [index + 1, pages.size()]


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var step := 0
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code in [KEY_RIGHT, KEY_PAGEDOWN, KEY_E]:
			step = 1
		elif code in [KEY_LEFT, KEY_PAGEUP, KEY_Q]:
			step = -1
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER]:
			step = 1
		elif event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER]:
			step = -1
	if step != 0:
		turn(step)
		get_viewport().set_input_as_handled()


static func dress_lectern_materials(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in mi.mesh.get_surface_count():
			var active := mi.get_active_material(s)
			if not (active is StandardMaterial3D):
				continue
			var std := active as StandardMaterial3D
			var has_vc := (mi.mesh is ArrayMesh) and ((mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0
			if not has_vc or std.vertex_color_use_as_albedo:
				continue
			var copy := std.duplicate() as StandardMaterial3D
			copy.vertex_color_use_as_albedo = true
			if String(copy.resource_name).contains("trim"):
				copy.emission_enabled = true
				copy.emission = LECTERN_GLOW_COLOR
				copy.emission_energy_multiplier = 0.38
			Palette.override_surface(mi, s, copy)


static func mount_lectern(hub) -> Node3D:
	var pit: Node3D = hub.piece(FIRE_PIT)
	if pit == null or not ResourceLoader.exists(LECTERN_PATH):
		return null
	var packed := load(LECTERN_PATH) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		return null
	model.name = "ScrapbookLectern"
	dress_lectern_materials(model)
	var holder := Node3D.new()
	holder.name = "ScrapbookStand"
	pit.add_child(holder)
	holder.position = LECTERN_OFFSET
	holder.scale = Vector3.ONE * LECTERN_SCALE
	var origin: Vector3 = hub.root.global_position if hub.get("root") != null else Vector3.ZERO
	var to_cam := holder.global_position - origin
	to_cam.y = 0.0
	if to_cam.length_squared() > 0.01:
		var yaw := atan2(-to_cam.x, to_cam.z) + 0.45
		holder.global_rotation = Vector3(0.0, yaw, 0.0)
	holder.add_child(model)
	var col_body := StaticBody3D.new()
	col_body.name = "LecternCollider"
	col_body.collision_layer = 0
	col_body.collision_mask = 0
	col_body.set_collision_layer_value(1, true)
	var col_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = LECTERN_COL_RADIUS
	cyl.height = LECTERN_COL_HEIGHT
	col_shape.shape = cyl
	col_shape.position.y = LECTERN_COL_HEIGHT * 0.5
	col_body.add_child(col_shape)
	holder.add_child(col_body)
	var ao := MeshInstance3D.new()
	ao.name = "LecternAO"
	var disc := SurfaceTool.new()
	disc.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		disc.set_color(Color.WHITE)
		disc.add_vertex(Vector3.ZERO)
		disc.set_color(Color(Color.WHITE, 0.0))
		for k in [i, i + 1]:
			var edge := Vector2.from_angle(TAU * k / 24.0) * LECTERN_AO_RADIUS
			disc.add_vertex(Vector3(edge.x, 0.0, edge.y))
	ao.mesh = disc.commit()
	var ao_mat := StandardMaterial3D.new()
	ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ao_mat.vertex_color_use_as_albedo = true
	ao_mat.albedo_color = Color(0.08, 0.06, 0.05, 0.44)
	ao.material_override = ao_mat
	ao.position.y = 0.018
	ao.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(ao)
	if hub.has_method("plaza_top") and hub.get("root") != null:
		var top: float = hub.plaza_top(Vector2(holder.global_position.x - origin.x, holder.global_position.z - origin.z))
		if top > -INF:
			holder.global_position.y = origin.y + top
	return holder


static func attach(hub) -> void:
	var game = hub.game
	var dir: String = game.storage_dir if game != null and game.get("storage_dir") != null else "user://"
	var store := ScrapbookStore.new(dir)
	var book: Control = (load("res://src/ui/camp_scrapbook.gd") as GDScript).new()
	book.name = "CampScrapbook"
	book.store = store
	book.visible = false
	var pit: Node3D = hub.piece(FIRE_PIT)
	var lectern: Node3D = mount_lectern(hub)
	var at: Vector3 = (lectern.global_position if lectern != null else (pit.global_position if pit != null else Vector3.ZERO)) + Vector3(0.0, 1.0, 0.0)
	var open := func():
		book.show_pages(store.summaries())
		game.screens.open_walk_page(book)
	hub.add_station(STATION_ID, at, STATION_LABEL, STATION_KEY, STATION_RADIUS, open)
	hub.tree_exiting.connect(func():
		if is_instance_valid(book) and book.get_parent() == null:
			book.free())
	var layer := CanvasLayer.new()
	layer.name = "CampLineLayer"
	layer.layer = 40
	hub.add_child(layer)
	hub.walk_entered.connect(func():
		var stats: Dictionary = {}
		var profile = game.ctx.profile if game.get("ctx") != null else null
		if profile != null and profile.has_method("stat"):
			for key in ["stages_cleared", "deaths", "kills"]:
				stats[key] = profile.stat(key)
		var story: Dictionary = game.progress.take_camp_story() if game.get("progress") != null else {}
		show_line(layer, CampLines.line_for(store.summaries(), stats, story)))
	hub.walk_left.connect(func():
		for card in layer.get_children():
			card.queue_free())


static func show_line(layer: Node, text: String) -> Control:
	var card := PanelContainer.new()
	card.name = "CampLine"
	card.add_to_group(LINE_GROUP)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.focus_mode = Control.FOCUS_NONE
	PageShell.dress_hand_panel(card, UiTokens.Hand.KEEPER, UiTokens.GAP_M, UiTokens.GAP_S)
	var label := UiDraw.label(UiTokens.BODY, Palette.LEDGER_CREAM, text, HORIZONTAL_ALIGNMENT_LEFT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 420.0
	card.add_child(label)
	card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	card.offset_left = 24.0
	card.offset_bottom = -90.0
	card.offset_top = -90.0
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(card)
	var tween := card.create_tween()
	tween.tween_interval(LINE_SECONDS)
	tween.tween_property(card, "modulate:a", 0.0, LINE_FADE)
	tween.tween_callback(card.queue_free)
	return card
