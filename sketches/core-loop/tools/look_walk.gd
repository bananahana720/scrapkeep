extends "res://tools/capture_rig.gd"

# Sharp stills through the game's own chase camera, from places a ball rolls
# through between the start of a park and its Warden. scripts/look-walk.mjs
# starts it. --jitter also draws a stop nine times with the picture shifted by
# parts of a pixel while the world stands still, so anything that shimmers in
# motion differs between those pictures. --stay keeps the game open afterwards
# and obeys the lines that scripts/look-walk.mjs --do hands over (see _obey).
const Parks := preload("res://src/core/park_defs.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SHIFTS := [Vector2.ZERO, Vector2(0.25, 0.1), Vector2(0.5, 0.2), Vector2(0.75, 0.3), Vector2(1.0, 0.0),
	Vector2(0.1, 0.25), Vector2(0.2, 0.5), Vector2(0.3, 0.75), Vector2(0.0, 1.0)]

const ROLL_SPEED := 18.0
const LOAD_MS := 900000
# Pictures before the one that is kept, without a graphics card: the air of a park needs some to gather.
const SOFT_DRAWS := 8

var stage := 1
var every := 90.0
var turns := PackedFloat32Array([0.0, 115.0])
var jitter := 0
var travel := 0
var rays := {}
var hud := false
var pilot := ""
var stay := 0.0
var later := PackedStringArray()
var take := 1
var views := 0
var rolls := 0
var picked: Array[Vector3] = []
var stops: Array[Dictionary] = []


func _tool_tag() -> String:
	return "look_walk"


func _initialize() -> void:
	_parse_out_arg()
	var size := Vector2i(2560, 1440)
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--stage": stage = value.to_int()
			"--every": every = value.to_float()
			"--turns": turns = PackedFloat32Array(Array(value.split(",")).map(func(t): return float(t)))
			"--jitter": jitter = value.to_int()
			"--travel": travel = value.to_int()
			"--hud": hud = true
			"--pilot": pilot = value
			"--stay": stay = value.to_float()
			"--tour": later = arg.trim_prefix("--tour=").split(";", false)
			"--size": size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--at":
				for spot in value.split(";"):
					var part := spot.split_floats(",")
					picked.append(Vector3(part[0], part[2] if part.size() > 2 else NAN, part[1]))
	if not _require_out_dir():
		return
	root.size = size
	root.content_scale_size = size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


# Frames that draw nothing pass in no time, so the limit is a clock.
func _until(done: Callable) -> bool:
	var from := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - from > LOAD_MS:
			return false
		await process_frame
	return true


# The game on its feet in `stage`, everything built, nobody at the controls and nothing that attacks.
func _start() -> bool:
	_drawing(false)
	seed(1)
	game = Game.new()
	root.add_child(game)
	if not await _until(func() -> bool: return game.flow != null and game.gameplay_ready()):
		_fail("the game never got ready")
		return false
	game.run_menu_modules()
	game.ctx.rng.seed = 1
	game.run.run_seed_override = 1
	game.flow.press_start()
	game.flow.choose_class(maxi(0, game.flow.classes.find_custom(func(row): return row.id == pilot)))
	if stage != 1:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	if not await _until(func() -> bool: return terrain.is_ready(stage) and terrain.rows_ready(stage)):
		_fail("the park never finished loading")
		return false
	terrain.finish_scatter(stage)
	game.presentation.park_props.finish()
	# The game is still paused here, so nothing else would put the breakables' shapes up.
	if is_instance_valid(game.ctx.destructibles):
		game.ctx.destructibles.finish_build()
	game.ctx.calm = true
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	# A machine that still builds its shaders holds the first park, and the ball and the ground with it.
	while game.launch_take.busy():
		await process_frame
	# Before the opening is over the game refuses the pick, and then the card with the picks holds the ball.
	game.flow.take_start_pick(0)
	if paused:
		_fail("something still holds the game")
		return false
	await _frames(30)
	return true


func _run() -> void:
	if not await _start():
		return
	var terrain = game.ctx.terrain
	var map: String = Parks.of(stage).map
	for spot in _spots(map, terrain):
		await _stop(spot, terrain)
	_write_json(out.path_join("stops.json"), {"stage": stage, "map": map, "drawn_by": DrawnBy.words(), "size": [root.size.x, root.size.y], "stops": stops})
	print("look_walk: %d stops, %s" % [stops.size(), out])
	for line in later:
		print("look_walk: ", await _obey(line.strip_edges().split(" ", false), terrain))
	if stay > 0.0:
		await _serve(terrain)
	game.queue_free()
	await _frames(4)
	quit()


