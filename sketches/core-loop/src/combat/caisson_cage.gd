extends Node3D

# The iron cage round the Lamp Warden, as round a miner's lamp. While it stands shut a blow on him does not count: the
# cage rings white and shakes. When he can be struck its six sides fall open like petals, below his crown.
# A blow that counts tears off the side the ball leaves by, for good: the next time he shuts himself in, a gap stays.

const Paint := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const TornSide := preload("res://src/combat/caisson_torn_side.gd")

const SIDES := 6
# From his middle: how far out the sides stand, where they are hinged and how high they reach.
const OUT := 4.5
const FOOT := -1.3
const TALL := 8.6
const HOOPS := [0.0, 0.34, 0.68, 1.0]
const BAR := 0.15
# Fallen open they hang a little under level.
const OPEN_DEG := 98.0
# Seconds it takes to fall open, and to close.
const OPENS_S := 0.22
const SHUTS_S := 0.5
const RINGS_S := 0.28
const RINGS := 2.0
const SHAKE_DEG := 4.0
# Automatic weapons do not make it flicker.
const RINGS_AGAIN_S := 0.6
const GONE_S := 0.4
# The blows he outlives.
const TEARS := 3
# The torn side flies on ahead of the ball and off its way: turned by the first of these that brings it down so far beside
# that way, so that the lens behind the ball passes clear of it.
const TURNS_DEG: Array[float] = [27.0, 40.0, 55.0, 70.0, 90.0, 110.0]
const BESIDE_M := 14.0
# So many seconds of the ball's own way, and at least so many metres. It is a little faster than the ball.
const LANDS_S := 0.8
const LANDS_M := 20.0
const FASTER := 1.15
const FLIES_S := Vector2(0.45, 0.9)
# The sides beside a gap hang crooked.
const CROOKED_DEG := 18.0
# The colour of iron just torn.
const HOT := Color("c8743c")
# How far its bars are bowed.
const BOW_M := 1.1
# Warm and darker than his zinc in any light, so that the bars stand before him and are no part of him.
const IRON := Color(0.13, 0.085, 0.06)
const WHITE := Color("eef4f8")

var _warden: Node3D
var _petals: Array[Node3D] = []
var _iron: StandardMaterial3D
var _open := 0.0
# Seconds since it last rang. It stays a number: the shake is worked out from it.
var _rung := RINGS_AGAIN_S
var _gone := -1.0
var _torn: Array[TornSide] = []
var _lost := 0


# `keeps`, the machine of the bowl, outlives him and holds what was torn off.
func build(warden: Node3D, keeps: Node3D) -> void:
	name = "LampCage"
	_warden = warden
	warden.add_child(self)
	_iron = Paint.weathered_material(IRON, 0.6, 0.5).duplicate()
	_iron.emission_enabled = true
	_iron.emission = WHITE
	Palette.fade_scenery(_iron)
	var side := _side()
	for k in SIDES:
		var turn := Node3D.new()
		turn.rotation.y = TAU * k / SIDES
		add_child(turn)
		var petal := MeshInstance3D.new()
		petal.name = "CageSide%d" % (k + 1)
		petal.mesh = side
		petal.material_override = _iron
		petal.position = Vector3(0.0, FOOT, OUT)
		turn.add_child(petal)
		_petals.append(petal)
	var bent := _side(BOW_M)
	for k in TEARS:
		var torn := TornSide.new()
		torn.name = "TornSide%d" % (k + 1)
		var iron: StandardMaterial3D = _iron.duplicate()
		iron.emission = HOT
		torn.build(bent, TALL, iron, HOT, _tell)
		torn.visible = false
		torn.set_physics_process(false)
		torn.top_level = true
		keeps.add_child(torn)
		_torn.append(torn)
	if warden.fleet != null:
		warden.fleet.events().strike_deflected.connect(_on_deflected)
	_pose()


# 0 shut, 1 with its sides down.
func open_share() -> float:
	return _open


func ringing() -> bool:
	return _rung < RINGS_S


func pose(delta: float, open: bool) -> void:
	_rung += delta
	_open = move_toward(_open, 1.0 if open else 0.0, delta / (OPENS_S if open else SHUTS_S))
	_pose()


# With the last blow it folds away, so that what is left of him lies free.
func fall_away() -> void:
	_gone = 0.0


# A fight begun anew has it round him again, whole.
func stand() -> void:
	_whole()
	_lost = 0
	for petal in _petals:
		petal.visible = true
		petal.rotation.z = 0.0
	for torn in _torn:
		torn.visible = false
		torn.set_physics_process(false)


