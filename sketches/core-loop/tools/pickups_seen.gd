# old map: only the rig's other start has one; this tool starts in the park (_boot_park)
extends "res://tools/capture_rig.gd"

# Is everything a player can pick up really drawn? Each kind in tools/support/pickup_catalogue.gd is stood in front
# of a still camera, and the picture is compared with and without it. Needs a drawn run: with no picture it says
# NOT RUN and exits 2. Exit 0 every kind is seen, 1 some kind is not.
# Planted fault, must fail: `-- --plant-range` gives the field's batches the 300 m draw range again.
# `-- --out=<folder>` also writes one picture per kind that is not seen.

const Catalogue := preload("res://tools/support/pickup_catalogue.gd")
const Field := preload("res://src/build/scrap_field.gd")
const ActivityView := preload("res://src/world/activity_view.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const RADIO := "res://src/world/radio_cache.gd"
# The smallest thing, a gear lying flat, covers about 5000 pixels from where the camera stands; a thing is seen
# from a ninth of that, and only when that is also well above how much the same still picture differs from itself.
const FLOOR_PX := 600
const NOISE_TIMES := 5
# A channel has to differ by more than this of 255 for a pixel to count.
const APART := 10
const BOX := Vector2i(560, 440)
# Pieces of a batch lie all over the world; these stand for the ones far from the camera.
const FAR_M := 1000.0
const PLANT_RANGE_M := 300.0

var _plant := false
var _spot := Vector3.ZERO
var _seen := 0
var _rows := 0
var _no_far := 0


func _initialize() -> void:
	root.size = Vector2i(1600, 900)
	_run.call_deferred()


func _tool_tag() -> String:
	return "pickups_seen"


func _fail(why: String) -> void:
	push_error("pickups_seen: " + why)
	failed = why


func _not_run(why: String) -> void:
	print("PICKUPS SEEN: NOT RUN, %s" % why)
	quit(2)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _picture() -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image != null:
		image.convert(Image.FORMAT_RGB8)
	return image


func _differ(a: Image, b: Image, box: Rect2i) -> int:
	var one := a.get_region(box).get_data()
	var two := b.get_region(box).get_data()
	var count := 0
	for i in range(0, one.size(), 3):
		if absi(one[i] - two[i]) > APART or absi(one[i + 1] - two[i + 1]) > APART or absi(one[i + 2] - two[i + 2]) > APART:
			count += 1
	return count


func _look_at(at: Vector3) -> Rect2i:
	cam.position = at + Vector3(0.0, 2.6, 4.4)
	cam.look_at(at)
	var middle := Vector2i(cam.unproject_position(at))
	return Rect2i(middle - BOX / 2, BOX).intersection(Rect2i(Vector2i.ZERO, root.size))


# Words and prompts would count as the thing though the thing itself were not drawn.
func _hush(node: Node) -> void:
	for child in node.find_children("*", "", true, false):
		# A prompt is drawn over the picture and does not go away with its owner.
		if child is Label3D or child.name == &"Prompt":
			child.set("visible", false)


# `node` is what draws the thing and `take` removes it from the picture; `at` is where to look.
func _weigh(label: String, node: Node3D, take: Callable, at: Vector3) -> void:
	_rows += 1
	if node == null or not is_instance_valid(node):
		print("SEEN %-34s FAIL nothing was made" % label)
		return
	_hush(node)
	var box := _look_at(at)
	Engine.time_scale = 0.0
	await _frames(4)
	var shown := node.is_visible_in_tree()
	var first := await _picture()
	await _frames(2)
	var again := await _picture()
	take.call()
	await _frames(4)
	var without := await _picture()
	Engine.time_scale = 1.0
	var noise := _differ(first, again, box)
	var pixels := _differ(first, without, box)
	var good := shown and pixels >= FLOOR_PX and pixels >= NOISE_TIMES * noise
	_seen += 1 if good else 0
	print("SEEN %-34s %s visible_in_tree=%s pixels=%d noise=%d" % [label, "pass" if good else "FAIL", shown, pixels, noise])
	if not good and not out.is_empty():
		first.save_png("%s/%s.png" % [out, label.replace(":", "-")])


func _batches(field: Node) -> Array:
	return field.get_children().filter(func(node): return node is MultiMeshInstance3D)


# Lays a piece of batch `want` at `at`: the pieces' batches come first, one a shape, then the spills', then the gears'.
# A piece's shape follows from where it lies, so places a millimetre apart are tried. Returns where it lies.
func _lay_in(field: Node, want: int, at: Vector3) -> Vector3:
	var shapes := Field.PICKUP_VARIANTS.size()
	for nudge in 300:
		var spot := at + Vector3(nudge * 0.001, 0.0, nudge * 0.0013)
		var before: int = _batches(field)[want].multimesh.visible_instance_count
		if want == shapes * 2:
			field.lay_again([["cogs", spot.x, spot.y, spot.z, 1]])
		elif want < shapes:
			field.lay_again([["scrap", spot.x, spot.y, spot.z, 1]])
		else:
			# A spill falls ahead of where it is thrown from; the same draws say how far.
			var twin := RandomNumberGenerator.new()
			twin.seed = 5
			var ahead := lerpf(Field.RECOVERY_AHEAD.x, Field.RECOVERY_AHEAD.y, twin.randf())
			var aside := twin.randf_range(-1.0, 1.0)
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			field.drop_recovery(null, spot - Vector3.FORWARD * ahead - Vector3.FORWARD.cross(Vector3.UP) * aside,
				Vector3.FORWARD, 1, 1, rng)
		field.flush_multimeshes()
		if _batches(field)[want].multimesh.visible_instance_count > maxi(0, before):
			return spot
		field.keep_clear(Vector2(spot.x, spot.z), 0.05)
		field.flush_multimeshes()
	return Vector3.INF


func _weigh_batch(label: String, want: int) -> void:
	var field = game.ctx.build.scrap
	var at := _lay_in(field, want, _spot)
	if at == Vector3.INF:
		_rows += 1
		print("SEEN %-34s FAIL no piece of this batch could be laid" % label)
		return
	var take := func() -> void:
		field.keep_clear(Vector2(at.x, at.z), 0.05)
		field.flush_multimeshes()
	var batch: MultiMeshInstance3D = _batches(field)[want]
	var off := batch.get_aabb().get_center().distance_to(at)
	# Without its stand-in the batch is all near, and a draw range on it would hide nothing.
	if off <= PLANT_RANGE_M:
		_rows += 1
		print("SEEN %-34s FAIL no stand-in far off, the middle of its batch is %.0f m away" % [label, off])
		take.call()
		return
	if _plant:
		print("PLANTED %s: the middle of its batch is %.0f m from the place" % [label, off])
	await _weigh(label, batch, take, at)


func _newest(parent: Node, before: Array) -> Node3D:
	for child in parent.get_children():
		if child is Node3D and not before.has(child):
			return child
	return null


func _weigh_node(label: String, node: Node3D, at: Vector3) -> void:
	await _weigh(label, node, func() -> void: node.visible = false, at)
	if node != null and is_instance_valid(node):
		node.queue_free()


func _weigh_plate(label: String, id: String) -> void:
	var field = game.ctx.build.scrap
	var before: Array = field.get_children()
	field.drop_panel(_spot + Vector3.DOWN * 1.2, id)
	await _frames(2)
	var node := _newest(field, before)
	await _weigh(label, node, func() -> void: node.visible = false, _spot)
	field.keep_clear(Vector2(_spot.x, _spot.z), 0.5)
	field.flush_multimeshes()


func _weigh_active(label: String, id: String) -> void:
	var rack = game.ctx.spawner.actives
	var other: String = Catalogue.ActiveDefs.ROWS.keys().filter(func(row): return row != id)[0]
	rack.rack(id)
	var before: int = rack.dropped.size()
	rack.take(other, _spot + Vector3.DOWN * 1.2)
	await _frames(2)
	var node: Node3D = rack.dropped.back()["node"] if rack.dropped.size() > before else null
	await _weigh(label, node, func() -> void: node.visible = false, _spot)
	rack.reset()


# The ground under a spot, or NAN over nothing or far from the ball's level.
func _ground(at: Vector3, level: float) -> float:
	var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(at.x, level + 3.0, at.z), Vector3(at.x, level - 4.0, at.z), 1))
	if hit.is_empty() or absf(hit["position"].y - level) > 0.8:
		return NAN
	return hit["position"].y


