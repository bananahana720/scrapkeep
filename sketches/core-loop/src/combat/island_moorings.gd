extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Rope := preload("res://src/combat/island_rope.gd")
const Lash := preload("res://src/combat/island_lash.gd")
const Ballast := preload("res://src/combat/island_ballast.gd")
const EmptyHook := preload("res://src/combat/island_empty_hook.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const EyeLight := preload("res://src/combat/eye_light.gd")
const HempHoop := preload("res://src/combat/hemp_hoop.gd")
const Braid := preload("res://assets/shaders/island_braid.gdshader")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const JERK_M := 13.0
# Round the outside of a wheel's ring, which is 7 m to its rim, so the way through it stays free. Its iron ends at 7.5 m.
const HOOP_R := 8.3
const HOOP_THICK_M := 0.85
const IRON_FROM_M := 7.2
const HOOP_APART_M := 2.2
const HOOP_TURN := 0.5
const HOOP_FALLS_S := 0.9
# Three irons on each ring carry the hoops: they stand out from its rim and run back over every hoop, with an eye round the
# rope for each. They stand round its
# crown, so that its flanks stay free for the high sign.
const IRON_TURNS: Array[float] = [1.05, 1.571, 2.09]
const IRON_M := 0.34
const SIGN_GROUP := "island_wheel_signs"
const EYE_R := 1.1
const EYE_THICK_M := 0.17
# The lump throws dust and loose fibres off the rope all round.
const SHED_R := 11.5
# The iron eye (iw_tie.glb): from its middle to the outside of its plate, and from the rope's end to there.
const PLATE_M := 6.2
const EYE_M := PLATE_M + 4.5
# The rope without a winch is drawn down to here: under the lowest cloud, and inside the rock of the deck before the gap.
const UNDER_THE_CLOUD_Y := -70.0
# What flies where a blow meets the ground, and where a rope is cut: how many pieces, how large a patch, how fast, and their surface.
const DEBRIS := {
	"pluck": {"bits": 34, "puffs": 52, "piece": Vector3(0.09, 0.8, 0.09), "patch": Vector3(1.2, 0.1, 22), "skin": "w1_mooring_rope"},
	"cut": {"bits": 30, "puffs": 14, "piece": Vector3(0.09, 1.1, 0.09), "patch": Vector3(1.0, 2.4, 1.0), "skin": "w1_mooring_rope"},
	"ballast": {"bits": 30, "puffs": 26, "piece": Vector3(0.55, 0.45, 0.5), "patch": Vector3(2.2, 0.2, 2.2), "skin": ""},
	"knock": {"bits": 9, "puffs": 3, "piece": Vector3(0.09, 0.8, 0.09), "patch": Vector3(0.8, 0.8, 0.8), "skin": "w1_mooring_rope"},
	# A drum gives nothing: a little dust that stays low, and no splinter flies.
	"drum": {"bits": 0, "puffs": 12, "piece": Vector3.ONE, "patch": Vector3(1.6, 0.4, 0.4), "skin": "", "mps": Vector2(2, 5)},
	"shed": {"bits": 26, "puffs": 30, "piece": Vector3(0.07, 2.4, 0.07), "patch": Vector3.ONE, "skin": "w1_mooring_rope", "mps": Vector2(4, 9)},
}
# It all flies on the way the ball rolls and faster than most balls, so that it never comes between ball and lens.
const BITS_MPS := Vector2(22, 34)
const BITS_SCALE := Vector2(0.6, 1.5)
const PUFFS_MPS := Vector2(16, 28)
# None of it is drawn this close to the lens, and it is whole from here on. The ball is seen from 7 to 9 m away.
const CLEAR_M := Vector2(4, 7)
# The chain of the last blow: its links, how far one is from the next and how it falls. And the ring: to its rim, and how
# far round it rolls.
const LINKS := 15
const LINK_M := 4.0
const CHAIN_FALLS := 30.0
# How fast its links lose their speed, in the air and where they drag over the ground (per second).
const CHAIN_DRAG := Vector2(0.9, 9.0)
# It slides off the ball's way, so far and so fast.
const CHAIN_CLEAR_M := 9.0
const CHAIN_CLEARS_MPS := 24.0
const CHAIN_LOW_M := 7.0
const CHAIN_OFF_BALL_M := 5.0
const RING_M := 9.0
const RING_ROLLS := 9.0
const MODEL := "res://assets/models/world_three/iw_%s.glb"

var eye: Node3D
var _shapes := {}
var _iron := _dye(Color.WHITE)
var _rims: Array[MeshInstance3D] = []
var _ropes: Array[Node3D] = []
var _lines: Array[MeshInstance3D] = []
var _strands: Array[Rope] = []
var _ball_was := Vector3.ZERO
var _tail: Array[MeshInstance3D] = []
var _tail_was: Array[Vector3] = []
var _remains: Node3D
var _thrown_from := Vector3.ZERO
var _fall_dust: Array[CPUParticles3D] = []
var _winches: Array[Winch] = []
# One hemp hoop for each rope, on the ring of the wheel that leads to it. It turns while its rope holds.
var _hoops := {}
# For each wheel the irons on its ring, the ropes it leads to and the high sign on it.
var _wheels: Array[Dictionary] = []
var _shed: Array[CPUParticles3D] = []
var _started := false
var _shed_on := -1
var _glass := EyeLight.new()
var _debris := {}
# Particles that stand where they are needed and are thrown in so many ticks.
var _placed := {}
# Two, because one may still be drawn in when the next is thrown.
var _lashes: Array[Lash] = [Lash.new(), Lash.new()]
var _ballast := Ballast.new()
var _empty := EmptyHook.new()
# Where the ropes hold on to the mountain while it hangs upright, and what knows how it hangs.
var _holds: Array = []
var _rig
var _wind: Node3D
var _dark := _dye(Palette.CHARCOAL)
var _gold := _dye(Palette.AMBER)
var _shine := _dye(Palette.ANCIENT)


static func _dye(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Braid
	mat.set_shader_parameter("dye", color)
	return mat


# Single-mesh pieces share their geometry.
func _shape(key: String) -> Mesh:
	if not _shapes.has(key):
		var scene := load(MODEL % key) as PackedScene
		var model := scene.instantiate()
		var pieces := model.find_children("*", "MeshInstance3D", true, false)
		_shapes[key] = pieces[0].mesh
		model.free()
	return _shapes[key]


# Each rope runs along the line from its foot through its top. `holds` says where on the rock it ends: on that line or
# beside it. Without them it ends at its top.
func build(terrain, feet: Array, tops: Array, holds: Array = []) -> void:
	name = "Moorings"
	top_level = true
	global_transform = Transform3D.IDENTITY
	_holds = holds if not holds.is_empty() else tops
	for i in feet.size():
		var foot: Vector3 = feet[i]
		var deck: float = terrain.height(foot.x, foot.z)
		var on_deck := deck > foot.y - 8.0
		if on_deck:
			foot.y = deck
		var rope := Node3D.new()
		rope.name = "Braid%d" % (i + 1)
		add_child(rope)
		_ropes.append(rope)
		var cords := Rope.new()
		cords.name = "Cords"
		rope.add_child(cords)
		var line: Vector3 = (tops[i] - foot).normalized()
		cords.build(foot, foot + line * ((_holds[i] - foot).dot(line) - EYE_M), on_deck, UNDER_THE_CLOUD_Y)
		_strands.append(cords)
		_lines.append(_mesh(rope, _shape("tie"), _iron, "Tie"))
		# It is moved each drawn frame.
		_lines[i].physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var winch := Winch.new()
		winch.build(_iron)
		rope.add_child(winch)
		winch.position = foot + Vector3.UP * Winch.MIDDLE_M
		# A rope that comes up out of the cloud is tied somewhere below it.
		winch.set_there(on_deck)
		_winches.append(winch)
	_hang_on()
	for lash in _lashes:
		add_child(lash)
	add_child(_ballast)
	add_child(_empty)
	add_child(_glass)
	for kind: String in DEBRIS.keys().filter(func(k: String) -> bool: return k != "shed"):
		_debris[kind] = [_puffs(DEBRIS[kind])]
		if DEBRIS[kind].bits > 0:
			_debris[kind].append(_bits(DEBRIS[kind]))
		for part: CPUParticles3D in _debris[kind]:
			add_child(part)
	for part: CPUParticles3D in [_puffs(DEBRIS.shed), _bits(DEBRIS.shed)]:
		_shed.append(_all_round(part))
		add_child(part)
	_wind = Node3D.new()
	_wind.name = "Updraft"
	add_child(_wind)
	_wind.visible = false
	for i in 6:
		var streak := _mesh(_wind, CylinderMesh.new(), _shine, "Stream")
		streak.scale = Vector3(0.12, 3.5, 0.12)
	eye = Node3D.new()
	eye.name = "Eye"
	add_child(eye)
	for i in 3:
		var diameter := 26 - 4 * i
		var metal := _dye(Color.WHITE)
		metal.set_shader_parameter("eye_radius", diameter * 0.5)
		var rim := _mesh(eye, _shape("eye_ring_%d" % diameter), metal, "Iris")
		rim.position.z = i * 0.9
		_rims.append(rim)


func pose(point: Vector3, ball: Vector3, gone: Array[bool], hits: int, opened: bool, rig) -> void:
	eye.global_position = point
	var aim := ball - point
	if aim.cross(Vector3.UP).length() > 0.1:
		eye.look_at(point + aim, Vector3.UP, true)
	_rig = rig
	_tell_signs(ball)
	for strand in _strands:
		strand.heed(ball, ball - _ball_was)
	_ball_was = ball
	for i in _ropes.size():
		_rims[i].visible = i >= hits
		# While he can be rammed the light in his eye is the only one.
		var light := 0.45 if i == hits and not opened else 0.0
		_rims[i].material_override.set_shader_parameter("inner_light", light)


func light_eye(place: Transform3D, on: bool, delta: float) -> void:
	_glass.shine(place, on, delta)


func eye_lit() -> bool:
	return _glass.lit()


# Each drawn frame, after the mountain has moved.
func _process(_delta: float) -> void:
	_hang_on()


# Every eye sits on the rock, whichever way it leans, and the rope's end goes with it. That holds for a cut one too.
func _hang_on() -> void:
	for i in _strands.size():
		var hold := hold_of(i)
		var up := _strands[i].way_up(hold)
		_strands[i].hold_at(hold - up * EYE_M)
		_span(_lines[i], hold - up * EYE_M, hold - up * (EYE_M - 9.0), 9.0)


# The middle of a drawn rope at this height, for the fight: where the mountain stands in this tick, not between two.
func middle_of(index: int, height: float) -> Vector3:
	var hold: Vector3 = _rig.stands(_holds[index]) if is_instance_valid(_rig) else _holds[index]
	return _strands[index].middle_at(height, hold - _strands[index].way_up(hold) * EYE_M)


# Where on the rock the eye of this rope belongs now.
func hold_of(index: int) -> Vector3:
	return _rig.carried(_holds[index]) if is_instance_valid(_rig) else _holds[index]


# Where the plate of its drawn eye is.
func eye_plate(index: int) -> Vector3:
	return _lines[index].global_transform * Vector3(0.0, PLATE_M, 0.0)


# And where the rope runs into it.
func eye_foot(index: int) -> Vector3:
	return _lines[index].global_transform * Vector3(0.0, PLATE_M - EYE_M, 0.0)


func advance(delta: float) -> void:
	_throw_placed()
	for lash in _lashes:
		lash.advance(delta)
	_ballast.advance(delta)
	_turn_hoops(delta)
	for i in _strands.size():
		_strands[i].advance(delta)
		_winches[i].advance(delta)
	_shed_at_the_lump()


func updraft(ball: Vector3, active: bool, clock: float) -> void:
	_wind.visible = active
	if active:
		_wind.position = ball
		for i in 6:
			var streak := _wind.get_child(i) as Node3D
			streak.position = Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6.0 + clock) * 8.0
			streak.position.y = fposmod(clock * 16.0 + 7.0 * i, 24.0) - 4.0


func pluck(index: int, direction: Vector3, progress: float) -> void:
	var pull := sin(PI * progress) * cos(TAU * progress)
	_strands[index].bend(direction * pull * 12.0)


# A ball went into the rope and did not part it.
func knock(index: int, at: Vector3, way: Vector3, terrain) -> void:
	_strands[index].shiver(at, way)
	burst("knock", at, way, way, terrain)


# So a glance at a wheel says how many ropes it still leads to. One without a hoop leads nowhere.
func hang_hoops(wheels: Array) -> void:
	for wheel: Dictionary in wheels:
		var way: Vector3 = wheel.way.normalized()
		var irons := _mesh(self, _irons(wheel.ropes.size()), Ballast.scanned("nb3_w2_quarry_iron", 0.7), "HoopIrons")
		irons.transform = Transform3D(Basis.looking_at(way), wheel.mouth)
		_wheels.append({"first": wheel.first, "irons": irons, "ropes": wheel.ropes, "sign": null})
		for k in wheel.ropes.size():
			var hoop := Node3D.new()
			hoop.name = "Hoop%d" % (wheel.ropes[k] + 1)
			add_child(hoop)
			hoop.transform = Transform3D(Basis.looking_at(way), wheel.mouth - way * HOOP_APART_M * (k + 0.5))
			var turning := Node3D.new()
			hoop.add_child(turning)
			var hemp := HempHoop.new()
			hemp.name = "Hemp"
			hemp.build(HOOP_R, HOOP_THICK_M)
			turning.add_child(hemp)
			_hoops[wheel.ropes[k]] = {"hoop": hoop, "turning": turning, "at": hoop.position, "falls": -1.0}


# The rope to go for now, or -1 for none.
func call_rope(index: int) -> void:
	for i in _strands.size():
		_strands[i].beckon(i == index)


# A high sign on a wheel. It says itself where it stands, in the ring's own space: a ball comes from +z, and y is up. It
# stands bare until the wheels are started, then runs as long as its wheel leads to a rope, and hears meanwhile how far away
# the ball is. A fight before this one may have left its own.
func hang_sign(first: String, board: Node3D) -> void:
	for row in _wheels:
		if row.first == first:
			for old in get_tree().get_nodes_in_group(SIGN_GROUP):
				if old.get_meta("wheel", "") == first:
					old.queue_free()
			board.set_meta("wheel", first)
			board.add_to_group(SIGN_GROUP)
			row.sign = board
			row.irons.add_child(board)
			board.run(_started and _leads(row))


func start_signs() -> void:
	if not _started:
		_started = true
		_run_signs()


func _run_signs() -> void:
	for row in _wheels:
		if row.sign != null:
			row.sign.run(_started and _leads(row))


# Something heavy came down on the sign of this wheel here.
func break_sign(first: String, at: Vector3) -> void:
	for row in _wheels:
		if row.first == first and row.sign != null:
			row.sign.break_at(at)


# The fight ends, and what is left of the signs stays in the park, bare, for this visit. When the park is entered again its
# list of breakable things is a new one, and no post may stand that a ball cannot break.
func leave_signs(park: Node, entered: Signal) -> void:
	for row in _wheels:
		if row.sign != null:
			row.sign.run(false)
			row.sign.reparent(park)
			entered.connect(row.sign.queue_free.unbind(2))
			row.sign = null


func _tell_signs(ball: Vector3) -> void:
	for row in _wheels:
		if row.sign != null and _started and _leads(row):
			row.sign.ball_away(ball.distance_to(row.irons.global_position))


func _leads(row: Dictionary) -> bool:
	return row.ropes.any(func(i: int) -> bool: return not _strands[i].parted)


# In the ring's own space, where a ball comes from +z.
static func _irons(hoops: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_rope := TorusMesh.new()
	round_rope.inner_radius = EYE_R - EYE_THICK_M
	round_rope.outer_radius = EYE_R + EYE_THICK_M
	round_rope.rings = 20
	round_rope.ring_segments = 8
	var over := HOOP_R + EYE_R + EYE_THICK_M + IRON_M * 0.4
	var long := HOOP_APART_M * hoops
	for turn in IRON_TURNS:
		var out := Vector3(cos(turn), sin(turn), 0.0)
		var round_it := Basis(out, out.cross(Vector3.BACK), Vector3.BACK)
		_forge(st, _bar(Vector3(IRON_M, over - IRON_FROM_M + IRON_M * 0.5, IRON_M)), Transform3D(Basis(out.cross(Vector3.BACK), out, Vector3.BACK), out * (IRON_FROM_M + over + IRON_M * 0.5) * 0.5))
		_forge(st, _bar(Vector3(IRON_M, IRON_M, long)), Transform3D(Basis(out.cross(Vector3.BACK), out, Vector3.BACK), out * over + Vector3.BACK * long * 0.5))
		for k in hoops:
			_forge(st, round_rope, Transform3D(round_it, out * HOOP_R + Vector3.BACK * HOOP_APART_M * (k + 0.5)))
	st.generate_tangents()
	return st.commit()


static func _bar(size: Vector3) -> BoxMesh:
	var bar := BoxMesh.new()
	bar.size = size
	return bar


# Adds a shape to the iron, with the scan laid over it at one size everywhere.
static func _forge(st: SurfaceTool, shape: Mesh, at: Transform3D) -> void:
	var arrays := shape.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var order := PackedInt32Array(range(points.size()))
	if arrays[Mesh.ARRAY_INDEX] != null:
		order = arrays[Mesh.ARRAY_INDEX]
	for i in order:
		var p := points[i]
		var n := normals[i]
		st.set_normal((at.basis * n).normalized())
		st.set_uv(Vector2(p.z, p.y) * 0.5 if absf(n.x) > 0.7 else (Vector2(p.x, p.z) * 0.5 if absf(n.y) > 0.7 else Vector2(p.x, p.y) * 0.5))
		st.add_vertex(at * p)


# Whether the hoop of this rope still hangs at its wheel.
func hoop_hangs(index: int) -> bool:
	return _hoops.has(index) and _hoops[index].falls < 0.0


func _turn_hoops(delta: float) -> void:
	for row: Dictionary in _hoops.values():
		if row.falls < 0.0:
			if not MotionPrefs.reduced_motion:
				row.turning.rotate_z(HOOP_TURN * delta)
			continue
		row.falls = minf(row.falls + delta, HOOP_FALLS_S)
		var t: float = row.falls / HOOP_FALLS_S
		row.hoop.position = row.at + Vector3.DOWN * HOOP_R * 2.4 * t * t
		row.hoop.visible = t < 1.0


# The winch a ball has just hit, or -1.
func winch_hit(at: Vector3, before: Vector3, after: Vector3) -> int:
	for i in _winches.size():
		if _winches[i].was_hit(at, before, after):
			return i
	return -1


# Dust where the ball met it: before the ball as the lens sees it, and it rises where it is.
func knock_drum(at: Vector3, way: Vector3) -> void:
	for part: CPUParticles3D in _debris["drum"]:
		part.global_transform = Transform3D(Basis.looking_at(way), at + way * Tuning.RADIUS)
		part.direction = Vector3.UP
		part.reset_physics_interpolation()
		_placed[part] = 2


# How far this rope hangs beside its straight line at this height.
func sag_of(index: int, height: float) -> Vector3:
	return _strands[index].sag_at(height)


# How much thicker than ever this rope is drawn at this height just now.
func swell_of(index: int, height: float) -> float:
	return _strands[index].swell_at(height)


func _shed_at_the_lump() -> void:
	var on := -1
	for i in _strands.size():
		var high := _strands[i].lump_height()
		if high == -INF:
			continue
		on = i
		var at := middle_of(i, high)
		for part in _shed:
			part.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, _strands[i].way_up(hold_of(i)))), at)
	# Particles start where their node was a tick ago, so none fly in the first tick at a new place. What flies off a rope gives
	# way to the lens with it, or it would hang about the ball alone.
	for part in _shed:
		part.emitting = on >= 0 and on == _shed_on
	_shed_on = on
	if on >= 0:
		var left := 1.0 - _strands[on].gives()
		_shed[0].color = Color(Palette.SAND, left)
		_shed[1].scale_amount_min = BITS_SCALE.x * left
		_shed[1].scale_amount_max = BITS_SCALE.y * left


