@warning_ignore_start("return_value_discarded")
extends SceneTree
# guards: tools/frame_cost.gd compare _wear _settle

# Ways to draw the picture are timed in turns with today's. Setting the edge of the sun's shadow makes the engine throw
# away every finished drawing program, also when the edge stays the same, so it is set only when it changes and what
# follows is waited for. Otherwise a stand-in is timed.
# Evidence limit: the headless renderer compiles nothing. This sees what the tool says it renewed and that it waits,
# not the programs themselves.
# PLANT --plant-renew -> [today's look twice renews nothing], [a look with the same edge renews nothing], [the same other edge again renews nothing]
# PLANT --plant-hasty -> [renewed programs are waited for]
# PLANT --plant-worn -> [today's look is back at the end], [and so is the edge of its shadow]

const FrameCost := preload("res://tools/frame_cost.gd")
const T := preload("res://tests/support/t.gd")

const EDGE := "sun shadows: low edge"
const THIRD_EDGE := "sun shadows: medium edge"
const SAME_EDGE := "edges: SMAA alone"
const DARK := "sun shadows: off"


# Its clock only counts the blocks, so a time tells when it was taken, and no time passes.
class Counted extends FrameCost:
	var blocks := 0
	var waits := 0
	var renewals := 0
	var unsettled := 0
	var dark: Array[float] = []
	var sun: DirectionalLight3D
	var _ready_to_time := false

	func _settle(anew: bool) -> bool:
		waits += 1
		renewals += int(anew)
		_ready_to_time = true
		return true

	func _count(frames: int) -> Dictionary:
		if frames == CALM:
			return {}
		blocks += 1
		unsettled += int(not _ready_to_time)
		_ready_to_time = false
		if not sun.shadow_enabled:
			dark.append(float(blocks))
		return {"gpu_ms": float(blocks), "render_cpu_ms": 0.0, "frame_ms": 0.0}


var t := T.new("look_times_test")
var sun := DirectionalLight3D.new()
var pictures := 0
var air := WorldEnvironment.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	sun.shadow_enabled = true
	root.add_child(sun)
	air.environment = Environment.new()
	root.add_child(air)
	# Without a screen the engine draws no picture and never tells of one.
	var _error := process_frame.connect(_draw)
	_look_at_renewals()
	await _look_at_waits()
	await _look_at_turns()
	quit(t.verdict())


func _draw() -> void:
	pictures += 1
	RenderingServer.frame_post_draw.emit()


func _look_at_renewals() -> void:
	var cost := FrameCost.new(self, null, 0, 1)
	_wear(cost, {})
	t.eq("today's look twice renews nothing", _wear(cost, {}), false)
	t.eq("a look with the same edge renews nothing", _wear(cost, FrameCost.LOOKS[SAME_EDGE]), false)
	t.eq("another edge renews", _wear(cost, FrameCost.LOOKS[EDGE]), true)
	t.eq("the same other edge again renews nothing", _wear(cost, FrameCost.LOOKS[EDGE]), false)
	t.eq("the way back renews", _wear(cost, {}), true)


# Asked by name, so that a tool that tells nothing turns a check red instead of stopping the script.
static func _wear(cost: FrameCost, look: Dictionary) -> Variant:
	if T.plant_active("--plant-renew"):
		cost.call("_wear", FrameCost.LOOKS[THIRD_EDGE])
	return cost.call("_wear", look)


func _look_at_waits() -> void:
	var cost := FrameCost.new(self, null, 0, 1)
	t.eq("nothing renewed costs only a few pictures", await _waited(cost, false), FrameCost.SETTLE)
	var long := await _waited(cost, not T.plant_active("--plant-hasty"))
	t.check("renewed programs are waited for", long > FrameCost.SETTLE, "%d pictures" % long)


# In pictures: the tool itself waits by the clock.
func _waited(cost: FrameCost, anew: bool) -> int:
	if not cost.has_method("_settle"):
		return -1
	var from := pictures
	await cost.call("_settle", anew)
	return pictures - from


func _look_at_turns() -> void:
	var cost := Counted.new(self, null, 0, FrameCost.CALM + 1)
	cost.sun = sun
	_wear(cost, {})
	var today := _worn()
	await cost.compare()
	if T.plant_active("--plant-worn"):
		_wear(cost, FrameCost.LOOKS["SMAA, low edge, no corner shade"])
	t.eq("today's look is back at the end", _worn(), today)
	t.eq("and so is the edge of its shadow", _wear(cost, {}), false)
	t.check("every block is waited for", cost.blocks > 0 and cost.unsettled == 0, "%d of %d timed at once" % [cost.unsettled, cost.blocks])
	t.check("the last look is waited for too", cost.waits == cost.blocks + 1, "%d waits, %d blocks" % [cost.waits, cost.blocks])
	var edges := FrameCost.LOOKS.values().filter(func(look: Dictionary) -> bool: return look.has("filter")).size()
	t.check("the wait knows of each renewal", cost.renewals >= 2 * edges and cost.renewals < cost.waits, "%d renewals, %d looks with another edge" % [cost.renewals, edges])
	var rows: Dictionary = cost.report.looks
	t.eq("every look is timed", rows.keys(), FrameCost.LOOKS.keys())
	var uneven := rows.keys().filter(func(look: String) -> bool: return not _alternates(rows[look]))
	t.check("old and new take turns to go first", uneven.is_empty(), ", ".join(uneven))
	t.eq("a look's times are its own", rows[DARK].new_ms, cost.dark)


static func _alternates(row: Dictionary) -> bool:
	var old_first := range(FrameCost.ROUNDS).map(func(turn: int) -> bool: return row.old_ms[turn] < row.new_ms[turn])
	return range(1, FrameCost.ROUNDS).all(func(turn: int) -> bool: return old_first[turn] != old_first[turn - 1])


func _worn() -> Array:
	return [root.msaa_3d, root.screen_space_aa, air.environment.ssao_enabled, sun.shadow_enabled, sun.directional_shadow_blend_splits]
