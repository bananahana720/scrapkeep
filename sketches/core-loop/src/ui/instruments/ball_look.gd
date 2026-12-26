extends Control

# On the ball: five lamps in a rail clamped to the left side of the ring for the hull, and on the right the one tool of
# the moment, large.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const LAMP_SHADER := preload("res://assets/shaders/instrument_lamps_3d.gdshader")
const TOOL_SHADER := preload("res://assets/shaders/instrument_tool_3d.gdshader")

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# The red ground of a blow never paints over the lamps or the tool: that is when they are looked at.
const OVER_DANGER := Threat.LINE_PRIORITY + 1
# Metres from the middle of the ball: the tool stands beside the shell, never before the pilot.
const TUBE_M := Vector2(0.60, 1.14)
const TUBE_AT := Vector3(1.60, -0.74, 0.35)
# The rail with the lamps, one for every fifth of the hull. Its places are written in the shader and in the bake.
const LAMPS := 5
const RAIL_M := Vector2(1.0, 1.9)
const RAIL_AT := Vector3(-1.02, -0.29, 0.40)

# The camera and the ring have their last word of the frame before this (ui/edge_markers.gd waits for them too).
const AFTER_LENS := 120

# Where the ring of a dark tool stands under its foot. Red nearer to it than this sends the key away, and it comes back
# only with this much more room.
const WAIT_AT := Vector2(0.0, 18.0)
const KEY_REACH := ToolFace.WAIT_RING + 6.0
const KEY_MORE := 14.0
const GIVES_WAY_S := 0.08

# In a set piece the tool stays away.
var put_away := false
# The ring that turns with the aim.
var _ring := Callable()
var _red_at := Callable()
# 0 while a red mark has the place of the key.
var _key_room := 1.0
var _red_there := false
var _mount := Node3D.new()
var _leans := 0.0
var _tube := MeshInstance3D.new()
var _tube_mat := ShaderMaterial.new()
var _rail := MeshInstance3D.new()
var _rail_mat := ShaderMaterial.new()
var _keys := ToolFace.Layer.new(_draw_key)
var _reading: Reading
var _lamps_as := -1
var _key_as := []
# The shake of a tool that says no, on top of its place.
var _no_way := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = AFTER_LENS
	add_child(_keys)
	_build()


func _build() -> void:
	_mount.name = "BallInstruments"
	_hang(_rail, _rail_mat, RAIL_M, LAMP_SHADER)
	_hang(_tube, _tube_mat, TUBE_M, TOOL_SHADER)
	_rail.position = RAIL_AT
	_rail_mat.set_shader_parameter("body", Kit.texture("lamp_rail"))
	_tube_mat.set_shader_parameter("body", Kit.texture("tube_body"))
	_tube_mat.set_shader_parameter("glass", Kit.texture("tube_glass"))


# A flat card in the ring's plane, lit by the light of the place.
func _hang(on: MeshInstance3D, mat: ShaderMaterial, metres: Vector2, shader: Shader) -> void:
	var card := QuadMesh.new()
	card.size = metres
	on.mesh = card
	on.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = shader
	mat.render_priority = OVER_DANGER
	on.material_override = mat
	_mount.add_child(on)
	Kit.follow_light(mat)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for mat: ShaderMaterial in [_tube_mat, _rail_mat]:
			Kit.forget(mat)
		if is_instance_valid(_mount) and _mount.get_parent() == null:
			_mount.free()


# `ring` gives the ring that turns with the aim, `red_at` whether a red mark lies near a place on the screen.
func seat(ring: Callable, red_at := Callable()) -> void:
	_ring = ring
	_red_at = red_at


# Off the ball, where nobody rides.
func take_off() -> void:
	if is_instance_valid(_mount) and _mount.get_parent() != null:
		_mount.get_parent().remove_child(_mount)