# x, z and the compass direction in degrees, one per stop.
func _spots(map: String, terrain) -> Array[Vector3]:
	if not picked.is_empty() and not is_nan(picked[0].y):
		return picked
	var graph = ParkGraph.read("res://assets/park/%s/graph.bin" % map)
	var spawn: Vector3 = terrain.spawn_point(stage)
	var goal: Vector3 = terrain.beacon_point(stage)
	var first: int = graph.nearest(Vector2(spawn.x, spawn.z))
	var node: int = graph.nearest(Vector2(goal.x, goal.z))
	var previous: PackedInt32Array = graph.search_prev(first).prev
	var road := PackedVector3Array()
	while node != -1:
		road.insert(0, graph.position(node))
		node = previous[node]
	var spots: Array[Vector3] = []
	var walked := every
	for i in road.size():
		walked += road[i].distance_to(road[maxi(0, i - 1)])
		if walked >= every or not picked.is_empty():
			walked = 0.0
			var ahead := _flat(road[mini(road.size() - 1, i + 6)] - road[maxi(0, i - 2)])
			spots.append(Vector3(road[i].x, rad_to_deg(atan2(ahead.x, ahead.z)), road[i].z))
	if picked.is_empty():
		return spots
	var near: Array[Vector3] = []
	for want in picked:
		var best := spots[0]
		for spot in spots:
			if Vector2(spot.x - want.x, spot.z - want.z).length() < Vector2(best.x - want.x, best.z - want.z).length():
				best = spot
		near.append(Vector3(want.x, best.y, want.z))
	return near


func _stop(spot: Vector3, terrain) -> void:
	stops.append({"at": [spot.x, spot.z], "height": terrain.height(spot.x, spot.z), "heading": spot.y})
	await _draw_stop(stops.size() - 1, terrain)


# With the loop off the engine still draws every view while it has something to upload, so the view rests too.
func _drawing(on: bool) -> void:
	on = on or not DrawnBy.by_processor()
	RenderingServer.render_loop_enabled = on
	RenderingServer.viewport_set_active(root.get_viewport_rid(), on)


# The workshop's card for a new part stops the game until somebody picks, and nobody does here.
func _go_on() -> void:
	paused = false


func _draw_stop(index: int, terrain) -> void:
	_go_on()
	var spot := Vector3(stops[index].at[0], stops[index].heading, stops[index].at[1])
	var point := Vector3(spot.x, terrain.height(spot.x, spot.z) + 0.95, spot.z)
	for turn in turns.size():
		var heading := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(spot.y + turns[turn]))
		_drawing(false)
		await _place(point, heading, SETTLE, -0.2)
		if not hud:
			_hide_overlay()
		_drawing(true)
		for i in SOFT_DRAWS if DrawnBy.by_processor() else 2:
			await RenderingServer.frame_post_draw
		var id := "%02d%s%s" % [index, String.chr(97 + turn), "" if take == 1 else "-t%d" % take]
		root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
		print("look_walk: %s at %.0f %.0f heading %.0f" % [id, spot.x, spot.z, spot.y + turns[turn]])
		var shifts := jitter > 0 and index % jitter == 0
		var steps := travel > 0 and index % travel == 0
		if turn == 0 and (shifts or steps):
			await _probe(id, shifts, steps, point, terrain)


# Waits for do.txt, carries out its lines and answers in done.txt.
func _serve(terrain) -> void:
	var orders := out.path_join("do.txt")
	var last := Time.get_ticks_msec()
	print("look_walk: ready for orders")
	var pace := Engine.max_fps
	while Time.get_ticks_msec() - last < stay * 1000.0:
		# Several sessions share one machine, so an idle one stands still and hardly draws.
		paused = true
		Engine.max_fps = 8
		await process_frame
		if not FileAccess.file_exists(orders):
			continue
		paused = false
		Engine.max_fps = pace
		var lines := FileAccess.get_file_as_string(orders).split("\n", false)
		DirAccess.remove_absolute(orders)
		var answers := PackedStringArray()
		for line in lines:
			answers.append(await _obey(line.split(" ", false), terrain))
		var note := FileAccess.open(out.path_join("done.txt.part"), FileAccess.WRITE)
		note.store_string("\n".join(answers) + "\n")
		note.close()
		DirAccess.rename_absolute(out.path_join("done.txt.part"), out.path_join("done.txt"))
		if "quit" in lines:
			return
		last = Time.get_ticks_msec()


