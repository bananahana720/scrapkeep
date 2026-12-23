extends SceneTree

const MindGloves := preload("res://src/boss/mind_gloves.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const StopSign := preload("res://src/boss/mind_stop_sign.gd")
const T := preload("res://tests/support/t.gd")

# The stop signs of the Mind's gloves. Red means "this hurts you now" and cream "yours to use", so a sign is neither: dull
# iron and cold steel at rest, white for a moment when it refuses a blow, dull again within 0.3 s, and never red on the way.
# The glove that met the blow answers and no other. Where none stands, or the one there is away to strike, the tower shows
# the sign over the ball for half a second.
#
# Evidence limit: colours of the materials, not of the picture. Nothing is drawn.

const TICK := 1.0 / 90.0
const DULL_AGAIN := 0.3

var _t := T.new("mind_stop_sign_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var gloves := MindGloves.new()
	root.add_child(gloves)
	for i in 180:
		gloves.step(TICK, MindGuard.SIDES, MindGuard.GLOVES, false, false)
	var signs := gloves.find_children("StopSign", "", true, false)
	_t.eq("every glove holds up a sign", signs.size(), MindGuard.GLOVES)
	_t.check("at rest none is red or cream", signs.all(func(stop): return _colours(stop).all(_says_nothing_else)), str(_colours(signs[0])))
	_t.check("the bar and the rim stand out from the plate", minf(_light(signs[0], "Bar"), _light(signs[0], "Rim")) - _light(signs[0], "Plate") > 0.4)
	_t.check("planted: danger red and usable cream would be seen", not _says_nothing_else(StopSign.Palette.HAZARD) and not _says_nothing_else(StopSign.Palette.LEDGER_CREAM))
	var dull := _colours(signs[0])
	var met: Node3D = signs[0].get_parent()
	var at := met.position
	_t.check("a refused blow is answered by the glove it met", gloves.refuse(met.global_position * 1.2) == signs[0])
	_t.check("and by no other", signs.slice(1).all(func(stop): return stop.flashing() == 0.0) and not gloves.get_node("ShutSign").visible)
	_t.check("the glove gives way a little", met.position.length() < at.length() and met.position.distance_to(at) < 1.0)
	_t.check("a refused blow turns it white", _light(signs[0], "Plate") > 0.85 and _light(signs[0], "Bar") > 0.85)
	var clean := true
	for i in ceili(DULL_AGAIN / TICK):
		signs[0]._process(TICK)
		clean = clean and _colours(signs[0]).all(_says_nothing_else)
	_t.check("it is never red or cream on the way back", clean)
	_t.eq("and it is dull again within %.1f s" % DULL_AGAIN, _colours(signs[0]), dull)
	_tower(gloves)
	gloves.free()
	quit(_t.verdict())


func _tower(gloves: MindGloves) -> void:
	var shut: Node3D = gloves.get_node("ShutSign")
	for up: float in [1.0, 5.0]:
		for i in 90:
			gloves.step(TICK, "", MindGuard.GLOVES, false, false)
		var ball := Vector3(4.0, up, 1.0)
		_t.check("with no glove there the tower answers, ball %d m up" % up, gloves.refuse(ball) == shut and shut.visible)
		_t.check("over the ball, not behind it", shut.position.y > ball.y + 2.0 and shut.position.slide(Vector3.UP).angle_to(ball.slide(Vector3.UP)) < 0.01, str(shut.position))
		_t.check("facing the ball", (-shut.basis.z).normalized().dot(ball.slide(Vector3.UP).normalized()) > 0.99)
		var seconds := 0.0
		while shut.visible and seconds < 2.0:
			gloves.step(TICK, "", MindGuard.GLOVES, false, false)
			seconds += TICK
		_t.check("for no more than 0.6 s", seconds > 0.3 and seconds <= 0.6, "%.2f s" % seconds)
	for i in 180:
		gloves.step(TICK, "", 1, true, false)
	var lone := gloves.lone_at()
	_t.check("the last glove answers for its own side", gloves.refuse(lone * 1.2) != shut)
	var slap = MindAttacks.build(MindAttacks.glove_slap(Vector3.ZERO, Vector3.FORWARD, 1.0))
	root.add_child(slap)
	gloves.reach_out(slap, 10.0)
	gloves.step(TICK, "", 1, true, false)
	_t.check("away to strike, it leaves the answer to the tower", gloves.refuse(lone * 1.2) == shut)
	slap.free()


static func _colours(stop: Node) -> Array:
	var out := []
	for part in ["Plate", "Bar", "Rim"]:
		var look: BaseMaterial3D = stop.get_node(part).material_override
		out.append(look.albedo_color)
		out.append(look.emission)
	return out


static func _light(stop: Node, part: String) -> float:
	return (stop.get_node(part).material_override as BaseMaterial3D).albedo_color.get_luminance()


# Red and cream are both warmer than they are blue.
static func _says_nothing_else(color: Color) -> bool:
	return color.b >= color.r
