extends Node3D

const Crests := preload("res://src/presentation/pilot_crests.gd")
const Gauntlets := preload("res://src/presentation/tarn_gauntlets.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Outriggers := preload("res://src/presentation/pilot_signature_outriggers.gd")

var _crests: Array[Node3D] = []
var _ruff: Node3D
var _seat: Transform3D
var _bounce := Vector2.ZERO
var _last_heave := 0.0
var _brace_left := 0.0
var _flex := 0.0
var _kick := 0.0
var _recoil := 0.0
var _deployed := false
var _gauntlets: Gauntlets
var _outriggers: Outriggers
var _travel := Vector2.ZERO
var _phase := 0.0
var _impact := 0.0
var _impact_age := 0.0
var _record: Dictionary


static func fit(record: Dictionary, context) -> void:
	var id: String = record["class"]
	if not Crests.FITTINGS.has(id):
		return
	var pod := record.pod as Node3D
	if pod.has_node("PilotSignature"):
		return
	var rig := new()
	rig.name = "PilotSignature"
	pod.add_child(rig)
	rig._record = record
	rig._crests = Crests.mount(record.pilot, id)
	rig._flex = Crests.FITTINGS[id].flex
	var events := context.get("events") as GameEvents
	if events == null:
		return
	events.shot_fired.connect(rig._pulse.bind(0.65).unbind(3))
	events.slot_cast.connect(rig._pulse.bind(1.0).unbind(3))
	events.slammed.connect(rig._slam)
	events.landed.connect(rig._land)
	events.jumped.connect(rig._pulse.bind(0.8).unbind(1))
	events.ultimate_started.connect(rig._deploy.bind(true).unbind(5))
	events.ultimate_landed.connect(rig._deploy.bind(false).unbind(4))
	events.ultimate_cancelled.connect(rig._reset.unbind(3))
	events.stage_content_cleared.connect(rig._reset.unbind(1))
	events.player_died.connect(rig._reset)
	if Crests.FITTINGS[id].get("gauntlets", false):
		rig._gauntlets = Gauntlets.fit(pod, events, context.get("spawner"), context.get("root"))
		if not rig._crests.is_empty():
			rig._seat = record.pilot.transform
			rig._ruff = rig._crests[0].get_parent().get_node("TigerRuff")
		rig.process_priority = 1
	else:
		rig._outriggers = Outriggers.new(pod, Crests.FITTINGS[id].kit, events, record.player)
		events.line_skill_fired.connect(rig._pulse.bind(1.0).unbind(4))
	rig.step(0.0)


func _pulse(force: float) -> void:
	_kick = maxf(force, _kick)
	_recoil = maxf(force, _recoil)


func _land(speed: float) -> void:
	var weight := clampf(speed / 28.0, 0.0, 0.75)
	if _impact_age > 0.16 or weight >= _impact:
		_impact = weight
		_impact_age = 0.0


func _slam(at: Vector3, strength: float, _flatness: float) -> void:
	_kick = 1.0
	_recoil = 0.0
	_impact = clampf(strength, 0.0, 1.0)
	_impact_age = 0.0
	if _gauntlets != null and strength >= 0.05:
		_gauntlets.plant(at, _record.player.state.contact_normal, strength)
		if strength >= 0.65:
			_brace_left = 0.28


func _deploy(active: bool) -> void:
	if not active and _deployed and _gauntlets != null:
		_brace_left = 0.28
	_deployed = active
	_pulse(1.0)


func _reset() -> void:
	_deployed = false
	_kick = 0.0
	_recoil = 0.0
	_phase = 0.0
	_impact = 0.0
	_impact_age = 0.0
	_brace_left = 0.0
	if _ruff != null:
		_ruff.transform = Transform3D.IDENTITY
	_travel = Vector2.ZERO
	_bounce = Vector2.ZERO
	_last_heave = 0.0
	for crest in _crests:
		crest.rotation.z = 0.0
	if _gauntlets != null:
		_gauntlets.reset()
	if _outriggers != null:
		_outriggers.reset()
	step(0.0)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	var reduced := MotionPrefs.reduced_motion or bool(_record.get("reduced_pref", false))
	if _ruff != null or _kick > 0.0 or _deployed or _brace_left > 0.0:
		_kick = move_toward(_kick, 0.0, delta * 3.8)
		var fold := _flex * (_kick * _kick - (0.7 if _deployed else 0.0))
		_brace_left = maxf(0.0, _brace_left - delta)
		if _ruff != null:
			var brace := smoothstep(0.0, 0.19, _brace_left)
			var squeeze := brace * (0.024 if reduced else 0.12)
			_ruff.scale.y = 1.0 - squeeze
			_ruff.position.y = 0.18 * squeeze
			fold += brace * 0.67
		for crest in _crests:
			crest.rotation.z = -signf(crest.position.x) * fold * (0.18 if reduced else 1.0)
	if _gauntlets == null and _outriggers == null:
		return
	if not is_inside_tree():
		return
	var player = _record.player
	var velocity: Vector3 = player.planar_velocity()
	var speed := velocity.length()
	var right := global_basis.x.normalized()
	var grade: float = player.state.contact_normal.dot(right)
	var lean := clampf(velocity.dot(right) / 20.0 + grade, -1.0, 1.0)
	var heave := clampf(player.state.velocity.y / 18.0, -1.0, 1.0)
	_phase = fmod(_phase + delta * (2.5 + minf(speed, 35.0) * 0.21), TAU)
	_impact_age += delta
	var stroke := Vector2.ZERO
	for index in 2:
		var side := index * 2 - 1
		var target := -heave * 0.19 - side * lean * 0.14
		_travel[index] = lerpf(_travel[index], target, 1.0 - exp(-delta * (11.0 - index * 4.0)))
		var age := maxf(0.0, _impact_age - index * 0.045)
		var compress := smoothstep(0.0, 0.07, age) - smoothstep(0.11, 0.27, age)
		var rebound := smoothstep(0.13, 0.29, age) - smoothstep(0.29, 0.62, age)
		var cam := sin(_phase + index * 2.61) * minf(speed / 19.0, 1.0) * 0.13
		stroke[index] = _travel[index] + cam + _impact * (0.18 * rebound - 0.33 * compress)
	if _gauntlets != null:
		var shocks := _gauntlets.suspension(grade, delta)
		stroke += shocks
		if _ruff != null:
			_ride(delta, heave, shocks.x - shocks.y, speed, reduced)
	if reduced:
		stroke *= 0.16
	if _gauntlets != null:
		_gauntlets.step(delta, speed, reduced, stroke, _phase, player.shown_position())
	else:
		_recoil = move_toward(_recoil, 0.0, delta * 3.8)
		_outriggers.step(delta, stroke, _phase, _recoil, _deployed, reduced, player)


func _ride(delta: float, heave: float, roll: float, speed: float, reduced: bool) -> void:
	# A change of vertical speed loads the seat. Steady travel lets it settle.
	if delta > 0.0:
		_bounce.y = clampf(_bounce.y + _last_heave - heave, -1.0, 1.0)
	_last_heave = heave
	_bounce = _bounce.rotated(-18.0 * delta) * exp(-7.0 * delta)
	var compress := smoothstep(0.0, 0.07, _impact_age) - smoothstep(0.11, 0.25, _impact_age)
	var rebound := smoothstep(0.13, 0.27, _impact_age) - smoothstep(0.27, 0.58, _impact_age)
	var motion := 0.16 if reduced else 1.0
	# Follow the alternating suspension cams even on a long, steady grade.
	var travel := smoothstep(3.0, 13.0, speed)
	var load := sin(_phase * 2.0) * travel
	var rise := clampf(_bounce.x + _impact * (rebound - compress) + 0.65 * load, -1.0, 1.0) * motion
	var bank := clampf(roll * 0.6 + sin(_phase) * travel * 0.21, -0.24, 0.24) * motion
	var juice: Node3D = _record.player.juice_node()
	var drop := clampf(-juice.position.y - 0.08, 0.0, 0.28) if juice != null else 0.0
	# At full squash the near rim crosses the jaw. Rise through it and
	# square the shoulders toward the chase view only while bracing.
	var brace := smoothstep(0.09, 0.28, drop)
	var camera := get_viewport().get_camera_3d()
	var turn := global_basis.x.dot(camera.global_basis.z) * brace * 0.76 * motion if camera != null else 0.0
	var pose := _seat
	pose.origin.y += 0.17 + drop + 0.18 * brace + 0.085 * rise
	pose.basis = Basis.from_euler(Vector3(0.19 * rise, turn, bank)) * _seat.basis
	_record.pilot.transform = pose
	for ear in _crests:
		ear.rotation.x = rise * 0.32
		ear.rotation.z += bank * 0.7
