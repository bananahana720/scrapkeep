extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Icons := preload("res://src/ui/icons.gd")
const Parts := preload("res://src/build/parts.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")


const RUN := 0.9
const SNAP_S := 0.105
const COOLDOWN := 4.0
# A card teaches its trick once; after that the effect speaks for itself.
const NAME_USES := 1
const SLOT := "why:card"
const CALM_SECONDS := 3.0
const SIZE := Vector2(176.0, 62.0)
const RETICLE_CLEAR := 70.0
const BESIDE := 34.0
const GAP := 8.0
const NAME_FONT := UiTokens.CAPTION
const USE_PREFIX := "why:"


var game
var profile
# Where the ball is on screen; a card sits beside it, never on it.
var ball_box := Callable()

var _pieces: Array = []
var _since := {}
var _calm_left := 0.0


static func callout_icons(id: String, held: Array) -> Array:
	return _partners(id, held).map(Parts.icon_of)


static func _partners(id: String, held: Array) -> Array:
	var row := Synergies.row(id)
	if not row.has("callout"):
		return []
	var first := ""
	for part in held:
		if part == first or Parts.maker_of(part) != row.maker:
			continue
		if first == "":
			first = part
		else:
			return [first, part]
	return []


static func place(anchor: Vector2, part: Vector2, screen: Vector2, blocked: Array[Rect2] = [], clear := RETICLE_CLEAR) -> Vector2:
	var middle := screen.x * 0.5
	var edge := screen.x * (0.5 - ScreenRegions.SIDE_MARGIN) - part.x
	var top := ScreenRegions.rect("toasts", screen).end.y
	var bottom := ScreenRegions.rect("prompts", screen).position.y - part.y
	var reach := absf(anchor.x - middle) + BESIDE
	if reach > edge:
		reach -= part.x + 2.0 * BESIDE
	var y := clampf(anchor.y - part.y * 0.5, top, bottom)
	var inner := clear + GAP
	for row in [y, bottom, top]:
		for offset: float in [clampf(reach, inner, edge), inner, edge]:
			var x := middle - offset - part.x if anchor.x < middle else middle + offset
			var spot := Vector2(x, row).round()
			var box := Rect2(spot, part).grow(GAP)
			if not blocked.any(func(other: Rect2): return box.intersects(other)):
				return spot
	return Vector2(middle + inner, y).round()


func setup(game_ref, profile_ref) -> void:
	game = game_ref
	profile = profile_ref
	name = "WhyCallout"
	for row in EventKinds.CAUSE_ROWS.values():
		Icons.shape(row.shape)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	game.events.cause_fired.connect(_on_fired)
	if game.build != null:
		game.build.field_rig.reacted.connect(_on_reaction)
	game.events.player_hit.connect(func(_amount: float, _source: String): _calm_left = CALM_SECONDS)
	game.events.stage_entered.connect(func(_stage: int, _retry: bool): clear())


func callouts() -> Array:
	return _pieces.duplicate()


func clear() -> void:
	for piece in _pieces:
		if is_instance_valid(piece):
			piece.queue_free()
	_pieces.clear()
	_since.clear()
	_free_slot()


func _busy():
	var ctx = game.get("ctx") if game != null else null
	return ctx.get("screen_busy") if ctx != null else null


# One card at a time, under everything else: a trick that cannot be shown now is taught next time.
func _may_teach(key: String) -> bool:
	if not _pieces.is_empty() or profile != null and profile.uses(key) >= NAME_USES:
		return false
	if _busy() != null and not _busy().claim_note(SLOT):
		return false
	if profile != null:
		profile.add_use(key)
	return true


func _free_slot() -> void:
	if _busy() != null:
		_busy().done(SLOT)


static func threat_live(tree: SceneTree) -> bool:
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(Threat.GROUP):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			return true
	return false


# Whether a warning lies within `metres` of `at`. One that cannot say how far off it is counts.
static func threat_near(tree: SceneTree, at: Vector3, metres: float) -> bool:
	if tree == null:
		return false
	return tree.get_nodes_in_group(Threat.GROUP).any(func(node) -> bool:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			return false
		if node.has_method("gap_to"):
			return node.gap_to(at) <= metres
		return not node.has_method("threat_at") or at.distance_to(node.threat_at()) <= metres)


static func calm_left_after(left: float, delta: float, tree: SceneTree) -> float:
	if threat_live(tree):
		return CALM_SECONDS
	return maxf(0.0, left - delta)


static func is_calm(left: float, tree: SceneTree) -> bool:
	return left <= 0.0 and not threat_live(tree) and not (tree != null and tree.paused)


static func warden_fight_live(flow) -> bool:
	if flow == null or not flow.sealed or not is_instance_valid(flow.warden) or not flow.engaged():
		return false
	return not (flow.warden.has_method("is_dead") and flow.warden.is_dead())


static func find_may_speak(left: float, tree: SceneTree, flow) -> bool:
	return is_calm(left, tree) and not warden_fight_live(flow)


func fight() -> bool:
	return not is_calm(_calm_left, get_tree() if is_inside_tree() else null)


func _on_reaction(words: String, at: Vector3) -> void:
	var label := words.replace("Conductive Arc Chain", "Arc chain").replace("Thermal Shatter Steam", "Steam shatter")
	if float(_since.get("rig", COOLDOWN)) < COOLDOWN or not _may_teach(USE_PREFIX + label):
		return
	_since["rig"] = 0.0
	var piece := Piece.new()
	piece.id = "rig"
	piece.shape = "bolt"
	piece.color = UiTokens.hand_edge(UiTokens.Hand.KEEPER)
	piece.part_icons = ["cat_transform", "cat_damage"]
	piece.label = label
	piece.size = SIZE
	add_child(piece)
	_place(piece, null, at)
	_pieces.append(piece)


