extends RefCounted

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const STEP_SMOOTH := 0.0
const STEP_30 := 30.0
const STEP_HZ := STEP_30

const LEVER_DEG := 35.0
const CRANK_DEG := 180.0
const PLUNGER_M := 0.06
const THROW_S := 0.08
const RETURN_S := 0.25
const TRIGGER_DEG := 12.0
const TRIGGER_S := 0.06
const TRIGGER_INTERVAL := 0.12
const PEDAL_DEG := 20.0
const PEDAL_S := 0.06
const LAP_DEG := -25.0
const CANNON_CLASS := "remembered_cannon"
const CANNON_FOLD := 0.85
const CANNON_FOLD_S := 0.08
const CANNON_SPRING_S := 0.12
const LANDING_FOLD := false
const LANDING_FOLD_SCALE := 0.92
const LANDING_FOLD_S := 0.25
const CAST_CLIPS := ["cast_special", "cast_line"]
const CONTROL_KINDS := {"PlateCrank": "crank", "Crank": "crank", "FusePlunger": "plunger", "Plunger": "plunger",
	"ChargeKey": "key", "Slot3": "button", "CardTab.0": "tab", "CardTab.1": "tab", "CardTab.2": "tab"}
const PRESS_KINDS := ["plunger", "key", "tab", "button"]

const FACTS := ["meter_fill", "selected_slot", "slot_ready", "pressure", "gliding", "cloaked", "line_load",
	"set_piece_phase", "heft_class", "shot_fired", "aim", "reloading", "gauge_fill", "idle_still"]
const PULSE_FACTS := ["shot_fired"]
const IDLE_STILL_S := 1.5
const MOTIONS := ["turn", "slide", "grow", "show", "spin", "throw", "step", "aim", "param"]
const BONE_MOTIONS := ["turn", "slide", "grow", "spin", "throw", "step"]
const STEP_EASE_S := 0.05
const SLOT_NAMES := {1: "weapon", 2: "special", 3: "line"}
const AXIS_INDEX := {"x": 0, "y": 1, "z": 2}
const EASE_RATE := 12.0

static var echo := true


static func reset_for_tests() -> void:
	echo = true

var class_id := ""
var skip_lines: Array = []
var _pod: Node3D
var _core: Node3D
var _rows: Array = []
var _nodes := {}
var _rest := {}
var _pulses := {}
var _clock := 0.0
var _last_shot := -INF
var _edges := {}
var _pulse_count := {}
var _row_last := {}
var _row_state := {}
var _joints := {}


class BoneJoint extends RefCounted:
	var skeleton: Skeleton3D
	var bone := -1
	var rotation_degrees := Vector3.ZERO:
		set(value):
			if value != rotation_degrees:
				rotation_degrees = value
				_write_rot()
	var position := Vector3.ZERO:
		set(value):
			if value != position:
				position = value
				_write_pos()
	var scale := Vector3.ONE:
		set(value):
			if value != scale:
				scale = value
				_write_scale()
	var _rest: Transform3D
	var _rest_frame: Basis
	var _rest_quat: Quaternion
	var _rest_scale: Vector3

	func _init(skel: Skeleton3D, index: int) -> void:
		bone = index
		_rest = skel.get_bone_rest(index)
		_rest_frame = _rest.basis.orthonormalized()
		_rest_quat = _rest_frame.get_rotation_quaternion()
		_rest_scale = _rest.basis.get_scale()
		rotation_degrees = (_rest_quat.inverse() * skel.get_bone_pose_rotation(index)).get_euler() * (180.0 / PI)
		position = _rest_frame.inverse() * (skel.get_bone_pose_position(index) - _rest.origin)
		scale = skel.get_bone_pose_scale(index) / _rest_scale
		skeleton = skel

	func valid() -> bool:
		return is_instance_valid(skeleton)

	func _write_pos() -> void:
		if valid():
			skeleton.set_bone_pose_position(bone, _rest.origin + _rest_frame * position)

	func _write_rot() -> void:
		if valid():
			skeleton.set_bone_pose_rotation(bone, _rest_quat * Quaternion.from_euler(rotation_degrees * (PI / 180.0)))

	func _write_scale() -> void:
		if valid():
			skeleton.set_bone_pose_scale(bone, _rest_scale * scale)


