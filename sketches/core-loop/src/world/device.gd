extends Node3D

const FlumeCrew := preload("res://src/world/flume_lock.gd")
const Gear := preload("res://src/core/field_tools.gd")
const MotionSettings := preload("res://src/core/motion_prefs.gd")
const TOOL_REACH := 58.0
const PROMPT_LIFT := Vector3.UP * 2.2
const PROMPT_LEAD_M := 5.0
const PROMPT_RELEASE_M := 5.0
const PULL_SECONDS := 0.36
const SEAT_SECONDS := 0.12
const Interactables := preload("res://src/world/interactables.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const Palette := preload("res://src/core/palette.gd")
const DevicePropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Struck := preload("res://src/world/struck.gd")
# A thing a hit does not open answers it: a dull knock, a short shake and one swell of its sign.
const KNOCK_S := 0.3
const KNOCK_M := 0.12
const KNOCK_HZ := 13.0
const KNOCK_SOUND := "clank"


static func reset_for_tests() -> void:
	DevicePropMeshes.reset_for_tests()

# One interactable (LOOP-REDESIGN section 9). The interact system (interact.gd) picks
# the device Interact reaches, runs its consent (roll, hold or press) and calls fire(); the
# device owns its greybox, its own rules and its prompt. A subclass overrides ready_now,
# gauge, terms, fire and tick. Travel devices also carry a RollThrough in `roll`.
#
# The prompt grammar, shared by every device: from GLYPH_REACH the family glyph alone;
# when Interact would reach it, its bound keycap, the glyph and at most PROMPT_WORDS words; a
# device that is not ready shows its gauge round the glyph and never the keycap.

var ctx
var system
var id := ""
var family := "secret"
var spec := {}
# Used up once and for all. The park remembers it, so a run that is continued finds it used up.
var spent := false:
	set(value):
		if value and not spent:
			_remember(true)
		spent = value
var roll = null
var prompt: Label
var _prompt_anchor: Node3D
var _prompt_live := false
var _display: Node3D
var _tool_id := ""
var _heard := false
# How often this thing has answered a ball that ran into it.
var knocks := 0
var _knocker := Struck.new()
var _knocked := -1.0
var _knock_way := Vector3.ZERO
var _shaken: Array = []
var _shake := Vector3.ZERO


func setup(ctx_ref, system_ref, spec_ref: Dictionary) -> void:
	ctx = ctx_ref
	system = system_ref
	spec = spec_ref
	id = String(spec.get("id", id))
	name = id
	_prompt_anchor = Node3D.new()
	add_child(_prompt_anchor)
	prompt = WorldPrompt.new()
	prompt.add_theme_color_override("font_color", Interactables.color(family))
	prompt.attach(_prompt_anchor, Vector3.ZERO, Interactables.GLYPH_REACH)
	_prompt_anchor.add_child(prompt)
	build()
	if not spent and used_before():
		stand_spent()
	if spec.get("device") == "salvage_lock":
		FlumeCrew.mount(get_node("SalvageWorks"), spent)


func build() -> void:
	pass


# Shows it as it was left, without paying or telling again.
func stand_spent() -> void:
	spent = true


# Whether this park has already given what it holds, before the run was closed.
func used_before() -> bool:
	return id != "" and _given() != null and _given().taken(_given_id())


func _given():
	return ctx.get("given") if ctx != null else null


func _given_id() -> String:
	return "device/" + id


func _remember(left: Variant) -> void:
	if id != "" and _given() != null:
		_given().take(_given_id(), left)


func stage_world() -> int:
	if ctx == null or ctx.get("stages") == null or ctx.get("run") == null:
		return 1
	return ctx.stages.world_of(ctx.run.stage)


# The point E measures reach and facing from, and the prompt hangs over.
func reach_point() -> Vector3:
	return global_position + Vector3.UP


func ready_now() -> bool:
	return not spent


func refusal_reason(_ball: Vector3) -> String:
	return ""


func refusal_label() -> String:
	return ""


# A not-ready device's fill, 0 to 1, drawn round its glyph; -1 draws none.
func gauge() -> float:
	return -1.0


# The words after the family verb.
func terms() -> String:
	return ""


func words() -> String:
	return Interactables.prompt(family, terms())


# Acts on consent. True when the device acted now; false when it will call
# system.fired(self) after its own beat.
func fire() -> bool:
	return true


func tick(_delta: float) -> void:
	pass


# {"at", "half"} boxes in the thing's own frame, for a thing that wants E and costs or gives by choice.
# None for everything else.
func knock_boxes() -> Array:
	return []


func answer_knock(delta: float) -> void:
	if _knocked >= 0.0:
		_step_knock(delta)
	var here := knock_boxes()
	if here.is_empty() or ctx == null or ctx.get("player") == null:
		return
	var boxes: Array = here.map(func(box): return {"frame": global_transform.translated_local(box["at"]), "half": box["half"]})
	var blow := _knocker.ask(boxes, ctx.player.ball_position(), ctx.player.state.velocity, delta,
		float(spec.get("hard", Struck.HARD_SPEED)))
	if blow.is_empty() or not blow["hard"]:
		return
	knocks += 1
	play_at(KNOCK_SOUND, blow["at"], -4.0, 0.55)
	if MotionSettings.reduced_motion:
		return
	if _knocked < 0.0:
		_shaken = find_children("*", "MeshInstance3D", true, false).filter(func(view): return not view.get_parent() is MeshInstance3D)
	_knocked = 0.0
	_knock_way = -(blow["face"] as Vector3)
	if not spent and prompt != null:
		prompt.swell()


# Only what is drawn moves: a solid that shook could push the ball.
func _step_knock(delta: float) -> void:
	_knocked += delta
	var next := Vector3.ZERO
	if _knocked < KNOCK_S:
		next = _knock_way * KNOCK_M * sin(TAU * KNOCK_HZ * _knocked) * (1.0 - _knocked / KNOCK_S)
	for view in _shaken:
		if is_instance_valid(view):
			view.global_position += next - _shake
	_shake = next
	if _knocked >= KNOCK_S:
		_knocked = -1.0


func play_at(sound: String, at: Vector3, db: float, pitch: float) -> void:
	if ctx.get("root") != null and ctx.root.get("presentation") != null:
		ctx.root.presentation.audio.play_at("world_fact", at, db, pitch, "SFX", sound)


# E can lock it: within LOCK_REACH and inside FACING_DEG of where the camera looks. A
# travel device locks anywhere in its lane instead.
func acquirable(ball: Vector3, forward: Vector3) -> bool:
	if roll != null:
		return roll.in_lane(ball)
	var to := reach_point() - ball
	if to.length_squared() > Interactables.LOCK_REACH * Interactables.LOCK_REACH:
		return false
	var flat := Vector2(to.x, to.z)
	var look := Vector2(forward.x, forward.z)
	if flat.length() < 1.5 or look.length() < 0.01:
		return true
	return absf(rad_to_deg(flat.angle_to(look))) <= Interactables.FACING_DEG


# A lock, once made, holds while this is true, facing or not: the ball may pass the
# device mid-hold. A travel lock holds while the ball is in the lane.
func holds_lock(ball: Vector3) -> bool:
	if roll != null:
		return roll.in_lane(ball)
	return ball.distance_squared_to(reach_point()) <= Interactables.RELEASE_REACH * Interactables.RELEASE_REACH


# Close enough to win E over a steep face Sable could mount.
func near(ball: Vector3) -> bool:
	return roll != null or ball.distance_squared_to(reach_point()) <= Interactables.REACH * Interactables.REACH


func display_tool(socket: Vector3, size: float) -> void:
	if not spec.has("risk"):
		return
	var tool := Gear.for_world(stage_world())
	if tool == "" or Gear.fitted(ctx.run, tool):
		return
	_tool_id = tool
	var scene: PackedScene = load("res://assets/models/field_tools/%s.glb" % tool)
	_display = scene.instantiate()
	DevicePropMeshes.apply_paint(_display)
	_display.name = "FieldTool"
	add_child(_display)
	_display.position = socket
	_display.scale = Vector3.ONE * size
	prompt.reach = TOOL_REACH
	# Hooking a high vault opens it before the rider reaches the shelf.
	prompt.detail_range = TOOL_REACH if spec.has("hook") else 24.0


func dismiss_tool(taken := false) -> void:
	if _display != null:
		var camera := get_viewport().get_camera_3d()
		if taken and not MotionSettings.reduced_motion and camera != null and camera.is_position_in_frustum(_display.global_position):
			# Keep the painted part in the moving ball's frame so it catches up through a turn.
			_display.reparent(ctx.player.visual_root())
			tree_exiting.connect(_display.queue_free, CONNECT_ONE_SHOT)
			var pull := _display.create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
			pull.tween_property(_display, "position", Vector3.UP * 1.08, PULL_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			pull.tween_property(_display, "scale", Vector3.ONE * 0.68, PULL_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			pull.chain().tween_property(_display, "position", Vector3.UP * 0.6, SEAT_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			pull.parallel().tween_property(_display, "scale", Vector3.ONE * 0.2, SEAT_SECONDS)
			pull.chain().tween_callback(_display.queue_free)
		else:
			_display.hide()
			_display.queue_free()
		_display = null
	_tool_id = ""
	prompt.reach = Interactables.GLYPH_REACH
	prompt.detail_range = WorldPrompt.DETAIL_RANGE


func displayed_tool() -> String:
	return _tool_id if _display != null and not spent else ""


func reward_words() -> String:
	var count := int(spec.risk.cores)
	return "%d %s" % [count, "core" if count == 1 else "cores"] if count > 0 else ""


func refresh_prompt(ball: Vector3, targeted: bool) -> void:
	# Prepare the label before the HUD can show it. Field tools also use this path to
	# announce a find at a separate socket, so keep listening until they leave it.
	var needed := targeted or _display != null
	if not needed and not spent:
		var reach: float = prompt.reach + PROMPT_LEAD_M + (PROMPT_RELEASE_M if _prompt_live else 0.0)
		needed = ball.distance_squared_to(reach_point() + PROMPT_LIFT + prompt.offset) <= reach * reach
	if needed:
		show_prompt(targeted)
	elif _prompt_live:
		prompt.set_interact("", "", "", -1.0)
	_prompt_live = needed


func show_prompt(targeted: bool) -> void:
	_prompt_anchor.global_position = reach_point() + PROMPT_LIFT
	var icon: String = Interactables.row(family)["icon"]
	if spent and not targeted:
		prompt.set_interact("", "", "", -1.0)
		return
	var title := ""
	var detail := ""
	if spec.has("risk"):
		detail = reward_words()
		if _display != null:
			var gear: Dictionary = Gear.ROWS[_tool_id]
			icon = gear.icon
			title = gear.name
			var at := _display.global_position
			if not _heard and ctx.player.ball_position().distance_squared_to(at) <= TOOL_REACH * TOOL_REACH:
				_heard = true
				ctx.events.field_tool.emit(_tool_id, "find", at)
			if targeted:
				detail = "%s · %s\n%s" % [title, detail, gear.action]
			else:
				detail = gear.action
				_prompt_anchor.global_position = at + Vector3.UP * (_display.scale.y * 1.33 + 0.52)
	if targeted:
		var consent := String(Interactables.row(family).get("consent", "press"))
		var use_detail := detail
		if consent == "hold":
			use_detail = "Hold" if use_detail == "" else "Hold · " + use_detail
		prompt.set_interact(icon, words(), Glyphs.of("interact"), -1.0, use_detail)
	elif ctx != null and ctx.player != null and _show_refusal(ctx.player.ball_position()):
		prompt.set_interact(icon, refusal_label(), "", -1.0, title)
	else:
		prompt.set_interact(icon, title, "", gauge() if not ready_now() else -1.0, detail)


func _show_refusal(ball: Vector3) -> bool:
	var in_range := holds_lock(ball) if spec.has("risk") else near(ball)
	return in_range and refusal_reason(ball) != ""


func stand_down() -> void:
	pass


# Crafted beveled hardware block, optionally solid. Preserves BoxMesh only for GLB-model fallback diagnostics.
func box(size: Vector3, at: Vector3, mat: Material, solid := false, parent: Node3D = self) -> Node3D:
	var mesh := MeshInstance3D.new()
	if get("MODEL") != null:
		var bm := BoxMesh.new()
		bm.size = size
		mesh.mesh = bm
	else:
		mesh.mesh = DevicePropMeshes.bevel_prop_box(size)
	mesh.material_override = mat
	if not solid:
		mesh.position = at
		parent.add_child(mesh)
		return mesh
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	body.add_child(mesh)
	body.position = at
	parent.add_child(body)
	return body


static func _crafted_column_mesh(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := height * 0.5
	var flange_h := minf(height * 0.14, maxf(0.06, radius * 0.25))
	var bevel := minf(0.04, minf(radius * 0.2, height * 0.15))
	DevicePropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius * 0.96, height, 10, bevel, 0.5)
	if height >= radius * 1.4:
		DevicePropMeshes.bevel_cyl(st, Vector3(0.0, -hh + flange_h * 0.5, 0.0), radius * 1.16, radius * 1.1, flange_h, 10, bevel * 0.7, 0.5)
		DevicePropMeshes.bevel_cyl(st, Vector3(0.0, hh - flange_h * 0.5, 0.0), radius * 1.08, radius * 1.14, flange_h, 10, bevel * 0.7, 0.5)
	st.generate_tangents()
	return st.commit()


func cylinder(radius: float, height: float, at: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _crafted_column_mesh(radius, height)
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh


# The family's ring on the ground, dashed like the event ring, in the family colour.
func ground_ring(radius: float, color: Color, parent: Node3D = self) -> Node3D:
	var ring := Node3D.new()
	parent.add_child(ring)
	var mat := Palette.solid(color, 1.4)
	var dash_mesh := DevicePropMeshes.activity_ring_dash(radius * TAU / 40.0)
	for k in 20:
		var a := TAU * k / 20.0
		var dash := MeshInstance3D.new()
		dash.mesh = dash_mesh
		dash.material_override = mat
		dash.position = Vector3(cos(a), 0.05, sin(a)) * radius
		dash.rotation.y = -a
		ring.add_child(dash)
	return ring


# The ground height under a point near the device, in the device's own frame.
func ground_y(local: Vector3) -> float:
	var world := global_transform * local
	return ctx.terrain.height(world.x, world.z) - global_position.y if ctx != null and ctx.terrain != null else 0.0
