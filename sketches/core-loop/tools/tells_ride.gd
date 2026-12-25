extends "res://tools/tells_stills.gd"

# The cable from the camp's engine to the rake, in the Dam. With --ride the ball rides from above the camp through its engine and on
# under the rake, seen by the game's own camera; without it, stills of the cable whole, going dark and dark.
# --chalk shows the chalk line from the road, --cost measures what the scarf, the cable and the chalk take of a frame.
# --scarf shows the freed pilot's scarf on the locked, opened and rammed cage.
# --lane rides down the middle of the road instead, and a shot breaks the engine as the ball comes near.
# --places rides down the middle of the road past the cage, already opened, and the camp, still standing.
# --night takes the Dam's night shift, --mps=N the ride's speed.
const ShiftVariants := preload("res://src/core/shift_variants.gd")

const EYES := {
	"road": [Vector2(126, -292), 5.0, Vector2(106, -236), 3.0],
	"side": [Vector2(122, -262), 5.0, Vector2(103, -230), 5.0],
	"close": [Vector2(110, -243), 2.6, Vector2(104, -233), 0.0],
	"tear": [Vector2(116, -252), 4.0, Vector2(110, -258), 0.0],
	"high": [Vector2(134, -262), 26.0, Vector2(108, -242), 0.0],
	"wall_5": [Vector2(111.2, -237), 12.0, Vector2(106.6, -234), 0.0],
	"wall_20": [Vector2(125, -243), 8.0, Vector2(106.6, -234), 0.0],
	"wall_40": [Vector2(128, -268), 4.0, Vector2(106.6, -234), 0.0],
}


const CHALK_EYES := {
	"start": [Vector2(127, -300), 5.0, Vector2(112, -266), 0.0],
	"road": [Vector2(121, -284), 5.0, Vector2(104, -260), 0.0],
	"bend": [Vector2(108, -262), 5.0, Vector2(88, -266), 0.0],
	"ramp": [Vector2(92, -256), 6.0, Vector2(74, -282), 0.0],
	"end": [Vector2(64, -290), 5.0, Vector2(30, -272), 0.0],
	"above": [Vector2(110, -240), 34.0, Vector2(80, -275), 0.0],
}
const SCARF_EYES := {
	"near": [Vector2(136, -321), 2.5, Vector2(142, -315), 1.6],
	"road": [Vector2(127, -336), 4.0, Vector2(142, -315), 1.6],
}
const COST_FRAMES := 10
const COST_TURNS := 80