# How far up this rope a shiver is, or -1.
func shiver_at(index: int) -> float:
	return _strands[index].shiver_at()


# The rope parts where the ball went through, and the jerk goes through the ones that still hold.
func part_braid(index: int, at: Vector3, across: Vector3) -> void:
	_strands[index].part(at)
	_winches[index].run_free(14.0)
	if _hoops.has(index):
		_hoops[index].falls = 0.0
	_run_signs()
	for i in _strands.size():
		if not _strands[i].parted:
			_strands[i].jerk(across * JERK_M)


# A jerk goes through this rope, and it holds.
func jolt(index: int, way: Vector3) -> void:
	_strands[index].jerk(way * JERK_M)


# The chain he hung on tears off the mountain's tip and goes with him. The last ring round him comes loose.
func break_chain(from: Vector3, to: Vector3) -> void:
	_wind.visible = false
	for rope in _ropes:
		rope.visible = false
	for winch in _winches:
		winch.set_there(false)
	_remains = Node3D.new()
	_remains.name = "Remains"
	_thrown_from = from
	add_child(_remains)
	for i in LINKS:
		var link := _ring(_remains, 1.65, 1.05, _gold if i % 4 == 0 else _dark, "LooseLink")
		link.position = from.move_toward(to, LINK_M * (i + 1))
		_tail.append(link)
		_tail_was.append(link.position)
	for k in 4:
		_fall_dust.append(_thrown_dust())
		_remains.add_child(_fall_dust[k])


