extends SceneTree

# The marching crowd on a bare floor, without the game: what it looks like and what a step costs.
#   godot --path . --write-movie <file>.avi --fixed-fps 30 --script res://tools/march_stand.gd -- --figure=0 --speed=8 --seconds=10
# `--from` is where the ball starts before the figure, `--aside` how far beside its middle, `--break=<s>` breaks it then.
# Headless it prints what one step costs in microseconds: the middle, and the slowest in a hundred.

const MarchCrowd := preload("res://src/combat/patterns/march/march_crowd.gd")
const MarchLook := preload("res://src/combat/patterns/march/march_look.gd")
const DrawnBetween := preload("res://src/core/drawn_between.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const CrowdStand := preload("res://tools/crowd_stand.gd")
const HZ := 90.0

var _settings: Dictionary[String, String] = {"figure": "0", "speed": "8", "seconds": "10", "from": "90", "aside": "0",
	"break": "0", "high": "4.2", "arm": "9.5", "fov": "72", "world": "1"}
var _floor := CrowdStand.Floor.new()
var _crowd: MarchCrowd
var _ball: Node3D
var _camera := Camera3D.new()
var _clock := 0.0
var _costs: Array[int] = []


func _init() -> void:
	for said in OS.get_cmdline_user_args():
		var pair := said.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2:
			_settings[pair[0]] = pair[1]
	_raise.call_deferred()


func _raise() -> void:
	_ball = CrowdStand.scene_in(root)
	_ball.position = Vector3(_of("aside"), 1.0, _of("from"))
	_camera.fov = _of("fov")
	_camera.far = 500.0
	root.add_child(_camera)
	_crowd = MarchCrowd.new()
	root.add_child(_crowd)
	_crowd.setup(_floor.heights, null, 1.0)
	_crowd.dress(MarchLook.new().of_world(int(_of("world"))), MarchLook.loose())
	_crowd.muster(int(_of("figure")), Vector3.ZERO, Vector3.FORWARD)
	var picture := DrawnBetween.new()
	picture.drawn = [_crowd.draw]
	root.add_child(picture)
	var _ticks := physics_frame.connect(_tick)


func _tick() -> void:
	var delta := 1.0 / Engine.physics_ticks_per_second
	var going := Vector3.FORWARD * _of("speed")
	_clock += delta
	_ball.position += going * delta
	_camera.look_at_from_position(_ball.position + Vector3(0.0, _of("high") - 1.0, _of("arm")), _ball.position + Vector3(0.0, 1.0, -12.0))
	if _of("break") > 0.0 and _clock >= _of("break"):
		_crowd.break_up(Vector3.ZERO)
	var from := Time.get_ticks_usec()
	_crowd.step(delta, _ball.position, going)
	_costs.append(Time.get_ticks_usec() - from)
	if _clock >= _of("seconds"):
		_costs.sort()
		print("MARCH %s cuts=%d fallen=%d step=%d worst=%d" % [Figures.NAMES[int(_of("figure"))], _crowd.cuts, _crowd.fallen,
			_costs[_costs.size() >> 1], _costs[int(_costs.size() * 0.99)]])
		quit()


func _of(what: String) -> float:
	return float(_settings[what])