func show_reading(reading: Reading, _delta: float) -> void:
	_reading = reading
	if not is_instance_valid(_mount):
		# A new shell came with a new ring; what hung on the old one went with it.
		_mount = Node3D.new()
		_tube = MeshInstance3D.new()
		_rail = MeshInstance3D.new()
		_lamps_as = -1
		_build()
	var place: Node3D = _ring.call()
	if _mount.get_parent() != place:
		take_off()
		if place != null:
			place.add_child(_mount)
	_step_tube(reading)


# What rides on springs, for every frame.
func swing(reading: Reading, _delta: float) -> void:
	_reading = reading
	if is_instance_valid(_mount):
		_step_lamps(reading)


# In a fall the camera is moved again after the display has had its turn, and a key placed before that hangs metres
# away from its tool.
func _process(delta: float) -> void:
	# Gone with the shell it hung on, until the next reading builds it anew.
	if _reading == null or not is_instance_valid(_mount):
		_keys.visible = false
		return
	_face_camera()
	_step_key(_reading, delta)


# The key stands under the tool while the world asks for it, or as long as it has to be told, and over it the time a
# picked tool stays in hand. It follows the ball by its place alone and is drawn anew only when it looks different.
func _step_key(reading: Reading, delta: float) -> void:
	var tool := reading.focus
	_keys.visible = _tube.visible and tool != null and (tool.key >= 0.02 or tool.left > 0.0 or tool.denied > 0.0)
	if not _keys.visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or not _mount.is_inside_tree():
		_keys.visible = false
		return
	var foot := _foot(cam)
	_keys.visible = not cam.is_position_behind(foot)
	_keys.position = cam.unproject_position(foot)
	_no_way = ToolFace.jolt(tool) if tool.denied > 0.0 and not reading.reduced else Vector2.ZERO
	_keys.position += _no_way
	# It comes and goes with its tool, and it gives way to red: two marks on one place are none.
	_red_there = _red_at.is_valid() and _red_at.call(_keys.position + WAIT_AT, KEY_REACH + (KEY_MORE if _red_there else 0.0))
	_key_room = move_toward(_key_room, 0.0 if _red_there else 1.0, delta / GIVES_WAY_S)
	_keys.modulate.a = reading.focus_there * _key_room
	var now := [tool.plate, snappedf(tool.key, 0.02), snappedf(tool.called, 0.02), snappedf(tool.left, 0.03), Kit.tint(), tool.denied > 0.0, snappedf(ToolFace.level(tool), 0.01)]
	if now != _key_as:
		_key_as = now
		_keys.queue_redraw()


func _foot(cam: Camera3D) -> Vector3:
	return _tube.global_position - cam.global_basis.y * TUBE_M.y * 0.66 * _tube.scale.y


# How many pixels the key stands from the foot of its tool in the picture that was just drawn. 0 without a key.
func key_drift() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not _keys.is_visible_in_tree() or not _mount.is_inside_tree():
		return 0.0
	return (_keys.position - _no_way).distance_to(cam.unproject_position(_foot(cam)))


# Where the key at the ball stands on the screen and how clearly, 0 to 1.
func key_there() -> Dictionary:
	return {"at": _keys.position - _no_way + WAIT_AT, "there": _keys.modulate.a if _keys.is_visible_in_tree() else 0.0}


# The ring lies down on a wall the ball rides, the cards stay upright beside it: the full end of the lamps is always the
# upper one. They turn to the side with the aim alone, and lean back until they face the camera.
func _face_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	var place := _mount.get_parent_node_3d()
	if cam == null or place == null or not place.is_inside_tree():
		return
	var ring := place.global_basis.orthonormalized()
	var level := level_of(ring, HeroAssets.carrier_bank(place.get_parent_node_3d()))
	_leans = lean_of(level, cam.global_basis, _leans)
	_mount.basis = ring.inverse() * level * Basis(Vector3.RIGHT, _leans)


# How the ring would stand on flat ground.
static func level_of(ring: Basis, bank: Basis) -> Basis:
	return bank.inverse() * ring