# He holds the chain's end at `grip` and the ground is at `floor_y`. The ring leaves him at `loose` of his way, rolls on
# beside him and is down flat when he is.
func tumble(grip: Vector3, lies: Vector3, way: Vector3, t: float, loose: float, ball: Vector3, delta: float) -> void:
	_throw_placed()
	_drag_chain(grip, lies, way, ball, delta)
	var out := smoothstep(loose, 1.0, t)
	var rolled := RING_ROLLS * t
	var upright := Basis(way.cross(Vector3.UP), way.cross(Vector3.UP).cross(way), way).orthonormalized()
	# On its rim it rolls the way he flies. Then it falls over.
	var wheel := Basis(way.cross(Vector3.UP), -rolled) * Basis(-way, Vector3.UP, way.cross(Vector3.UP))
	var over := Basis(way, PI * 0.5 * smoothstep(0.55, 1.0, out)) * wheel
	eye.global_basis = Basis(upright.get_rotation_quaternion().slerp(over.get_rotation_quaternion(), smoothstep(0.0, 0.25, t)))
	var rim := RING_M * lerpf(1.0, 0.05, smoothstep(0.55, 1.0, out))
	var beside := lies + way * 5.0
	beside.y = lies.y + rim
	eye.global_position = grip.lerp(beside, out)
	eye.global_position.y = maxf(eye.global_position.y, lies.y + rim)