func _on_fired(id: String, target: Node3D, at: Vector3) -> void:
	if float(_since.get(id, COOLDOWN)) < COOLDOWN:
		return
	var row := EventKinds.cause_row(id)
	if row.is_empty():
		return
	var pair := _partners(id, game.run.parts)
	if pair.is_empty() or not _may_teach(USE_PREFIX + id):
		return
	_since[id] = 0.0
	var piece := Piece.new()
	piece.id = id
	piece.shape = row.shape
	piece.color = EventKinds.cause_color(id)
	piece.part_icons = pair.map(Parts.icon_of)
	piece.marks = pair.map(EquipmentMarks.for_id)
	piece.result = EquipmentMarks.for_id(id)
	piece.label = Synergies.row(id).name
	piece.size = SIZE
	piece.custom_minimum_size = SIZE
	add_child(piece)
	_place(piece, target, at)
	_pieces.append(piece)


var _why_accum := 0.0


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	var horde_on := root != null and bool(root.get_meta("horde_active", false))
	if horde_on and _pieces.is_empty() and delta > 0.0:
		_why_accum += delta
		if _why_accum < 0.048:
			return
		delta = _why_accum
		_why_accum = 0.0
	else:
		_why_accum = 0.0
	step(delta)


func step(delta: float) -> void:
	_calm_left = calm_left_after(_calm_left, delta, get_tree() if is_inside_tree() else null)
	for id in _since:
		_since[id] += delta
	if not _pieces.is_empty() and _busy() != null and (_pieces.any(func(piece: Piece) -> bool: return _busy().gives_way(SLOT, piece.get_global_rect())) \
			or not _busy().holds(SLOT)):
		# A bigger card has the screen.
		for piece in _pieces:
			piece.queue_free()
		_pieces.clear()
	for i in range(_pieces.size() - 1, -1, -1):
		var piece: Piece = _pieces[i]
		piece.age += delta
		if piece.age >= RUN:
			_pieces.remove_at(i)
			piece.queue_free()
			_free_slot()
		else:
			piece.modulate.a = minf(1.0, (RUN - piece.age) / (RUN * 0.2))
			if piece.age - delta < SNAP_S and not UiTokens.reduced_motion:
				piece.queue_redraw()


func _place(piece: Piece, target: Node3D, at: Vector3) -> void:
	var screen := get_viewport_rect().size if is_inside_tree() else Vector2(1600.0, 900.0)
	var world := target.global_position + Vector3.UP if is_instance_valid(target) else at
	var anchor := screen * 0.5
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null and game.camera != null:
		cam = game.camera.cam
	if cam != null and cam.is_inside_tree() and not cam.is_position_behind(world):
		anchor = cam.unproject_position(world)
	var blocked: Array[Rect2] = []
	var flourish = game.presentation.flourish if game.presentation != null else null
	if flourish != null and flourish.playing:
		blocked = flourish.keep_clear_rects()
	for other in _pieces:
		blocked.append(other.get_rect())
	var clear := RETICLE_CLEAR
	var ball: Rect2 = ball_box.call() if ball_box.is_valid() else Rect2()
	# A ball filling the screen leaves no side to step to.
	if ball.has_area() and ball.size.x < screen.x * 0.3:
		blocked.append(ball)
		clear = maxf(clear, maxf(screen.x * 0.5 - ball.position.x, ball.end.x - screen.x * 0.5))
	piece.position = place(anchor, piece.size, screen, blocked, clear)


class Piece extends Control:
	var id := ""
	var shape := ""
	var color := Color.WHITE
	var part_icons: Array = []
	var marks: Array = []
	var result: Texture2D
	var label := ""
	var age := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		name = "Callout"

	func drawn_words() -> PackedStringArray:
		return PackedStringArray([label]) if label != "" else PackedStringArray()

	func word_colors() -> Array[Color]:
		var out: Array[Color] = []
		if label != "":
			out.append(UiTokens.STEEL_HAND.ink)
		return out

	func _draw() -> void:
		# The mark wears the colour of what just happened in the world, everything else is cream.
		var ink := UiTokens.lift_contrast(color, UiTokens.STEEL_FILL)
		var text: Color = UiTokens.STEEL_HAND.ink
		UiDraw.steel_plate(self, Rect2(Vector2.ZERO, SIZE).grow(-1.5))
		var pop := 0.0 if UiTokens.reduced_motion else sin(minf(age / SNAP_S, 1.0) * PI)
		if result != null and marks.size() == 2 and not marks.has(null):
			EquipmentMarks.draw_pair(self, Vector2(13, 22), marks, result, ink, pop)
		else:
			for i in part_icons.size():
				var icon: String = part_icons[i]
				var box := Rect2(17.0 + i * 44.0, 8.0, 24.0, 24.0)
				draw_texture_rect(Icons.texture(icon), box, false, Icons.tint(icon, text))
			draw_texture_rect(Icons.shape(shape), Rect2(121, 5, 30, 30), false, ink)
		var font := UiFonts.bold()
		var baseline := Vector2(10, 55)
		draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x - 20.0, NAME_FONT, 2, UiDraw.OUTLINE)
		draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x - 20.0, NAME_FONT, text)
