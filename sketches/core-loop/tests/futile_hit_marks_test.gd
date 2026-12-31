extends SceneTree
# guards: src/presentation/active_fx.gd _contact
# guards: src/combat/enemy.gd _paint_flash _too_big_to_repaint
# guards: src/presentation/dull_hit.gd _on_deflected
# guards: src/combat/struck_cream.gd paint
# guards: src/presentation/player_fx.gd _on_struck

# A blow that costs a machine nothing is shown none of what says a blow counted: no light, no mark of its own, no comic
# frame and no vanes leaping to it, whether they go up as the blow is judged or after it. The same machine shows them
# when it does count.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BallTuning := preload("res://src/movement/tuning.gd")

var _t := T.new("futile_hit_marks_test")
var _game
var _boss


# A script error stops _run where it stands and nothing else would end the run. Far past what the checks take.
const LIMIT_TICKS := 36000

var _ticks := 0


func _initialize() -> void:
	physics_frame.connect(func():
		_ticks += 1
		if _ticks == LIMIT_TICKS:
			_t.check("the test reached its end", false, "stopped after %d ticks" % _ticks)
			quit(_t.verdict()))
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
	var boss = _game.ctx.spawner.spawn_enemy("miniboss", _game.player.shown_position())
	boss.set_physics_process(false)
	# It is stood about by hand, and a solid body put down on the ball would strike it.
	boss.collision_layer = 0
	boss.collision_mask = 0
	_boss = boss
	# Every blow is strong enough to count.
	boss.plating = 0.0
	# A harpoon smash is not here: it hurts through its slam, and on its own it only throws up the ground's dust.
	var raised := {
		"a ram": func(): _game.ctx.spawner.strike(boss, "ram", 40.0),
		"a slam": func(): _game.ctx.spawner.strike(boss, "slam", 40.0),
		"a gun hit": func(): _game.ctx.spawner.strike(boss, "cannon", 40.0),
		"a blow on the beat": func(): _game.presentation.player_fx.on_beat_hit(boss, "ram"),
		"a leap arriving": func(): _game.presentation.vfx.landing_light(boss),
	}
	for how in raised:
		boss.hp = boss.max_hp
		var shown := await _shows(raised[how])
		_t.check("%s that counts is marked" % how, shown.lights > 0 or shown.marks > 0, str(shown))
		if how == "a gun hit":
			_t.check("a gun hit that counts starts the vanes", shown.vanes, str(shown))
	_stand_ahead()
	var hull := boss.find_child("MinibossHull", true, false) as MeshInstance3D
	var paint := hull.get_surface_override_material(0) as StandardMaterial3D
	var rest := paint.albedo_color
	boss.flash()
	var spot: Vector4 = hull.material_overlay.get_shader_parameter("spot") if hull.material_overlay != null else Vector4.ZERO
	_t.check("a painted hull keeps its colour and takes the cream as a layer round the place struck",
		paint.albedo_color.is_equal_approx(rest) and is_equal_approx(spot.w, boss.hit_cream_reach())
			and Vector3(spot.x, spot.y, spot.z).distance_to(boss.global_position) < boss.radius + boss.half_height,
		"%s %s" % [paint.albedo_color, spot])
	boss.set_physics_process(true)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	boss.set_physics_process(false)
	_t.check("the layer is gone once the hit is over", hull.material_overlay == null)
	await _keeps_its_paint()
	# A ram's bounce springs the pilot; its ring belongs to the ground, never upright in front of the ball.
	var vfx = _game.presentation.vfx
	var rings: int = vfx.spawned.get("landed", 0)
	vfx.anticipation_coil(boss.global_position, Vector3.BACK, 0.4)
	_t.eq("a bounce off a plate draws no ring in front of the ball", int(vfx.spawned.get("landed", 0)), rings)
	# A slope: ground, but not the floor the ball rolls on, so no landing ring of its own stands in for this one.
	vfx.anticipation_coil(boss.global_position, Vector3(0.6, 0.8, 0.0), 0.4)
	_t.check("a bounce off a slope still draws it", int(vfx.spawned.get("landed", 0)) > rings)
	boss.enter_phase(2)
	for how in raised:
		var shown := await _shows(raised[how])
		_t.eq("%s while it turns: no light, mark or vanes" % how, shown,
			{"lights": 0, "marks": 0, "vanes": false})
	# The one answer of a hit that changes nothing, against the same hit that counts.
	for kind in ["ram", "slam", "cannon"]:
		boss.enter_phase(2)
		var no := await _answers(func(): _game.ctx.spawner.strike(boss, kind, 40.0))
		_t.check("%s while it turns: a puff, a scuff and the deflected sound" % kind,
			no.puffs == 1 and no.scuffs == 1 and no.cues.has("strike_deflected"), str(no))
		_t.check("%s while it turns: no hit sound, spark or sand square" % kind, not no.cues.has("enemy_struck")
			and not no.cues.has("hit_on_beat") and no.sparks == 0 and no.squares == 0, str(no))
	await _scrape_ends_with_its_machine()
	quit(_t.verdict())


