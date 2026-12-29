# smoke: solo fixed-fps=15 timeout=300s (20 slams through the grate in the powerhouse's roof)
extends SceneTree

# Every slam through the roof grate of the Dam's powerhouse from x 122 to 126.8 pays, not only the one in the middle of
# the hole: from five places across it and at four speeds, at 90 steps a second and in grate_slam_rates_test at 60 and
# 120, the ball comes down inside the slide and is out
# of the hall faster than it rolled on the roof. A ball that meets the top edge of the slide's wall, or the floor beside
# it, hops over the wall and is out at 14 m/s.
# Machines let the ball pass, as in pipe_works_test. `--hz=60` slams at one tick rate only, with the same --fixed-fps.
# With --plant-slide-aside the slide lies 3 m further west under the hole.
# PLANT --plant-slide-aside -> [90 Hz: every slam through the grate leaves the hall faster than it came]

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Lines := preload("res://tools/support/powerhouse_lines.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS: Array[float] = [25.0, 29.0, 33.0, 37.0]
## Where a ball is in its jump when the slam is pressed. The kicker stands in the way of the western two until its end.
const FROM: Array[Vector3] = [Vector3(122.0, 22.6, 507.0), Vector3(123.5, 22.6, 507.0), Vector3(125.3, 24.2, 503.0),
	Vector3(126.0, 24.2, 503.0), Vector3(126.8, 24.2, 503.0)]
const SLAM_Z := 514.0
## The points of the skill line behind the grate.
const REST := 7
## A slam that pays is out of the hall well within this.
const SECONDS := 2.2
const ASIDE_M := 3.0

var _t: T
var _game: Node


func _initialize() -> void:
	_t = T.new((get_script() as Script).resource_path.get_file().get_basename())
	if _t.refused:
		return
	_run.call_deferred()


func _rates() -> Array[int]:
	return [90]


func _run() -> void:
	seed(1)
	var rates := _rates()
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			rates = [int(word.trim_prefix("--hz="))]
	_game = await Drive.boot(self)
	Drive.let_ball_pass_machines(self)
	if T.plant_active("--plant-slide-aside"):
		for row: Dictionary in _game.ctx.terrain.map().park["pipe_rows"]:
			if row["id"] == "grate_slide":
				row["at"] = [row["at"][0] - ASIDE_M, row["at"][1], row["at"][2]]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		await _slams(hz)
	quit(_t.verdict())


func _slams(hz: int) -> void:
	var slow := PackedStringArray()
	var whole := PackedStringArray()
	var least := INF
	for from in FROM:
		for mps in SPEEDS:
			var line := {"from": Vector2(from.x, from.z), "from_y": from.y, "speed": mps, "seconds": SECONDS,
				"via": [[from.x, SLAM_Z, {"slam": true}]] + Lines.grate(0.0, mps).via.slice(REST)}
			var d: Dictionary = await Drive.drive(self, _game, line)
			var name := "x %.1f at %.0f m/s: out at %.0f" % [from.x, mps, d.exit_mps]
			least = minf(least, d.exit_mps)
			if not "powerhouse_grate" in d.broke:
				whole.append(name)
			elif d.exit_mps <= mps:
				slow.append(name)
	_t.check("%d Hz: every slam breaks the grate" % hz, whole.is_empty(), "; ".join(whole))
	_t.check("%d Hz: every slam through the grate leaves the hall faster than it came" % hz, slow.is_empty(),
		"; ".join(slow) if not slow.is_empty() else "%.0f m/s at the slowest" % least)