# He has lost `lost` pieces and lives. The ball goes `velocity` and passes on his side `beside`. `lies` gives the place on
# the floor of the bowl nearest to a point.
func tear(lost: int, velocity: Vector3, beside: Vector3, lies: Callable) -> void:
	_whole()
	if _petals.is_empty():
		return
	var onward := velocity.slide(Vector3.UP).normalized() if velocity.slide(Vector3.UP).length() > 1.0 else -global_basis.z.slide(Vector3.UP).normalized()
	while _lost < mini(lost, TEARS):
		var k := _leaves_by(onward)
		var petal := _petals[k]
		var torn := _torn[_lost]
		_lost += 1
		petal.visible = false
		for next: int in [1, SIDES - 1]:
			_petals[(k + next) % SIDES].rotation.z = deg_to_rad(CROOKED_DEG) * (1.0 if next == 1 else -1.0)
		var from := petal.global_transform.translated_local(Vector3.UP * TALL * 0.5)
		# The ring he loses flies on his side of the ball, so the bars take the other.
		var off := -signf(onward.cross(beside).y)
		var lands := Vector3.ZERO
		for turn in TURNS_DEG:
			var way := onward.rotated(Vector3.UP, deg_to_rad(turn) * (off if off != 0.0 else 1.0))
			lands = lies.call(from.origin + way * maxf(LANDS_M, velocity.length() * LANDS_S))
			if absf((lands - global_position).dot(onward.cross(Vector3.UP))) >= BESIDE_M:
				break
		torn.visible = true
		torn.fly(from, lands, TALL, clampf(from.origin.distance_to(lands) / maxf(1.0, velocity.length() * FASTER), FLIES_S.x, FLIES_S.y))


# How many sides still stand round him.
func sides() -> int:
	return SIDES - _lost


func _whole() -> void:
	_gone = -1.0
	scale = Vector3.ONE
	visible = true


func _tell(sticks: bool, at: Vector3) -> void:
	var crew: Object = _warden.get("fleet")
	if crew == null:
		return
	var heard: GameEvents = crew.call("events")
	if sticks:
		heard.world_fact.emit("cage_side_sticks", at)
	else:
		heard.world_fact.emit("cage_side_torn", at)


# Of the sides that still hang, the one that looks most the way the ball goes.
func _leaves_by(onward: Vector3) -> int:
	var best := 0
	var most := -INF
	for k in SIDES:
		var looks := (_petals[k].get_parent_node_3d().global_basis.z).dot(onward)
		if _petals[k].visible and looks > most:
			most = looks
			best = k
	return best



func _process(delta: float) -> void:
	if _gone < 0.0:
		return
	_gone += delta
	scale = Vector3.ONE * maxf(0.01, 1.0 - _gone / GONE_S)
	visible = _gone < GONE_S


func _on_deflected(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
	if enemy == _warden and _rung >= RINGS_AGAIN_S and enemy.hit_is_futile(_warden.fleet.combat.pending_strike_result(enemy)):
		_rung = 0.0
		_pose()


func _pose() -> void:
	var ring := clampf(1.0 - _rung / RINGS_S, 0.0, 1.0)
	var shake := 0.0 if MotionPrefs.reduced_motion else SHAKE_DEG * ring * sin(_rung * 70.0)
	for petal in _petals:
		petal.rotation.x = deg_to_rad(OPEN_DEG * _open + shake)
	_iron.albedo_color = IRON.lerp(WHITE, ring)
	_iron.emission_energy_multiplier = FlashGuard.emit(RINGS * ring, 0.0)


# One side: a post in the middle and one on its edge, held by the hoops. The next side brings the other edge. Torn off,
# its bars are bowed by `bow` metres.
static func _side(bow := 0.0) -> Mesh:
	var wide := 2.0 * OUT * tan(PI / SIDES)
	var box := BoxMesh.new()
	if bow > 0.0:
		box.subdivide_height = 6
	var st := SurfaceTool.new()
	for x: float in [0.0, wide * 0.5]:
		st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(BAR, TALL, BAR)), Vector3(x, TALL * 0.5, 0.0)))
	for share: float in HOOPS:
		st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(wide, BAR * 1.4, BAR * 1.4)), Vector3(0.0, TALL * share, 0.0)))
	if bow == 0.0:
		return st.commit()
	var arrays := st.commit_to_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var up := points[i].y / TALL
		var along := points[i].x / wide
		points[i] += Vector3(0.35 * bow * sin(up * PI * 1.5), 0.0, bow * (4.0 * up * (1.0 - up) + 2.0 * along * along))
	arrays[Mesh.ARRAY_VERTEX] = points
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
