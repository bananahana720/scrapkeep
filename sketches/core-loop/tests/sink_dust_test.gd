# smoke: fixed-fps=60 timeout=60s
# PLANT --plant-tall -> [no puff rises over the ball's top by more than a metre]: the cloud lies 2 m higher
# PLANT --plant-dry -> [in standing water it is all splash]: nobody knows of the water
# PLANT --plant-uncovered -> [a cover over the whole screen does not use up the pictures it is drawn in]: no cover
# PLANT --plant-looks -> [its paint does not look at the scene behind it, which costs the whole picture]: the blast's paint
# PLANT --plant-late -> [phase 2: before the wall drops the water's bed is known]: the wall drops at once
# PLANT --plant-stuck -> [soon it is gone]: its clock stands still
extends SceneTree

const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const PipeLook := preload("res://src/presentation/pipe_look.gd")
const BlastDust := preload("res://src/world/blast_dust.gd")
const SinkDust := preload("res://src/presentation/sink_dust.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's return wall (park_dam.json) leaves a low puff along its foot when it drops. The puff waits unseen while the
# wall stands, never comes when the wall was gone before the player looked, and is no curtain: a ball is 2.1 m high.

const DamGround := preload("res://src/presentation/dam_ground.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const PARK := "res://src/world/park/park_dam.json"
const WALL := "return_wall"
const GROUND_Y := -0.5
const LOW_M := 3.1
const GONE_S := 1.5
## No fight is shorter than this.
const FIGHT_FRAMES := 90
## The wall is about 50 m long, and no gap in its dust is wider than this.
const LONG_M := 40.0
const GAP_M := 1.5

class Floor extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return GROUND_Y


## The Warden's yard, as its water asks for it. The wall stands in the middle of it.
class Winch extends RefCounted:
	var terrain := Floor.new()
	var home := Vector3(-15.0, 0.0, 640.0)
	var fleet: Object = null


class Driver extends RefCounted:
	var count := Count.new()
	var vent := Vent.new()
	var timber := false

	func in_backwash() -> bool:
		return false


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
	await _splashes()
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
	if T.plant_active("--plant-looks"):
		_paint(cloud).shader = BlastDust.SHADER
	_t.check("its paint does not look at the scene behind it, which costs the whole picture", not _looks_behind(_paint(cloud).shader))
	_t.check("the blast's paint does, so this check would see it", _looks_behind(BlastDust.SHADER))
	root.disable_3d = not T.plant_active("--plant-uncovered")
	await _frames(SinkDust.REHEARSED * 2)
	_t.check("a cover over the whole screen does not use up the pictures it is drawn in", cloud.visible)
	root.disable_3d = false
	await _frames(10)
	_t.check("while the wall stands it is drawn, for the graphics card, with no puff begun", cloud.visible and _clock(cloud) < 0.0)
	await _frames(SinkDust.REHEARSED)
	_t.check("and soon no longer", not cloud.visible)
	works.sink([WALL], true)
	await _frames(3)
	_t.check("as it drops the dust is there", (cloud.visible and _clock(cloud) > 0.0) or T.plant_active("--plant-stuck"))
	await _frames(int(GONE_S * 60.0))
	_t.check("soon it is gone", _cloud(works) == null)
	works.free()


# From the second drum on the whole yard is under water, before that only a lane for a moment.
func _splashes() -> void:
	for case: Array in [[1, true], [2, true], [2, false]]:
		var phase: int = case[0]
		var waits: bool = case[1]
		var winch := Winch.new()
		var driver := Driver.new()
		driver.count.phase = phase
		var water := DamGround.new()
		root.add_child(water)
		water.position = Vector3(winch.home.x, 0.0, winch.home.z)
		water.build(winch, StandardMaterial3D.new(), StandardMaterial3D.new())
		water.pose(winch, driver, Vector3(0.0, 0.0, -46.0), 0.01)
		if T.plant_active("--plant-dry"):
			water.remove_from_group(DamGround.GROUP)
		var works := _works()
		var dust: SinkDust = _cloud(works).get_parent()
		var all := dust.puffs()
		if waits and not T.plant_active("--plant-late"):
			await _frames(FIGHT_FRAMES)
		if waits:
			_t.check("phase %d: before the wall drops the water's bed is known" % phase, dust.is_ready())
		works.sink([WALL], true)
		if phase == 1:
			_t.eq("on dry ground it is all dust", dust.puffs(), Vector2i(all.x, 0))
		elif waits:
			_t.eq("in standing water it is all splash", dust.puffs(), Vector2i(0, all.x))
		else:
			_t.eq("and so it is when the wall drops at once", dust.puffs(), Vector2i(0, all.x))
		works.free()
		water.free()
		await _frames(1)


func _paint(cloud: MultiMeshInstance3D) -> ShaderMaterial:
	return cloud.multimesh.mesh.surface_get_material(0)


func _looks_behind(paint: Shader) -> bool:
	return paint.get_shader_uniform_list().any(func(row: Dictionary) -> bool: return row.name == "depth_texture") \
		or paint.code.contains("FEELS_THE_SCENE")


func _clock(cloud: MultiMeshInstance3D) -> float:
	return _paint(cloud).get_shader_parameter("clock")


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
	var splash := BlastDust.new()
	splash.build_splash_along(place, foot, 1)
	place.free()
	var top := maxf(dust.top_y(), splash.top_y()) - GROUND_Y
	_t.check("no puff rises over the ball's top by more than a metre", top <= LOW_M, "%.1f m" % top)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
