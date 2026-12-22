extends RefCounted

# A current, in metres relative to the foot of the spillway. Leave either
# bank and gravity takes over. Only the idle pickup reaches beyond the banks.
var foot: Vector3
var width: float
var bend: float
var rise: float
var run: float
var lift: float
var spill: float
var pickup: float
var _idle := 0.0
var _collecting := false
var _climbed := false
var _rig


func _init(exit: Dictionary, ground: Node, cruise: float) -> void:
	var row: Dictionary = exit["river"]
	var p: Array = row["foot"]
	foot = Vector3(p[0], p[1], p[2])
	width = row["width_m"]
	bend = row["bend_m"]
	rise = row["rise_m"]
	run = row["run_m"]
	lift = row["lift_mps"]
	spill = maxf(row["spill_mps"], cruise * float(exit["speed_cruise"]))
	pickup = row["pickup_s"]
	_rig = ground.find_child("DamRig", true, false)
	if _rig != null:
		_rig.release_gates()


func clear() -> void:
	if is_instance_valid(_rig):
		_rig.reset_gates()


func step(delta: float, player, offers: Array, chosen: bool) -> bool:
	var pos: Vector3 = player.shown_position() - foot
	var v: Vector3 = player.state.velocity
	var gravity: float = player.tuning.f("gravity")
	if v.length() < 1.5:
		_idle += delta
	else:
		_idle = 0.0
	if _idle >= pickup:
		_collecting = true
	if not chosen:
		if _collecting and not offers.is_empty():
			var gate: Dictionary = offers[offers.size() / 2]
			var to: Vector3 = gate.at - foot - pos
			to.y = 0.0
			var side := -1.0 if to.dot(gate.facing) < 0.0 else 1.0
			_push_toward(player, to + gate.facing * side * 4.0, v)
		return false
	if absf(pos.x) > width * 0.5 or pos.z < -100.0:
		if _collecting:
			_push_toward(player, Vector3(-pos.x, 0.0, -pos.z - 20.0), v)
		return false
	_collecting = false
	if pos.y >= rise - 5.0:
		_climbed = true
	if _climbed and pos.z >= run and pos.y > rise - 10.0:
		return true
	player.add_external_accel(current(pos, v, gravity))
	return false


func _push_toward(player, to: Vector3, v: Vector3) -> void:
	var drift := to.normalized() * 10.0 - Vector3(v.x, 0.0, v.z)
	player.add_external_accel(drift.limit_length(9.0))


func current(p: Vector3, v: Vector3, gravity: float) -> Vector3:
	if p.z < 0.0 and p.y < 10.0:
		return Vector3.BACK * clampf((lift - v.z) * 3.0, 0.0, 35.0)
	# The bend supplies centripetal force. Pressure falls off as the ball
	# matches the water, leaving its lateral motion entirely to the driver.
	var forward := clampf((bend - p.z) * 5.0 - v.z * 4.0, -75.0, 45.0)
	var up := clampf((lift - v.y) * 5.0 + gravity, 0.0, 87.0)
	# Gravity rounds the upper lip. A shallow upwelling carries the ball
	# across both parapets, then it falls into the next park.
	var head := lift * lift / (2.0 * gravity)
	if p.y >= rise - head:
		forward = clampf((spill - v.z) * 4.0, 0.0, 35.0)
		up = clampf(gravity + (rise - p.y) * 5.0 - v.y * 6.0, 0.0, gravity * 2.0)
	return Vector3(0.0, up, forward)
