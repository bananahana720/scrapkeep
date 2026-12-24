extends SceneTree
# smoke: fixed-fps=60
# A machine that opens for the ball looks as it did, but for the hole. Every kind and every Warden is drawn in its
# own paint and in its coat with the hole forced shut: hardly a dot of it may differ.
# Headless nothing is drawn; there it asks that the engine answers for every paint.
# Plant: -- --plant=guess (the engine's own text is not listened to, the coat is mixed by hand)
# or --plant=reach (masts and long arms are not measured).

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Game := preload("res://src/game.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const OpenedPaint := preload("res://src/combat/opened_paint.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Warden := preload("res://src/combat/warden.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const WARDENS := [[1, "reactor", ""], [2, "reactor", "meltdown"], [3, "swarm", ""], [4, "swarm", "brood"], [5, "mind", ""], [6, "mind", "choir"]]
const HIGH := Vector3(0.0, 400.0, 0.0)
const VISIBLE := 0.04
const MOST := 0.02
# How much of a machine the hole must take at least. Without it nothing would say that the coat is on.
const HOLE := 0.03

var _t := T.new("clear_view_look_test")
var _game
var _room: SubViewport
var _view: Camera3D
var _cover: Cover


class Ground:
	func height(_x: float, _z: float) -> float:
		return HIGH.y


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
	await physics_frame
	_room = SubViewport.new()
	_room.world_3d = root.world_3d
	_room.size = Vector2i(320, 180)
	_room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_room)
	_view = Camera3D.new()
	_room.add_child(_view)
	_view.make_current()
	if T.plant_active("--plant=guess"):
		# Asked once, so that it is there to be made deaf.
		OpenedPaint.wear(ShaderMaterial.new(), StandardMaterial3D.new(), true)
		await process_frame
		root.get_node("OpenedPaint").remove_from_group(OpenedPaint.LISTENERS)
	else:
		await _lost_answer()
	var kinds := []
	for world: int in BakeWarm.WORLD_KITS:
		for kit: Script in BakeWarm.WORLD_KITS[world]:
			kinds.append(BakeWarm.kind_of(kit))
	for row: Dictionary in ParkDefs.DEFS:
		for boss: String in ParkMachines.BOSS_SENDS:
			kinds.append_array(ParkMachines.kinds(row, ParkDefs, boss))
	kinds = kinds.reduce(func(all, kind): return all if kind in all else all + [kind], [])
	for kind: String in kinds:
		var holder := BakeWarm.spawn_view(BakeWarm.kit_of(kind), _game, _game.player, Ground.new(), kind)
		holder.position = Vector3.ZERO
		(holder.get_child(0) as Node3D).position = HIGH
		await _compare(holder.get_child(0), kind)
		holder.free()
	for row: Array in WARDENS:
		var spec: Dictionary = _game.combat.warden_spec(row[0])
		spec.merge({"stage": row[0], "family": row[1], "variant": row[2]}, true)
		var warden := Warden.new()
		_game.add_child(warden)
		warden.setup(_game.player, Ground.new(), _game, func() -> bool: return false, 1.0, spec)
		_game.events.enemy_spawned.emit(warden, "warden")
		await process_frame
		warden.global_position = HIGH
		await process_frame
		await _compare(warden, "warden of stage %d" % row[0])
		warden.queue_free()
		await process_frame
	Engine.time_scale = 1.0
	paused = false
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# The engine's answer to one ask is lost. The next paint still wears its own text, and the lost one asks again.
func _lost_answer() -> void:
	var paints: Array[StandardMaterial3D] = []
	var coats: Array[ShaderMaterial] = []
	for i in 3:
		paints.append(StandardMaterial3D.new())
		coats.append(ShaderMaterial.new())
	paints[1].rim_enabled = true
	paints[2].emission_enabled = true
	# Alone, for comparison.
	var own: Array[RID] = []
	for paint in paints:
		var alone := ShaderMaterial.new()
		OpenedPaint.wear(alone, paint, true)
		await process_frame
		own.append(OpenedPaint.text_from(alone))
	# The one that is lost wore another paint before.
	OpenedPaint.wear(coats[1], paints[0], true)
	await process_frame
	var ear := root.get_node("OpenedPaint")
	OpenedPaint.wear(coats[0], paints[0], true)
	ear.remove_from_group.call_deferred(OpenedPaint.LISTENERS)
	OpenedPaint.wear(coats[1], paints[1], true)
	ear.add_to_group.call_deferred(OpenedPaint.LISTENERS)
	OpenedPaint.wear(coats[2], paints[2], true)
	await process_frame
	_t.check("a lost answer leaves its own coat without a text and nobody else's",
		own[0] != own[1] and own[1] != own[2] and OpenedPaint.text_from(coats[0]) == own[0] and OpenedPaint.text_from(coats[1]) == RID()
			and OpenedPaint.text_from(coats[2]) == own[2] and OpenedPaint.waiting() == 0)
	OpenedPaint.wear(coats[1], paints[1], false)
	await process_frame
	_t.check("the lost one asks again and gets its own", OpenedPaint.text_from(coats[1]) == own[1])


