extends Node3D

# Some of the jobs of a park wake its Warden (a park's release and its job_rows). Until then it hangs dark and out of
# reach and is no part of the fight. A finished job sets its own outlet running, for good and seen from anywhere; when
# enough of them run, whichever they are, the Warden wakes: its lamps light and turn to the ball, but it still hangs.
# It comes down when the ball is in its yard. The jobs that are left can be done at any time, also after the fight.
# No door shuts and nothing counts for the player in words: a ball that comes too early finds an open yard.
# It has no body and never touches the ball. Nothing here is saved: a stage entered again starts dry.

const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")

const POUR_S := 1.8
const PASS_DOWN_M := 2.0
# A step longer than this in one tick is a ball that was placed, not one that rolled.
const PLACED_MPS := 300.0
# The Warden takes its last metres only when no ball is in its way, so it never lands on one.
const WAIT_UP_M := 14.0
const CLEAR_M := 5.0
const DRY := 0.001
const LIGHT_S := 0.8
const TURN_RATE := 2.2
const LAMP_DARK := 0.25
# Another open job takes the marker only when it is nearer by this much, so the marker never flickers between two.
const NEARER_M := 20.0

signal job_finished(id: String)
signal woke

var finished: Array[String] = []

var _ctx
var _need := 0
var _hang := Vector3.ZERO
var _down_s := 1.0
var _yard := Rect2()
var _lit := 0.0
var _yaw := 0.0
var _head: Node3D
var _lamps: Array[MeshInstance3D] = []
var _jobs: Array[Dictionary] = []
var _activities_done := {}
var _last_ball := Vector3.INF
var _fall := -1.0
var _marked := ""


static func rows_in(park: Dictionary) -> Array:
	return [{"release": park.release, "jobs": park.job_rows}] if park.has("release") else []


# Whether a ball that went from one place to the next in a tick crossed the way's line, low enough to have used it.
static func passed(way: Dictionary, before: Vector3, now: Vector3) -> bool:
	var a := Vector2(way.from[0], way.from[2])
	var b := Vector2(way.to[0], way.to[2])
	var at = Geometry2D.segment_intersects_segment(Vector2(before.x, before.z), Vector2(now.x, now.z), a, b)
	if at == null:
		return false
	var floor_y := lerpf(float(way.from[1]), float(way.to[1]), a.distance_to(at) / a.distance_to(b))
	var flat := Vector2(before.x, before.z).distance_to(Vector2(now.x, now.z))
	var y := lerpf(before.y, now.y, Vector2(before.x, before.z).distance_to(at) / flat)
	return y >= floor_y - PASS_DOWN_M and y <= floor_y + float(way.high_m)


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "WardenRelease"
	top_level = true
	_ctx = ctx_ref
	_need = int(row.release.need)
	_hang = _v3(row.release.hang)
	_down_s = float(row.release.down_s)
	var yard: Array = row.release.yard
	_yard = Rect2(yard[0], yard[1], yard[2], yard[3])
	for job in row.jobs:
		_jobs.append({"row": job, "t": 0.0, "fall": null, "at": job.ways.map(_place_of)})
	if draw:
		for job in _jobs:
			_build(job)
		_build_head()
	_ctx.events.activity_done.connect(func(id: String, _at: Vector3): _activities_done[id] = true)


func need() -> int:
	return _need


func is_awake() -> bool:
	return finished.size() >= _need


# The place of the nearest open job, the only one that is ever marked. INF once the Warden is awake: then it is marked itself.
func open_job_at(ball: Vector3) -> Vector3:
	if is_awake():
		return Vector3.INF
	var best := {}
	var kept := {}
	for job in _jobs:
		if finished.has(String(job.row.id)):
			continue
		for at in job.at:
			var spot := {"id": String(job.row.id), "at": at, "far": Vector2(ball.x - at.x, ball.z - at.z).length()}
			if best.is_empty() or spot.far < best.far:
				best = spot
			if spot.id == _marked and (kept.is_empty() or spot.far < kept.far):
				kept = spot
	if not kept.is_empty() and kept.far <= best.far + NEARER_M:
		best = kept
	_marked = best.id
	return best.at


# Activities that are a way to finish a job. While the Warden sleeps open_job_at marks them, so nothing else does.
func activity_ids() -> Array:
	var ids := []
	if is_awake():
		return ids
	for job in _jobs:
		for way in job.row.ways:
			if way.on == "activity":
				ids.append(String(way.id))
	return ids


# 0 while the Warden sleeps, 1 when its lamps are fully lit.
func lit() -> float:
	return _lit


# Which way its lamps look.
func facing() -> Vector3:
	return Vector3(sin(_yaw), 0.0, cos(_yaw))


# How far the water of a job's outlet has fallen: 0 dry, 1 down to its foot.
func running(id: String) -> float:
	for job in _jobs:
		if job.row.id == id:
			return float(job.t)
	return 0.0


func _place_of(way: Dictionary) -> Vector3:
	var park: Dictionary = _ctx.terrain.map().park
	match String(way.on):
		"break":
			return _ctx.destructibles.bounds_of(String(way.id)).get_center()
		"pass":
			return (_v3(way.from) + _v3(way.to)) * 0.5
	var rows: Array = park.contraption_rows if way.on == "valve" else park.activity_rows
	for row in rows:
		if row.id == way.id:
			return Vector3(row.at[0], _ctx.terrain.height(row.at[0], row.at[1]), row.at[1])
	return Vector3.INF


