extends Node3D

# What the dark ball of a curse looks and sounds like (curse_ball.gd says where it is and what it does).
# Its front is a drill of red teeth that turns as it rolls, as wide as what bites. Scales lie back from it over the
# shell. Its back is open: a cream core in a cream ring, and the scales spread while somebody is behind it and near.

const CurseBall := preload("res://src/combat/curse_ball.gd")
const GameAudio := preload("res://src/presentation/audio.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const Palette := preload("res://src/core/palette.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const NEAR_SOUND := "curse_ball_near"
const HEARD_M := 34.0
# From further off it is heard as soon as the two would meet within so long: no later than its first marks.
const HEARD_S := 2.1
# How loud it arrives from HEARD_M and from NEAREST_M, in dB, whatever the distance takes off it. The fight's music is
# as loud as that.
const LOUD_DB := [-6.0, 0.0]
const NEAREST_M := 6.0
# What the bank and its rank take off it.
const TAKEN_DB := 12.0
# While it waits it keeps so far from the ball, middle to middle, and rolls back on its own line for that, so many seconds
# of it in one, or all of it in BACK_S.
const SPACE_M := 3.4
const BACK_PACE := 3.0
const BACK_S := 0.4
const WORLD_MASK := 1
# Nearer than this it beats twice as fast.
const QUICK_M := 16.0
# Steps of the key it climbs as it comes near, one for each of these distances.
const RUNGS := [0, 3, 7, 12]
const RUNG_M := [26.0, 17.0, 9.0]
# Seconds between two beats of it while no music keeps time.
const ALONE_S := 0.7
const SCALES := 8
const HINGE := 0.98
const SPREAD := 0.62
const SPREADS_M := 15.0
# One turn of the drill for so many metres rolled.
const TURN_M := 7.0
# Further off than this it is drawn larger, so that it is made out in time, but so little that it still grows clearly
# as it comes. Near, it is as large as what bites.
const TRUE_M := 10.0
const LARGEST := 1.6
# So far its shell reaches with its scales, from its middle. Only its teeth reach further.
const WIDE := 1.3
const SNAP_S := 0.32
const LUNGE_M := 0.6
const PIECES_S := 1.1
const FALL := 22.0

var _curse: CurseBall
var _player: PlayerBall
var _audio: Node
var _drill := Node3D.new()
var _cup := Node3D.new()
var _core := MeshInstance3D.new()
var _ring := MeshInstance3D.new()
var _scales: Array[Node3D] = []
var _spread := 0.0
var _since_beat := 0.0
var _last := Vector3.INF
var _was_off := INF
var _heard_now := false
var _back := 0.0
var _rests := 0.0
var _waited := false
var _room := PhysicsShapeQueryParameters3D.new()
var _room_ball := SphereShape3D.new()
# After a bite or a break it plays to its end by itself, for so long already.
var _ends := ""
var _ended := 0.0
# The last bite of a run: it stays where it is seen.
var _stays := false
var _fly: Array[Vector3] = []


func _init() -> void:
	# Ahead of play: the shapes take some milliseconds.
	_build()
	_room.shape = _room_ball
	_room.collision_mask = WORLD_MASK
	visible = false


func setup(curse: CurseBall, player: PlayerBall, audio: Node) -> void:
	name = "CurseBallLook"
	_curse = curse
	_player = player
	_audio = audio
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var _wired := curse.bit.connect(_end.bind("bite"))
	_wired = curse.broke.connect(_end.bind("break"))


# How far it has come: which of RUNGS it sounds.
static func rung(metres: float) -> int:
	var at := 0
	for edge: float in RUNG_M:
		if metres < edge:
			at += 1
	return at


# What the distance to the camera takes off it is given back, and it grows louder as it nears the ball.
static func lift_db(metres: float, to_camera: float) -> float:
	var near := inverse_lerp(HEARD_M, NEAREST_M, clampf(metres, NEAREST_M, HEARD_M))
	return TAKEN_DB + lerpf(LOUD_DB[0], LOUD_DB[1], near) - taken_by(to_camera)


# What a placed sound loses over its way, as `_play_spatial` sets it up: with the distance, and in a line to its end.
static func taken_by(to_camera: float) -> float:
	var fades := clampf(1.0 - to_camera / GameAudio.SPATIAL_MAX_M, 0.05, 1.0)
	return linear_to_db(fades * GameAudio.SPATIAL_UNIT_M / maxf(to_camera, 1.0))


# No larger than there is room for outside of the player's own ball.
static func drawn_size(metres: float) -> float:
	return minf(clampf(pow(metres / TRUE_M, 0.35), 1.0, LARGEST), maxf(0.01, (metres - Tuning.RADIUS) / WIDE))


func _process(delta: float) -> void:
	if _curse == null:
		return
	if _ends != "":
		_play_end(delta)
		return
	if _stays and _curse.shown() and not _curse.hunts():
		return
	visible = _curse.shown()
	if not visible:
		_last = Vector3.INF
		_was_off = INF
		_back = 0.0
		_waited = false
		return
	# It is heard from where it bites, also while it is drawn on its way to or from where it waits.
	var bites_from := _curse.stands().origin
	var stands := _curse.stands(_rolls_back(delta))
	var to_ball := _player.shown_position() - stands.origin
	var size := drawn_size(to_ball.length())
	global_transform = Transform3D(stands.basis * size, clear_of_walls(stands.origin, size))
	var behind := to_ball.normalized().dot(global_basis.z.normalized())
	var near := clampf(1.0 - to_ball.length() / SPREADS_M, 0.0, 1.0)
	_pose(delta, near * smoothstep(-0.2, 0.3, behind))
	_beat(_player.shown_position().distance_to(bites_from), delta)


# How far back on its line it is drawn: not at all while it is after somebody.
func _rolls_back(delta: float) -> float:
	var waits := _curse.waits()
	var ball := _player.shown_position()
	if waits and (not _waited or _curse.where(CurseBall.LAG_S + _rests).distance_to(ball) < SPACE_M - 0.8):
		_rests = _curse.rests_back(ball, SPACE_M)
	_waited = waits
	_back = move_toward(_back, _rests if waits else 0.0, maxf(BACK_PACE, absf(_rests) / BACK_S) * delta)
	return _back


# Drawn larger than it is, it would stand in the floor, the wall or the roof of a tube: it is moved off what it touches.
func clear_of_walls(at: Vector3, size: float) -> Vector3:
	if size <= 1.01:
		return at
	_room_ball.radius = size
	var space := get_world_3d().direct_space_state
	# Twice, for a corner.
	for i in 2:
		_room.transform = Transform3D(Basis.IDENTITY, at)
		var rest := space.get_rest_info(_room)
		if rest.is_empty():
			break
		var point: Vector3 = rest["point"]
		var normal: Vector3 = rest["normal"]
		at += normal * clampf(size - (at - point).dot(normal), 0.0, size - 1.0)
	return at


func _pose(delta: float, opens: float) -> void:
	if _last.is_finite():
		_drill.rotate_z(TAU * global_position.distance_to(_last) / TURN_M)
	_last = global_position
	_spread = lerpf(_spread, sqrt(opens), 1.0 - exp(-9.0 * delta))
	_lift_scales(-SPREAD * _spread)
	_since_beat += delta
	_core.scale = Vector3.ONE * (1.0 + 0.16 * exp(-7.0 * _since_beat) + 0.12 * _spread)


# Its heart beats on the music, twice as fast when it is near. Only what is seen and heard waits for the beat.
func _beat(metres: float, delta: float) -> void:
	var closes := (_was_off - metres) / maxf(delta, 0.001) if is_finite(_was_off) else 0.0
	_was_off = metres
	var near := metres < HEARD_M or metres < closes * HEARD_S
	if not near or not _curse.hunts() or not _curse.rolls():
		_heard_now = false
		return
	var parts := 2 if metres < QUICK_M else 1
	var due := _since_beat >= ALONE_S / parts
	var beat := MusicBeat.now()
	if beat != Vector2.ZERO:
		due = MusicBeat.since(0.0, parts) <= delta and _since_beat > beat.y / parts * 0.5
	# The first one waits for no beat, unless another was just heard.
	if not due and (_heard_now or _since_beat < ALONE_S * 0.5):
		return
	_heard_now = true
	_since_beat = 0.0
	var camera := get_viewport().get_camera_3d()
	var to_camera := camera.global_position.distance_to(global_position) if camera != null else metres
	@warning_ignore("unsafe_method_access")
	var _heard: bool = _audio.play_at("world_fact", global_position, lift_db(metres, to_camera), Harmony.ratio(RUNGS[rung(metres)]), "SFX", NEAR_SOUND, 1)


func _end(_at: Vector3, how: String) -> void:
	_ends = how
	_ended = 0.0
	_stays = how == "bite" and not _curse.hunts()
	visible = true
	_fly.clear()
	for scale_node in _scales:
		var out := scale_node.transform.basis.y
		_fly.append(out * 11.0 + Vector3(0.0, 4.0, 5.0))


func _play_end(delta: float) -> void:
	_ended += delta
	if _ended >= (SNAP_S if _ends == "bite" else PIECES_S):
		_ends = ""
		_put_together()
		return
	if _ends == "bite":
		_snap(_ended / SNAP_S)
	else:
		_fly_apart(delta)


# It lunges, the scales slam shut, and it is swallowed from the back.
func _snap(part: float) -> void:
	var out := sin(minf(part * 2.0, 1.0) * PI * 0.5)
	_drill.position.z = -LUNGE_M * out * (1.0 - part)
	_drill.rotate_z(0.5 * (1.0 - part))
	_lift_scales(0.12 * out)
	var left := 1.0 if _stays else 1.0 - smoothstep(0.55, 1.0, part)
	_drill.scale = Vector3.ONE * maxf(0.01, left)
	_cup.scale = _drill.scale


func _fly_apart(delta: float) -> void:
	var down := (global_basis.inverse() * Vector3.DOWN).normalized() * FALL * _ended
	var left := maxf(0.01, 1.0 - smoothstep(0.65, 1.0, _ended / PIECES_S))
	for i in _scales.size():
		_scales[i].position += (_fly[i] + down) * delta
		_scales[i].rotate_object_local(Vector3.RIGHT, -13.0 * delta)
		_scales[i].scale = Vector3.ONE * left
	_drill.position += (Vector3(0.0, 3.0, -9.0) + down) * delta
	_drill.rotate_object_local(Vector3.RIGHT, -6.0 * delta)
	_drill.scale = Vector3.ONE * left
	# The core bursts at once and its ring runs out from it.
	_core.scale = Vector3.ONE * maxf(0.01, 1.9 * (1.0 - _ended / 0.16))
	_ring.scale = Vector3.ONE * (1.0 + 9.0 * _ended)
	_ring.visible = _ended < 0.3
	_cup.scale = Vector3.ONE
	for part: Node3D in _cup.get_children():
		if part != _core and part != _ring:
			part.visible = false


func _put_together() -> void:
	visible = _stays
	_spread = 0.0
	_last = Vector3.INF
	_drill.transform = Transform3D.IDENTITY
	_cup.scale = Vector3.ONE
	for part: Node3D in _cup.get_children():
		part.visible = true
	_core.scale = Vector3.ONE
	_ring.scale = Vector3.ONE
	for i in _scales.size():
		_scales[i].transform = _seat(i)


func _lift_scales(turn: float) -> void:
	for i in SCALES:
		_scales[i].transform = _seat(i) * Transform3D(Basis(Vector3.RIGHT, turn), Vector3.ZERO)


static func _seat(i: int) -> Transform3D:
	var turn := Basis(Vector3.BACK, TAU * i / SCALES)
	return Transform3D(turn, turn * _on_shell(HINGE, 0.0, 1.0))


# A point on a shell round the middle: `off` from straight ahead, `turned` round the way it rolls.
static func _on_shell(off: float, turned: float, out: float) -> Vector3:
	return Vector3(sin(off) * sin(turned), sin(off) * cos(turned), -cos(off)) * out


func _build() -> void:
	var iron := Palette.solid(Palette.CHARCOAL, 0.0, false)
	iron.roughness = 0.42
	iron.metallic = 0.55
	# danger: the teeth of the dark ball, which hurt who rolls into them.
	var hot := Palette.solid(Palette.HAZARD, 0.45, false)
	# Cream, the sign of "hit here".
	var cream := Palette.solid(Palette.LEDGER_CREAM, 0.45, false)
	add_child(_drill)
	add_child(_cup)
	_part(_drill, MeshInstance3D.new(), _shell(0.0, 1.02, func(off: float, turned: float) -> float:
		return 1.03 + 0.09 * sin(off * 1.5) * cos(6.0 * turned), true), iron)
	_part(_drill, MeshInstance3D.new(), teeth(), hot)
	# From afar the teeth are thin: a ring round them carries the red.
	var bite_ring := TorusMesh.new()
	bite_ring.inner_radius = 0.66
	bite_ring.outer_radius = 0.9
	bite_ring.rings = 24
	bite_ring.ring_segments = 6
	var band := MeshInstance3D.new()
	_part(_drill, band, bite_ring, hot)
	band.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.FORWARD * 0.74)
	var wall := func(_off: float, _turned: float) -> float: return 0.92
	_part(_cup, MeshInstance3D.new(), _shell(0.9, 1.95, wall, true), iron)
	_part(_cup, MeshInstance3D.new(), _shell(0.0, 1.95, func(_off: float, _turned: float) -> float: return 0.86, false), iron)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 10
	ball.rings = 5
	_part(_cup, _core, ball, cream)
	_core.position.z = 0.22
	var rim := TorusMesh.new()
	rim.inner_radius = 0.79
	rim.outer_radius = 0.95
	rim.rings = 32
	rim.ring_segments = 6
	_part(_cup, _ring, rim, cream)
	_ring.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.BACK * 0.35)
	var scale_mesh := _scale_mesh()
	for i in SCALES:
		var hinge := MeshInstance3D.new()
		_part(self, hinge, scale_mesh, iron)
		hinge.transform = _seat(i)
		_scales.append(hinge)


