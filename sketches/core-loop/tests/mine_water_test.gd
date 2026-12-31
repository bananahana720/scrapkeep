extends SceneTree

# The pools of pit water (src/presentation/mine_water.gd) that the ground's shader paints from the park's "brine" rows.
# (a) the ball is in the water in the middle of every pool and not beside it, and the shader has the same edge and shape.
# (b) it leaves rings there by the metre, alike at 60, 90 and 120 Hz, none when it stands, and they die away.
# (c) reduced motion: no rings, slower water. (d) stones lie at the edge, on the ground, and none of them is solid.
# (e) the ball throws the dark drops of still water there, and the tread of dry ground beside it.
# PLANT --plant-dry -> [every pool of the park is wet in its middle]: (a) the rows of the park never reach the water
# PLANT --plant-stuck -> [and they die away, at 60 Hz]: (b) time does not pass for the rings

const T := preload("res://tests/support/t.gd")
const MineWater := preload("res://src/presentation/mine_water.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const PARK := "res://src/world/park/park_pit.json"
const SHADER := "res://assets/shaders/mine_ground.gdshaderinc"

const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")

var _t := T.new("mine_water_test")


# Stands in for audio.gd's cue log.
class Ears:
	extends RefCounted

	var heard: Array = []

	func note_cue(_kind: String, sound: String, volume: float, _bus := "SFX") -> void:
		heard.append([sound, volume])


class Land:
	extends RefCounted

	var stage := 1

	func world() -> int:
		return 2

	func material_at(at: Vector3) -> Dictionary:
		return {"surface_y": 0.0, "material": "sand", "at": at}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(PARK)).works.rows
	var pools := rows.filter(func(row): return row.kind == "brine")
	var water := _water(rows)
	var middle := true
	var beside := true
	for row in pools:
		var at := Vector2(row.at[0], row.at[1])
		middle = middle and water.level_at(at) >= MineWater.EDGE
		beside = beside and water.level_at(at + Vector2(row.size[0], row.size[1])) == 0.0
	_t.check("every pool of the park is wet in its middle", pools.size() > 0 and middle, str(pools.size()))
	_t.check("and dry beside it", beside)
	var paint := FileAccess.get_file_as_string(SHADER)
	for line in ["const float POOL_EDGE = %.2f;" % MineWater.EDGE, "0.26 * (world_patch(at * 0.17 + 9.3) - 0.5) + 0.09 * (world_patch(at * 0.71 + 4.1) - 0.5)", "0.03 * (world_patch(at * 2.3) - 0.5)"]:
		_t.check("the shader says the same: %s" % line.left(34), paint.contains(line))
	for global_name in [MineWater.CLOCK, MineWater.RINGS]:
		_t.check("%s is a project shader global" % global_name, ProjectSettings.has_setting("shader_globals/%s" % global_name))
	_stones(water)
	_drops(pools[0])
	water.free()
	for rate: int in [60, 90, 120]:
		_rings(rows, pools[0], rate)
	for rate: int in [60, 90, 120]:
		await _splashes(rows, pools[0], rate)
	MineWater.calm = true
	var still := _water(rows)
	MineWater.touch(Vector3(pools[0].at[0], 0.0, pools[0].at[1]), 20.0)
	_t.check("reduced motion leaves no rings", _alive(still) == 0)
	MineWater.calm = false
	still.free()
	_t.check("with the water gone nothing is wet", not MineWater.touch(Vector3(pools[0].at[0], 0.0, pools[0].at[1]), 20.0))
	quit(_t.verdict())


func _water(rows: Array) -> MineWater:
	var water := MineWater.new()
	root.add_child(water)
	water.set_process(false)
	water.setup([] if T.plant_active("--plant-dry") else rows, func(x: float, _z: float) -> float: return x * 0.01)
	return water


func _alive(water: MineWater) -> int:
	return water.rings().filter(func(ring: Vector4): return ring.w > 0.0).size()


# Straight over the pool at 20 m/s, then a wait.
func _rings(rows: Array, row: Dictionary, rate: int) -> void:
	var water := _water(rows)
	var middle := Vector3(row.at[0], 0.0, row.at[1])
	var dt := 1.0 / rate
	MineWater.touch(middle, 1.0)
	_t.check("a ball that stands leaves no ring, at %d Hz" % rate, _alive(water) == 0)
	MineWater.touch(middle + Vector3.RIGHT * 90.0, 20.0)
	for i in rate * 2:
		MineWater.touch(middle + Vector3.RIGHT * (i * dt * 20.0 - 20.0), 20.0)
		water.step(0.0 if T.plant_active("--plant-stuck") else dt)
	# Out of the water since about a second and a half.
	_t.check("a crossing leaves rings, at %d Hz" % rate, _alive(water) >= 2, str(water.rings()))
	for i in rate * 2:
		water.step(0.0 if T.plant_active("--plant-stuck") else dt)
	_t.check("and they die away, at %d Hz" % rate, _alive(water) == 0, str(water.rings()))
	water.free()