func _drag_chain(grip: Vector3, lies: Vector3, way: Vector3, ball: Vector3, delta: float) -> void:
	var floor_y := lies.y
	var off := (lies - _thrown_from).slide(Vector3.UP).slide(way)
	var side := off.normalized() if off.length() > 1.0 else Vector3.ZERO
	for i in _tail.size():
		var at := _tail[i].position
		var drag := CHAIN_DRAG.y if at.y < floor_y + 0.8 else CHAIN_DRAG.x
		_tail[i].position = at + (at - _tail_was[i]) * exp(-drag * delta) + Vector3.DOWN * CHAIN_FALLS * delta * delta
		_tail_was[i] = at
		var aside := (at - _thrown_from).dot(side)
		if aside < CHAIN_CLEAR_M and at.y < floor_y + CHAIN_LOW_M:
			_tail[i].position += side * minf(CHAIN_CLEAR_M - aside, CHAIN_CLEARS_MPS * delta)
	for k in 4:
		var anchor := grip
		for link in _tail:
			link.position = anchor + (link.position - anchor).limit_length(LINK_M)
			link.position.y = maxf(link.position.y, floor_y + 0.5)
			# The ball knocks it out of its way.
			var from_ball := link.position - ball
			if from_ball.length() < CHAIN_OFF_BALL_M:
				link.position = ball + (from_ball + side * 0.5 + Vector3.UP * 0.5).normalized() * CHAIN_OFF_BALL_M
			anchor = link.position
	var before := grip
	for i in _tail.size():
		var axis := (before - _tail[i].position).normalized()
		before = _tail[i].position
		if axis.length_squared() < 0.5:
			continue
		var flat := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
		var normal := flat.rotated(axis, PI * 0.5 * (i % 2))
		_tail[i].basis = Basis(axis * 1.55, normal, axis.cross(normal))


