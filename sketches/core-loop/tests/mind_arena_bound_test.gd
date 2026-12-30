# smoke: fixed-fps=15
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")
const ColossalBoss := preload("res://src/boss/colossal_boss.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The floor marks stay in the room. Static: the families the Remembered Cannon fires, over a seed and phase sweep with the
# bound radius PAD_RADIUS and the ball inside PAD_RADIUS - CLEAR, keep every region within PAD_RADIUS, and escape_point is
# never null and lands within PAD_RADIUS - CLEAR. Live: the Mind on the default table, world three, taken through its four
# phases; every frame every live mark is measured against the room's rim.
#
# Evidence limit: geometry of committed marks only; the ball is the test-mode bot, so where they fall depends on its path.

const COMMITS := 200
const CENTER := Vector3(3.0, 0.0, -2.0)
const PAD_R := ColossalBoss.PAD_RADIUS
const SLACK := 0.01
const PHASE_FRAMES := 90 * 14

var _t
var _game


func _initialize() -> void:
	_t = T.new("mind_arena_bound_test")
	if _t.refused:
		return
	_static()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await _live()
	_game.free()
	quit(_t.verdict())


func _static() -> void:
	var cruise := Tuning.new().f("cruise")
	var off := 0
	var nulls := 0
	var far_escape := 0
	var regions := 0
	var worst := 0.0
	for s in COMMITS:
		var phase := s % MindAttacks.phase_cap() + 1
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * s + 11
		var r := sqrt(rng.randf()) * (PAD_R - MindAttacks.CLEAR)
		var a := rng.randf() * TAU
		var ball := CENTER + Vector3(cos(a) * r, 0.0, sin(a) * r)
		for family in MindAttacks.FAMILIES:
			var descs := MindAttacks.commit(family, s, ball, CENTER, phase, PAD_R)
			for d in descs:
				regions += 1
				var reach := _reach(d)
				worst = maxf(worst, reach)
				if reach > PAD_R + SLACK:
					off += 1
			var escape = MindAttacks.escape_point(descs, ball, cruise, CENTER, PAD_R)
			if escape == null:
				nulls += 1
			elif _flat(escape - CENTER).length() > PAD_R - MindAttacks.CLEAR + SLACK:
				far_escape += 1
	_t.check("every family's region stays within PAD_RADIUS", off == 0 and regions > 0,
			"%d of %d off the pad, widest %.2f m of %.1f" % [off, regions, worst, PAD_R])
	_t.check("escape_point is never null on the pad", nulls == 0, "%d null" % nulls)
	_t.check("escape_point stays within PAD_RADIUS - CLEAR", far_escape == 0, "%d beyond" % far_escape)


# The farthest a descriptor reaches from CENTER: lane far corners, or the band's outer radius.
func _reach(d: Dictionary) -> float:
	var far := 0.0
	match d["shape"]:
		"lane":
			var dir: Vector3 = d["dir"]
			var side := Vector3.UP.cross(dir).normalized()
			for along in [-float(d["behind"]), float(d["ahead"])]:
				for lat in [-float(d["half"]), float(d["half"])]:
					far = maxf(far, _flat(d["from"] + dir * along + side * lat - CENTER).length())
		_:
			far = _flat(d["at"] - CENTER).length() + float(d["band"].y)
	return far


func _live() -> void:
	var game = _game
	Harness.boot(game)
	Harness.enter_world(game, 3)
	game.run.set_max_hp(100000.0)
	var mod = Harness.module(game, 3)
	var path: String = mod.get_script().resource_path if mod != null else "none"
	if not _t.check("world 3 module is mind.gd", path.ends_with("mind.gd"), "module %s" % path):
		return
	var families := {}
	var over := 0
	var measured := 0
	var widest := 0.0
	var rim: float = MindRoom.rim_r()
	for phase in [1, 2, 3, 4]:
		if phase > 1:
			mod.jump_to_phase(phase)
		for i in PHASE_FRAMES:
			for attack in mod.attacks:
				families[String(attack["family"])] = true
				for h in attack["hazards"]:
					if not is_instance_valid(h):
						continue
					var reach := _hazard_reach(h, mod.pad.global_position)
					measured += 1
					widest = maxf(widest, reach)
					if reach > rim + SLACK:
						over += 1
			await physics_frame
	print("mind arena bound: %d attack(s), %d hazard-frame(s), families %s, widest %.2f m of %.1f" % [mod.attack_count,
			measured, families.keys(), widest, rim])
	_t.check("the hand and the glove both struck", families.size() >= 2, "%s" % [families.keys()])
	_t.check("every mark stays inside the room's rim", over == 0 and measured > 0,
			"%d of %d hazard-frame(s) over, widest %.2f m" % [over, measured, widest])


func _hazard_reach(h, centre: Vector3) -> float:
	if h.shape == Hazard.Shape.LANE:
		var side := Vector3.UP.cross(h.heading).normalized()
		var far := 0.0
		for lat in [-h.half_width, h.half_width]:
			far = maxf(far, _flat(h.centre + h.heading * h.length + side * lat - centre).length())
		return far
	return h.r_out + _flat(h.centre - centre).length()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
