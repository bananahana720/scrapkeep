extends SceneTree

const MindGloves := preload("res://src/boss/mind_gloves.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const StopSign := preload("res://src/boss/mind_stop_sign.gd")
const T := preload("res://tests/support/t.gd")

# The stop signs of the Mind's gloves. Red means "this hurts you now" and cream "yours to use", so a sign is neither: dull
# iron and cold steel at rest, white for a moment when it refuses a blow, dull again within 0.3 s, and never red on the way.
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
	_t.check("the bar stands out from the plate", _light(signs[0], "Bar") - _light(signs[0], "Plate") > 0.4)
	_t.check("planted: danger red and usable cream would be seen", not _says_nothing_else(StopSign.Palette.HAZARD) and not _says_nothing_else(StopSign.Palette.LEDGER_CREAM))
	var dull := _colours(signs[0])
	gloves.clang()
	_t.check("a refused blow turns it white", _light(signs[0], "Plate") > 0.85 and _light(signs[0], "Bar") > 0.85)
	var clean := true
	for i in ceili(DULL_AGAIN / TICK):
		signs[0]._process(TICK)
		clean = clean and _colours(signs[0]).all(_says_nothing_else)
	_t.check("it is never red or cream on the way back", clean)
	_t.eq("and it is dull again within %.1f s" % DULL_AGAIN, _colours(signs[0]), dull)
	gloves.free()
	quit(_t.verdict())


static func _colours(stop: Node) -> Array:
	var out := []
	for part in ["Plate", "Bar"]:
		var look: BaseMaterial3D = stop.get_node(part).material_override
		out.append(look.albedo_color)
		out.append(look.emission)
	return out


static func _light(stop: Node, part: String) -> float:
	return (stop.get_node(part).material_override as BaseMaterial3D).albedo_color.get_luminance()


# Red and cream are both warmer than they are blue.
static func _says_nothing_else(color: Color) -> bool:
	return color.b >= color.r