# reload <res path>...            read shaders and includes from disk again
# dress <script path>...          read these scripts again and build the park's pipes anew
# global <name> <value>           set a global shader value, written as in GDScript without spaces
# image <name> <absolute path>    set a global shader texture from a picture on disk
# at <x> <z> [heading]            a new stop
# snap [stop]...                  draw these stops again, or all of them
# view <x> <y> <z> <heading> <pitch> [fov] [frames]   stills from a free camera, y above the ground there;
#                              frames > 1 saves that many in a row, for what moves
# ride, console, wait <seconds>   see _ride and _console
# flood <front> <ball> [up the wall] [turn] [spans]   a still of the Flume's flood: metres along the trough of its front and
#                                 of the ball, degrees up the wall and to look aside, and how many spans are down already
# flood_ride <front> <ball> <mps> [shots] [ticks between]   the same flood, running, from a ball that rolls: rideNNa.jpg, b, c
# stage <n> [sites]               goes to another park and waits until it stands; with its sites comes the trough, and the enemies
# climb <x> <mps> <turn> <from s> <s between> <shots>   rides the river out of this park as a player does, the lens turned
#                              this many degrees from the way ahead: climbNNa.jpg, b, c, with place and speed
# dash <x> <z> <heading> <mps> [shots] [ticks between]  a ball that rolls over the ground from here: dashNNa.jpg, b, c
# dip <front> <at> <above> [turn]   the flood through a lens this many metres over its water, below 0 for one half in it
# event <id> <above> [above]...   starts a natural event of this park, waits until its water stands, and draws it the same way
# ground <x> <z> <x> <z> <step>  the height of the ground along this line, in metres
# river <seconds>                 opens the park's exit river this long ago, for the views that follow
# break <id> <speed x y z> <view ...>   breaks a door or a kicker as a ball at that speed would, eight stills of it
# what <x> <y> [id] [step]        names hits at the last stop or stored probe pose
# hide <node name>...             takes these nodes out of the picture until "show"
# lens                            where the lens is, how deep in the solid, what cuts the rock, which sky
# cost <node name>...             what these nodes cost at the last stop, drawn and hidden in turn
# run <script path> [word]...     calls its static run(game, terrain, words)
func _obey(order: PackedStringArray, terrain) -> String:
	if order.is_empty():
		return ""
	match order[0]:
		"reload":
			for path in order.slice(1):
				# CACHE_MODE_REPLACE recompiles dependants while the include
				# is still loading, so their #include directives fail.
				if path.ends_with(".gdshaderinc") and FileAccess.file_exists(path):
					var include := load(path) as ShaderInclude
					if include != null:
						include.code = FileAccess.get_file_as_string(path)
						continue
				if ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) == null:
					return "failed: reload %s" % path
			await _frames(3)
			return "reloaded %d" % (order.size() - 1)
		"dress":
			for path in order.slice(1):
				var script: GDScript = load(path)
				script.source_code = FileAccess.get_file_as_string(path)
				if script.reload(true) != OK:
					return "failed: dress %s" % path
				if script.has_method("reset"):
					script.reset()
			var began := Time.get_ticks_msec()
			game.world.rebuild_pipe_works()
			game.world.rebuild_destructibles()
			began = Time.get_ticks_msec() - began
			await _frames(3)
			return "dressed in %d ms" % began
		"global":
			RenderingServer.global_shader_parameter_set(order[1], str_to_var(order[2]))
			return "set %s" % order[1]
		"image":
			var picture := Image.load_from_file(order[2])
			if picture == null:
				return "failed: image %s" % order[2]
			picture.generate_mipmaps()
			RenderingServer.global_shader_parameter_set(order[1], ImageTexture.create_from_image(picture))
			return "set %s" % order[1]
		"at":
			await _stop(Vector3(order[1].to_float(), order[3].to_float() if order.size() > 3 else 0.0, order[2].to_float()), terrain)
			return "stop %d" % (stops.size() - 1)
		"snap":
			take += 1
			for index in (Array(order.slice(1)).map(func(id): return int(id)) if order.size() > 1 else range(stops.size())):
				await _draw_stop(index, terrain)
			return "take %d" % take
		"view":
			return await _view(order.slice(1), terrain)
		"river":
			return await _river(order[1].to_float())
		"flood":
			return await _flood(order.slice(1))
		"ground":
			var ends := order.slice(1)
			var from := Vector2(ends[0].to_float(), ends[1].to_float())
			var to := Vector2(ends[2].to_float(), ends[3].to_float())
			var heights := PackedStringArray()
			for i in ceili(from.distance_to(to) / ends[4].to_float()) + 1:
				var p := from.move_toward(to, i * ends[4].to_float())
				heights.append("%.1f" % terrain.height(p.x, p.y))
			return " ".join(heights)
		"dip":
			return await _dip(order.slice(1))
		"event":
			return await _event(order.slice(1))
		"flood_ride":
			return await _flood_ride(order.slice(1))
		"dash":
			return await _run_over(order.slice(1), terrain)
		"stage":
			return await _to_stage(order[1].to_int(), terrain, "sites" in order)
		"climb":
			return await _climb(order.slice(1), terrain)
		"burst":
			return await _burst(Vector2(order[1].to_float(), order[2].to_float()), terrain)
		"break":
			return await _break(order[1], order.slice(2), terrain)
		"run":
			# Compiled from the file as it is now: load() would hand back the first copy it read.
			var script := GDScript.new()
			script.source_code = FileAccess.get_file_as_string(order[1])
			if script.source_code.is_empty() or script.reload() != OK:
				return "failed: run %s" % order[1]
			return str(await script.call("run", game, terrain, order.slice(2)))
		"what":
			var key := ""
			if order.size() > 3:
				key = order[3] + ("-step" + order[4] if order.size() > 4 else "")
				if not rays.has(key):
					return "failed: unknown probe %s" % key
			return _what(Vector2(order[1].to_float(), order[2].to_float()), terrain, key)
		"roll":
			return await _roll(order.slice(1), terrain)
		"ride":
			return await _ride(order.slice(1), terrain)
		"console":
			return _console(" ".join(order.slice(1)))
		"wait":
			await _frames(int(order[1].to_float() * 60.0))
			return "waited"
		"hide", "show":
			var count := 0
			for name_of in order.slice(1):
				for node: Node3D in root.find_children(name_of, "Node3D", true, false):
					node.visible = order[0] == "show"
					count += 1
			return "%s %d" % [order[0], count]
		"lens":
			return _lens(terrain)
		"cost":
			return await _cost(order.slice(1))
		"quit":
			return "bye"
	return "failed: %s is not an order" % order[0]