static func _part(under: Node3D, part: MeshInstance3D, mesh: Mesh, stuff: Material) -> void:
	part.mesh = mesh
	part.material_override = stuff
	under.add_child(part)


# A piece of the shell between two angles from straight ahead, seen from outside or from inside.
static func _shell(from: float, to: float, out: Callable, outside: bool) -> ArrayMesh:
	var tool := _begin()
	var bands := 6
	var round_ := 36
	for b in bands:
		for r in round_:
			var corners: Array[Vector3] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
				var off := lerpf(from, to, float(b + step.x) / bands)
				var turned := TAU * (r + step.y) / round_
				var radius: float = out.call(off, turned)
				corners.append(_on_shell(off, turned, radius))
			_quad(tool, corners, outside)
	return _done(tool)


# Six long teeth round the edge of what bites, and three that lean together in the middle.
static func teeth() -> ArrayMesh:
	var tool := _begin()
	for i in 6:
		_tooth(tool, 0.86, TAU * (i + 0.5) / 6.0, 0.21, 0.82, 0.55)
	for i in 3:
		_tooth(tool, 0.36, TAU * i / 3.0, 0.26, 0.95, 0.35)
	return _done(tool)


# A horn that grows out of the shell and bends forward.
static func _tooth(tool: SurfaceTool, off: float, turned: float, wide: float, long: float, bends: float) -> void:
	var root := _on_shell(off, turned, 0.96)
	var aside := root.cross(Vector3.FORWARD).normalized()
	var way := root.normalized()
	var rings: Array[PackedVector3Array] = []
	var at := root
	for k in 5:
		var part := k / 4.0
		var leans := way.slerp(Vector3.FORWARD, bends * part).normalized()
		var flat := leans.cross(aside).normalized()
		var ring := PackedVector3Array()
		for c in 6:
			var turn := TAU * c / 6.0
			var _grew := ring.push_back(at + (aside * cos(turn) * 0.8 + flat * sin(turn)) * wide * (1.0 - part * 0.96))
		rings.append(ring)
		at += leans * long / 4.0
	for k in 4:
		for c in 6:
			var next := (c + 1) % 6
			_quad(tool, [rings[k][c], rings[k][next], rings[k + 1][next], rings[k + 1][c]], false)