func _said(key: String, other: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			return arg.get_slice("=", 1)
	return other


func _wait(ticks: int) -> void:
	if OS.get_cmdline_user_args().has("--night") and _game.flow.in_play() and not ShiftVariants.has(_game.run, ShiftVariants.DAM_NIGHT_SHIFT):
		_game.run.extra[ShiftVariants.RUN_KEY] = [ShiftVariants.DAM_NIGHT_SHIFT]
		_game.ctx.calm = false
		_game.flow.enter_stage(1, Vector3.ZERO, false)
		while not _game.world.activities.is_built():
			await process_frame
		_game.ctx.calm = true
	await super(ticks)


func _vista(name: String, turn: String) -> void:
	if name != "vista_rake" or turn != "a":
		return
	var rake = root.find_children("Rake_headrace_rake", "", true, false)[0]
	var line: MeshInstance3D = rake.feed()
	var lamp := "green"
	print("TELLS cable %.1f m, power %s" % [line.long_m(), rake.has_power()])
	if OS.get_cmdline_user_args().has("--chalk"):
		for eye: String in CHALK_EYES:
			var spot: Array = CHALK_EYES[eye]
			await _shot(_on_ground(spot[0], spot[1]), _on_ground(spot[2], spot[3]), "chalk_" + eye)
		return
	if OS.get_cmdline_user_args().has("--scarf"):
		await _scarf_stills()
		return
	if OS.get_cmdline_user_args().has("--cost"):
		await _costs(line)
		return
	if OS.get_cmdline_user_args().has("--ride"):
		await _ride(rake)
		return
	await _all(lamp + "_whole")
	_finish("piece:activity_camp_domes_camp")
	await _wait(int(0.4 * Engine.physics_ticks_per_second))
	print("TELLS dark %.1f of %.1f" % [line.dark_m(), line.long_m()])
	await _wait(300)
	await _all(lamp + "_dark")


# Each thing shown and hidden in turn from an eye that has it large in the picture.
func _costs(line: Node3D) -> void:
	_finish("cage:rivet")
	await _wait(200)
	var chalk: Array = root.find_children("*", "Decal", true, false).filter(func(mark: Decal) -> bool:
		return mark.texture_albedo != null and "wall_line_" in mark.texture_albedo.resource_path)
	var things := {
		"scarf": [root.find_children("KeeperScarf", "", true, false), Vector2(136, -322), Vector2(142, -316), 2.0],
		"cable": [[line], Vector2(122, -262), Vector2(103, -230), 5.0],
		"chalk": [chalk, Vector2(108, -262), Vector2(88, -266), 0.0],
	}
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for thing: String in things:
		var row: Array = things[thing]
		await _shot(_on_ground(row[1], 5.0), _on_ground(row[2], row[3]), "cost_" + thing)
		# Shown and hidden in short blocks by turns, so that what else the graphics card does falls on both alike. The first frames of a
		# block still report the block before. The same with nothing hidden shows how large the noise is.
		for hide: bool in [true, false]:
			var low := {true: [], false: []}
			for turn in COST_TURNS * 2:
				var shown := turn % 2 == 0
				for node: Node3D in row[0]:
					node.visible = shown or not hide
				var block := []
				for i in COST_FRAMES:
					await RenderingServer.frame_post_draw
					if i >= 4:
						block.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
				low[shown].append(block.min())
			var apart := range(COST_TURNS).map(func(i: int) -> float: return low[true][i] - low[false][i])
			for list: Array in [apart, low[true], low[false]]:
				list.sort()
			var quarter := COST_TURNS / 4
			print("COST %s nodes %d %s: middle of differences %.3f ms (quarters %.3f to %.3f), lowest shown %.3f hidden %.3f, lower quarter shown %.3f hidden %.3f" % [thing, row[0].size(), "hidden by turns" if hide else "nothing hidden", apart[COST_TURNS / 2], apart[quarter], apart[-quarter], low[true][0], low[false][0], low[true][quarter], low[false][quarter]])


# The freed pilot's scarf on the opened cage, and on the same cage once a ball has rammed it.
func _scarf_stills() -> void:
	for state: String in ["locked", "opened", "rammed"]:
		if state == "opened":
			_finish("cage:rivet")
		elif state == "rammed":
			_game.world.rescue.cage("rivet")._break_apart(Vector3.BACK, 24.0, Vector3(0.0, 0.0, -4.0))
		await _wait(240)
		for eye: String in SCARF_EYES:
			var row: Array = SCARF_EYES[eye]
			await _shot(_on_ground(row[0], row[1]), _on_ground(row[2], row[3]), "scarf_%s_%s" % [state, eye])


func _all(label: String) -> void:
	for eye: String in EYES:
		var row: Array = EYES[eye]
		await _shot(_on_ground(row[0], row[1]), _on_ground(row[2], row[3]), "%s_%s" % [eye, label])


# The ball rolls on the engine, breaks it, and rolls on down the road. Nothing steers it but the held stick.
func _ride(rake) -> void:
	_game.ctx.calm = false
	var mps := float(_said("mps", "24"))
	var lane := OS.get_cmdline_user_args().has("--lane")
	var places := OS.get_cmdline_user_args().has("--places")
	if places:
		_finish("cage:rivet")
		await _wait(200)
	var from := Vector2(127, -385) if places else Vector2(127, -330) if lane else Vector2(119, -330)
	var way := Vector2(0, 1) if lane or places else (Vector2(114, -262) - from).normalized()
	_game.camera.snap(Vector3(way.x, 0.0, way.y))
	_game.player.body().freeze = false
	_game.player.reset_to(_on_ground(from, 1.2), Vector3(way.x, 0.0, way.y) * mps)
	_game.player.source.hold = {"move": Vector2(0, 1)}
	var was := ""
	for i in 9 * Engine.physics_ticks_per_second:
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		if lane and ball.z > -285.0 and not _finished("piece:activity_camp_domes_camp"):
			_finish("piece:activity_camp_domes_camp")
		var now := "engine %s power %s phase %d" % [_finished("piece:activity_camp_domes_camp"), rake.has_power(), rake.phase]
		if now != was or i % 45 == 0:
			print("TELLS %.2f s ball %s %.1f m/s dark %.0f load %s %s" % [i / float(Engine.physics_ticks_per_second), ball.snapped(Vector3.ONE * 0.1), _game.player.state.velocity.length(), rake.feed().dark_m(), rake.scrap_point().snapped(Vector3.ONE * 0.1), now])
			was = now
	quit()