func _compare(body: Enemy, who: String) -> void:
	for i in 6:
		await process_frame
	paused = true
	Engine.time_scale = 0.0
	var box := AABB(body.global_position, Vector3.ZERO)
	var far := 0.0
	for part: Variant in body.hull_parts():
		if is_instance_valid(part) and part.is_visible_in_tree() and part.layers != 0:
			var own_box: AABB = part.global_transform * part.get_aabb()
			# A line to a mate that is not there runs off to nowhere.
			if own_box.end.distance_to(body.global_position) < 60.0:
				box = box.merge(own_box)
				far = maxf(far, ((own_box.get_center() - body.global_position).abs() + own_box.size * 0.5).length())
	var reach: float = maxf(body.radius, body.half_height) + 5.0 if T.plant_active("--plant=reach") else body.hull_reach()
	_t.check("%s: it is looked at as far as it reaches" % who, far <= reach, "%.1f m of %.1f" % [far, reach])
	# Where nothing can be measured, its body gives the measure.
	if not box.has_surface():
		box = AABB(body.global_position, Vector3.ZERO).grow(maxf(body.radius, body.half_height))
	var size := box.size.length()
	var from := box.get_center() + Vector3(0.5, 0.35, 0.8).normalized() * (size * 0.9 + 5.0)
	_view.look_at_from_position(from, box.get_center())
	_view.fov = rad_to_deg(2.0 * atan(0.5 * size / from.distance_to(box.get_center())))
	var behind := from.direction_to(box.get_center()) * 400.0
	# The hole is shut: nothing of the ball is asked for.
	ModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	var own := await _shot()
	_cover = Cover.new()
	# No picture may be drawn with a coat that still waits for its text.
	var early := []
	RenderingServer.frame_pre_draw.connect(func() -> void: early.append(OpenedPaint.waiting() + _cover.guessed().size()), CONNECT_ONE_SHOT)
	_cover.present([body], from, from + behind, 120.0)
	var coats := _cover.coat_count()
	var open := await _shot()
	var guessed := _cover.guessed()
	var opens := _opens_itself(body)
	_t.check("%s: %s" % [who, "it wears no coat, its own paint opens" if opens else "it wears a coat"], (coats == 0) == opens, "%d coats" % coats)
	if AppShell.headless():
		_t.check("%s: the engine answers for each of its %d paints" % [who, coats], OpenedPaint.waiting() == 0)
	else:
		_t.check("%s: its first open picture is drawn with the engine's text" % who, early == [0], str(early))
		ModelKit.set_ball_silhouette(box.get_center() + behind.normalized() * size, size * 0.2)
		var hole := await _shot()
		ModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
		_cover.clear()
		var again := await _shot()
		body.visible = false
		var without := await _shot()
		body.visible = true
		var dots := [0, 0, 0, 0]
		for y in own.get_height():
			for x in own.get_width():
				var dot := own.get_pixel(x, y)
				if _apart(dot, without.get_pixel(x, y)) < VISIBLE:
					continue
				dots[0] += 1
				dots[1] += int(_apart(dot, open.get_pixel(x, y)) >= VISIBLE)
				dots[2] += int(_apart(dot, again.get_pixel(x, y)) >= VISIBLE)
				dots[3] += int(_apart(dot, hole.get_pixel(x, y)) >= VISIBLE)
		_keep(who, [own, open, hole])
		var least := maxf(dots[0], 1.0)
		_t.check("%s: open, but for the hole it looks as before" % who, dots[0] > 300 and dots[1] <= dots[0] * MOST and guessed.is_empty() and dots[3] >= dots[0] * HOLE,
				"%.1f %% of %d dots differ, %.1f %% with nothing changed, the hole takes %.0f %%, %d coats, mixed by hand: %s" % [
				dots[1] * 100.0 / least, dots[0], dots[2] * 100.0 / least, dots[3] * 100.0 / least, coats, guessed])
	_cover.clear()
	Engine.time_scale = 1.0
	paused = false


func _keep(_who: String, _pictures: Array) -> void:
	pass


func _apart(a: Color, b: Color) -> float:
	return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b))


func _shot() -> Image:
	for i in 3:
		await process_frame
	return null if AppShell.headless() else _room.get_texture().get_image()


# Whether every part in sight has the hole in its own paint, as the chaser and the machines of worn paint do.
func _opens_itself(body: Enemy) -> bool:
	for part: Variant in body.hull_parts():
		if not is_instance_valid(part) or not part.is_visible_in_tree() or part.layers == 0:
			continue
		# Lines that are not drawn just now, such as the foreman's to his crew.
		if part is MeshInstance3D and (part.mesh == null or part.mesh.get_surface_count() == 0):
			continue
		var worn: Array = [part.material_override]
		if part.material_override == null and part is MeshInstance3D and part.mesh != null:
			worn = range(part.mesh.get_surface_count()).map(func(i: int) -> Material: return part.get_active_material(i))
		for paint: Material in worn:
			if not (paint is ShaderMaterial and paint.shader != null and paint.shader.code.contains("horde_sight_ball")):
				return false
	return true