# The part of the way from the level ring to the camera that goes over its side axis. A turn to the side does not
# change it; with its back to the camera there is no such part and the cards stay as they were.
static func lean_of(level: Basis, cam: Basis, now: float) -> float:
	var way := level.orthonormalized().inverse() * cam.orthonormalized()
	var over := Vector2(way.y.y + way.z.z, way.y.z - way.z.y)
	return over.angle() if over.length() > 0.05 else now


# The last lamp is larger, burns red and gives out with the gauge's own.
func _step_lamps(reading: Reading) -> void:
	var lit := maxi(1, ceili(clampf(reading.shutter.at, 0.0, 1.0) * LAMPS - 0.05))
	var dip := reading.low and GaugeFace.lamp_of(reading) < 0.45
	var now := lit * 4 + int(reading.low) * 2 + int(dip)
	if now == _lamps_as:
		return
	_lamps_as = now
	_rail_mat.set_shader_parameter("lit_lamps", float(lit))
	_rail_mat.set_shader_parameter("low", 1.0 if reading.low else 0.0)
	_rail_mat.set_shader_parameter("steady", 0.0 if dip else 1.0)


func _step_tube(reading: Reading) -> void:
	var tool := reading.focus
	_tube.visible = tool != null and not put_away and reading.focus_there > 0.02
	if not _tube.visible:
		return
	var there := reading.focus_there
	_tube.position = TUBE_AT + Vector3(-0.35 * (1.0 - there), -0.25 * (1.0 - there), 0.0)
	_tube.scale = Vector3.ONE * (lerpf(0.55, 1.0, there) + 0.18 * tool.called)
	tell_tube(_tube_mat, tool)
	_tube_mat.set_shader_parameter("there", there)


# Everything the glass shows of a tool: its sign, its levels and its light, by the same answers as on the pipe.
static func tell_tube(mat: ShaderMaterial, tool: Reading.Tool) -> void:
	_show_sign(mat, ToolFace.sign_of(tool))
	var parts := mini(ToolFace.parts(tool), 4)
	var levels := Vector4.ZERO
	var whole := Vector4.ZERO
	for i in parts:
		levels[i] = ToolFace.level(tool, i)
		whole[i] = 1.0 if ToolFace.whole(tool, i) else 0.0
	mat.set_shader_parameter("parts", float(parts))
	mat.set_shader_parameter("levels", levels)
	mat.set_shader_parameter("whole", whole)
	mat.set_shader_parameter("burns", ToolFace.burn(tool))
	mat.set_shader_parameter("pulse", maxf(tool.pulse, tool.called * 0.5))
	mat.set_shader_parameter("called", tool.called)


# A material samples the whole sheet a sign is cut from, so it is told which part.
static func _show_sign(mat: ShaderMaterial, sign: Texture2D) -> void:
	var cut := sign as AtlasTexture
	mat.set_shader_parameter("sign", cut.atlas if cut != null else sign)
	mat.set_shader_parameter("sign_part", part_of(sign))


static func part_of(sign: Texture2D) -> Vector4:
	var cut := sign as AtlasTexture
	if cut == null or cut.atlas == null:
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var all := cut.atlas.get_size()
	return Vector4(cut.region.position.x / all.x, cut.region.position.y / all.y, cut.region.size.x / all.x, cut.region.size.y / all.y)


func _draw_key(on: CanvasItem) -> void:
	if _reading == null or _reading.focus == null:
		return
	var tool := _reading.focus
	if tool.denied > 0.0:
		ToolFace.wait_ring(on, tool, WAIT_AT)
		return
	if tool.left > 0.0:
		ToolFace.fuse(on, Vector2(0.0, -4.0), Vector2(78.0, 14.0), tool.left)
	ToolFace.key_plate(on, tool, Vector2(0.0, 24.0 if tool.left > 0.0 else 0.0))