func _init(pod: Node3D, core: Node3D, pilot_class: String, machinery: Array = []) -> void:
	_pod = pod
	_core = core
	class_id = pilot_class
	for row in machinery:
		if row is Dictionary:
			_add_row(row)


func needs_facts() -> bool:
	return not _rows.is_empty()


static func effective_step_hz(rate := STEP_HZ) -> float:
	if MotionPrefs.reduced_motion or rate <= 0.0:
		return 0.0
	return rate


func handle(control: String) -> Node3D:
	var pivot := _node("Control." + control)
	if pivot == null:
		return null
	return pivot.get_node_or_null("Handle_" + control.replace(".", "_")) as Node3D


func cast(_clip: String, control: String, contact_seconds: float) -> void:
	var node := _node("Control." + control)
	if node == null:
		return
	var curve := "" if MotionPrefs.reduced_motion else "out_quad"
	var kind: String = CONTROL_KINDS.get(control, "lever")
	if kind in PRESS_KINDS:
		_start(node, "pos", 1, -PLUNGER_M, THROW_S, RETURN_S, contact_seconds, false, curve)
	elif kind == "crank":
		_start(node, "rot", 0, CRANK_DEG, THROW_S, RETURN_S, contact_seconds, false, curve)
	else:
		_start(node, "rot", 0, LEVER_DEG, THROW_S, RETURN_S, contact_seconds, false, curve)


func shot() -> bool:
	pulse("shot_fired")
	if _clock - _last_shot < TRIGGER_INTERVAL - 1e-6:
		return false
	_last_shot = _clock
	var node := _node("Control.Trigger")
	if node != null:
		_start(node, "rot", 0, TRIGGER_DEG, TRIGGER_S, TRIGGER_S, 0.0)
	return true


func kick() -> void:
	var curve := "" if MotionPrefs.reduced_motion else "out_quad"
	for pedal in ["Control.Pedal.L", "Control.Pedal.R"]:
		var node := _node(pedal)
		if node != null:
			_start(node, "rot", 0, PEDAL_DEG, PEDAL_S, RETURN_S, 0.0, false, curve)


func ultimate_started() -> void:
	var lap := _node("Control.LapBar")
	if lap != null:
		_start(lap, "rot", 0, LAP_DEG, THROW_S, RETURN_S, 0.0, true)
	if class_id == CANNON_CLASS and _core_valid():
		_start(_core, "scale", -1, CANNON_FOLD - 1.0, CANNON_FOLD_S, CANNON_SPRING_S, 0.0, true)


func ultimate_ended() -> void:
	var lap := _node("Control.LapBar")
	if lap != null:
		_release(lap, "rot", 0)
	if class_id == CANNON_CLASS and _core_valid():
		_release(_core, "scale", -1)


func landed() -> void:
	if LANDING_FOLD and _core_valid() and class_id != CANNON_CLASS:
		_start(_core, "scale", -1, LANDING_FOLD_SCALE - 1.0, 0.0, LANDING_FOLD_S, 0.0)


func pulse(fact: String) -> void:
	_edges[fact] = int(_edges.get(fact, 0)) + 1


func step(delta: float, facts: Dictionary = {}) -> void:
	if not is_instance_valid(_pod):
		return
	_clock += delta
	for index in _rows.size():
		_step_row(index, delta, facts)
	for fact in _edges:
		_pulse_count[fact] = int(_pulse_count.get(fact, 0)) + int(_edges[fact])
	_edges.clear()
	for key in _pulses.keys():
		var p: Dictionary = _pulses[key]
		if not _alive(p.node):
			_pulses.erase(key)
			continue
		p.t += delta
		var value := _pulse_value(p)
		_apply(p.node, p.channel, p.axis, value)
		if p.done:
			_pulses.erase(key)


