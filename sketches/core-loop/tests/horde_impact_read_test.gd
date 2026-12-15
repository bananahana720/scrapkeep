extends SceneTree

const T := preload("res://tests/support/t.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Palette := preload("res://src/core/palette.gd")
const ImpactSpray := preload("res://src/presentation/impact_spray.gd")
const ShellBurst := preload("res://src/presentation/shell_burst.gd")
const PickupFlight := preload("res://src/presentation/pickup_flight.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const KillMark := preload("res://src/presentation/kill_mark.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const ArmourMarks := preload("res://src/presentation/armour_marks.gd")
const GlyphShader := preload("res://assets/shaders/fx_glyph.gdshader")
const WayOut := preload("res://src/presentation/way_out_paint.gd")

var _t := T.new("horde_impact_read_test")


class Ball:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


class Room:
	extends Node

	func word_gate_open(_force: bool) -> bool:
		return true

	func spot_free(_rect: Rect2) -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var cam := Camera3D.new()
	cam.position.z = 5.5
	stage.add_child(cam)
	cam.make_current()
	var ball := Ball.new()
	var room := Room.new()
	stage.add_child(room)
	room.add_to_group(PlayerFx.ROOM_GROUP)
	var fx := MachineFx.new()
	stage.add_child(fx)
	fx.setup({"root": stage, "events": stage, "player": ball})
	stage.set_meta("horde_active", true)
	await process_frame
	var at := cam.unproject_position(ball.at)
	var radius := at.distance_to(cam.unproject_position(ball.at + Vector3.RIGHT))
	var reserve := Rect2(at, Vector2.ZERO).grow(radius * 1.1)
	_t.check("Heavy impacts keep a readable accent in a horde", fx.word("KLANG", ball.at, Palette.BRASS))
	var drawn := fx.word_rects(cam)
	_t.check("The first pop stays compact and off the rolling ball", drawn.size() == 1
		and drawn[0].size.x < root.get_visible_rect().size.y * 0.27 and not reserve.intersects(drawn[0]), str(drawn))
	if not drawn.is_empty():
		ball.at = cam.project_position(drawn[0].get_center(), cam.position.z)
		await process_frame
		await process_frame
		var after := fx.word_rects(cam)
		_t.check("A roll beneath old lettering keeps the ball clear", after.is_empty() or not after[0].has_point(cam.unproject_position(ball.at)), str(after))
	fx.clear()
	stage.set_meta("horde_active", false)
	fx.word("KLANG", Vector3.ZERO, Palette.BRASS, true)
	drawn = fx.word_rects(cam)
	_t.check("Ordinary impacts retain their full-size pop", drawn.size() == 1 and drawn[0].size.x > root.get_visible_rect().size.y * 0.45, str(drawn))
	stage.free()
	_guide()
	if DisplayServer.get_name() != "headless":
		await _render_guide()
		await _render_effects()
	quit(_t.verdict())


func _guide() -> void:
	var at := Vector3(8.0, 0.0, -5.0)
	for way in [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]:
		var strokes := WayOut.strokes_for(at, way, 0.45, 0.25, true)
		_t.check("A short escape has two swept arms pointing %s" % way, strokes.size() == 2
			and strokes[0].to.is_equal_approx(strokes[1].to)
			and strokes.all(func(s): return (s.from - at).dot(way) > 1.4 and (s.to - s.from).dot(way) > 0.0))
	var long := WayOut.strokes_for(at, Vector3.LEFT, 8.0, 0.25, true)
	_t.check("A long escape still paints the route over the floor", long.size() > 4 and long.any(
		func(s): return (s.to - at).dot(Vector3.LEFT) > 5.0))


func _render_guide() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.environment = Environment.new()
	cam.environment.background_mode = Environment.BG_COLOR
	cam.environment.background_color = Color.BLACK
	var paint := WayOut.new()
	root.add_child(paint)
	paint.set_process(false)
	paint.ground = func(_x, _z): return 0.0
	cam.position = Vector3(0.0, 2.0, 6.6)
	cam.look_at(Vector3.UP)
	# The camera can see the floor behind the player through the rolling shell.
	# Move the displayed ball between floor samples and check the drawn pixels.
	for way in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		paint.paint({"dir": way, "metres": 0.45}, Vector3.UP, true)
		var ball := Vector3(0.65, 1.0, 0.0)
		ModelKit.set_ball_silhouette(ball, 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var centre := cam.unproject_position(ball) * scale
		var radius := centre.distance_to(cam.unproject_position(ball + Vector3.RIGHT) * scale)
		var heading := Vector2(way.x, way.z)
		var clear := true
		var lit := 0
		for y in range(0, image.get_height(), 3):
			for x in range(0, image.get_width(), 3):
				if image.get_pixel(x, y).r > 0.5:
					lit += 1
					if (Vector2(x, y) - centre).dot(heading) < 1.35 * radius:
						clear = false
		_t.check("At a grazing angle the cue stays beyond the rim toward %s" % way, clear and lit > 10, str(lit))
	ModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	paint.free()
	cam.free()


func _render_effects() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.position.z = 7.0
	cam.environment = Environment.new()
	cam.environment.background_mode = Environment.BG_COLOR
	cam.environment.background_color = Color.BLACK
	cam.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color = Color.WHITE
	var burst := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(4.8, 1.6)
	burst.mesh = mesh
	var ink := ShaderMaterial.new()
	ink.shader = GlyphShader
	burst.material_override = ink
	root.add_child(burst)
	await _read_effect(cam, "impact stars")
	burst.free()
	var mark := KillMark.new()
	root.add_child(mark)
	mark.set_process(false)
	mark.fire(Vector3(0.6, 0.0, -0.6), 4.2, Color.WHITE)
	mark.step(KillMark.LIFE * KillMark.POP)
	await _read_effect(cam, "kill flashes")
	mark.free()
	var spray := ImpactSpray.new()
	root.add_child(spray)
	spray.fire(Vector3.ZERO, Vector3.FORWARD, 1.0, Color.WHITE, Vector3.ONE)
	spray.set_process(false)
	spray.get_child(0).set_instance_shader_parameter("age", 0.07)
	await _read_effect(cam, "flying chips")
	spray.free()
	var shell := ShellBurst.new()
	root.add_child(shell)
	for landing: bool in [false, true]:
		shell.fire(Vector3(0.62, 0.0, -0.35), 1.3, landing)
		shell.set_physics_process(false)
		shell.set_instance_shader_parameter("phase", 0.18)
		await _read_effect(cam, "landing dust" if landing else "bursting shells")
	shell.free()
	var flight := PickupFlight.new()
	root.add_child(flight)
	flight.credit(Vector3.ZERO, 2, 2, true)
	flight.step(PickupFlight.THROW + PickupFlight.RETURN + 0.02, Vector3.ZERO, Basis.IDENTITY, Vector3.ONE)
	await _read_effect(cam, "returning gears")
	flight.free()
	for look: String in ["puff", "streak"]:
		var hits := Node3D.new()
		root.add_child(hits)
		for x: float in [0.0, 2.0]:
			var plume := MeshInstance3D.new()
			var card := QuadMesh.new()
			card.size = Vector2(1.6, 2.0)
			plume.mesh = card
			plume.material_override = FxLibrary.look_material(look)
			plume.position = Vector3(x, 0.0, 0.5)
			hits.add_child(plume)
		await _read_effect(cam, look + " particles")
		hits.free()
	var chunks := Node3D.new()
	root.add_child(chunks)
	for x: float in [0.2, 2.0]:
		var chip := MeshInstance3D.new()
		chip.mesh = BoxMesh.new()
		chip.material_override = FxLibrary.look_material("chunk")
		chip.position.x = x
		chunks.add_child(chip)
	await _read_effect(cam, "solid debris")
	chunks.free()
	var pile := Node3D.new()
	root.add_child(pile)
	var pool := HordePool.new()
	pool.setup(pile)
	for x: float in [0.0, 2.4]:
		pool.spawn_death_scatter(Vector3(x, -0.6, -0.45), Vector3.ZERO, 2, 1.0, "pop", Callable(), Color.WHITE)
	pool.step_scatter(0.01)
	await _read_effect(cam, "pooled wreckage")
	pool.detach()
	pile.free()
	var badges := Node3D.new()
	root.add_child(badges)
	for x: float in [0.0, 1.65]:
		var icon := ArmourMarks.icon_view(ArmourMarks.icon_mesh(), ArmourMarks.icon_material())
		icon.position = Vector3(x, 0.0, 1.7)
		badges.add_child(icon)
	var reads := await _read_effect(cam, "armour badges")
	_t.check("An approaching armour badge stays compact", reads[1].y * 4 < reads[0].y, str(reads))
	badges.free()
	await _read_stock_parts(cam)
	ModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	cam.free()


func _read_stock_parts(cam: Camera3D) -> void:
	var cover := Cover.new()
	var body := Enemy.new()
	body.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(body)
	body.position.z = 1.7
	# One half uses a surface paint, the other a whole-part override.
	for side in [-1, 1]:
		var plate := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(2.0, 1.7)
		var stock := Palette.solid(Color.WHITE)
		if side == 1:
			plate.material_override = stock
		else:
			mesh.material = stock
		plate.mesh = mesh
		plate.position.x = side
		body.visual_root().add_child(plate)
	await _read_effect(cam, "articulated hulls", func(crowded: bool):
		if crowded:
			cover.present([body], cam.global_position, Vector3.ZERO, 1.0)
		else:
			cover.clear())
	body.free()


func _read_effect(cam: Camera3D, label: String, apply := Callable()) -> Array[Vector2i]:
	# The same frozen draw must reveal the pilot without losing the hit outside
	# the rim. The camera and ball stay fixed while combat enters and leaves a crowd.
	var counts: Array[Vector2i] = []
	for crowded: bool in [false, true, false]:
		ModelKit.set_ball_silhouette(Vector3.ZERO, 1.0, crowded)
		if apply.is_valid():
			apply.call(crowded)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var centre := cam.unproject_position(Vector3.ZERO) * scale
		var radius := centre.distance_to(cam.unproject_position(Vector3.RIGHT) * scale)
		var hits := Vector2i.ZERO
		for y in range(0, image.get_height(), 4):
			for x in range(0, image.get_width(), 4):
				if image.get_pixel(x, y).v < 0.12:
					continue
				var distance := Vector2(x, y).distance_to(centre) / radius
				if distance < 0.93:
					hits.x += 1
				elif distance > 1.23:
					hits.y += 1
		counts.append(hits)
	_t.check("Ordinary %s reach the contact" % label, counts[0].x > 5, str(counts))
	_t.check("Crowded %s clear the pilot and keep their accent" % label,
		counts[1].x == 0 and counts[1].y > 5, str(counts))
	_t.check("The full %s return after a crowd" % label, counts[2].x > 5, str(counts))
	return counts
