extends SceneTree

# A blow that costs a machine nothing is shown none of what says a blow counted: no ring, no mark of its own, no comic
# frame and no vanes leaping to it, whether they go up as the blow is judged or after it. The same machine shows them
# when it does count.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

var _t := T.new("futile_hit_marks_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# No hit pause: it would slow the clocks the effects count their gaps by.
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	# Ahead of the camera: a comic frame is drawn only round what it can see.
	var ahead: Vector3 = -_game.camera.cam.global_basis.z
	var boss = _game.ctx.spawner.spawn_enemy("miniboss",
		_game.player.shown_position() + Vector3(ahead.x, 0.0, ahead.z).normalized() * 6.0)
	boss.set_physics_process(false)
	# Every blow is strong enough to count.
	boss.plating = 0.0
	var raised := {
		"a ram": func(): _game.ctx.spawner.strike(boss, "ram", 40.0),
		"a slam": func(): _game.ctx.spawner.strike(boss, "slam", 40.0),
		"a gun hit": func(): _game.ctx.spawner.strike(boss, "cannon", 40.0),
		"a blow on the beat": func(): _game.presentation.player_fx.on_beat_hit(boss, "ram"),
		"a harpoon smash": func(): _game.events.harpoon_smashed.emit(boss, boss.global_position, 40.0),
		"a leap arriving": func(): _game.presentation.vfx.landing_ring(boss),
	}
	for how in raised:
		boss.hp = boss.max_hp
		var shown := await _shows(raised[how])
		_t.check("%s that counts is marked" % how, shown.rings > 0 or shown.frames > 0, str(shown))
		if how == "a gun hit":
			_t.check("a gun hit that counts starts the vanes", shown.vanes, str(shown))
		elif how in ["a ram", "a slam", "a harpoon smash"]:
			_t.check("%s that counts draws the comic frame" % how, shown.frames == 1, str(shown))
	boss.enter_phase(2)
	for how in raised:
		var shown := await _shows(raised[how])
		_t.eq("%s while it turns: no ring, mark, comic frame or vanes" % how, shown,
			{"rings": 0, "marks": 0, "frames": 0, "vanes": false})
	quit(_t.verdict())


# What one blow put up, once it has had a frame to arrive.
func _shows(blow: Callable) -> Dictionary:
	var vfx = _game.presentation.vfx
	var player_fx = _game.presentation.player_fx
	# Past every effect's own gap, in game time: the comic frame's is 0.6 s.
	var left := 1.5
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()
	await process_frame
	vfx.hit_ring.clear()
	var vanes: Node = _game.presentation.panel_fx.find_child("InductionVanes", true, false)
	for leap in vanes.get_children().filter(func(child): return child.has_method("busy")):
		leap.clear()
	# A heavy ball, which is when a blow gets the comic frame.
	player_fx.might = 1.0
	var marks: int = vfx.spawned.get("enemy_struck", 0)
	var frames: int = player_fx.spawned.get("impact_frame", 0)
	blow.call()
	# The vanes are told at once; with nothing fitted to leap from they are put away again on the next frame.
	var leaping := vanes.get_children().any(func(child): return child.has_method("busy") and child.busy())
	await process_frame
	return {"vanes": leaping, "rings": vfx.hit_ring.count(), "marks": int(vfx.spawned.get("enemy_struck", 0)) - marks,
		"frames": int(player_fx.spawned.get("impact_frame", 0)) - frames}
