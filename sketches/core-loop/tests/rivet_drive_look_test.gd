extends "res://tests/rivet_cutter_look_test.gd"

# What Rivet's Juggernaut Drive draws, over a whole ride and from several lenses: never more than COVER_LIMIT of the
# picture, nothing between the lens and the ball, the landing ring where the landing reaches, and nothing left over.
# The hit volumes painted as solids must turn the measure red; `--plant-solid-drive` adds
# the ram's to the whole run.

const Telegraph := preload("res://src/combat/telegraph.gd")
const DriveHeat := preload("res://src/combat/drive_heat.gd")

const RIDE := 2.4
const STEP := 1.0 / 20.0


func _initialize() -> void:
	_t = T.new("rivet_drive_look_test")
	_expected_checks = 17
	_plant = T.plant_active("--plant-solid-drive")
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	await _boot()
	_lens = Camera3D.new()
	root.add_child(_lens)
	_lens.make_current()
	_kit.heat.ball_at = func(): return _ball
	await _ride_seen()
	await _ring_reach()
	await _pressure_stops()
	await _calm_ride()
	MotionPrefs.reset_for_tests()
	_lens.free()
	_finish()


func _view() -> Node3D:
	return _kit.heat


func _planted_layer() -> String:
	return "rivet_ram"


func _aim_along(at: Vector3) -> void:
	_aim_from(at, Vector3.RIGHT)


func _ride_seen() -> void:
	await _fresh()
	_piece("juggernaut_drive")
	_hold_steps()
	var start: Vector3 = _player.ball_position()
	var worst := 0.0
	var worst_at := ""
	var least := 1.0
	var solid := 0.0
	var over_ball := 0
	var red := 0.0
	var beat := 0
	var landed := false
	var most := 0
	var t := 0.0
	while t < RIDE + DriveHeat.TORN_LIFE + 0.3:
		_ball = start + Vector3.RIGHT * SPEED * minf(t, RIDE)
		_aim_along(_ball)
		if t < RIDE:
			_kit.drive_step(_ball)
			if t >= BEAT * (beat + 1):
				beat += 1
				_kit.tech("juggernaut_drive", beat, _ball, Vector3.RIGHT, 1.0)
		elif not landed:
			landed = true
			_kit.landing("juggernaut_drive", _ball, 1.0, 1.0)
		_kit.heat.advance(STEP)
		most = maxi(most, _corners().size())
		for name in LENSES:
			_look_from(name)
			_kit.heat.advance(0.0)
			var share := _covered(_drawn())
			if t > 0.4 and t < RIDE:
				least = minf(least, share)
			if share > worst:
				worst = share
				worst_at = "%s at %.2f s" % [name, t]
			over_ball = maxi(over_ball, _over_ball())
			red = maxf(red, _reddest())
			if beat == 3 and _kit.heat.shapes.has("rivet_ram") and _kit.heat.shapes.has("rivet_wave"):
				solid = maxf(solid, _covered(_solid(_kit.heat.shapes["rivet_ram"]) + _solid(_kit.heat.shapes["rivet_wave"])))
		t += STEP
	_t.check("the ride holds a small share of the picture", worst <= COVER_LIMIT, "%.1f%% %s, limit %.0f%%" % [worst * 100.0, worst_at, COVER_LIMIT * 100.0])
	_t.check("the ride is seen from every lens all the way", least > 0.003, "least %.2f%%" % (least * 100.0))
	_t.eq("nothing of it lies between the lens and the ball", over_ball, 0)
	_t.check("white to pale gold, never red or orange; thrown ground is dark", red < 0.2, "%.2f more red than green" % red)
	_t.check("the hit volumes painted solid turn the measure red", solid > COVER_LIMIT, "%.1f%%" % (solid * 100.0))
	_t.check("gone when the ride is over", not _kit.heat.lit() and _mesh().get_surface_count() == 0)
	_t.check("the ride never piles up", most < 12000, "%d corners" % most)
	_t.check("at most three flashes a second", _kit.heat.flashes >= 1 and _kit.heat.flashes <= ceili(RIDE / FlashGuard.MIN_PERIOD) + 1, "%d flashes in %.1f s" % [_kit.heat.flashes, RIDE])