# The scrape is drawn on the machine and is no part of it, and goes when the machine does.
func _scrape_ends_with_its_machine() -> void:
	var marks: Node = _game.presentation.dull_hit.marks
	marks.clear()
	var machine: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.player.shown_position() + Vector3(0.0, 0.0, 14.0))
	machine.set_physics_process(false)
	await process_frame
	var parts := machine.find_children("*", "", true, false).size()
	marks.stamp(machine, machine.global_position, Vector3.BACK)
	_t.eq("a scrape adds no part to the machine", machine.find_children("*", "", true, false).size(), parts)
	var scrape: Node3D = marks.get_child(marks.get_child_count() - 1)
	var off := scrape.global_position - machine.global_position
	machine.global_position += Vector3(3.0, 0.0, 0.0)
	machine.reset_physics_interpolation()
	marks.step(0.0)
	_t.check("it goes where the machine goes", (scrape.global_position - machine.global_position).distance_to(off) < 0.01,
		"%s, was %s" % [scrape.global_position - machine.global_position, off])
	# As a crowd machine dies and is used again between two frames.
	machine.visible = false
	machine.visible = true
	_t.eq("it is gone when the machine was hidden and stands again", marks.scuffs(), 0)
	marks.stamp(machine, machine.global_position, Vector3.BACK)
	_t.eq("a machine used again can be scraped again", marks.scuffs(), 1)
	machine.free()
	marks.step(0.0)
	_t.eq("it is gone when the machine is freed", marks.scuffs(), 0)
	await process_frame
	_t.check("and nothing of it is left to draw", not is_instance_valid(scrape))


# What one blow sounded like and threw, on the frame it landed.
func _answers(blow: Callable) -> Dictionary:
	var presentation = _game.presentation
	await _shows(func(): pass)
	var audio = presentation.audio
	audio.cue_log.clear()
	var marks: Node = presentation.dull_hit.marks
	marks.clear()
	var squares: int = presentation.vfx.spawned.get("strike_deflected", 0)
	var sparks: int = presentation.machine_fx.moments.size()
	blow.call()
	return {"cues": audio.cue_log.map(func(cue): return cue[0]),
		"puffs": marks.puffs(), "scuffs": marks.scuffs(),
		"squares": int(presentation.vfx.spawned.get("strike_deflected", 0)) - squares,
		"sparks": presentation.machine_fx.moments.size() - sparks}


# A comic frame is drawn only round what the camera can see, and the camera turns while a test waits.
func _stand_ahead() -> void:
	var ahead: Vector3 = -_game.camera.cam.global_basis.z
	_boss.global_position = _game.player.shown_position() + Vector3(ahead.x, 0.0, ahead.z).normalized() * 6.0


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
	_stand_ahead()
	vfx.hit_light.clear()
	var vanes: Node = _game.presentation.panel_fx.find_child("InductionVanes", true, false)
	for leap in vanes.get_children().filter(func(child): return child.has_method("busy")):
		leap.clear()
	# A heavy ball, which gets the most light.
	player_fx.might = 1.0
	var marks: int = vfx.spawned.get("enemy_struck", 0)
	blow.call()
	# The vanes are told at once; with nothing fitted to leap from they are put away again on the next frame.
	var leaping := vanes.get_children().any(func(child): return child.has_method("busy") and child.busy())
	await process_frame
	return {"vanes": leaping, "lights": int(vfx.hit_light.live()), "marks": int(vfx.spawned.get("enemy_struck", 0)) - marks}

# The colour of every painted surface of a body.
func _paint_of(body: Node3D) -> Array:
	var out: Array = []
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for surface in (mesh.mesh.get_surface_count() if mesh.mesh != null else 0):
			var mat := mesh.get_active_material(surface) as BaseMaterial3D
			if mat != null:
				out.append(mat.albedo_color)
	return out


# The widest cream laid on any of this body's painted plates, in metres.
func _cream_reach_on(body: Node3D) -> float:
	var most := 0.0
	for plate: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var layer := plate.material_overlay as ShaderMaterial
		if layer != null and layer.get_shader_parameter("spot") != null:
			most = maxf(most, (layer.get_shader_parameter("spot") as Vector4).w)
	return most


# A Warden wears paint of its own, not its base colour: a hit leaves it, while it shows and after.
func _keeps_its_paint() -> void:
	var warden: Node3D = _game.ctx.spawner.spawn_enemy("warden", _game.player.shown_position() + Vector3(0.0, 0.0, 14.0))
	warden.collision_layer = 0
	warden.collision_mask = 0
	# Its painted body takes its own colour a few frames after it stands.
	for i in Engine.physics_ticks_per_second / 2:
		await physics_frame
	await process_frame
	var rest := _paint_of(warden)
	# Held still while it is read: its own ticks fade the light, and a busy machine runs many between two frames.
	warden.set_physics_process(false)
	warden.flash()
	# Its painted body follows the flash a frame later.
	for i in 3:
		await process_frame
	_t.check("a Warden's own paint stays while a hit shows on it", not rest.is_empty() and _paint_of(warden) == rest
		and warden.flash_amount() > 0.0)
	_t.check("the cream reaches round the ball that struck a Warden", _cream_reach_on(warden) >= BallTuning.RADIUS + 1.5)
	var small: Node3D = _game.ctx.spawner.spawn_enemy("chaser", warden.global_position + Vector3(8.0, 0.0, 0.0))
	_t.check("and a small machine's cream stays as small as it was", is_equal_approx(small.hit_cream_reach(), small.HIT_CREAM_M))
	small.queue_free()
	warden.set_physics_process(true)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	_t.check("and it has that paint once the hit is over", _paint_of(warden) == rest)
	warden.queue_free()
	await physics_frame
