extends "res://tools/crowd_cost.gd"
# What a horde of the game's own director costs, in one park, so that two versions of the packs can be compared.
# The ball rolls its circle at the start of the park, one machine near it falls every FALL_S, and the next horde is
# called as soon as one may come. Only steps and pictures while a horde is on are counted, --seconds of them.
# godot --path . --script res://tools/horde_cost.gd -- --stage=1 --seconds=60 --out=/abs/file.json
# Without a picture add --fixed-fps 90 before --script. Give it a save folder of its own.

const Rhythm := preload("res://src/world/crowd_rhythm.gd")

const FALL_S := 3.0
const FALL_NEAR_M := 60.0
# Given up after so many times --seconds: a park that sends no horde must not run for ever.
const PATIENCE := 6.0
const ON: Array[int] = [Rhythm.Phase.HORDE, Rhythm.Phase.FADE]

var _alive: Array[float] = []
var _came := {}


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration")
func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var hands := Intent.Scripted.new()
	_game.player.source = hands
	_game.flow.press_start()
	_game.flow.choose_class(0)
	if _stage > 1:
		_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	while not _game.ctx.terrain.is_ready(_stage):
		await physics_frame
	_game.run.set_max_hp(999999.0)
	for _i in SETTLE_TICKS:
		await physics_frame
	await _before_horde()
	var home: Vector3 = _game.player.ball_position()
	var director = _game.world.director
	var hz := Engine.physics_ticks_per_second
	var counted := 0
	var falls := 0.0
	var i := 0
	while counted < _seconds * hz and i < _seconds * hz * PATIENCE:
		# A hurt ball would end the horde.
		director.rhythm.heat = 0.0
		director.rhythm.spent = false
		if director.rhythm.phase == Rhythm.Phase.BUILD:
			director.call_horde(Vector2(home.x, home.z) + Vector2.UP * FALL_NEAR_M)
		_recording = director.rhythm.phase in ON
		if not _recording:
			_picture_at = 0
		await _one_tick(hands, home, i)
		i += 1
		falls += 1.0 / hz
		if falls >= FALL_S and _beat_one():
			falls = 0.0
		if _recording:
			counted += 1
			_alive.append(float(_count()))
	_recording = false
	var all_counted := counted >= _seconds * hz
	var row := {"stage": _stage, "seconds": snappedf(float(counted) / hz, 0.1), "hordes": director.rhythm.hordes, "came": _came.size(),
		"alive": _stats(_alive) if not _alive.is_empty() else {}, "tick_ms": _stats(_steps) if not _steps.is_empty() else {}}
	for key: String in _rows:
		row[key] = _stats(_rows[key])
	if all_counted:
		print("HORDE park %d, %d s of it, %d hordes, %d came | alive %s | picture %s | step %s | gpu %s | draws %s" % [_stage, roundi(row["seconds"]), row["hordes"],
			row["came"], _short(row["alive"]), _short(row["frame_ms"]), _short(row["tick_ms"]), _short(row["gpu_ms"]), _short(row["draws"])])
	else:
		printerr("horde_cost: only %.1f s of a horde in park %d" % [row["seconds"], _stage])
	if _out != "":
		var file := FileAccess.open(_out, FileAccess.WRITE)
		file.store_string(JSON.stringify({"drawn": _drawn, "hz": hz, "processor": OS.get_processor_name(),
			"graphics": RenderingServer.get_video_adapter_name(), "rows": [row]}, "\t"))
		file.close()
	_game.free()
	quit(0 if all_counted else 1)


# The park stands, and no horde has been called yet.
func _before_horde() -> void:
	await physics_frame


func _packs() -> Array:
	return get_nodes_in_group("enemy").filter(func(enemy) -> bool: return enemy is Node3D and int(enemy.get_meta("pack_seq", -1)) >= 0 \
		and not enemy.is_queued_for_deletion() and not (enemy.has_method("is_dead") and enemy.is_dead()))


func _count() -> int:
	var living := _packs()
	for enemy in living:
		_came[enemy.get_instance_id()] = true
	return living.size()


# The machine of a pack nearest to the ball falls.
func _beat_one() -> bool:
	var ball: Vector3 = _game.player.ball_position()
	var nearest: Node3D = null
	for enemy: Node3D in _packs():
		var gap := enemy.global_position.distance_to(ball)
		if gap < FALL_NEAR_M and (nearest == null or gap < nearest.global_position.distance_to(ball)):
			nearest = enemy
	if nearest == null:
		return false
	nearest.take_damage(1.0e6)
	return true