func _start(node, channel: String, axis: int, amount: float, throw_s: float, return_s: float,
		delay: float, held := false, curve := "") -> void:
	_remember(node)
	var key := "%d:%s:%d" % [node.get_instance_id(), channel, axis]
	_pulses[key] = {"node": node, "channel": channel, "axis": axis, "amount": amount, "throw": throw_s,
		"ret": return_s, "delay": delay, "held": held, "t": 0.0, "done": false,
		"from": _offset(node, channel, axis), "curve": curve}


func _release(node, channel: String, axis: int) -> void:
	var key := "%d:%s:%d" % [node.get_instance_id(), channel, axis]
	if not _pulses.has(key):
		return
	var p: Dictionary = _pulses[key]
	var now := _pulse_value(p)
	p.amount = now
	p.from = now
	p.delay = 0.0
	p.throw = 0.0
	p.held = false
	p.t = 0.0


func _pulse_value(p: Dictionary) -> float:
	var t: float = p.t - p.delay
	if t < 0.0 or (t <= 0.0 and p.throw > 0.0):
		return p.from
	if p.throw > 0.0 and t < p.throw:
		return lerpf(p.from, p.amount, _eased(t / p.throw, p.curve))
	if p.held:
		return p.amount
	var r: float = t - p.throw
	if p.ret > 0.0 and r < p.ret - 1e-6:
		return p.amount * (1.0 - _eased(r / p.ret, p.curve))
	p.done = true
	return 0.0


static func _eased(u: float, curve: String) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - (1.0 - u) * (1.0 - u) if curve == "out_quad" else u


func _offset(node, channel: String, axis: int) -> float:
	var rest: Dictionary = _rest[node.get_instance_id()]
	match channel:
		"rot":
			return node.rotation_degrees[axis] - rest.rot[axis]
		"pos":
			return node.position[axis] - rest.pos[axis]
		"scale":
			return node.scale.x / rest.scale.x - 1.0 if absf(rest.scale.x) > 1e-6 else 0.0
	return 0.0


func _turn(node, degrees: Vector3, rest: Dictionary) -> void:
	node.rotation_degrees = degrees
	if rest.has("quarter"):
		# The 90- and 180-degree poses span any rigid turn about the hinge.
		var angle := deg_to_rad(degrees.x - float(rest.rot.x))
		var seat := _pod as MeshInstance3D
		seat.set_blend_shape_value(rest.quarter, sin(angle))
		seat.set_blend_shape_value(rest.half, (1.0 - cos(angle) - sin(angle)) * 0.5)


func _apply(node, channel: String, axis: int, value: float) -> void:
	var rest: Dictionary = _rest[node.get_instance_id()]
	match channel:
		"rot":
			var degrees: Vector3 = rest.rot
			degrees[axis] += value
			_turn(node, degrees, rest)
		"pos":
			var at: Vector3 = rest.pos
			at[axis] += value
			node.position = at
			if rest.has("press"):
				(_pod as MeshInstance3D).set_blend_shape_value(rest.press, -value / PLUNGER_M)
		"scale":
			node.scale = rest.scale * (1.0 + value)


func _remember(node) -> void:
	var id: int = node.get_instance_id()
	if _rest.has(id):
		return
	if node is BoneJoint:
		_rest[id] = {"rot": Vector3.ZERO, "pos": Vector3.ZERO, "scale": Vector3.ONE}
		return
	var rest := {"rot": node.rotation_degrees, "pos": node.position, "scale": node.scale}
	_rest[id] = rest
	var seat := _pod as MeshInstance3D
	if seat == null or seat.mesh == null or not String(node.name).begins_with("Control_"):
		return
	var key := seat.find_blend_shape_by_name(node.name)
	if key < 0:
		return
	var half := seat.find_blend_shape_by_name(String(node.name) + "_half")
	if half < 0:
		rest.press = key
	else:
		rest.quarter = key
		rest.half = half


func _core_valid() -> bool:
	return _core != null and is_instance_valid(_core)


static func _alive(target) -> bool:
	return is_instance_valid(target) and (not target is BoneJoint or target.valid())


