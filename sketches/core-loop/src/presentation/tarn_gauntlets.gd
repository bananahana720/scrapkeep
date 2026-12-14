extends RefCounted

const Forge := preload("res://src/presentation/pilot_forge.gd")
const Palette := preload("res://src/core/palette.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Contacts := preload("res://src/presentation/tarn_gauntlets_contacts.gd")
const TarnClaw := preload("res://src/combat/tarn_claw.gd")

enum Stroke { REST, SWEEP, SNAP, PULL, RISE, SLAM, REND, PEAK, HURL, FINISH }

var _arms: Array[Node3D] = []
var _anchors: Array[Vector3] = []
var _forearms: Array[Node3D] = []
var _struts: Array[Node3D] = []
var _contacts: Contacts
var _effects: Node
var _vanes: Node3D
var _hinges: Array[Node3D] = []
var _braces: Array[Node3D] = []
var _upper: Array[Node3D] = []
var _lower: Array[Node3D] = []
var _rakes: Array[Node3D] = []
var _sparks: Array[Node3D] = []
var _flash_age := 1.0
var _flash_side := 0
var _grade := 0.0
var _shocks: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _combat: Node
var _stroke := Stroke.REST
var _side := 0
var _elapsed := 0.0
var _latched := false
var _rend := false


static func fit(pod: Node3D, events: GameEvents, combat: Node, world: Node):
	var bank := pod.get_node_or_null("CarrierBank") as Node3D
	if bank == null:
		return null
	for suffix in ["_L", "_R"]:
		for part in ["ClawUpper", "ClawLower", "ClawPivot"]:
			if not bank.has_node(part + suffix):
				return null
	var rig := new()
	rig._combat = combat
	rig._contacts = Contacts.new(world)
	if world != null:
		rig._effects = world.get_node_or_null("PresentationFx")
		rig._vanes = world.get_node_or_null("Presentation/PanelFx/InductionVanes")
		events.near_miss.connect(rig._clear_ring)
	var upper := _blade(true)
	var lower := _blade(false)
	var rakes := _rake_mesh()
	var spark := _spark_mesh()
	var strut := _strut()
	for suffix in ["_L", "_R"]:
		var arm := Node3D.new()
		arm.name = "Redjaw" + suffix
		arm.position = bank.get_node("ClawPivot" + suffix).position
		bank.add_child(arm)
		rig._arms.append(arm)
		rig._anchors.append(arm.position)
		var link := Forge.mount(bank, "Hydraulic" + suffix, strut)
		rig._struts.append(link)
		rig._forearms.append(Forge.mount(bank, "Forearm" + suffix, strut))
		if rig._vanes != null:
			rig._hinges.append(rig._vanes.get_node_or_null("Vane1" if suffix == "_L" else "Vane0"))
			var brace := Forge.mount(bank, "VaneBrace" + suffix, strut)
			brace.hide()
			rig._braces.append(brace)
		rig._upper.append(Forge.mount(arm, "Sickle", upper))
		rig._lower.append(Forge.mount(arm, "Fang", lower))
		rig._rakes.append(Forge.mount(arm, "Rake", rakes))
		rig._sparks.append(Forge.mount(arm, "KnuckleSpark", spark))
		bank.get_node("ClawUpper" + suffix).hide()
		bank.get_node("ClawLower" + suffix).hide()
	events.shot_fired.connect(rig._shot)
	events.enemy_struck.connect(rig._hit)
	events.line_state_changed.connect(rig._line)
	events.slot_cast.connect(rig._cast)
	events.jumped.connect(rig._strike.bind(Stroke.RISE).unbind(1))
	events.ultimate_started.connect(rig._start)
	events.ultimate_peak.connect(rig._peak)
	events.ultimate_landed.connect(rig._land)
	var claw := combat.get_node_or_null("TarnClaw") as TarnClaw if combat != null else null
	if claw != null:
		claw.snatch_swung.connect(rig._snatch)
		claw.hurled.connect(rig._strike.bind(Stroke.HURL))
	return rig


static func _strut() -> ArrayMesh:
	var forge := Forge.new()
	forge.ridge([Vector4(0, 0, 0, 0.102), Vector4(1, 0, 0, 0.089)], Forge.BONE, 0.088)
	forge.ridge([Vector4(0, 0, 0, 0.125), Vector4(0.53, 0, 0, 0.11)], Forge.RED, 0.104)
	forge.ridge([Vector4(0.4, 0, 0, 0.13), Vector4(0.55, 0, 0, 0.13)], Forge.GOLD, 0.115)
	return forge.finish()


func plant(at: Vector3, normal: Vector3, strength: float) -> void:
	_strike(Stroke.SLAM)
	_flash()
	_contacts.plant(at, normal, strength)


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
			var angle := lerpf(1.12 - index * 0.23, -0.72 - index * 0.13, fraction)
			var radius := 0.74 + index * 0.175 + fraction * 0.09
			var edge := fraction * (1.0 - smoothstep(0.72, 1.0, fraction))
			spine.append(Vector4(radius * cos(angle), radius * sin(angle), 0.09 - 0.22 * fraction,
				0.002 + edge * (0.062 + 0.032 * index)))
		forge.ridge(spine, [Forge.EMBER, Forge.GOLD, Forge.BONE][index], 0.0)
	forge.ridge([Vector4(1.14, -0.46, 0, 0.004), Vector4(0.89, -0.83, 0, 0.097),
		Vector4(0.39, -1.15, 0, 0.003)], Forge.GOLD, 0.0)
	return forge.finish()


static func _spark_mesh() -> ArrayMesh:
	var forge := Forge.new()
	for index in 7:
		var ray := Vector2.from_angle(-1.41 + index * 0.47)
		var tip := ray * (0.73 if index % 2 else 0.43)
		forge.ridge([Vector4(0, 0, 0, 0.008), Vector4(ray.x * 0.18, ray.y * 0.18, 0, 0.074),
			Vector4(tip.x, tip.y, 0, 0.002)], Forge.BONE if index % 2 else Forge.EMBER, 0.0)
	forge.boss(Vector3.ZERO, Vector3(0.154, 0.154, 0.047), Forge.GOLD, 4)
	return forge.finish()


func _strike(stroke: Stroke, side := 0) -> void:
	_stroke = stroke
	_side = side
	_elapsed = 0.0


func reset() -> void:
	_rend = false
	_latched = false
	_flash_age = 1.0
	_shocks.fill(Vector2.ZERO)
	_strike(Stroke.REST)


func suspension(grade: float, delta: float) -> Vector2:
	var change := grade - _grade if delta > 0.0 else 0.0
	_grade = grade
	for index in 2:
		var shock := _shocks[index]
		shock.y = clampf(shock.y + change * (0.59 if index == 0 else -0.59), -0.64, 0.64)
		_shocks[index] = shock.rotated(-delta * (24.0 - index * 6.0)) * exp(-delta * (9.0 - index * 2.0))
	return Vector2(_shocks[0].x, _shocks[1].x)


func _flash() -> void:
	_flash_side = _side
	_flash_age = 0.0


func _hit(_enemy: Node3D, kind: String, _force: float) -> void:
	if kind == "claw" and _elapsed < 0.4 and _stroke in [Stroke.SWEEP, Stroke.SNAP, Stroke.PULL, Stroke.REND, Stroke.PEAK]:
		_flash()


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


func _land(id: String, _at: Vector3, hits: int, _damage: float) -> void:
	if id in TarnClaw.SET_PIECES:
		_rend = false
		_strike(Stroke.FINISH)
		if hits > 0:
			_flash()


func _clear_ring(_kind: String, at: Vector3) -> void:
	if not is_instance_valid(_effects):
		return
	# The near-miss chevron already flies high. Keep its ring above the ears too.
	for cue in _effects.get_children():
		if not (cue is MeshInstance3D and cue.visible and cue.mesh is TorusMesh and cue.global_position.is_equal_approx(at)):
			continue
		var material := cue.material_override as ShaderMaterial
		if material != null and material.get_shader_parameter("tint") == Palette.AMBER:
			cue.global_position += Vector3.UP * 1.85


static func _connect_link(link: Node3D, end: Vector3) -> void:
	var reach := end - link.position
	var axis := Vector3.BACK if absf(reach.z) < reach.length() * 0.95 else Vector3.UP
	var up := axis.cross(reach).normalized()
	link.basis = Basis(reach, up, reach.cross(up).normalized())


func step(delta: float, speed: float, reduced: bool, stroke: Vector2, phase: float, center: Vector3) -> void:
	_contacts.seat_meter(center)
	_elapsed += delta
	_flash_age += delta
	var travel := clampf(speed / 23.0, 0.0, 1.0)
	var motion := 0.22 if reduced else 1.0
	var load := 1.0 - smoothstep(0.065, 0.165, _elapsed)
	var strike := smoothstep(0.065, 0.155, _elapsed) * (1.0 - smoothstep(0.19, 0.52, _elapsed))
	var lift := smoothstep(0.0, 0.065, _elapsed) * load
	# Match the vane carriage as the pod turns broadside under the camera.
	var carriage := Basis.IDENTITY
	var bank := _arms[0].get_parent() as Node3D
	if is_instance_valid(_vanes) and _vanes.is_visible_in_tree():
		carriage = bank.global_basis.inverse() * _vanes.global_basis
	for index in 2:
		var side := index * 2 - 1
		var swing := sin(phase) * side * (0.044 + travel * 0.14)
		var gape := 0.225 + travel * 0.086 + cos(phase) * 0.045
		var yaw := 0.13 + travel * 0.23
		var cut := 0.0
		var spread := 0.0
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
					swing += (lift * 0.65 - strike * 0.97) * heft * (-1.0 if _side == 1 else 1.0)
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
					var impact := 1.0 - smoothstep(0.15, 0.52 + index * 0.09, _elapsed)
					spread = 0.39 * impact
					swing -= 1.36 * impact
					gape += 0.37 * impact
					yaw -= 0.37 * impact
					cut = 1.86 if _stroke == Stroke.FINISH else 1.42
		# Send the wrist out as the jaws open so the inner blade clears the ears.
		var roll := clampf(swing * motion + stroke[index] * 0.57, -1.24, 1.24)
		var extension := smoothstep(0.85, 1.65, absf(roll) + absf(gape) * motion)
		var reach := absf(stroke[index]) * 0.37 + spread * motion + extension * 0.29
		var wrist := _anchors[index] + Vector3(side * reach, stroke[index], -stroke[index] * 0.6)
		_arms[index].position = carriage * wrist
		var link := _struts[index]
		var forearm := _forearms[index]
		var base := _anchors[index] - Vector3(side * 0.47, 0.29, -0.13)
		link.position = carriage * base
		forearm.position = carriage * (base.lerp(wrist, 0.46) + Vector3(side * 0.06, 0.13, 0.12))
		_connect_link(link, forearm.position)
		_connect_link(forearm, _arms[index].position)
		if not _braces.is_empty():
			var brace := _braces[index]
			var vane := _hinges[index]
			brace.visible = is_instance_valid(vane) and vane.is_visible_in_tree()
			if brace.visible:
				brace.position = forearm.position
				_connect_link(brace, bank.to_local(vane.global_position))
		var turn := Basis.from_euler(Vector3(0, side * minf(yaw, 0.98) * motion, side * roll))
		_arms[index].basis = carriage * turn
		_upper[index].basis = Basis(Vector3.BACK, side * gape * motion).scaled_local(Vector3(side, 1, 1))
		_lower[index].basis = Basis(Vector3.BACK, -side * gape * motion).scaled_local(Vector3(side, 1, 1))
		_streak(index, side, cut, reduced, turn)


func _streak(index: int, side: int, cut: float, reduced: bool, turn: Basis) -> void:
	var rake := _rakes[index]
	var spark := _sparks[index]
	var duration := 0.5 if _stroke in [Stroke.SLAM, Stroke.FINISH] else 0.32
	rake.visible = not reduced and cut > 0.0 and _elapsed < duration
	spark.visible = not reduced and _flash_age < 0.19 and (_flash_side == 0 or _flash_side == side)
	if not rake.visible and not spark.visible:
		return
	var outward := turn.transposed().scaled_local(Vector3(side, 1, 1))
	if rake.visible:
		var span := _elapsed / duration
		rake.position = outward * Vector3(0.12, 0.27 * sin(PI * span), 0.0)
		var direction := -1.0 if _side == 1 or _stroke == Stroke.PEAK else 1.0
		var arc := Basis(Vector3.BACK, 0.32 - span * 0.68)
		var width := 1.0 - smoothstep(0.58, 1.0, span) * 0.94
		rake.basis = outward.scaled_local(Vector3(1, direction, 1)) * arc.scaled_local(Vector3(1, width, 1) * cut * (0.76 + span * 0.52))
	if spark.visible:
		var age := _flash_age / 0.19
		spark.position = outward * Vector3(0.29 + age * 0.54, 0.07 - age * 0.12, 0.26)
		spark.basis = outward.scaled_local(Vector3.ONE * (1.0 - smoothstep(0.28, 1.0, age) * 0.98))
