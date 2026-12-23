extends SceneTree

# The boxes Brindle's ship reports for placing marks beside it cover everything of it that is drawn. The
# oracle is the loaded model's own meshes (every visible one but the magnets and caps, which are strike
# pieces of their own), projected here, from the side and with the ship turned 45 degrees.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const BossModel := preload("res://src/boss/boss_model.gd")

# Close enough that the 5 m above the placeholder box is taller on screen than a word.
const CAM_M := 26.0

var t := T.new("player_fx_brindle_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	for _i in 30:
		await process_frame
	# Brindle's arrival row puts a caption and a close-up panel on screen for a game-time span, and how much of it
	# has played by a frame count depends on the machine's load. The tries below ask for clear screen, so no row
	# is showing: stop it, as a screen change does. (Waiting for it to end instead runs on into the fight's first
	# attacks, whose warnings are also game-time driven.)
	_game.presentation.flourish.stop_all()
	for _i in 2:
		await process_frame
	# The boss walks the ship along its route every frame (requisition.move_to), by game time, so how far it has
	# gone when the tries start depends on the machine's load, and so do the hull's screen rects. Hold it still.
	_game.boss.process_mode = Node.PROCESS_MODE_DISABLED
	var fx = _game.presentation.player_fx
	var ship: Node3D = _game.boss.ship
	var cam: Camera3D = _game.camera.cam
	t.check("Brindle's model loaded over the primitives", ship.model != null)
	# The intro arcs the model over the rim on a tween bound to it (flourish_cues._rise), by game time, so under load
	# the tries met the hull up to 2 m along that arc. Stop the model processing, which pauses the tween, and stand
	# it where the arc lands.
	ship.model.process_mode = Node.PROCESS_MODE_DISABLED
	ship.model.position = Vector3.ZERO
	# The idle roll loops on game time, so the hull's screen rects (and the room beside them) shift by a few dozen
	# pixels with how far the clip has run when the tries start. Hold it at its first frame.
	var idle := BossModel.player_of(ship.model)
	if idle != null:
		# Under load the fight has reached its next clip by now, whose first frame poses the hull elsewhere, so put
		# the idle roll back with no blend before holding it.
		idle.play("idle_roll", 0.0)
		idle.seek(0.0, true)
		idle.speed_scale = 0.0
	_game.player.set_frozen(true)
	var meshes: Array[MeshInstance3D] = []
	for m in ship.model.find_children("*", "MeshInstance3D", true, false):
		if m.layers != 0 and m.is_visible_in_tree() and m.get_aabb().size != Vector3.ZERO and not String(m.name).begins_with("Magnet") and not String(m.name).begins_with("Cap") \
				and not (m.get_parent() is Node3D and String(m.get_parent().name).begins_with("Cap")):
			meshes.append(m)
	t.check("the oracle holds the model's body meshes", meshes.size() >= 20, "%d meshes" % meshes.size())
	var base_xf: Transform3D = ship.global_transform
	# The reported boxes cover the drawn body: every on-screen corner of every oracle mesh lies inside one of
	# the rects the hull piece reports, from the side camera and with the ship turned 45 degrees.
	var uncovered := ""
	for yaw in [0.0, 45.0]:
		ship.global_transform = Transform3D(base_xf.basis.rotated(Vector3.UP, deg_to_rad(yaw)), base_xf.origin)
		cam.global_position = ship.to_global(Vector3(CAM_M, 8.0, 3.0))
		cam.look_at(ship.to_global(Vector3(0.0, 4.0, 0.0)), Vector3.UP)
		var reported := PlayerFx.foe_rects(ship.hull, cam)
		for m in meshes:
			var mb := m.get_aabb()
			for c in 8:
				var corner: Vector3 = m.global_transform * (mb.position + mb.size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1))
				if cam.is_position_behind(corner):
					continue
				var px := cam.unproject_position(corner)
				if not cam.get_viewport().get_visible_rect().has_point(px):
					continue
				if not reported.any(func(r: Rect2): return r.grow(2.0).has_point(px)) and uncovered == "":
					uncovered = "yaw %d mesh %s corner %s" % [yaw, m.name, px]
	t.check("the boxes the hull piece reports cover every corner of every body mesh on screen", uncovered == "" and not PlayerFx.foe_rects(ship.hull, cam).is_empty(), uncovered)
	ship.global_transform = base_xf
	quit(t.verdict())
