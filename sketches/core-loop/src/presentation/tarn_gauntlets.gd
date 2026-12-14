extends RefCounted

const Forge := preload("res://src/presentation/pilot_forge.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const TarnClaw := preload("res://src/combat/tarn_claw.gd")

enum Stroke { REST, SWEEP, SNAP, PULL, RISE, SLAM, REND, PEAK, HURL, FINISH }

var _arms: Array[Node3D] = []
var _upper: Array[Node3D] = []
var _lower: Array[Node3D] = []
var _rakes: Array[Node3D] = []
var _combat: Node
var _stroke := Stroke.REST
var _side := 0
var _elapsed := 0.0
var _stride := 0.0
var _latched := false
var _rend := false


static func fit(pod: Node3D, events: GameEvents, combat: Node):
	var bank := pod.get_node_or_null("CarrierBank") as Node3D
	if bank == null:
		return null
	for suffix in ["_L", "_R"]:
		for part in ["ClawUpper", "ClawLower", "ClawPivot"]:
			if not bank.has_node(part + suffix):
				return null
	var rig := new()
	rig._combat = combat
	var upper := _blade(true)
	var lower := _blade(false)
	var rakes := _rake_mesh()
	for suffix in ["_L", "_R"]:
		var arm := Node3D.new()
		arm.name = "Redjaw" + suffix
		arm.position = bank.get_node("ClawPivot" + suffix).position
		bank.add_child(arm)
		rig._arms.append(arm)
		rig._upper.append(Forge.mount(arm, "Sickle", upper))
		rig._lower.append(Forge.mount(arm, "Fang", lower))
		rig._rakes.append(Forge.mount(arm, "Rake", rakes))
		bank.get_node("ClawUpper" + suffix).hide()
		bank.get_node("ClawLower" + suffix).hide()
	events.shot_fired.connect(rig._shot)
	events.line_state_changed.connect(rig._line)
	events.slot_cast.connect(rig._cast)
	events.jumped.connect(rig._strike.bind(Stroke.RISE).unbind(1))
	events.slammed.connect(rig._strike.bind(Stroke.SLAM).unbind(3))
	events.ultimate_started.connect(rig._start)
	events.ultimate_peak.connect(rig._peak)
	events.ultimate_landed.connect(rig._land)
	var claw := combat.get_node_or_null("TarnClaw") as TarnClaw if combat != null else null
	if claw != null:
		claw.snatch_swung.connect(rig._snatch)
		claw.hurled.connect(rig._strike.bind(Stroke.HURL))
	return rig


static func _blade(upper: bool) -> ArrayMesh:
	var forge := Forge.new()
	var sign_y := 1.0 if upper else -1.0
	var plane := 0.058 if upper else -0.057
	forge.ridge([Vector4(-0.067, -0.03 * sign_y, plane, 0.05), Vector4(0.177, 0.169 * sign_y, plane, 0.148),
		Vector4(0.417, 0.249 * sign_y, plane, 0.133), Vector4(0.57, 0.188 * sign_y, plane, 0.091),
		Vector4(0.626, 0.033 * sign_y, plane, 0.002)], Forge.INK, 0.069)
	for face in [-1.0, 1.0]:
		_inlay(forge, sign_y, plane, face)
		if face == sign_y:
			forge.boss(Vector3(0, 0, face * 0.126), Vector3(0.156, 0.156, face * 0.065), Forge.INK, 10)
			forge.boss(Vector3(0, 0, face * 0.194), Vector3(0.128, 0.128, face * 0.023), Forge.GOLD, 10)
			forge.boss(Vector3(0, 0, face * 0.219), Vector3(0.081, 0.081, face * 0.024), Forge.INK, 6)
			forge.boss(Vector3(0, 0, face * 0.244), Vector3(0.05, 0.05, face * 0.015), Forge.BONE, 6)
	return forge.finish()


static func _inlay(forge: Forge, sign_y: float, plane: float, face: float) -> void:
	forge.ridge([Vector4(-0.02, 0, plane + face * 0.024, 0.035), Vector4(0.179, 0.168 * sign_y, plane + face * 0.042, 0.124),
		Vector4(0.405, 0.248 * sign_y, plane + face * 0.042, 0.106), Vector4(0.533, 0.199 * sign_y, plane + face * 0.041, 0.076),
		Vector4(0.577, 0.115 * sign_y, plane + face * 0.031, 0.002)], Forge.EMBER if sign_y > 0 else Forge.RED, face * 0.077)
	forge.ridge([Vector4(0.366, 0.18 * sign_y, plane + face * 0.113, 0.004), Vector4(0.551, 0.187 * sign_y, plane + face * 0.098, 0.074),
		Vector4(0.644, 0.074 * sign_y, plane + face * 0.064, 0.064), Vector4(0.615, -0.088 * sign_y, plane, 0.002)], Forge.BONE, face * 0.055)
	for offset in [0.0, 0.115]:
		forge.ridge([Vector4(0.134 + offset, (0.267 + offset * 0.39) * sign_y, plane + face * 0.091, 0.028),
			Vector4(0.208 + offset, (0.189 + offset * 0.39) * sign_y, plane + face * 0.127, 0.034),
			Vector4(0.277 + offset, (0.12 + offset * 0.39) * sign_y, plane + face * 0.119, 0.001)], Forge.INK, face * 0.016)


static func _rake_mesh() -> ArrayMesh:
	var forge := Forge.new()
	for index in 3:
		var spine: Array[Vector4] = []
		for segment in 17:
			var fraction := segment / 16.0
			var angle := lerpf(1.65 - index * 0.16, -0.55, fraction)
			var radius := 0.78 + index * 0.141 + fraction * 0.08
			spine.append(Vector4(radius * cos(angle), radius * sin(angle), 0.13 - 0.51 * fraction,
				0.001 + sin(fraction * PI) * (0.034 + 0.013 * index)))
		forge.ridge(spine, [Forge.EMBER, Forge.GOLD, Forge.BONE][index], 0.02)
	return forge.finish()


func _strike(stroke: Stroke, side := 0) -> void:
	_stroke = stroke
	_side = side
	_elapsed = 0.0


func reset() -> void:
	_rend = false
	_latched = false
	_stride = 0.0
	_strike(Stroke.REST)


func _shot(weapon: String, _from: Vector3, _to: Vector3) -> void:
	if weapon == "claw_sweep" and not _rend:
		var beat: int = _combat.last_shot.get("beat", 0) if _combat != null else 0
		_strike(Stroke.SWEEP, -1 if beat == 1 else (1 if beat == 2 else 0))


func _line(state: String, _target: Node3D, _at: Vector3, _cause: String) -> void:
	var pulling := state in ["latched_body", "latched_world", "smash_committed"]
	if pulling and not _latched:
		_strike(Stroke.PULL)
	elif _latched and not pulling:
		_strike(Stroke.HURL)
	_latched = pulling


func _cast(_slot: String, ability: String, _at: Vector3) -> void:
	if ability == "clamp":
		_strike(Stroke.SNAP)
	elif ability in ["claw_pull", "claw_drag"]:
		_strike(Stroke.PULL)


func _start(id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float) -> void:
	if id in TarnClaw.SET_PIECES:
		_rend = true
		_strike(Stroke.REND)


func _snatch(side: int) -> void:
	_strike(Stroke.REND, side)


func _peak(id: String, _at: Vector3) -> void:
	if id in TarnClaw.SET_PIECES:
		_strike(Stroke.PEAK)


func _land(id: String, _at: Vector3, _hits: int, _damage: float) -> void:
	if id in TarnClaw.SET_PIECES:
		_rend = false
		_strike(Stroke.FINISH)


func step(delta: float, speed: float, reduced: bool) -> void:
	_elapsed += delta
	_stride = fmod(_stride + delta * (2.5 + minf(speed, 35.0) * 0.21), TAU)
	var travel := clampf(speed / 23.0, 0.0, 1.0)
	var motion := 0.22 if reduced else 1.0
	var load := 1.0 - smoothstep(0.065, 0.165, _elapsed)
	var strike := smoothstep(0.065, 0.155, _elapsed) * (1.0 - smoothstep(0.19, 0.52, _elapsed))
	var lift := smoothstep(0.0, 0.065, _elapsed) * load
	for index in 2:
		var side := index * 2 - 1
		var swing := sin(_stride) * side * (0.044 + travel * 0.14)
		var gape := 0.225 + travel * 0.086 + cos(_stride) * 0.045
		var yaw := 0.13 + travel * 0.23
		var cut := 0.0
		if _latched:
			gape = -0.105
			yaw = 0.95
		if _rend:
			gape += 0.25
			swing += 0.25
		if _side == 0 or _side == side:
			match _stroke:
				Stroke.SWEEP, Stroke.REND:
					var heft := 1.22 if _side == 0 or _rend else 1.0
					swing += (lift * 0.65 - strike * 0.97) * heft
					gape += lift * 0.46 - strike * 0.33
					yaw += strike * 0.57
					cut = heft
				Stroke.PULL, Stroke.SNAP:
					gape = lerpf(gape + lift * 0.59, -0.115, strike)
					yaw += lift * 0.56 - strike * 0.24
					swing += lift * 0.49 - strike * 0.41
				Stroke.RISE, Stroke.PEAK, Stroke.HURL:
					swing += (lift + strike) * 0.77
					gape += (lift + strike) * 0.35
					cut = 1.36 if _stroke == Stroke.PEAK else 0.0
				Stroke.SLAM, Stroke.FINISH:
					var impact := 1.0 - smoothstep(0.15, 0.55, _elapsed)
					swing -= 1.4 * impact
					gape += 0.37 * impact
					yaw -= 0.37 * impact
					cut = 1.86 if _stroke == Stroke.FINISH else 1.42
		_arms[index].rotation = Vector3(0, side * yaw * motion, side * swing * motion)
		_upper[index].basis = Basis(Vector3.BACK, side * gape * motion).scaled_local(Vector3(side, 1, 1))
		_lower[index].basis = Basis(Vector3.BACK, -side * gape * motion).scaled_local(Vector3(side, 1, 1))
		var rake := _rakes[index]
		var duration := 0.5 if _stroke in [Stroke.SLAM, Stroke.FINISH] else 0.32
		rake.visible = not reduced and cut > 0.0 and _elapsed < duration
		if rake.visible:
			var span := _elapsed / duration
			rake.rotation = Vector3(0.0, -side * yaw * 0.76, side * (0.49 - span * 1.51))
			rake.scale = Vector3(side, 1.0 - smoothstep(0.58, 1.0, span) * 0.94, 1) * cut * (0.7 + span * 0.53)