func _lens(terrain) -> String:
	var lens: Camera3D = game.camera.cam
	var eye := lens.global_position
	var sky := root.world_3d.environment.sky if root.world_3d.environment != null else null
	if lens.environment != null:
		sky = lens.environment.sky
	var paint: Material = sky.sky_material if sky != null else null
	return "lens %.1v, %.2f over the solid, cut %s, sky %s" % [eye, eye.y - terrain.floor_height(eye.x, eye.z),
		game.presentation.cliff_cut(),
		paint.shader.resource_path if paint is ShaderMaterial else str(paint)]


func _cost(names: PackedStringArray) -> String:
	var parts: Array[Node] = []
	for name_of in names:
		parts.append_array(root.find_children(name_of, "Node3D", true, false).filter(func(node: Node) -> bool: return node.is_visible_in_tree()))
	if parts.is_empty():
		return "failed: nothing visible is called %s" % " or ".join(names)
	# A part may draw a picture of its own, such as a mirror. That counts while it is being drawn.
	var views: Array[Viewport] = [root]
	for part in parts:
		views.append_array(part.find_children("*", "SubViewport", true, false))
	for view in views:
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	var found := [[[], []], [[], []]]
	var draws := [0, 0]
	for turn in 8:
		var hidden := turn % 2
		for part in parts:
			part.visible = hidden == 0
		await _frames(10)
		for frame in 40:
			await process_frame
			var gpu := 0.0
			var cpu := 0.0
			for view in views:
				if view is SubViewport and view.render_target_update_mode == SubViewport.UPDATE_DISABLED:
					continue
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(view.get_viewport_rid())
			found[hidden][0].append(gpu)
			found[hidden][1].append(cpu)
		draws[hidden] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	for part in parts:
		part.visible = true
	for view in views:
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), false)
	var say := func(hidden: int) -> String:
		var middle: Array = found[hidden].map(func(times: Array) -> float:
			times.sort()
			return times[times.size() / 2])
		return "gpu %.2f ms, cpu %.2f ms, %d draws" % [middle[0], middle[1], draws[hidden]]
	# What the parts' own scripts take of the main thread in one frame.
	var steps := []
	for turn in 120:
		var began := Time.get_ticks_usec()
		for part in parts:
			if part.is_processing():
				part._process(part.get_process_delta_time())
		steps.append((Time.get_ticks_usec() - began) / 1000.0)
		await process_frame
	steps.sort()
	return "cost of %s: drawn %s | hidden %s | own script %.3f ms, worst of 120 %.3f ms" % [" ".join(names), say.call(0), say.call(1), steps[60], steps[-1]]


func _view(row: PackedStringArray, terrain) -> String:
	var free := _free_camera(row, terrain)
	await _frames(SETTLE)
	var id := "view%02d" % views
	rays[id] = [free.global_transform, free.fov]
	var names := PackedStringArray()
	var frames := int(row[6]) if row.size() > 6 else 1
	for i in frames:
		names.append(await _still() + ".jpg")
	_put_away(free)
	return " ".join(names)


func _break(id: String, row: PackedStringArray, terrain) -> String:
	var speed := Vector3(row[0].to_float(), row[1].to_float(), row[2].to_float())
	var free := _free_camera(row.slice(3), terrain)
	await _frames(SETTLE)
	var made := [await _still()]
	var pieces = game.ctx.destructibles
	if pieces.has_piece(id):
		var middle: Vector3 = pieces.bounds_of(id).get_center()
		pieces.on_ball(middle - speed.normalized() * 2.6, speed, 5)
	else:
		for works in root.get_tree().get_nodes_in_group("pipe_works"):
			works.kicker_broke.emit(id, speed)
			works.get_node(id).get_child(1).visible = false
	for shot in 7:
		await _frames([2, 4, 6, 8, 12, 20, 90][shot])
		made.append(await _still())
	_put_away(free)
	return "%s to %s, %s" % [made[0], made[-1], pieces.state_of(id)]


func _put_away(free: Camera3D) -> void:
	game.camera.cam.current = true
	free.queue_free()


func _still() -> String:
	await RenderingServer.frame_post_draw
	var id := "view%02d" % views
	views += 1
	root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
	return id


func _free_camera(row: PackedStringArray, terrain) -> Camera3D:
	var number := Array(row).map(func(text): return float(text))
	var lens: Camera3D = game.camera.cam
	var free := Camera3D.new()
	free.environment = lens.environment
	free.attributes = lens.attributes
	free.cull_mask = lens.cull_mask
	free.near = lens.near
	free.far = lens.far
	free.fov = number[5] if number.size() > 5 else lens.fov
	root.add_child(free)
	free.position = Vector3(number[0], terrain.height(number[0], number[2]) + number[1], number[2])
	free.rotation_degrees = Vector3(number[4], number[3] + 180.0, 0.0)
	free.current = true
	return free