# What lies about when he has fallen: it stays when he goes.
func leave_remains(park: Node) -> Node3D:
	_remains.reparent(park)
	eye.reparent(_remains)
	return _remains


# He strikes the ground for the `which`th time, or lies down for good (-1).
func dust_up(which: int, at: Vector3) -> void:
	var dust := _fall_dust[which]
	dust.global_position = at + Vector3.UP
	dust.reset_physics_interpolation()
	_placed[dust] = 2


# As wide as he is, low, and it drifts for a while.
static func _thrown_dust() -> CPUParticles3D:
	var dust := _puffs({"puffs": 26, "piece": Vector3.ONE, "patch": Vector3(6, 0.5, 6), "skin": "", "mps": Vector2(5, 14)})
	dust.name = "FallDust"
	dust.direction = Vector3.UP
	dust.spread = 84.0
	dust.lifetime = 0.9
	dust.scale_amount_min = 3.0
	dust.scale_amount_max = 7.0
	return dust


func throw_lash(foot: Vector3, along: Vector3, terrain, warn: float) -> void:
	var free := _lashes[0] if _lashes[0].age() >= _lashes[1].age() else _lashes[1]
	free.throw(foot, along, terrain, warn)


func drop_ballast(spot: Vector3, way: Vector3, warn: float) -> void:
	_ballast.fall(spot, way, warn)