func _joint(node_name: String, bone_name: String) -> BoneJoint:
	var node := _node(node_name)
	if node == null:
		return null
	var skeleton := node as Skeleton3D
	if skeleton == null:
		var found := node.find_children("*", "Skeleton3D", true, false)
		skeleton = found[0] as Skeleton3D if not found.is_empty() else null
	var index := skeleton.find_bone(bone_name) if skeleton != null else -1
	if index < 0:
		_skip("SKIP bone %s %s" % [node_name, bone_name])
		return null
	var key := "%d:%d" % [skeleton.get_instance_id(), index]
	if not _joints.has(key):
		_joints[key] = BoneJoint.new(skeleton, index)
	return _joints[key]


func _node(node_name: String) -> Node3D:
	if _nodes.has(node_name):
		var cached = _nodes[node_name]
		return cached if cached != null and is_instance_valid(cached) else null
	var found: Node3D = null
	if is_instance_valid(_pod):
		for candidate in [node_name, node_name.replace(".", "_")]:
			if candidate == "Core" and _core_valid():
				found = _core
			elif candidate == "Pod":
				found = _pod
			elif candidate.begins_with("Core/") and _core_valid():
				found = _core.get_node_or_null(candidate.trim_prefix("Core/")) as Node3D
			elif candidate.begins_with("Pod/"):
				found = _pod.get_node_or_null(candidate.trim_prefix("Pod/")) as Node3D
			else:
				var shell_root := _pod.get_parent()
				if shell_root != null:
					found = shell_root.get_node_or_null(candidate) as Node3D
				if found == null:
					found = _pod.get_node_or_null(candidate) as Node3D
				if found == null and _core_valid():
					found = _core.get_node_or_null(candidate) as Node3D
			if found != null:
				break
		if found == null:
			var scopes: Array = [_pod]
			if _core_valid():
				scopes.append(_core)
			if _pod.get_parent() != null:
				for sibling in _pod.get_parent().get_children():
					if sibling != _pod and not sibling in scopes:
						scopes.append(sibling)
			var name_only := node_name.get_file()
			for scope in scopes:
				for candidate in [name_only, name_only.replace(".", "_")]:
					found = scope if String(scope.name) == candidate and scope is Node3D else scope.find_child(candidate, true, false) as Node3D
					if found != null:
						break
				if found != null:
					break
	if found == null:
		_skip("SKIP control " + node_name.trim_prefix("Control."))
	_nodes[node_name] = found
	return found


func _skip(line: String) -> void:
	if line in skip_lines:
		return
	skip_lines.append(line)
	if echo:
		print(line)


func _add_row(row: Dictionary) -> void:
	var fact := String(row.get("fact", ""))
	var motion := String(row.get("motion", ""))
	var node_name := String(row.get("node", ""))
	var start: Dictionary = row.get("start", {})
	var facts: Array = [fact] + Array(start.get("or", []))
	for each in facts:
		if not each in FACTS or not motion in MOTIONS:
			_skip("SKIP machinery %s: fact '%s' or motion '%s' outside the vocabulary" % [node_name, each, motion])
			return
	var node = _node(node_name)
	if row.has("bone"):
		if not motion in BONE_MOTIONS:
			_skip("SKIP machinery %s %s: motion '%s' does not move a bone" % [node_name, row.bone, motion])
			return
		node = _joint(node_name, String(row.bone)) if node != null else null
	if node == null:
		return
	_remember(node)
	var default_axis := "y" if motion == "slide" else "x"
	var axis: int = AXIS_INDEX.get(String(start.get("axis", default_axis)), 0)
	var is_pulse := fact in PULSE_FACTS
	var or_list: Array = []
	for other in start.get("or", []):
		or_list.append(String(other))
	var rest_dict: Dictionary = _rest[node.get_instance_id()]
	var param_name := StringName(start.get("param", "fill"))
	_rows.append({
		"node": node, "fact": fact, "motion": motion, "start": start,
		"axis": axis, "is_pulse": is_pulse, "or_facts": or_list, "rest": rest_dict,
		"rate": float(start.get("rate", EASE_RATE)),
		"deg": float(start.get("deg", 0.0)),
		"m": float(start.get("m", 0.0)),
		"scale_val": float(start.get("scale", 1.0)),
		"deg_s": float(start.get("deg_s", 0.0)),
		"has_for_s": start.has("for_s"),
		"for_s": float(start.get("for_s", 0.0)),
		"has_m": start.has("m"),
		"throw_s": float(start.get("throw_s", THROW_S)),
		"return_s": float(start.get("return_s", RETURN_S)),
		"curve": String(start.get("curve", "")),
		"lever_deg": float(start.get("deg", LEVER_DEG)),
		"param_sn": param_name,
		"every": maxi(1, int(start.get("every", 1))),
		"phase": posmod(int(start.get("phase", 0)), maxi(1, int(start.get("every", 1)))),
		"slot_str": _slot_name(start.get("slot", 2)),
		"max_denom": maxf(float(start.get("max", 1.0)), 0.0001),
		"phases_arr": Array(start.get("phases", ["windup", "flight"])),
		"_last_written": NAN,
	})