func _crown(fx: Node) -> GPUParticles3D:
	for one in fx.find_children("*", "GPUParticles3D", true, false):
		if one.get_meta("world_fx", "") == "spill_splash_crown":
			return one
	return null


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast")
# Going in fast throws a crown and sounds, once, and harder for a faster ball.
func _splashes(rows: Array, row: Dictionary, rate: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var eye := Camera3D.new()
	stage.add_child(eye)
	eye.position = Vector3(row.at[0], 6.0, row.at[1])
	eye.current = true
	var fx := WorldFx.install(stage, 2)
	fx.bind(eye, eye)
	var ears := Ears.new()
	WorldSound.audio = ears
	var water := _water(rows)
	var crossing := func(speed: float) -> Array:
		ears.heard.clear()
		var roll := RollResponse.new()
		roll.setup({"terrain": Land.new()})
		var state := BallState.new()
		state.grounded = true
		state.contact_normal = Vector3.UP
		state.velocity = Vector3(speed, 0.0, 0.0)
		for i in int(80.0 / speed * rate):
			roll.step(1.0 / rate, Vector3(row.at[0] - 40.0 + speed * i / rate, 1.0, row.at[1]), state)
		return ears.heard.duplicate()
	var slow: Array = crossing.call(4.0)
	var brisk: Array = crossing.call(12.0)
	var crown: GPUParticles3D = _crown(fx)
	var fast: Array = crossing.call(24.0)
	_t.check("a slow ball goes in without a splash, at %d Hz" % rate, slow.is_empty(), str(slow))
	_t.check("a fast one splashes once, at %d Hz" % rate, brisk.size() == 1 and fast.size() == 1, "%s %s" % [brisk, fast])
	_t.check("and throws its crown in dark drops, at %d Hz" % rate, crown != null and crown.emitting
		and (crown.get_instance_shader_parameter("tint") as Color).is_equal_approx(RollResponse.POOL_SPRAY))
	if brisk.size() == 1 and fast.size() == 1:
		_t.check("harder when it comes faster, at %d Hz" % rate, float(fast[0][1]) > float(brisk[0][1]) + 1.0, "%s %s" % [brisk, fast])
	WorldSound.audio = null
	water.free()
	stage.free()
	await process_frame
@warning_ignore_restore("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast")


func _stones(water: MineWater) -> void:
	var count := 0
	var wrong := 0
	for view: MultiMeshInstance3D in water.find_children("*", "MultiMeshInstance3D", true, false):
		var buffer := view.multimesh.buffer
		for i in range(0, buffer.size(), 12):
			var at := view.position + Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])
			var level: float = water.level_at(Vector2(at.x, at.z))
			count += 1
			if level < MineWater.SHORE.x - 0.01 or level > MineWater.SHORE.y + 0.01 or absf(at.y - at.x * 0.01) > 0.1:
				wrong += 1
	_t.check("stones lie at the edge and on the ground", count > 100 and wrong == 0, "%d stones, %d astray" % [count, wrong])
	_t.check("none of it is solid", water.find_children("*", "CollisionObject3D", true, false).is_empty())


func _drops(row: Dictionary) -> void:
	var roll := RollResponse.new()
	roll.setup({"terrain": Land.new()})
	var state := BallState.new()
	state.grounded = true
	state.contact_normal = Vector3.UP
	state.velocity = Vector3(20.0, 0.0, 0.0)
	roll.step(1.0 / 90.0, Vector3(row.at[0], 1.0, row.at[1]), state)
	_t.check("the ball throws dark drops in the pool", roll.kind == RollResponse.WATER and roll.in_pool and not roll.imprint)
	var out := Vector3(row.at[0] + 40.0, 1.0, row.at[1])
	roll.step(1.0 / 90.0, out, state)
	_t.check("it still drips when it is just out", roll.in_pool)
	for i in 90:
		roll.step(1.0 / 90.0, out, state)
	_t.check("and dry ground's tread beside it", roll.kind != RollResponse.WATER and not roll.in_pool and roll.imprint)