func call_back() -> void:
	for lash in _lashes:
		lash.call_back()
	_ballast.call_back()
	_empty.call_back()


# The hook his stones hung on comes down with nothing on it (island_empty_hook.gd).
func empty_hook() -> EmptyHook:
	return _empty


# Splinters or chips and low dust, thrown up where a blow met the ground: to both sides and on ahead of the ball, so
# that none of it flies between the ball and the lens behind it.
func burst(kind: String, at: Vector3, along: Vector3, way: Vector3, terrain) -> void:
	if kind == "ballast":
		_ballast.shatter(terrain)
	var level := along.slide(Vector3.UP).normalized()
	var turned := Basis.looking_at(level)
	var patch: Vector3 = DEBRIS[kind].patch
	var from := at + way * 5.0 + level * patch.z * level.dot(way) + Vector3.UP * 0.3
	for part: CPUParticles3D in _debris[kind]:
		part.global_transform = Transform3D(turned, from)
		part.direction = turned.inverse() * (Vector3.UP * 0.4 + way)
		part.reset_physics_interpolation()
		_placed[part] = 2


# Particles start where their node was a tick ago. So they are placed first and thrown in the next tick.
func _throw_placed() -> void:
	for part: CPUParticles3D in _placed.keys():
		_placed[part] -= 1
		if _placed[part] == 0:
			_placed.erase(part)
			part.restart()
			part.emitting = true


