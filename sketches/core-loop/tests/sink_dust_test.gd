# smoke: fixed-fps=60 timeout=60s
# PLANT --plant-tall -> [no puff rises over the ball's top by more than a metre]: the cloud lies 2 m higher
# PLANT --plant-stuck -> [soon it is gone]: its clock stands still
extends SceneTree

const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const PipeLook := preload("res://src/presentation/pipe_look.gd")
const BlastDust := preload("res://src/world/blast_dust.gd")
const SinkDust := preload("res://src/presentation/sink_dust.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's return wall (park_dam.json) leaves a low puff along its foot when it drops. The puff waits unseen while the
# wall stands, never comes when the wall was gone before the player looked, and is no curtain: a ball is 2.1 m high.

const PARK := "res://src/world/park/park_dam.json"
const WALL := "return_wall"
const GROUND_Y := -0.5
const LOW_M := 3.1
const GONE_S := 1.5
## The wall is about 50 m long, and no gap in its dust is wider than this.
const LONG_M := 40.0
const GAP_M := 1.5

var _t := T.new("sink_dust_test")
var _row: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(PARK))["pipe_rows"]
	_row = rows.filter(func(row: Dictionary) -> bool: return row["id"] == WALL)[0]
	_lies()
	_low()
	await _drops()
	await _was_gone()
	quit(_t.verdict())


func _ground(_x: float, _z: float) -> float:
	return GROUND_Y


func _works() -> Node3D:
	var works := PipeWorks.new()
	root.add_child(works)
	works.set_physics_process(false)
	works.build([_row], null, null, _ground)
	PipeLook.dress(works, [_row], _ground)
	return works


func _cloud(works: Node3D) -> MultiMeshInstance3D:
	var found := works.find_children("BlastDust", "MultiMeshInstance3D", true, false)
	return found[0] if not found.is_empty() else null


func _lies() -> void:
	var foot := SinkDust.foot(_row, _ground)
	var long := 0.0
	var gap := 0.0
	var off := 0.0
	for i in range(1, foot.size()):
		long += foot[i].distance_to(foot[i - 1])
		gap = maxf(gap, foot[i].distance_to(foot[i - 1]))
		off = maxf(off, absf(foot[i].y - GROUND_Y))
	_t.check("it follows the whole foot of the wall", long >= LONG_M and gap <= GAP_M, "%.0f m, widest gap %.1f m" % [long, gap])
	_t.check("on the ground", off < 0.05, "%.2f m off" % off)


func _drops() -> void:
	var works := _works()
	var cloud := _cloud(works)
	if T.plant_active("--plant-stuck"):
		cloud.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(10)
	_t.check("while the wall stands no dust is seen", not cloud.visible)
	works.sink([WALL], true)
	await _frames(3)
	_t.check("as it drops the dust is there", cloud.visible or T.plant_active("--plant-stuck"))
	await _frames(int(GONE_S * 60.0))
	_t.check("soon it is gone", _cloud(works) == null)
	works.free()


func _was_gone() -> void:
	var works := _works()
	works.sink([WALL], false)
	await _frames(3)
	_t.check("a wall that was gone before leaves none", _cloud(works) == null)
	works.free()


func _low() -> void:
	var foot := SinkDust.foot(_row, _ground)
	if T.plant_active("--plant-tall"):
		for i in foot.size():
			foot[i].y += 2.0
	var dust := BlastDust.new()
	var place := Node3D.new()
	root.add_child(place)
	dust.build_along(place, foot, 1)
	place.free()
	var top := dust.top_y() - GROUND_Y
	_t.check("no puff rises over the ball's top by more than a metre", top <= LOW_M, "%.1f m" % top)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