# Rolls along the foot of a wall with the lens pressed into it, one picture for every 60th of a second.
# side is 1 where the wall is on the left of the way, -1 on the right.
func _roll(row: PackedStringArray, terrain) -> String:
	var number := Array(row).map(func(text): return float(text))
	var at := Vector2(number[0], number[1])
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(number[2]))
	var side: float = number[3] if number.size() > 3 else 1.0
	var to_wall := way.cross(Vector3.UP) * -side
	var folder := out.path_join("roll%02d" % rolls)
	rolls += 1
	DirAccess.make_dir_absolute(folder)
	await _place(Vector3(at.x, terrain.height(at.x, at.y) + 0.95, at.y), way, SETTLE, -0.2)
	_hide_overlay()
	# The place of the lens in every picture, how high it is over the solid ground,
	# how far from the ball and how strongly the rock is cut open.
	var lenses := []
	for frame in int(number[4]) if number.size() > 4 else 240:
		at += Vector2(way.x, way.z) * ROLL_SPEED / 60.0
		var here: float = terrain.height(at.x, at.y)
		var beside: float = terrain.height(at.x + to_wall.x * 2.0, at.y + to_wall.z * 2.0)
		at += Vector2(to_wall.x, to_wall.z) * (0.12 if beside - here < 1.0 else -0.12)
		game.player.reset_to(Vector3(at.x, terrain.height(at.x, at.y) + 0.95, at.y))
		game.camera.snap((way - to_wall).normalized(), -0.2)
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		picture.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
		picture.save_jpg(folder.path_join("%04d.jpg" % frame), 0.9)
		var eye: Vector3 = game.camera.cam.global_position
		lenses.append([frame, snappedf(eye.x, 0.01), snappedf(eye.y, 0.01), snappedf(eye.z, 0.01),
			snappedf(eye.y - terrain.floor_height(eye.x, eye.z), 0.01), snappedf(eye.distance_to(game.player.shown_position()), 0.01),
			snappedf(game.presentation.cliff_cut().w, 0.01)])
	_write_json(folder.path_join("lenses.json"), {"drawn_by": DrawnBy.words(), "lenses": lenses})
	return folder


func _river(seconds: float) -> String:
	var map = game.ctx.terrain.map_for(stage)
	var ride = map.exit_ride(game.ctx.terrain.park_rows(stage), game.ctx.tuning.f("cruise"), Vector3.BACK, Callable(game.ctx.terrain, "height"))
	if ride == null:
		return "failed: no river here"
	await _ticks(roundi(seconds * Engine.physics_ticks_per_second))
	return "foot %s" % ride.foot


func _flood(row: PackedStringArray) -> String:
	var number := Array(row).map(func(text): return float(text))
	number.resize(5)
	var course := root.find_child("TroughCourse", true, false)
	if course == null or not course.ready_to_ride():
		return "failed: no trough here"
	# The course would bring the spans down behind the water, and the next picture here would have none.
	course.set_physics_process(false)
	var up := deg_to_rad(number[2]) if number[2] != null else 0.0
	var down := int(number[4]) if number[4] != null else 0
	course.model.begin()
	course.model.front = number[0]
	course.model.trough_front = number[0]
	for i in course.model.fallen.size():
		course.model.fallen[i] = 1 if i < down else 0
	var normal: Vector3 = (course.trough.line.side(number[1]) * -sin(up) + Vector3.UP * cos(up))
	var heading: Vector3 = _flat(course.trough.line.tangent(number[1])).rotated(Vector3.UP, deg_to_rad(number[3]) if number[3] != null else 0.0)
	await _place(course.trough.on_wall(number[1], up) + normal * 0.95, heading, SETTLE, -0.2)
	if not hud:
		_hide_overlay()
	for i in 2:
		await RenderingServer.frame_post_draw
	var id := "flood%02d" % views
	views += 1
	root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
	return "%s.jpg" % id


func _dip(row: PackedStringArray) -> String:
	var course := root.find_child("TroughCourse", true, false)
	if course == null or not course.ready_to_ride():
		return "failed: no trough here"
	# The course would bring the spans down behind the water, and the next picture here would have none.
	course.set_physics_process(false)
	var model = course.model
	model.begin()
	model.front = row[0].to_float()
	model.trough_front = model.front
	var at := row[1].to_float()
	var along: Vector3 = _flat(course.trough.line.tangent(at)).rotated(Vector3.UP, deg_to_rad(row[3].to_float()) if row.size() > 3 else 0.0)
	return await _still_from(course.trough.line.at(at) + Vector3.UP * (model.depth_at(at) + row[2].to_float()), along)


func _event(row: PackedStringArray) -> String:
	var natural := root.find_child("NaturalEvents", true, false)
	if natural == null or not game.world.events.trigger_event(row[0]):
		return "failed: no event %s here" % row[0]
	for i in 60 * Engine.physics_ticks_per_second:
		await physics_frame
		var state: Dictionary = natural.active.get(row[0], {})
		var water = state.get("water")
		if water == null or state.elapsed_s < 6.0:  # gone-name-ok
			continue
		var names := PackedStringArray()
		var half: Vector2 = water.geometry.half
		var along := (Vector3.RIGHT if half.x > half.y else Vector3.BACK).rotated(Vector3.UP, water.geometry.yaw)
		var from: Vector3 = water.geometry.at - along * maxf(half.x, half.y) * 0.5
		for above in row.slice(1):
			from.y = water.surface.height(Vector2(from.x, from.z)) + water.depth_m + above.to_float()
			names.append(await _still_from(from, along))
		return ", ".join(names)
	return "failed: %s never brought water" % row[0]


