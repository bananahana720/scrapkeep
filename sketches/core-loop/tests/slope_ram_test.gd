extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# A machine that lives never lifts the ball off a slope: up and down 12 and 22 degrees a graze and a straight ram leave it on
# the ground, with the share of its speed that it keeps on flat ground.
# A jump pressed in the last steps before the ball meets a machine always lifts the ball.
# Seen red by hand: before.slide(Vector3.UP) in _bounces_back() of player_ball.gd (the jumps, and the graze downhill), and
# normal in place of _level(normal) in _rebound() (the straight rams).

const SLOPES := [-22.0, -12.0, 12.0, 22.0]
const SLOPE_MPS := 26.0
# After a ram on a slope the ball may be off the ground for this long, and a graze leaves it this share of its speed.
const LOOSE_S := 0.1
const GRAZE_KEEPS := 0.8
# A light machine flies aside, and the ball goes on with this share at least. The others send it back.
const KINDS := ["chaser", "lobber", "ballast_heavy"]
const ROLLS_ON := 0.8
const JUMP_KEEPS := 0.85


func _suite() -> String:
	return "slope_ram_test"


func _all() -> void:
	# A ball that has grown by its kills is heavier than the ballast machine.
	_game.player.heft_of = func() -> float: return 1.0
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for degrees: float in SLOPES:
			await _on_slope(degrees, hz)
		for kind: String in KINDS:
			for steps in [1, 2]:
				await _jumps(kind, steps, hz)


# A long even slope high over the park. It rises along the ball's way, or falls.
func _slope(degrees: float) -> Node3D:
	var box := BoxShape3D.new()
	box.size = Vector3(64.0, 2.0, 80.0)
	return _solid(box, Transform3D(Basis(Vector3.LEFT, deg_to_rad(degrees)), _spot("open") + Vector3.UP * 100.0))


# The point `over` metres above the slope's face, x to the side and z along the ball's way.
func _on(slope: Node3D, x: float, z: float, over: float) -> Vector3:
	return slope.global_transform * Vector3(x, 1.0 + over, z)


func _on_slope(degrees: float, hz: int) -> void:
	var slope := _slope(degrees)
	for kind: String in KINDS:
		for deep: float in [DEEP_M[1], INF]:
			var enemy := _unhurt(kind, slope)
			for i in 2:
				await physics_frame
			var wide := 0.0
			if is_finite(deep):
				wide = 8.0
				while wide > 0.0 and not range(-12, 13).any(func(k: int) -> bool: return _reaches(enemy, _on(slope, -wide, 10.0 + k * 0.25, Tuning.RADIUS))):
					wide -= 0.02
				wide -= deep
			var way := slope.global_basis.z
			_game.player.reset_to(_on(slope, -wide, -4.0, Tuning.RADIUS + 0.02), way * SLOPE_MPS)
			var had := 0.0
			var left := Vector3.ZERO
			var met := -1
			var loose := 0
			for i in 2 * hz:
				if met < 0:
					had = _game.player.state.velocity.length()
				await physics_frame
				if met < 0 and enemy.hp < enemy.max_hp:
					met = i
				if met >= 0:
					loose += int(not _game.player.state.grounded)
					if i == met + 3:
						left = _game.player.state.velocity
					if i >= met + hz * 0.3:
						break
			var straight := not is_finite(deep)
			var back := straight and BACK.has(kind)
			var share := (-left.dot(way) if back else left.dot(way) if straight else left.length()) / maxf(had, 0.1)
			var least: float = BACK[kind][0] * 0.8 if back else ROLLS_ON if straight else GRAZE_KEEPS
			_t.check("%d Hz, %.0f degrees %s, a ball %s a %s: it stays on the ground and keeps its share" % [hz, absf(degrees),
				"up" if degrees > 0.0 else "down", "rams" if straight else "grazes", kind],
				met >= 0 and loose <= LOOSE_S * hz and share >= least,
				"%s, %.2f s in the air, %.0f %% of %.1f m/s" % ["met" if met >= 0 else "not met", float(loose) / hz, share * 100.0, had])
	_clear_away()
	slope.free()


# The player presses jump `steps` steps before the ball meets a machine that lives.
func _jumps(kind: String, steps: int, hz: int) -> void:
	var slope := _slope(0.0)
	var enemy := _unhurt(kind, slope)
	for i in 2:
		await physics_frame
	_game.player.reset_to(_on(slope, 0.0, -4.0, Tuning.RADIUS + 0.02), Vector3(0.0, 0.0, SLOPE_MPS))
	var pressed := false
	var met := false
	var up := 0.0
	for i in hz:
		_game.player.source.hold = {}
		var next: Vector3 = _game.player.ball_position() + _game.player.state.velocity * steps / hz
		if not pressed and _reaches(enemy, next):
			pressed = true
			_game.player.source.hold = {"jump_pressed": true, "jump_held": true}
		await physics_frame
		met = met or enemy.hp < enemy.max_hp
		if met:
			up = maxf(up, _game.player.state.velocity.y)
	_game.player.source.hold = {}
	_t.check("%d Hz, a jump pressed %d step(s) before the ball meets a %s: it jumps" % [hz, steps, kind],
		pressed and met and up >= _game.player.tuning.f("jump_speed") * JUMP_KEEPS, "%s, %.1f m/s up" % ["met" if met else "not met", up])
	_clear_away()
	slope.free()


func _unhurt(kind: String, slope: Node3D) -> Node3D:
	var enemy := _place(kind, _spot("open"))
	enemy.set_physics_process(false)
	enemy.max_hp = 100000.0
	enemy.hp = enemy.max_hp
	enemy.global_position = _on(slope, 0.0, 10.0, 0.0) + Vector3.UP * (enemy.half_height + 0.02)
	enemy.rotation.y = 0.0
	enemy.force_update_transform()
	return enemy