# A scale in the place of the first one: its hinge in the origin, its point behind it and a little off the shell.
static func _scale_mesh() -> ArrayMesh:
	var tool := _begin()
	var hinge := _on_shell(HINGE, 0.0, 1.0)
	var rows: Array[Array] = []
	var widths: Array[float] = [0.36, 0.42, 0.34, 0.2, 0.015]
	for k in 5:
		var part := k / 4.0
		var off := HINGE + 1.12 * part
		var half := widths[k]
		var out := 1.02 + 0.2 * part * part
		var row: Array[Vector3] = []
		for side: float in [-1.0, 0.0, 1.0]:
			row.append(_on_shell(off, side * half, out - 0.1 * absf(side)) - hinge)
		for side: float in [1.0, 0.0, -1.0]:
			row.append(_on_shell(off, side * half, out - 0.1 - 0.08 * (1.0 - part)) - hinge)
		rows.append(row)
	for k in 4:
		for c in 6:
			var next := (c + 1) % 6
			_quad(tool, [rows[k][c], rows[k][next], rows[k + 1][next], rows[k + 1][c]], true)
	_quad(tool, [rows[0][0], rows[0][1], rows[0][4], rows[0][5]], false)
	_quad(tool, [rows[0][1], rows[0][2], rows[0][3], rows[0][4]], false)
	return _done(tool)


static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	return tool


static func _quad(tool: SurfaceTool, corners: Array, as_given: bool) -> void:
	for k: int in ([0, 1, 2, 0, 2, 3] if as_given else [0, 2, 1, 0, 3, 2]):
		var at: Vector3 = corners[k]
		tool.add_vertex(at)


static func _done(tool: SurfaceTool) -> ArrayMesh:
	tool.generate_normals()
	return tool.commit()