func _physics_process(delta: float) -> void:
	_pour(delta)
	if not _ctx.flow.in_stage():
		_last_ball = Vector3.INF
		return
	var ball: Vector3 = _ctx.player.shown_position()
	_watch_jobs(ball, delta)
	_last_ball = ball
	if not _ctx.flow.sealed or not is_instance_valid(_ctx.flow.warden):
		if _head != null:
			_head.visible = false
		return
	if not is_awake() and not _ctx.flow.warden_held():
		_ctx.flow.hold_warden()
	if _ctx.flow.warden_held():
		_place_warden(ball, delta)
		_look_at(ball, delta)


func _watch_jobs(ball: Vector3, delta: float) -> void:
	var rolled := _last_ball.is_finite() and _last_ball.distance_to(ball) <= PLACED_MPS * delta
	for job in _jobs:
		var id := String(job.row.id)
		if finished.has(id):
			continue
		for way in job.row.ways:
			if _way_done(way, ball, rolled):
				_finish(id, job)
				break


func _way_done(way: Dictionary, ball: Vector3, rolled: bool) -> bool:
	match String(way.on):
		"break":
			return is_instance_valid(_ctx.destructibles) and _ctx.destructibles.state_of(String(way.id)) == "shattered"
		"valve":
			return _ctx.root.world.valve_open(String(way.id))
		"activity":
			return _activities_done.has(String(way.id))
		"pass":
			return rolled and passed(way, _last_ball, ball)
	return false


func _finish(id: String, job: Dictionary) -> void:
	finished.append(id)
	_ctx.events.world_fact.emit("route_opened", _v3(job.row.outlet.at))
	job_finished.emit(id)
	if String(job.row.pays) == "panel":
		_ctx.build.job_paid(_ctx.player.shown_position())
	if finished.size() == _need:
		woke.emit()


func _place_warden(ball: Vector3, delta: float) -> void:
	var warden: Node3D = _ctx.flow.warden
	if _fall < 0.0:
		warden.global_position = _hang
		if not is_awake() or not _yard.has_point(Vector2(ball.x, ball.z)):
			return
		_fall = 0.0
	var stand: Vector3 = warden.stand_point()
	var next := minf(1.0, _fall + delta / _down_s)
	var at := _hang.lerp(stand, smoothstep(0.0, 1.0, next))
	# It waits for a ball in its way until that ball is clear: one on the ground under its last metres, and at any
	# height one that is level with it or over it. It never moves through a ball, so it never pushes one.
	var in_way := Vector2(ball.x - at.x, ball.z - at.z).length() < float(warden.radius) + CLEAR_M
	var met := ball.y > at.y - float(warden.half_height) - CLEAR_M
	if in_way and (met or at.y < stand.y + WAIT_UP_M):
		return
	_fall = next
	warden.global_position = at
	if _fall >= 1.0:
		_ctx.flow.wake_warden()


func _look_at(ball: Vector3, delta: float) -> void:
	if not is_awake():
		return
	var at: Vector3 = _ctx.flow.warden.global_position
	_lit = minf(1.0, _lit + delta / LIGHT_S)
	_yaw = rotate_toward(_yaw, atan2(ball.x - at.x, ball.z - at.z), TURN_RATE * delta)
	if _head == null:
		return
	_head.visible = true
	_head.rotation.y = _yaw
	for lamp in _lamps:
		lamp.scale = Vector3.ONE * lerpf(LAMP_DARK, 1.0, _lit)
	_head.global_position = at + Vector3.UP * (float(_ctx.flow.warden.half_height) + 1.5)


# Grey stand-in for the Warden's own head: a bar with two lamps that open and turn to the ball once it is awake.
func _build_head() -> void:
	_head = Node3D.new()
	_head.name = "LampHead"
	_head.visible = false
	add_child(_head)
	var bar := _box(Vector3(9.0, 1.6, 2.0), CraftMeshes.weathered_material(Palette.CHARCOAL, 0.8, 0.2, 0.0, "warden_lamp_bar", true))
	bar.reparent(_head, false)
	for side in [-1.0, 1.0]:
		var lamp := _box(Vector3(3.2, 3.2, 0.8), CraftMeshes.weathered_material(Palette.LEDGER_CREAM, 0.3, 0.0, 2.5, "warden_lamp", false))
		lamp.reparent(_head, false)
		lamp.position = Vector3(side * 3.0, 0.0, 1.4)
		_lamps.append(lamp)


func _build(job: Dictionary) -> void:
	var outlet: Dictionary = job.row.outlet
	var at := _v3(outlet.at)
	var size := _v3(outlet.size)
	var turn := deg_to_rad(float(outlet.yaw_deg))
	var mouth := _box(Vector3(size.x + 4.0, 5.0, size.z + 4.0), CraftMeshes.weathered_material(Palette.CHARCOAL, 0.8, 0.2, 0.0, "outlet_mouth", true))
	mouth.position = at
	mouth.rotation.y = turn
	var fall := _box(size, CraftMeshes.weathered_material(Palette.ICE, 0.35, 0.0, 0.0, "outlet_water", false))
	fall.rotation.y = turn
	job.fall = fall
	_pose(job)


func _box(size: Vector3, look: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	view.mesh = box
	view.material_override = look
	add_child(view)
	return view


func _pour(delta: float) -> void:
	for job in _jobs:
		if job.t < 1.0 and finished.has(String(job.row.id)):
			job.t = minf(1.0, job.t + delta / POUR_S)
			_pose(job)


func _pose(job: Dictionary) -> void:
	if job.fall == null:
		return
	var tall := float(job.row.outlet.size[1])
	var shown := maxf(DRY, float(job.t) * float(job.t))
	job.fall.visible = job.t > 0.0
	job.fall.scale.y = shown
	job.fall.position = _v3(job.row.outlet.at) + Vector3.DOWN * tall * shown * 0.5


static func _v3(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])