func _slot_name(slot) -> String:
	if slot is int or slot is float:
		return String(SLOT_NAMES.get(int(slot), ""))
	return String(slot)


func _row_value(row: Dictionary, facts: Dictionary) -> float:
	var value := _fact_value_pre(row.fact, row, facts)
	var or_facts: Array = row.get("or_facts", [])
	for other in or_facts:
		value = maxf(value, _fact_value_pre(String(other), row, facts))
	return value


func _row_hits(index: int, row: Dictionary, value: float) -> int:
	if not bool(row.get("is_pulse", false)):
		return 1 if value >= 0.5 and float(_row_last.get(index, 0.0)) < 0.5 else 0
	var count := int(_edges.get(row.fact, 0))
	var every := int(row.get("every", 1))
	var phase := int(row.get("phase", 0))
	var first := int(_pulse_count.get(row.fact, 0))
	var hits := 0
	for i in count:
		if posmod(first + i, every) == phase:
			hits += 1
	return hits


func _fact_value_pre(fact: String, row: Dictionary, facts: Dictionary) -> float:
	match fact:
		"meter_fill", "line_load", "gauge_fill":
			return clampf(float(facts.get(fact, 0.0)), 0.0, 1.0)
		"selected_slot":
			return 1.0 if String(facts.get("selected_slot", "")) == String(row["slot_str"]) else 0.0
		"slot_ready":
			return 1.0 if bool(facts.get("slot_ready", {}).get(row["slot_str"], false)) else 0.0
		"pressure":
			return clampf(float(facts.get("pressure", 0.0)) / float(row["max_denom"]), 0.0, 1.0)
		"gliding", "cloaked", "reloading", "idle_still":
			return 1.0 if facts.get(fact, false) == true else 0.0
		"set_piece_phase":
			return 1.0 if String(facts.get("set_piece_phase", "idle")) in (row["phases_arr"] as Array) else 0.0
		"heft_class":
			return clampf((float(facts.get("heft_class", 1)) - 1.0) / 4.0, 0.0, 1.0)
		"shot_fired":
			return 1.0 if int(_edges.get("shot_fired", 0)) > 0 else 0.0
	return 1.0


