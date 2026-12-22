extends SceneTree

# The player's own effects must not bury the ball. With a full build and no enemy near, what
# the player owns may hold only a small share of the ball's outline and of the middle of the
# screen for longer than half a second, and none of a live danger mark. A planted loud sheet
# shows the measure turns red. `--plant-own-fx` leaves that sheet up for the whole run.
# Headless keeps no particle or instanced-mesh positions, so those are not measured; lit,
# solid parts are things on the ball rather than sheets over it, so they are not counted.

const Game := preload("res://src/game.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const Parts := preload("res://src/build/parts.gd")
const ScreenInk := preload("res://tools/screen_ink.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const T := preload("res://tests/support/t.gd")

const HELD_S := 0.5
const SAMPLE_S := 0.05
const OUTLINE_LIMIT := 0.35
const MIDDLE_LIMIT := 0.06
const WARNING_LIMIT := 0.02
const RINGS := ["pinwheel", "linked_spiral", "cross_split", "chill_break"]
# Children of Presentation that draw the world and its enemies, not the player's gear.
const NOT_OWN := ["set_dressing", "park_props", "ambient_life", "work_machines", "site_markers",
	"conduit_cable", "w50_assets", "title_stage", "spillway_story", "status_marks", "armour_marks"]

var checks := T.new("own_fx_cover_test")
var plant := T.plant_active("--plant-own-fx")
var _game: Game
var _start := {}
var _enemy: Node3D
var _warning: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _wait(1.5)
	# A still ball keeps the same patch of screen under every sample.
	_game.player.active_body().freeze = true
	for node in _own_geometry():
		_start[node.get_instance_id()] = true

	for id in Parts.ids():
		_game.run.add_part(id, "test")
	for id in RINGS:
		_game.presentation.vfx.add_ring(id, Color("ffae38"))
	_enemy = Node3D.new()
	root.add_child(_enemy)
	if plant:
		_plant_loud()
	# A new combination shows its hoop once, to be read; what stays after that is the standing gear.
	await _wait(Vfx.RING_READ + Vfx.RING_SETTLE + 0.5)

	var standing := await _measure(3.0, Callable())
	_judge("standing gear", standing)
	var loud := await _measure(3.0, _burst)
	_judge("a burst of hits every second", loud)

	_raise_warning()
	await _wait(0.3)
	checks.check("the owner hears a danger mark beside the ball", OwnFx.hushed(), "hush %.2f" % OwnFx.hush())
	var warned := await _measure(3.0, _burst)
	_judge("hits beside a danger mark", warned)
	checks.check("nothing of the player's holds the danger mark", warned.warning <= WARNING_LIMIT,
		"%.1f%% of the mark held, limit %.0f%%" % [warned.warning * 100.0, WARNING_LIMIT * 100.0])

	if not plant:
		var sheet := _plant_loud()
		var planted := await _measure(1.0, Callable())
		checks.check("a planted loud sheet turns the measure red",
			planted.outline > OUTLINE_LIMIT and planted.middle > MIDDLE_LIMIT and planted.warning > WARNING_LIMIT,
			"outline %.0f%%, middle %.0f%%, mark %.0f%%" % [planted.outline * 100.0, planted.middle * 100.0, planted.warning * 100.0])
		sheet.free()

	_warning.free()
	_enemy.free()
	_game.queue_free()
	await process_frame
	await process_frame
	quit(checks.verdict())


func _judge(label: String, held: Dictionary) -> void:
	checks.check("%s leaves the ball's outline readable" % label, held.outline <= OUTLINE_LIMIT,
		"%.1f%% of the outline held, limit %.0f%%" % [held.outline * 100.0, OUTLINE_LIMIT * 100.0])
	checks.check("%s leaves the middle of the screen clear" % label, held.middle <= MIDDLE_LIMIT,
		"%.1f%% of the middle held, limit %.0f%%" % [held.middle * 100.0, MIDDLE_LIMIT * 100.0])
	if held.worst != "":
		print("  held most by %s" % held.worst)


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


# The largest share of the outline, the middle and the mark that stayed covered for HELD_S.
func _measure(seconds: float, each_second: Callable) -> Dictionary:
	var cam := root.get_camera_3d()
	var runs := {}
	var best := {"outline": 0.0, "middle": 0.0, "warning": 0.0, "worst": ""}
	var played := 0.0
	var span := 0.0
	var next_call := 0.0
	while played < seconds:
		if each_second.is_valid() and played >= next_call:
			each_second.call()
			next_call += 1.0
		await process_frame
		var delta := root.get_process_delta_time()
		played += delta
		span += delta
		if span < SAMPLE_S:
			continue
		var covered := {}
		var by := {}
		for node in _own_geometry():
			if _start.has(node.get_instance_id()) or not _is_sheet(node):
				continue
			var cells := {}
			if ScreenInk.paint(node, cam, cells):
				covered.merge(cells)
				var name := "%s/%s" % [node.get_parent().name, node.name]
				by[name] = by.get(name, 0) + cells.size()
		for cell in runs.keys():
			if not covered.has(cell):
				runs.erase(cell)
		for cell in covered:
			# A cell first seen in this sample has been covered for no time yet.
			runs[cell] = runs[cell] + span if runs.has(cell) else 0.0
		span = 0.0
		var held := {}
		for cell in runs:
			if runs[cell] > HELD_S:
				held[cell] = true
		var outline := _share(held, _outline(cam))
		var middle := _share(held, _rect_cells(Rect2(ScreenInk.COLS / 3.0, ScreenInk.ROWS / 3.0, ScreenInk.COLS / 3.0, ScreenInk.ROWS / 3.0)))
		if outline + middle > best.outline + best.middle and not by.is_empty():
			var names := by.keys()
			names.sort_custom(func(a, b): return by[a] > by[b])
			best.worst = ", ".join(names.slice(0, 3))
		best.outline = maxf(best.outline, outline)
		best.middle = maxf(best.middle, middle)
		if _warning != null:
			best.warning = maxf(best.warning, _share(held, _warning_cells(cam)))
	return best


func _share(held: Dictionary, area: Dictionary) -> float:
	var hit := 0
	for cell in area:
		if held.has(cell):
			hit += 1
	return float(hit) / float(maxi(1, area.size()))


func _outline(cam: Camera3D) -> Dictionary:
	var at: Vector3 = _game.player.shown_position()
	var out := ScreenInk.circle_cells(cam, at, Tuning.RADIUS * 1.15)
	for cell in ScreenInk.circle_cells(cam, at, Tuning.RADIUS * 0.75):
		out.erase(cell)
	return out


func _rect_cells(rect: Rect2) -> Dictionary:
	var out := {}
	var shown := rect.intersection(Rect2(0, 0, ScreenInk.COLS, ScreenInk.ROWS))
	for y in range(int(shown.position.y), int(ceilf(shown.end.y))):
		for x in range(int(shown.position.x), int(ceilf(shown.end.x))):
			out[y * ScreenInk.COLS + x] = true
	return out


func _warning_cells(cam: Camera3D) -> Dictionary:
	var cells := {}
	for child in _warning.get_children():
		ScreenInk.paint(child, cam, cells)
	return cells


func _own_geometry() -> Array:
	var presentation: Node = _game.presentation
	var roots: Array = [_game.player.juice_node(), _game.player.roll_node(), presentation.vfx.root, presentation.player_fx.root]
	for child in presentation.get_children():
		if not NOT_OWN.any(func(member: String) -> bool: return presentation.get(member) == child):
			roots.append(child)
	var out: Array = []
	for at in roots:
		for node in at.find_children("*", "GeometryInstance3D", true, false):
			if node.is_visible_in_tree() and not (node is MultiMeshInstance3D or node is GPUParticles3D or node is CPUParticles3D):
				out.append(node)
	return out


# A flat or glowing surface, as against lit metal.
func _is_sheet(node: GeometryInstance3D) -> bool:
	var material: Material = node.material_override
	if material == null and node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() > 0:
		material = node.get_active_material(0)
	if material is ShaderMaterial and material.shader != null:
		var code: String = material.shader.code
		return "unshaded" in code or "ALPHA" in code or "blend_add" in code
	if material is BaseMaterial3D:
		return material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	return node is Label3D


# Every kind of the player's flashes asking to be huge, and the events a late fight sends.
func _burst() -> void:
	var ball: Vector3 = _game.player.shown_position()
	_enemy.global_position = ball + Vector3(2.0, 0.0, -2.0)
	for kind in OwnFx.GLYPHS:
		_game.presentation.vfx.glyph(kind, ball, 6.0, 18.0, 1.5)
	var events = _game.ctx.events
	events.cause_fired.emit("pinwheel", _enemy, _enemy.global_position)
	events.enemy_struck.emit(_enemy, "arc", 1.0)
	events.slammed.emit(ball, 1.0, 1.0)


func _raise_warning() -> void:
	var cam := root.get_camera_3d()
	var right := Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized()
	_warning = Node3D.new()
	_warning.add_to_group(Threat.GROUP)
	var mark := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.6
	disc.bottom_radius = 1.6
	disc.height = 0.05
	mark.mesh = disc
	_warning.add_child(mark)
	root.add_child(_warning)
	_warning.global_position = _game.player.shown_position() + right * 3.5 + Vector3.DOWN * (Tuning.RADIUS - 0.05)


# The fault this check exists for: a wide glowing sheet held over the ball.
func _plant_loud() -> MeshInstance3D:
	var cam := root.get_camera_3d()
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 12.0
	sheet.mesh = quad
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(1.0, 0.8, 0.2, 0.5)
	sheet.material_override = glow
	_game.presentation.vfx.root.add_child(sheet)
	sheet.global_transform = Transform3D(cam.global_basis, _game.player.shown_position())
	return sheet