# A still from a lens at this point, looking level this way.
func _still_from(at: Vector3, looks: Vector3) -> String:
	var lens: Camera3D = game.camera.cam
	var free := Camera3D.new()
	free.environment = lens.environment
	free.attributes = lens.attributes
	free.cull_mask = lens.cull_mask
	free.near = lens.near
	free.far = lens.far
	free.fov = lens.fov
	root.add_child(free)
	free.look_at_from_position(at, at + looks + Vector3.DOWN * 0.08)
	free.current = true
	if not hud:
		_hide_overlay()
	await _frames(4)
	await RenderingServer.frame_post_draw
	var id := "lens%02d" % views
	views += 1
	root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
	lens.current = true
	free.queue_free()
	return "%s.jpg" % id


func _flood_ride(row: PackedStringArray) -> String:
	var course := root.find_child("TroughCourse", true, false)
	if course == null or not course.ready_to_ride():
		return "failed: no trough here"
	# The course would bring the spans down behind the water, and the next picture here would have none.
	course.set_physics_process(false)
	var from := row[1].to_float()
	course.model.begin()
	course.model.fallen.fill(0)
	course.model.front = row[0].to_float()
	course.model.trough_front = course.model.front
	var way: Vector3 = course.trough.line.tangent(from)
	return await _roll_past("ride", course.trough.on_wall(from, 0.0) + Vector3.UP * 0.95, way * row[2].to_float(), row.slice(3), course.model)


func _run_over(row: PackedStringArray, terrain) -> String:
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row[2].to_float()))
	var at := Vector2(row[0].to_float(), row[1].to_float())
	return await _roll_past("dash", Vector3(at.x, terrain.height(at.x, at.y) + 0.95, at.y), way * row[3].to_float(), row.slice(4), null)


const BURST_LATE_S := [0.05, 0.15, 0.4, 0.75, 1.1, 2.5]


# Water breaks through the floor 10 m in front of the resting ball. One picture for each moment of it.
func _burst(at: Vector2, terrain) -> String:
	var water: Node3D = root.get_node_or_null("WaterBurst")
	if water == null:
		water = preload("res://src/presentation/water_burst.gd").new()
		water.ground = terrain.height
		root.add_child(water)
	await _place(Vector3(at.x - 10.0, terrain.height(at.x - 10.0, at.y) + 0.95, at.y), Vector3.RIGHT, SETTLE, -0.2)
	if not hud:
		_hide_overlay()
	var names := PackedStringArray()
	# Saving a picture takes longer than the water stands, so each picture gets a burst of its own.
	for late: float in BURST_LATE_S:
		water.burst(Vector3(at.x, terrain.height(at.x, at.y), at.y))
		var ran := 0.0
		while ran < late:
			await process_frame
			ran += root.get_process_delta_time()
		await RenderingServer.frame_post_draw
		var id := "burst%02d%s" % [views, String.chr(97 + names.size())]
		root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
		names.append(id + ".jpg")
	views += 1
	return ", ".join(names)


func _to_stage(number: int, terrain, sites := false) -> String:
	stage = number
	game.ctx.calm = not sites
	game.flow.enter_stage(number, Vector3.ZERO, false)
	for i in WAIT_TICKS:
		if terrain.is_ready(stage) and terrain.rows_ready(stage):
			break
		await process_frame
	if not terrain.rows_ready(stage):
		return "failed: the park never finished loading"
	terrain.finish_scatter(stage)
	game.presentation.park_props.finish()
	await _sites_stand()
	game.ctx.calm = true
	await _frames(30)
	return Parks.of(stage).map


func _sites_stand() -> void:
	for i in WAIT_TICKS:
		if game.world.activities.is_built():
			return
		await process_frame


# The way down from the last start and the shop hold the game: both are over once it has run for a second.
func _play_runs() -> bool:
	game.flow.take_start_pick(0)
	paused = false
	var free := 0
	for i in WAIT_TICKS:
		if free >= 60 and game.launch_take.phase == 0:
			return true
		await process_frame
		free = 0 if paused else free + 1
	return false


func _climb(row: PackedStringArray, terrain) -> String:
	if not await _play_runs():
		return "failed: the game stays paused"
	var map = terrain.map_for(stage)
	var foot: Array = map.park.exit.river.foot
	var at := Vector3(foot[0] + row[0].to_float(), 0.0, foot[2] - 2.0)
	at.y = terrain.height(at.x, at.z) + 0.95
	await _place(at, Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row[2].to_float())), SETTLE, -0.2)
	if not hud:
		_hide_overlay()
	game.player.body().freeze = false
	game.player.reset_to(at, Vector3.BACK * row[1].to_float())
	game.flow.unseal()
	game.build.gates.close()
	game.events.reward_chosen.emit("")
	var hz := Engine.physics_ticks_per_second
	var due := row[3].to_float()
	var names := PackedStringArray()
	for tick in hz * 16:
		await physics_frame
		paused = false
		if game.run.stage != stage or names.size() >= row[5].to_int():
			break
		if float(tick) / hz < due:
			continue
		due += row[4].to_float()
		await RenderingServer.frame_post_draw
		var id := "climb%02d%s" % [views, String.chr(97 + names.size())]
		root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
		names.append("%s.jpg %.1f s %s %.0f m/s" % [id, float(tick) / hz, game.player.shown_position().round(), game.player.state.velocity.length()])
	views += 1
	if game.run.stage == stage:
		game.player.body().freeze = true
	stage = game.run.stage
	return "\n".join(names)