func _step_row(index: int, delta: float, facts: Dictionary) -> void:
	var row: Dictionary = _rows[index]
	var node = row.node
	if not _alive(node):
		return
	var start: Dictionary = row.start
	var value := _row_value(row, facts)
	if bool(row["is_pulse"]):
		value = 1.0 if _row_hits(index, row, value) > 0 else 0.0
	var rest: Dictionary = row["rest"]
	var ease := 1.0 - exp(-float(row["rate"]) * delta)
	var axis: int = int(row["axis"])
	match row.motion:
		"turn":
			var target: float = rest.rot[axis] + value * float(row["deg"])
			var degrees: Vector3 = node.rotation_degrees
			if absf(degrees[axis] - target) > 1e-5:
				var next_deg := lerpf(degrees[axis], target, ease)
				if absf(next_deg - target) <= 1e-5:
					next_deg = target
				degrees[axis] = next_deg
				_turn(node, degrees, rest)
		"slide":
			var target: float = rest.pos[axis] + value * float(row["m"])
			var at: Vector3 = node.position
			if absf(at[axis] - target) > 1e-6:
				var next_pos := lerpf(at[axis], target, ease)
				if absf(next_pos - target) <= 1e-6:
					next_pos = target
				at[axis] = next_pos
				node.position = at
		"grow":
			var target_scale: Vector3 = rest.scale * lerpf(1.0, float(row["scale_val"]), value)
			var cur_scale: Vector3 = node.scale
			if not cur_scale.is_equal_approx(target_scale):
				var next_scale: Vector3 = cur_scale.lerp(target_scale, ease)
				if next_scale.is_equal_approx(target_scale):
					next_scale = target_scale
				node.scale = next_scale
		"show":
			var want_vis := value >= 0.5
			if node.visible != want_vis:
				node.visible = want_vis
		"spin":
			var turned := value * float(row["deg_s"]) * delta
			if bool(row["has_for_s"]):
				var state := _state(index)
				if _row_hits(index, row, value) > 0:
					state.left = maxf(0.0, float(row["for_s"]))
				var run := minf(delta, float(state.get("left", 0.0)))
				state.left = float(state.get("left", 0.0)) - run
				turned = float(row["deg_s"]) * run
			if turned != 0.0:
				var degrees: Vector3 = node.rotation_degrees
				degrees[axis] = wrapf(degrees[axis] + turned, -180.0, 180.0)
				node.rotation_degrees = degrees
		"throw":
			if _row_hits(index, row, value) > 0:
				var throw_s := float(row["throw_s"])
				var return_s := float(row["return_s"])
				var curve := String(row["curve"])
				if bool(row["has_m"]):
					_start(node, "pos", axis, float(row["m"]), throw_s, return_s, 0.0, false, curve)
				else:
					_start(node, "rot", axis, float(row["lever_deg"]), throw_s, return_s, 0.0, false, curve)
		"step":
			_step_index(index, row, value, delta, axis)
		"aim":
			var aim: Vector3 = facts.get("aim", Vector3.ZERO)
			if Vector2(aim.x, aim.z).length_squared() > 0.0001:
				var want := atan2(-aim.x, -aim.z)
				if _pod.is_inside_tree():
					want -= _pod.global_rotation.y
				if absf(angle_difference(node.rotation.y, want)) > 0.0005:
					node.rotation.y = lerp_angle(node.rotation.y, want, ease)
		"param":
			var out_p := value * float(row["scale_val"])
			if float(row["_last_written"]) != out_p:
				row["_last_written"] = out_p
				var geometry := node as GeometryInstance3D
				if geometry != null:
					geometry.set_instance_shader_parameter(row["param_sn"] as StringName, out_p)
	_row_last[index] = value


func _state(index: int) -> Dictionary:
	if not _row_state.has(index):
		_row_state[index] = {}
	return _row_state[index]


func _step_index(index: int, row: Dictionary, value: float, delta: float, axis: int) -> void:
	var node = row.node
	var start: Dictionary = row.start
	var state := _state(index)
	var hits := _row_hits(index, row, value)
	if hits > 0:
		var at := float(state.shown) if state.get("easing", false) else _offset(node, "rot", axis)
		var to := float(state.to) if state.get("easing", false) else at
		var turns := floorf(at / 360.0) * 360.0
		state.from = at - turns
		state.to = to - turns + float(start.get("deg", 0.0)) * hits
		state.t = 0.0
		state.easing = true
	if not state.get("easing", false):
		return
	state.t = float(state.t) + delta
	var ease_s := float(start.get("ease_s", STEP_EASE_S))
	var u := clampf(float(state.t) / ease_s, 0.0, 1.0) if ease_s > 0.0 else 1.0
	state.shown = lerpf(float(state.from), float(state.to), _eased(u, String(start.get("curve", ""))))
	var degrees: Vector3 = node.rotation_degrees
	degrees[axis] = wrapf(_rest[node.get_instance_id()].rot[axis] + float(state.shown), -180.0, 180.0)
	node.rotation_degrees = degrees
	if u >= 1.0:
		state.easing = false