static func _bits(row: Dictionary) -> CPUParticles3D:
	var piece := PrismMesh.new()
	piece.size = row.piece
	piece.material = Ballast.scanned(row.skin, 0.0) if row.skin != "" else Ballast.granite()
	var bits := _thrown(row, piece, "Bits")
	bits.amount = row.bits
	bits.lifetime = 1.1
	bits.spread = 32.0
	bits.initial_velocity_min = BITS_MPS.x
	bits.initial_velocity_max = BITS_MPS.y
	bits.gravity = Vector3.DOWN * 24.0
	bits.angle_max = 360.0
	bits.scale_amount_min = BITS_SCALE.x
	bits.scale_amount_max = BITS_SCALE.y
	bits.particle_flag_rotate_y = true
	return bits


static func _puffs(row: Dictionary) -> CPUParticles3D:
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var look := StandardMaterial3D.new()
	look.albedo_texture = soft
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 1.5
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = CLEAR_M.x
	look.distance_fade_max_distance = CLEAR_M.y
	var card := QuadMesh.new()
	card.material = look
	var puffs := _thrown(row, card, "Puffs")
	puffs.amount = row.puffs
	puffs.lifetime = 0.9
	puffs.spread = 34.0
	puffs.gravity = Vector3.ZERO
	var mps: Vector2 = row.get("mps", PUFFS_MPS)
	puffs.initial_velocity_min = mps.x
	puffs.initial_velocity_max = mps.y
	puffs.damping_min = 8.0
	puffs.damping_max = 14.0
	puffs.scale_amount_min = 1.8
	puffs.scale_amount_max = 4.0
	puffs.color = Palette.SAND
	puffs.color_ramp = Gradient.new()
	puffs.color_ramp.offsets = PackedFloat32Array([0.0, 0.1, 1.0])
	puffs.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return puffs