# The ring runs out to the landing's reach ahead and to its inner ring behind, low on the ground, and stops at a wall.
func _ring_reach() -> void:
	var open := await _landed()
	var reach: float = _kit.breach_reach()
	_t.check("the landing ring reaches as far as the landing", absf(open["ahead"] - reach) < 0.6, "%.1f of %.1f m" % [open["ahead"], reach])
	_t.check("and only its inner ring behind", absf(open["behind"] - Weapons.BREACH_INNER) < 0.6, "%.1f of %.1f m" % [open["behind"], Weapons.BREACH_INNER])
	_t.check("the ring stays low", open["high"] < 0.8, "%.2f m over the ground" % open["high"])
	var mark: Node3D = Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.INSTANT, _ball + Vector3.RIGHT * reach, 4.0)
	var marked := await _landed()
	var nearest := INF
	for v in _corners():
		nearest = minf(nearest, Vector2(v.x - mark.center.x, v.z - mark.center.z).length())
	_t.check("the ring leaves a danger mark free and is drawn beside it", nearest > 4.0 and nearest < 6.0 and marked["behind"] > 2.0, "light %.1f m from the middle of a 4 m mark" % nearest)
	mark.free()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 30.0, 60.0)
	collision.shape = box
	wall.add_child(collision)
	_game.add_child(wall)
	wall.global_position = _player.ball_position() + Vector3.RIGHT * 5.0
	var walled := await _landed()
	_t.check("a wall stops the ring where it stops the landing", walled["ahead"] > 4.2 and walled["ahead"] < 5.2, "%.1f m" % walled["ahead"])
	wall.queue_free()
	await physics_frame


# Thrown ground flies on, so only the ring's own light is measured: with reduced motion nothing is thrown.
func _landed() -> Dictionary:
	await _fresh()
	await physics_frame
	await physics_frame
	_piece("juggernaut_drive")
	_hold_steps()
	_ball = _player.ball_position()
	_look_from("high")
	_aim_along(_ball)
	MotionPrefs.reduced_motion = true
	_kit.landing("juggernaut_drive", _ball, 1.0, 1.0)
	_kit.heat.advance(0.01)
	MotionPrefs.reduced_motion = false
	var ground: float = _combat.floor_at(_ball).y
	var out := {"ahead": 0.0, "behind": 0.0, "high": 0.0}
	for v in _corners():
		var off: Vector3 = v - _ball
		out["ahead"] = maxf(out["ahead"], off.x)
		out["behind"] = maxf(out["behind"], -off.x)
		out["high"] = maxf(out["high"], v.y - ground)
	return out


func _pressure_stops() -> void:
	await _fresh()
	_piece("juggernaut_drive")
	_hold_steps()
	_ball = _player.ball_position()
	_look_from("beside")
	_aim_along(_ball)
	for i in 6:
		_kit.drive_step(_ball)
		_kit.heat.advance(STEP)
	var pressed := _corners().size()
	for i in 8:
		_kit.heat.advance(STEP)
	_t.check("the pressure lets go of the ball soon after the ride", pressed > 500 and _corners().size() < pressed / 4, "%d then %d corners" % [pressed, _corners().size()])


# With reduced motion the heat stands still on the shell and no ground is thrown.
func _calm_ride() -> void:
	await _fresh()
	_piece("juggernaut_drive")
	_hold_steps()
	MotionPrefs.reduced_motion = true
	_ball = _player.ball_position()
	_look_from("beside")
	_aim_along(_ball)
	for i in 6:
		_kit.drive_step(_ball)
		_kit.heat.advance(STEP)
	var first := _colors_drawn()
	_kit.drive_step(_ball)
	_kit.heat.advance(0.03)
	_t.check("with reduced motion the heat stands still", not first.is_empty() and first == _colors_drawn())
	_kit.tech("juggernaut_drive", 1, _ball, Vector3.RIGHT, 1.0)
	_t.eq("and no ground is thrown", _kit.heat.thrown(), 0)


func _colors_drawn() -> PackedColorArray:
	return _mesh().surface_get_arrays(0)[Mesh.ARRAY_COLOR] if _mesh().get_surface_count() > 0 else PackedColorArray()