# A place well ahead of the ball, level with it, so that the camera stands between them and nothing is pulled.
func _clear_spot() -> Vector3:
	await physics_frame
	var ball: Vector3 = game.player.ball_position()
	var level := _ground(ball, ball.y - 1.0)
	if is_nan(level):
		level = ball.y - 1.0
	for far: float in [30.0, 24.0, 36.0, 18.0]:
		for turn in 9:
			# Ahead is -z: the camera looks that way, from the ball's side.
			var at := ball + Vector3.FORWARD.rotated(Vector3.UP, (turn - 4) * 0.2) * far
			var y := _ground(at, level)
			if not is_nan(y) and not is_nan(_ground(at + Vector3(0.0, 0.0, 4.4), level)):
				return Vector3(at.x, y + 1.2, at.z)
	return Vector3.INF


func _run() -> void:
	_parse_out_arg()
	_plant = "--plant-range" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		_not_run("headless, there is no picture")
		return
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	if not await _boot_park(0):
		_not_run("the park did not start: %s" % failed)
		return
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(240)
	if game.hud is CanvasLayer or game.hud is CanvasItem:
		game.hud.visible = false
	game.player.body().freeze = true
	_spot = await _clear_spot()
	if _spot == Vector3.INF:
		_not_run("no level ground to stand things on")
		return
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 1800.0
	root.add_child(cam)
	cam.current = true
	_look_at(_spot)
	await _frames(8)
	var probe := await _picture()
	if probe == null or probe.is_empty() or probe.get_used_rect().size == Vector2i.ZERO:
		_not_run("the renderer gave no picture")
		return
	var field = game.ctx.build.scrap
	var shapes := Field.PICKUP_VARIANTS.size()
	# The stage's own scrap goes, or the field, full, folds stand-ins into newer pieces.
	field.clear()
	# Each on a place of its own: trying shapes at one place would take away the ones laid before.
	for want in shapes * 2 + 1:
		if _lay_in(field, want, _spot + Vector3(want * 3.0, 0.0, -FAR_M)) == Vector3.INF:
			_no_far += 1
			print("SEEN batch %d FAIL no stand-in could be laid far off" % want)
	field.flush_multimeshes()
	if _plant:
		for batch in _batches(field):
			batch.visibility_range_end = PLANT_RANGE_M
		print("PLANTED: the batches have a draw range of %d m" % PLANT_RANGE_M)
	var boss_rows := 0
	for kind: Array in Catalogue.kinds():
		var group: String = kind[0]
		var which = kind[1]
		var label := "%s:%s" % [group, which]
		match group:
			"scrap_piece":
				await _weigh_batch(label, which)
			"scrap_spill":
				await _weigh_batch(label, shapes + which)
			"gear":
				await _weigh_batch(label, shapes * 2)
			"plate":
				await _weigh_plate(label, which)
			"tool":
				await _weigh_node(label, game.ctx.spawner.drop_consumable(which, _spot + Vector3.DOWN * 1.2), _spot)
			"active":
				await _weigh_active(label, which)
			"job_reward":
				var stake := ActivityView.gem(which)
				root.add_child(stake)
				stake.global_position = _spot
				await _weigh_node(label, stake, _spot)
			"part_post":
				var view := PairSeat.loose_view(which)
				root.add_child(view)
				view.global_position = _spot
				await _weigh_node(label, view, _spot)
			"radio":
				var radio: Node3D = load(RADIO).new()
				root.add_child(radio)
				radio.global_position = _spot + Vector3.DOWN * 1.2
				await _frames(3)
				await _weigh_node(label, radio, _spot)
			"boss_reward":
				boss_rows += 1
	if boss_rows > 0:
		await _weigh_boss_reward()
	var all := Catalogue.kinds().size()
	var good := _seen == _rows and _rows == all and _no_far == 0
	print("PICKUPS SEEN: %s, %d of %d kinds seen (%d weighed)" % ["PASS" if good else "FAIL", _seen, all, _rows])
	quit(0 if good else 1)


# What a boss knocks out of the ball lies in its hall, so the first hall is entered for it.
func _weigh_boss_reward() -> void:
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(120)
	game.flow.enter_boss(Vector3.ZERO)
	await _frames(360)
	if game.hud is CanvasLayer or game.hud is CanvasItem:
		game.hud.visible = false
	var boss = game.ctx.boss
	var arena: Node = boss.get("arena") if boss != null else null
	var before: Array = arena.get_children() if arena != null else []
	var made: bool = boss != null and arena != null and boss.take_spill(game.player.ball_position(), Vector3.FORWARD, 6)
	await _frames(3)
	var node: Node3D = null
	if made:
		for child in arena.get_children():
			if not before.has(child) and child is Node3D:
				node = child
				break
	var at := node.global_position + Vector3.UP * 0.6 if node != null else Vector3.ZERO
	await _weigh("boss_reward:", node, func() -> void: node.visible = false, at)
