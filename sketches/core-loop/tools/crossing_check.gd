extends Node

# Loaded by the normal boot path with --self-play-script (scripts/crossing-check.mjs). Counts the graphics
# pipelines the game has to build at the two moments the player would feel them: the first rocket, and the
# ride off the Dam into the Flume. The counts follow from what is drawn, not from how fast the PC is.
# --plant-cold rides and fires without waiting for the warm-up, so both counts must go over their limits.
# --reject-ahead changes the ball's health in flight, so what was built ahead of it is thrown away at entry.
# --list names everything drawn for the first time from the ride on, to find what a failing count is made of.

const Combat := preload("res://src/combat/combat.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")

const KINDS := [
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
]
const WARM_LIMIT_S := 300.0
const MENU_LIMIT_S := 60.0
const PRESS_GAP_S := 0.5
const ROCKET_FRAMES := 8
const SETTLE_FRAMES := 30
const PARK_FRAMES := 60

var game: Node
var _frames := 0
var _seen := 0
var _last := 0
var _longest := 0
var _entered := 0
var _listing := "--list" in OS.get_cmdline_user_args()
var _naming := false
var _known := {}
var _kinds_at_entry := Vector4i.ZERO
var _kinds := Vector4i.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.frame_post_draw.connect(_drawn)
	_route.call_deferred()


func _drawn() -> void:
	var now := Time.get_ticks_usec()
	for i in KINDS.size():
		_kinds[i] = RenderingServer.get_rendering_info(KINDS[i])
	var built := _kinds.x + _kinds.y + _kinds.z + _kinds.w
	if _last:
		_longest = maxi(_longest, now - _last)
	if built != _seen:
		print("CROSSING_FRAME n=%d pipelines=%d ms=%d" % [_frames, built - _seen, (now - _last) / 1000])
		if _listing:
			_note_new()
	_seen = built
	_last = now
	_frames += 1


func _draw_frames(count: int) -> void:
	var until := _frames + count
	while _frames < until:
		await get_tree().process_frame


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame


func _route() -> void:
	while game.has_meta(&"intro_hold"):
		await get_tree().process_frame
	print("CROSSING_MENU n=%d" % _frames)
	var flow: Flow = game.flow
	if not await _begin_run(flow):
		print("CROSSING_FAIL no run had begun after %d s in the menu, which stands at %s" % [MENU_LIMIT_S, flow.state_name()])
		get_tree().quit(1)
		return
	await _play(1)
	var cold := "--plant-cold" in OS.get_cmdline_user_args()
	if not cold:
		var warm: Node = game.get_node("BakeWarm")
		var began := Time.get_ticks_msec()
		# A player is on the Dam for minutes: the warm-up and the next park's ground are both done by the ride.
		while warm.is_processing() or not game.ctx.terrain.is_ready(2):
			if Time.get_ticks_msec() - began > WARM_LIMIT_S * 1000.0:
				print("CROSSING_FAIL the next park was still being made ready after %d s" % WARM_LIMIT_S)
				get_tree().quit(1)
				return
			await get_tree().process_frame
		print("CROSSING_WARM n=%d" % _frames)
		await _draw_frames(SETTLE_FRAMES)
	var rack = game.build.active_rack()
	while rack.active_id == "":
		await get_tree().process_frame
	rack.rack(ActiveDefs.STARTER)
	var before := _seen
	print("CROSSING_ROCKET refused='%s'" % rack.press())
	while rack.winding > 0.0:
		await get_tree().process_frame
	await _draw_frames(ROCKET_FRAMES)
	var rocket := _seen - before
	# A player rides on with the weight that the beaten Warden gave. Coming only at the entry, it changes the ball, and
	# everything that was built ahead in flight is thrown away.
	var run: RunState = game.get("run")
	var combat: Combat = game.get("combat")
	run.lift_weight(combat.weight_after_warden(run.stage))
	await _draw_frames(SETTLE_FRAMES)
	before = _seen
	game.events.stage_entered.connect(func(stage: int, _retry: bool) -> void:
		if stage == 2 and not _entered:
			_entered = _seen
			_kinds_at_entry = _kinds
			_longest = 0)
	_naming = true
	_ride_out()
	if "--reject-ahead" in OS.get_cmdline_user_args():
		while game.world.activities.last_ahead_steps.is_empty() and game.run.stage == 1:
			await get_tree().process_frame
		print("CROSSING_REJECT in flight=%s" % (game.run.stage == 1))
		game.run.max_hp += 0.001
	await _play(2)
	await _draw_frames(PARK_FRAMES)
	var acts = game.world.activities
	print("CROSSING_ADOPTED %d of %d, built ahead %d" % [acts.last_entry_adopted, acts.sites.size(), acts.last_ahead_steps.size()])
	var after := _kinds - _kinds_at_entry
	print("CROSSING_KINDS canvas=%d mesh=%d surface=%d draw=%d" % [after.x, after.y, after.z, after.w])
	print("CROSSING_RESULT rocket=%d ride=%d crossing=%d longest_ms=%d" % [rocket, _entered - before, _seen - _entered, _longest / 1000])
	get_tree().quit()