# The ball is let go at `velocity` and the game's own camera follows it, so the pictures show what a rider sees.
func _roll_past(title: String, point: Vector3, velocity: Vector3, row: PackedStringArray, model) -> String:
	await _place(point, _flat(velocity), SETTLE, -0.2)
	if not hud:
		_hide_overlay()
	game.player.body().freeze = false
	game.player.reset_to(point, velocity)
	var shots := row[0].to_int() if row.size() > 0 else 4
	var gap := row[1].to_int() if row.size() > 1 else 20
	var names := PackedStringArray()
	for n in shots:
		for i in gap:
			await physics_frame
			if model != null:
				model.step(1.0 / Engine.physics_ticks_per_second, game.player.ball_position(), game.player.state.velocity)
		await RenderingServer.frame_post_draw
		var id := "%s%02d%s" % [title, views, String.chr(97 + n)]
		root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.96)
		names.append("%s.jpg %.0f m/s" % [id, game.player.state.velocity.length()])
	views += 1
	game.player.body().freeze = true
	return ", ".join(names)


# A frustum offset moves every pixel by the same amount at every depth, so a
# steady picture only slides. The world's clock and the shaders stand still.
func _probe(id: String, shifts: bool, steps: bool, point: Vector3, terrain) -> void:
	var lens: Camera3D = game.camera.cam
	var probe := Camera3D.new()
	probe.environment = lens.environment
	probe.attributes = lens.attributes
	probe.cull_mask = lens.cull_mask
	root.add_child(probe)
	probe.global_transform = lens.get_camera_transform()
	var height := 2.0 * lens.near * tan(deg_to_rad(lens.fov) * 0.5)
	Engine.time_scale = 0.0
	paused = true
	probe.current = true
	var home := probe.global_transform
	rays[id] = [home, lens.fov]
	for i in (SHIFTS.size() if shifts else 1):
		probe.set_frustum(height, SHIFTS[i] * height / root.size.y, lens.near, lens.far)
		await _save_probe("%s-shift%d" % [id, i])
	if steps:
		probe.set_frustum(height, Vector2.ZERO, lens.near, lens.far)
		var ahead := _flat(-home.basis.z).normalized()
		for axis in ["side", "forward"]:
			for mm in [1, 2]:
				probe.position = home.origin + (home.basis.x if axis == "side" else ahead) * mm * 0.001
				await _save_probe("%s-%s%d" % [id, axis, mm])
		# Start above the ball so the camera never travels through its shell.
		var clearance := maxf(2.5, home.origin.y - terrain.height(home.origin.x, home.origin.z))
		for i in 61:
			var eye := point + ahead * (i * 0.5)
			eye.y = terrain.height(eye.x, eye.z) + clearance
			probe.position = eye
			var key := "%s-step%d" % [id, i]
			rays[key] = [probe.global_transform, lens.fov]
			await _save_probe(key)
	lens.current = true
	probe.queue_free()
	paused = false
	Engine.time_scale = 1.0


func _save_probe(key: String) -> void:
	for frame in 3:
		await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(out.path_join(key + ".png")) != OK:
		_fail("cannot write " + key)


func _what(pixel: Vector2, terrain, key: String) -> String:
	var lens: Camera3D = game.camera.cam
	var from := lens.project_ray_origin(pixel)
	var along := lens.project_ray_normal(pixel)
	if not key.is_empty():
		# Use the stored pose, even after looking elsewhere. A pixel refers to its centre.
		var pose: Transform3D = rays[key][0]
		var offset := (pixel + Vector2(0.5, 0.5) - Vector2(root.size) * 0.5) * (2.0 * tan(deg_to_rad(rays[key][1]) * 0.5) / root.size.y)
		from = pose.origin
		along = pose.basis * Vector3(offset.x, -offset.y, -1.0).normalized()
	var found: Array[Array] = []
	# A lens that is in the rock looks out of it first.
	var outside: bool = from.y > terrain.height(from.x, from.z)
	for metre in range(1, 1600):
		var point := from + along * metre
		if point.y >= terrain.height(point.x, point.z):
			outside = true
		elif outside:
			found.append([float(metre), "the ground"])
			break
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or node.layers & lens.cull_mask == 0:
			continue
		var mesh: Mesh = node.get("mesh")
		var places: Array[Transform3D] = [node.global_transform]
		if node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
			places.clear()
			var visible: int = node.multimesh.visible_instance_count
			for i in (node.multimesh.instance_count if visible < 0 else visible):
				places.append(node.global_transform * node.multimesh.get_instance_transform(i))
		if mesh == null:
			continue
		var solid: TriangleMesh = null
		for place in places:
			# Pools also hide spare instances by scaling them to zero.
			if place.basis.determinant() == 0.0:
				continue
			var back := place.affine_inverse()
			var start := back * from
			var aim := (back.basis * along).normalized()
			if mesh.get_aabb().intersects_ray(start, aim) == null:
				continue
			if solid == null:
				solid = mesh.generate_triangle_mesh()
			var hit := solid.intersect_ray(start, aim) if solid != null else {}
			if hit.is_empty():
				continue
			var far := from.distance_to(place * hit.position)
			if far < node.visibility_range_begin or (node.visibility_range_end > 0.0 and far > node.visibility_range_end):
				continue
			var paint: Material = node.material_override if node.material_override != null else mesh.surface_get_material(0)
			var paint_name := "no material" if paint == null else paint.resource_path.get_file() if not paint.resource_path.is_empty() else paint.resource_name
			if paint is ShaderMaterial and paint.shader != null:
				paint_name += " " + paint.shader.resource_path.get_file()
			found.append([far, "%s, mesh %s, %s" % [root.get_path_to(node), mesh.resource_path.get_file() if not mesh.resource_path.is_empty() else mesh.resource_name, paint_name]])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return "\n".join(found.slice(0, 5).map(func(row): return "%.1f m  %s" % row))