# Not thrown once but shed for as long as it is let, from a ring round the rope, whose way is the node's own y.
static func _all_round(part: CPUParticles3D) -> CPUParticles3D:
	part.name = "Shed" + part.name
	part.one_shot = false
	part.explosiveness = 0.0
	part.spread = 180.0
	part.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	part.emission_ring_axis = Vector3.UP
	part.emission_ring_radius = SHED_R
	part.emission_ring_inner_radius = SHED_R * 0.9
	part.emission_ring_height = 6.0
	part.initial_velocity_min = 3.0
	part.initial_velocity_max = 9.0
	part.scale_amount_min *= 1.6
	part.scale_amount_max *= 2.4
	return part


static func _thrown(row: Dictionary, piece: Mesh, label: String) -> CPUParticles3D:
	var part := CPUParticles3D.new()
	part.name = label
	part.mesh = piece
	part.one_shot = true
	part.emitting = false
	part.explosiveness = 1.0
	part.local_coords = false
	part.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	part.emission_box_extents = row.patch
	return part


static func _span(part: MeshInstance3D, a: Vector3, b: Vector3, length: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	part.transform = Transform3D(Basis(x, (b - a) / length, x.cross(y)), a.lerp(b, 0.5))


static func _ring(parent: Node, outer: float, inner: float, mat: Material, label: String) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.outer_radius = outer
	ring.inner_radius = inner
	ring.rings = 32
	ring.ring_segments = 8
	return _mesh(parent, ring, mat, label)


static func _mesh(parent: Node, shape: Mesh, mat: Material, label: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	if shape is CylinderMesh:
		shape.top_radius = 1.0
		shape.bottom_radius = 1.0
		shape.radial_segments = 8
	piece.mesh = shape
	piece.material_override = mat
	parent.add_child(piece, true)
	return piece