# Start near the crest and ride over it, as a player does, without the climb.
func _ride_out() -> void:
	var player = game.player
	player.reset_to(game.ctx.terrain.drop_point(0.0, 581.0, player.tuning.RADIUS + 0.05), Vector3.BACK * 30)
	game.flow.unseal()
	game.build.gates.close()
	game.events.reward_chosen.emit("")


# A menu can miss a key that comes while it is still opening, so each key is pressed until the menu has moved on.
func _begin_run(flow: Flow) -> bool:
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < MENU_LIMIT_S * 1000.0:
		var state := flow.state_name()
		if state == "title":
			await _press(KEY_P)
		elif state != "class_select":
			return true
		elif game.run != null and game.screens.roster_visible():
			game.run.run_seed_override = 1
			await _press(KEY_E if game.screens.prologue_showing() else KEY_1)
		await get_tree().create_timer(PRESS_GAP_S).timeout
	return false


func _play(stage: int) -> void:
	while not game.flow.in_stage() or game.run.stage != stage or game.launch_take.busy() \
			or not game.ctx.terrain.is_ready(stage) or game.player.frozen() or get_tree().paused:
		if get_tree().paused:
			await _press(KEY_1)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("CROSSING_PLAY stage=%d n=%d" % [stage, _frames])


# One line for each new pairing of mesh layout and shader, with the first node that wears it.
func _note_new() -> void:
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children(true))
		if not node is GeometryInstance3D:
			continue
		for key: String in _wears(node):
			if not _known.has(key):
				_known[key] = true
				if _naming:
					print("CROSSING_NEW n=%d %s <- %s" % [_frames, key, node.get_path()])


func _wears(node: GeometryInstance3D) -> PackedStringArray:
	var kind := node.get_class()
	var meshes: Array[Mesh] = []
	if node is MeshInstance3D:
		meshes.append(node.mesh)
		if node.skin != null and node.skeleton != NodePath():
			kind = "Skinned"
	elif node is MultiMeshInstance3D and node.multimesh != null:
		meshes.append(node.multimesh.mesh)
		kind += " colors=%d" % int(node.multimesh.use_colors)
	elif node is GPUParticles3D:
		for i in node.draw_passes:
			meshes.append(node.get_draw_pass_mesh(i))
	elif node is CPUParticles3D:
		meshes.append(node.mesh)
	var out := PackedStringArray()
	for mesh in meshes:
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var material: Material = node.material_override
			if material == null:
				material = node.get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i)
			var format := str(mesh.surface_get_format(i)) if mesh is ArrayMesh else mesh.get_class()
			out.append("%s fmt=%s %s" % [kind, format, _shader_of(material)])
	if node.material_overlay != null:
		out.append("%s overlay %s" % [kind, _shader_of(node.material_overlay)])
	return out


# A standard material's shader follows from its switches and from which textures it carries.
func _shader_of(material: Material) -> String:
	if material is ShaderMaterial and material.shader != null:
		var path: String = material.shader.resource_path
		return path if path != "" else "code%d" % material.shader.code.hash()
	if material is BaseMaterial3D:
		var switches := []
		for property in material.get_property_list():
			if not property.usage & PROPERTY_USAGE_STORAGE or property.name.begins_with("resource"):
				continue
			if property.type in [TYPE_BOOL, TYPE_INT]:
				switches.append([property.name, material.get(property.name)])
			elif property.type == TYPE_OBJECT:
				switches.append([property.name, material.get(property.name) != null])
		return "standard%d" % switches.hash()
	return "none"