# Rolls the ball from one place through others at a steady pace and draws every second picture of 60 a second. `at`
# strikes a console line at a second of the ride. The camera turns with the road the way a player turns it.
#   ride <name> <seconds> <speed> <x> <z> <x> <z>... [at=<second>:<console command>]
func _ride(row: PackedStringArray, terrain) -> String:
	var name := row[0]
	var seconds := row[1].to_float()
	var pace := row[2].to_float()
	var road := PackedVector2Array()
	var cues := []
	var i := 3
	while i < row.size():
		if row[i].begins_with("at="):
			var cue := row[i].trim_prefix("at=")
			cues.append([cue.get_slice(":", 0).to_float(), cue.get_slice(":", 1).replace("_", " ")])
			i += 1
		else:
			road.append(Vector2(row[i].to_float(), row[i + 1].to_float()))
			i += 2
	_go_on()
	var start := road[0]
	var ahead := Vector3(road[1].x - start.x, 0.0, road[1].y - start.y).normalized()
	await _place(Vector3(start.x, terrain.height(start.x, start.y) + 1.0, start.y), ahead, SETTLE, -0.2)
	_hide_overlay()
	game.player.body().freeze = false
	game.player.set_velocity_now(ahead * pace)
	DirAccess.make_dir_recursive_absolute(out.path_join(name))
	var source := Intent.Scripted.new()
	game.player.source = source
	var goal := 1
	var log := []
	# The ball's own ticks are the clock, so a slow picture leaves a gap and never slows the ball in the notes.
	var began := Engine.get_physics_frames()
	var clock := 0.0
	var pictures := 0
	while clock < seconds:
		var now := float(Engine.get_physics_frames() - began) / Engine.physics_ticks_per_second
		var passed := now - clock
		clock = now
		# A card that opens on the way holds the whole game: the ball would hang in every picture that follows.
		if paused:
			_go_on()
			_hide_overlay()
		var at: Vector3 = game.player.shown_position()
		if goal < road.size() - 1 and Vector2(at.x, at.z).distance_to(road[goal]) < maxf(6.0, pace * 0.4):
			goal += 1
		var way := Vector3(road[goal].x - at.x, 0.0, road[goal].y - at.z).normalized()
		var wanted := atan2(-way.x, -way.z)
		game.camera.yaw = lerp_angle(game.camera.yaw, wanted, 1.0 - exp(-3.0 * passed))
		var side: Basis = game.camera.yaw_basis()
		var speed: float = game.player.planar_velocity().length()
		source.hold = {"move": Vector2(way.dot(side.x), -way.dot(side.z)) if speed < pace else Vector2.ZERO}
		for cue in cues:
			if cue[0] >= 0.0 and clock >= cue[0]:
				cue[0] = -1.0
				_console(cue[1])
		await RenderingServer.frame_post_draw
		if clock * 30.0 >= pictures:
			root.get_texture().get_image().save_jpg(out.path_join("%s/%04d.jpg" % [name, pictures]), 0.9)
			log.append("%04d  %.2f s  %.1f %.1f %.1f  %.1f m/s" % [pictures, clock, at.x, at.y, at.z, speed])
			pictures += 1
	game.player.body().freeze = true
	var file := FileAccess.open(out.path_join(name + ".txt"), FileAccess.WRITE)
	file.store_string("\n".join(log))
	return "%s: %d pictures" % [name, pictures]


func _console(line: String) -> String:
	var word := line.get_slice(" ", 0)
	var rest := line.get_slice(" ", 1)
	match word:
		"beat":
			game.ctx.deep_beat.fall("look", game.player.shown_position())
		"time":
			# "time 0" holds a wake or a ring still, so its cost can be measured.
			Engine.time_scale = rest.to_float()
		"mirror":
			root.find_child("StillLake", true, false).mirror_by(rest)
	return line
