extends SceneTree
# Two views at the rim of the Slag Bowl, each drawn twice from the same instant with the ball's back to the wall:
# a pillar of the crane rail (ball at 56 m) and an outlet housing (ball at 58 m). "before" gives the posts the
# plain paint and the narrow opening they had, "after" is the game as it is.
# godot --path sketches/core-loop --resolution 1280x720 --script res://tools/brindle_rim_pair.gd -- --out=<folder>
# Writes pillar-before.png, pillar-after.png, outlet-before.png and outlet-after.png.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Polar := preload("res://src/presentation/brindle_polar.gd")
const Dress := preload("res://src/presentation/arena_bowl_dress.gd")
const Props := preload("res://src/world/clear_view_props.gd")

const PITCH := 0.12

var _game
var _out := ""
var _hold := Vector3.INF


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if _out == "" or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("give a folder to write to: -- --out=<folder>")
		quit(2)
		return
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _hold.is_finite():
		_game.player.reset_to(_hold, Vector3.ZERO)
		_game.camera.pitch = PITCH
	return false


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	Harness.start_run(_game)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	_game.flow.enter_boss(Vector3(14, 0, 0))
	var boss = _game.ctx.boss
	var arena = boss.arena
	boss.set_physics_process(false)
	for i in 60:
		await process_frame
	var ship: Vector3 = boss.ship.global_position - arena.global_position
	var batches := [arena.find_child("Pillars", true, false), arena.find_child("OutletHousings", true, false)]
	var worn := batches.map(func(batch): return batch.material_override)
	var paint: Shader = Props.PAINT
	var code := paint.code
	for view in [["pillar", Polar.pillars(), 56.0], ["outlet", Dress.SlagBowlPhaseRim.outlets(), 58.0]]:
		# The post across the bowl from the ship, so that he stands in the picture.
		var post := Vector3.ZERO
		var facing := INF
		for pose: Transform3D in view[1]:
			var side := pose.origin.normalized().dot(ship.normalized())
			if side < facing:
				facing = side
				post = pose.origin
		_hold = arena.point_at(atan2(post.z, post.x), view[2], 1.05)
		_game.camera.snap((boss.ship.global_position - _hold).slide(Vector3.UP).normalized(), PITCH)
		for i in 20:
			await process_frame
		for step in ["after", "before"]:
			if step == "before":
				paint.code = code.replace("CHASE_LIP_INSET 1.8", "CHASE_LIP_INSET 0.4")
				for batch in batches:
					var plain := StandardMaterial3D.new()
					plain.albedo_color = Color("2c2e31")
					plain.roughness = 0.6
					batch.material_override = plain
			for i in 30:
				await process_frame
			var file := _out.path_join("%s-%s.png" % [view[0], step])
			root.get_texture().get_image().save_png(file)
			var lens := root.get_viewport().get_camera_3d()
			print("PAIR %s %s: lens %.1f m from the middle, ship at %s, ball at %s" % [view[0], step, arena.radius_of(lens.global_position),
				lens.unproject_position(boss.ship.global_position).round(), lens.unproject_position(_hold).round()])
		paint.code = code
		for i in 2:
			batches[i].material_override = worn[i]
	quit(0)
