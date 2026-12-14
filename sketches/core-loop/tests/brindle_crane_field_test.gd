extends SceneTree

# PLANT --plant-short-sweep -> [60 Hz live arcs join the moving mast to the committed floor endpoints]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_crane_field_test")
var _game
var _boss
var _started := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _started:
		return false
	_started = true
	Harness.install(_game)
	_game.ctx.calm = false
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	_boss = _game.boss
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 30.0)
	var motion := MotionPrefs.reduced_motion
	var guard := FlashGuard.on
	for hz in [60, 90, 120]:
		MotionPrefs.reduced_motion = hz == 90
		FlashGuard.on = hz == 120
		_check_sweeps(hz)
	MotionPrefs.reduced_motion = motion
	FlashGuard.on = guard
	_game.free()
	quit(_t.verdict())
	return false


func _check_sweeps(hz: int) -> void:
	_boss.jump_to_phase(1)
	var fields := [_boss.ship.magnets[0].get_node("CraneField"), _boss.ship.magnets[1].get_node("CraneField")]
	var warned := [false, false]
	var struck := [false, false]
	var ended := [false, false]
	var aligned := true
	var timed := true
	var peak_error := 0.0
	var shorten := T.plant_active("--plant-short-sweep") and hz == 60
	for _tick in 14 * hz:
		_boss.advance(1.0 / hz)
		var active := [false, false]
		for h in _boss.active_hazards():
			if not h.attack_id.begins_with("crane_"):
				continue
			var i := int(h.attack_id.right(1))
			var field: MeshInstance3D = fields[i]
			active[i] = true
			var pulse: Vector4 = field.get_instance_shader_parameter("pulse")
			var mast: Vector3 = field.get_instance_shader_parameter("mast")
			aligned = aligned and field.to_global(mast).distance_to(_boss.ship.pivot(i)) < 0.002
			timed = timed and (pulse.y >= 0.0) == h.is_live() and is_equal_approx(pulse.x, minf(h.age / h.warn_seconds, 1.0))
			timed = timed and (pulse.w < 1.0) == FlashGuard.on and (not MotionPrefs.reduced_motion or pulse.z == 0.0)
			if not h.is_live():
				if not warned[i]:
					_check_floor(h.descriptor(), hz, i)
				warned[i] = true
				continue
			struck[i] = true
			if shorten and i == 1:
				field.set_instance_shader_parameter("sweep", Vector3(7.5, -3.5, -1.0))
			var sweep: Vector3 = field.get_instance_shader_parameter("sweep")
			var angle := lerpf(h.a_from, h.a_to, (h.age - h.warn_seconds) / h.live_seconds)
			aligned = aligned and is_equal_approx(Threat.front_angle(h.descriptor()), angle) and sweep.z == signf(h.a_to - h.a_from)
			var ray := Vector3(cos(angle), 0.0, sin(angle))
			for sign_x in [-1.0, 1.0]:
				var tip := field.to_global(Vector3(sign_x * sweep.x, sweep.y, 0.0))
				var expected: Vector3 = h.centre + ray * (h.r_in if sign_x < 0.0 else h.r_out)
				peak_error = maxf(peak_error, tip.distance_to(expected))
		for i in 2:
			timed = timed and fields[i].is_visible_in_tree() == active[i]
			ended[i] = ended[i] or (struck[i] and not active[i])
		if ended.all(func(v): return v) and active.has(true):
			break
	_t.check("%d Hz both arms charge, strike and go dark with the hazard" % hz,
		warned == [true, true] and ended == [true, true] and timed, "warned %s ended %s" % [warned, ended])
	_t.check("%d Hz live arcs join the moving mast to the committed floor endpoints" % hz,
		aligned and peak_error < 0.002, "max offset %.5f m" % peak_error)
	var lit: bool = fields.any(func(f): return f.visible)
	_boss.jump_to_phase(2)
	_t.check("%d Hz changing phase cancels an in-flight charge" % hz, lit and not fields.any(func(f): return f.visible))


func _check_floor(d: Dictionary, hz: int, i: int) -> void:
	var marks := {}
	for m in Threat.marks(d, true):
		marks[m.role] = m
	var half := 0.0
	var tangent := Vector3(-sin(d.a0), 0.0, cos(d.a0))
	for p in marks.get("margin", {}).get("tris", []):
		half = maxf(half, absf(tangent.dot(p - d.centre)))
	_t.check("%d Hz arm %d keeps the full contact margin and jump height under a fine warning" % [hz, i],
		is_equal_approx(half, Threat.WAVE_EDGE) and marks.margin.tone.a < 0.2 and marks.band.height == d.reach
		and marks.band.tone.a < Threat.BAND_ALPHA and is_equal_approx(marks.front.angle, d.a0))
