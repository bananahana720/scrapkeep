extends Node3D

# Stay or go: one thing in a park that a ball hits on purpose to raise the stakes, up to three steps (a park's
# stay_rows entry). Each step sends more machines, from a place you can see, and makes every job done after it leave a
# find in the pot. The pot is paid at once when the Warden falls. The step shows as a big piece that moves into place,
# so it can be counted from anywhere without a word. Leaving it alone is always fine.
# It takes hits until the Warden fight begins: a step has to stand through the park, not just the last blow.
# It has no body and never touches the ball. Nothing here is saved: a stage entered again starts at step 0.

const Activities := preload("res://src/world/activities.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const LoopTally := preload("res://src/core/loop_tally.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const MODEL_PATH := "res://assets/models/%s.glb"
const HIT_UP_M := 5.0
const HIT_DOWN_M := 2.0
# The ball has to leave by this much before it can hit again, so rolling on the spot is one hit.
const LEAVE_M := 3.0
const RAISE_S := 2.4
const FIRST_COMPANY_S := 1.5
const FULL_RETRY_S := 4.0
# Closer to the machines' place than this, the way they come from is the way from the thing you hit.
const FROM_NEAR_M := 12.0
const IDLE_TURN := 0.5
const RAISE_TURN := 7.0
const FURLED := 0.07

signal raised(step: int)
signal paid(step: int, finds: Array)

var step := 0
var pot: Array[String] = []

var _ctx
var _row := {}
var _hit := {}
var _hit_at := Vector3.ZERO
var _near := true
var _company: Array[Dictionary] = []
var _calls: Array[Dictionary] = []
var _pieces: Array[Dictionary] = []
var _wheel: Node3D


static func rows_in(park: Dictionary) -> Array:
	return park.get("stay_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Stay_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_row = row
	_hit = row["hit"]
	_hit_at = _ground(_hit.at)
	for group in row.company:
		_company.append({"row": group, "left": 0.0})
	for call_row in row.calls:
		_calls.append({"row": call_row, "left": 0.0, "done": false})
	_ctx.events.activity_done.connect(_on_job_done)
	_ctx.events.beacon_unsealed.connect(_on_warden_down)
	if draw:
		_build()


func hit_at() -> Vector3:
	return _hit_at


func steps() -> int:
	return (_row.steps as Array).size()


# How far the piece of a step has come, 0 at rest and 1 in place.
func shown(index: int) -> float:
	return float(_pieces[index].t) if index < _pieces.size() else 0.0


func can_raise() -> bool:
	return step < steps() and _standing() and not _ctx.flow.engaged() \
		and _ctx.player.tuning.option("overtime") == "on"


func raise() -> bool:
	if not can_raise():
		return false
	step += 1
	_world().director.trigger_risk_beacon()
	for group in _company + _calls:
		if int(group.row.from_step) == step:
			group.left = FIRST_COMPANY_S
	LoopTally.note(_ctx.run, "overtime")
	_ctx.events.world_fact.emit("overtime_rung", _hit_at)
	raised.emit(step)
	return true


func _standing() -> bool:
	return _ctx.flow.in_stage() and _ctx.flow.sealed and is_instance_valid(_ctx.flow.warden)


func _world():
	return _ctx.root.world


func _ground(at: Array) -> Vector3:
	return Vector3(at[0], _ctx.terrain.height(at[0], at[1]), at[1])


func _physics_process(delta: float) -> void:
	_move_pieces(delta)
	if not _standing():
		return
	_watch_ball(_ctx.player.shown_position(), _ctx.player.state.velocity.length())
	if step > 0 and _ctx.can_spawn():
		_send(delta)


func _watch_ball(ball: Vector3, speed: float) -> void:
	var flat := Vector2(ball.x - _hit_at.x, ball.z - _hit_at.z).length()
	var up := ball.y - _hit_at.y
	var reach := float(_hit.reach_m)
	if flat > reach + LEAVE_M or up > HIT_UP_M + LEAVE_M or up < -HIT_DOWN_M - LEAVE_M:
		_near = false
	elif not _near and flat <= reach and up <= HIT_UP_M and up >= -HIT_DOWN_M \
			and speed >= Activities.RAM_MIN_PER_CRUISE * _ctx.player.tuning.tier_cruise():
		_near = true
		raise()


func _send(delta: float) -> void:
	for group in _company:
		if int(group.row.from_step) > step:
			continue
		group.left -= delta
		if group.left <= 0.0:
			group.left += float(group.row.every_s) if _land(group.row) else FULL_RETRY_S
	for call_row in _calls:
		if call_row.done or int(call_row.row.from_step) > step:
			continue
		call_row.left -= delta
		if call_row.left <= 0.0:
			# A row that runs already, or waits for its clear ground, is asked again later.
			var started: bool = _world().events.trigger_event(String(call_row.row.event))
			var every := float(call_row.row.every_s)
			call_row.done = started and every <= 0.0
			call_row.left += every if started else FULL_RETRY_S


# The director warns, finds safe ground and lands them, on the side of the ball that faces their place.
func _land(group: Dictionary) -> bool:
	var director = _world().director
	if _world().director_held() >= director.cap():
		return false
	var at: Vector3 = _ctx.player.shown_position()
	var ball := Vector2(at.x, at.z)
	return director.request_arrivals(String(group.kind), int(group.count), ball, way(group, ball)) > 0


func way(group: Dictionary, ball: Vector2) -> Vector2:
	var from := Vector2(group.from[0], group.from[1])
	if from.distance_to(ball) > FROM_NEAR_M:
		return (from - ball).normalized()
	return (from - Vector2(_hit_at.x, _hit_at.z)).normalized()


func _on_job_done(_id: String, _at: Vector3) -> void:
	if step > 0 and _standing():
		pot.append(String(_row.steps[step - 1].find))


func _on_warden_down(_stage: int) -> void:
	if step <= 0:
		return
	var at: Vector3 = _ctx.player.shown_position()
	var finds := pot.duplicate()
	var last := step
	_world().director.clear_risk_beacons()
	_ctx.build.overtime_paid(at, step, finds)
	_ctx.events.world_fact.emit("overtime_paid", at)
	step = 0
	pot.clear()
	paid.emit(last, finds)


func _build() -> void:
	var foot := _ground(_hit.at)
	var thing: Node3D = load(MODEL_PATH % String(_hit.model)).instantiate()
	thing.scale = Vector3.ONE * float(_hit.scale)
	thing.position = foot
	thing.rotation.y = deg_to_rad(float(_hit.yaw_deg))
	add_child(thing)
	_wheel = thing.find_child("Wheel", true, false)
	for stand in _row.get("stands", []):
		_box(stand.size, "steel").position = _ground(stand.at) + Vector3.UP * float(stand.size[1]) * 0.5
	for index in steps():
		var piece: Dictionary = _row.steps[index].piece
		var body := _box(piece.size, String(piece.look))
		body.rotation.y = deg_to_rad(float(piece.yaw_deg))
		_pieces.append({"row": piece, "node": body, "foot": _ground(piece.at), "t": 0.0})
		_pose(_pieces[-1])


func _box(size: Array, look: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size[0], size[1], size[2])
	view.mesh = box
	view.material_override = CraftMeshes.weathered_material(Palette.SAND, 0.92, 0.0, 0.0, "stay_cloth", false) if look == "cloth" \
		else CraftMeshes.weathered_material(Palette.STEEL, 0.6, 0.5, 0.0, "stay_steel", true)
	add_child(view)
	return view


func _move_pieces(delta: float) -> void:
	var moving := false
	for index in _pieces.size():
		var piece := _pieces[index]
		if index < step and piece.t < 1.0:
			piece.t = minf(1.0, piece.t + delta / RAISE_S)
			moving = true
			_pose(piece)
	if _wheel != null and not MotionPrefs.reduced_motion:
		# It turns slowly while it still takes a hit, and stands still when it does not.
		_wheel.rotate_z(delta * (RAISE_TURN if moving else IDLE_TURN if can_raise() else 0.0))


# "rise" lifts a piece until its foot is at "high". "unfurl" lifts a rolled cloth by its upper edge, then lets it fall open.
func _pose(piece: Dictionary) -> void:
	var row: Dictionary = piece.row
	var half := float(row.size[1]) * 0.5
	var t: float = piece.t
	if row.move == "unfurl":
		var open := lerpf(FURLED, 1.0, smoothstep(0.5, 1.0, t))
		piece.node.scale.y = open
		piece.node.position = piece.foot + Vector3.UP * (lerpf(float(row.low), float(row.high), smoothstep(0.0, 0.5, t)) - half * open)
	else:
		piece.node.position = piece.foot + Vector3.UP * (lerpf(float(row.low), float(row.high), smoothstep(0.0, 1.0, t)) + half)
