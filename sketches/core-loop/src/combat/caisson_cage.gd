extends Node3D

# The iron cage round the Lamp Warden, as round a miner's lamp. While it stands shut a blow on him does not count: the
# bars the ball met flash pale and shudder, and sparks fly back off them to the ball, also when from close by the cage
# itself is out of the picture. When he can be struck its six sides fall open like petals, below his crown.

signal refused

const Paint := preload("res://src/core/craft_prop_meshes.gd")
const PitLook := preload("res://src/combat/pit_hoist_look.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")

const SIDES := 6
# From his middle: how far out the sides stand, where they are hinged and how high they reach.
const OUT := 4.5
const FOOT := -1.3
const TALL := 8.6
const HOOPS := [0.0, 0.34, 0.68, 1.0]
const BAR := 0.24
# Fallen open they hang a little under level.
const OPEN_DEG := 98.0
# Seconds it takes to fall open, and to close.
const OPENS_S := 0.22
const SHUTS_S := 0.5
const RINGS_S := 0.36
const RINGS := 2.0
const SHAKE_DEG := 4.0
const STRUCK_DEG := Vector2(30.0, 150.0)
# Automatic weapons do not make it flicker.
const RINGS_AGAIN_S := 0.6
const GONE_S := 0.4
# The sparks: how many, for how long, how fast they leave, how far to the sides they spread, how long and thick each is,
# and how much brighter than white, so that they glow.
const SPARKS := 40
const SPARK_S := 0.38
const SPARK_MPS := Vector2(6.0, 26.0)
const SPARK_WIDE := 0.75
const SPARK_SIZE := Vector2(0.6, 0.045)
const SPARK_GLOW := 1.8
const SPARK_FALL := 22.0
# They keep up with a ball that is thrown off or rolls on by this share of its speed.
const SPARK_ALONG := 0.6
# What a blow on the shut cage sounds like, for whoever plays the answer.
const NO_SOUND := "cage_shut"
const IRON := Color(0.24, 0.23, 0.23)
# The player's own pennant on each side: width and length, and how far over the hinge it hangs.
const PENNANT := Vector2(2.6, 4.2)
const PENNANT_AT := 7.6
const WHITE := Color("eef4f8")

var _warden: Node3D
var _petals: Array[Node3D] = []
# Each side has its own paint: only what was struck lights up.
var _irons: Array[StandardMaterial3D] = []
var _struck: Array[float] = []
var _open := 0.0
# Seconds since it last rang. It stays a number: the shake is worked out from it.
var _rung := RINGS_AGAIN_S
var _gone := -1.0
# False leaves the bars dark and throws no sparks, for the proof.
var answers := true
var _sparks: MultiMeshInstance3D
var _flights: Array[Vector3] = []
var _sparks_from := Vector3.ZERO
var _sparks_age := SPARK_S


func build(warden: Node3D) -> void:
	name = "LampCage"
	_warden = warden
	warden.add_child(self)
	var side := _side()
	for k in SIDES:
		var turn := Node3D.new()
		turn.rotation.y = TAU * k / SIDES
		add_child(turn)
		var petal := MeshInstance3D.new()
		petal.name = "CageSide%d" % (k + 1)
		petal.mesh = side
		var iron: StandardMaterial3D = Paint.weathered_material(IRON, 0.6, 0.5).duplicate()
		iron.emission_enabled = true
		iron.emission = WHITE
		Palette.fade_scenery(iron)
		petal.material_override = iron
		_irons.append(iron)
		_struck.append(0.0)
		petal.position = Vector3(0.0, FOOT, OUT)
		turn.add_child(petal)
		_petals.append(petal)
	if warden.fleet != null:
		warden.fleet.events().strike_deflected.connect(_on_deflected)
	warden.set_meta("shut_sound", NO_SOUND)
	_sparks = _spark_row()
	# Beside him and not on him: what is part of him is taken out of the picture near the lens.
	warden.get_parent().add_child(_sparks)
	_pose()


# The player's own cloth on every other side of the cage: their job has loosened its chain. It falls open with them.
func fly_pennants() -> void:
	var cloth: StandardMaterial3D = Paint.weathered_material(Palette.ARC, 0.9, 0.0, 0.35).duplicate()
	Palette.fade_scenery(cloth)
	for k in range(0, SIDES, 2):
		var node := MeshInstance3D.new()
		node.name = "Pennant%d" % (k / 2 + 1)
		node.mesh = PitLook.pennant(Vector3.RIGHT, PENNANT.x, PENNANT.y)
		node.material_override = cloth
		node.position = Vector3(0.0, PENNANT_AT, BAR)
		_petals[k].add_child(node)


# 0 shut, 1 with its sides down.
func open_share() -> float:
	return _open


func ringing() -> bool:
	return _rung < RINGS_S


# How brightly each side answers now, 0 to 1.
func flashes() -> Array:
	return _struck.map(func(share: float) -> float: return share * _ring())


# Where the sparks are now; none while there are none.
func sparks() -> Array:
	return range(SPARKS if _sparks_age < SPARK_S else 0).map(_spark_at)


func pose(delta: float, open: bool) -> void:
	_rung += delta
	_open = move_toward(_open, 1.0 if open else 0.0, delta / (OPENS_S if open else SHUTS_S))
	_pose()


# With the last blow it folds away, so that what is left of him lies free.
func fall_away() -> void:
	_gone = 0.0


# A fight begun anew has it round him again.
func stand() -> void:
	_gone = -1.0
	scale = Vector3.ONE
	visible = true


func _exit_tree() -> void:
	if is_instance_valid(_sparks):
		_sparks.queue_free()


func _process(delta: float) -> void:
	_fly(delta)
	if _gone < 0.0:
		return
	_gone += delta
	scale = Vector3.ONE * maxf(0.01, 1.0 - _gone / GONE_S)
	visible = _gone < GONE_S


func _on_deflected(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
	if enemy != _warden or _rung < RINGS_AGAIN_S or not enemy.hit_is_futile(_warden.fleet.combat.pending_strike_result(enemy)):
		return
	_rung = 0.0
	var ball: Vector3 = _warden.target.shown_position()
	var at: Vector3 = ImpactLook.current(enemy).get("at", ImpactLook.contact_point(enemy, ball))
	if answers:
		_strike(at)
		_throw(at, ball, _warden.target.planar_velocity())
	_pose()
	refused.emit()


# The side that faces the contact answers in full, the others the less the further round they are: from close by the first
# is out of the picture, and the bars beside it have to tell it.
func _strike(at: Vector3) -> void:
	for k in SIDES:
		var side: Vector3 = (_petals[k].get_parent().global_basis.z * Vector3(1, 0, 1)).normalized()
		_struck[k] = smoothstep(STRUCK_DEG.y, STRUCK_DEG.x, rad_to_deg(side.angle_to((at - global_position) * Vector3(1, 0, 1))))


func _ring() -> float:
	return clampf(1.0 - _rung / RINGS_S, 0.0, 1.0)


func _pose() -> void:
	for k in _petals.size():
		var ring := _struck[k] * _ring()
		var shake := 0.0 if MotionPrefs.reduced_motion else SHAKE_DEG * ring * sin(_rung * 70.0)
		_petals[k].rotation.x = deg_to_rad(OPEN_DEG * _open + shake)
		_irons[k].albedo_color = IRON.lerp(WHITE, ring)
		_irons[k].emission_energy_multiplier = FlashGuard.emit(RINGS * ring, 0.0)


# A fan from the bars back to the ball.
func _throw(at: Vector3, ball: Vector3, along: Vector3) -> void:
	_sparks_from = at
	_sparks_age = 0.0
	_flights.clear()
	var back := at.direction_to(ball) if at.distance_to(ball) > 0.1 else Vector3.UP
	var aside := back.cross(Vector3.UP).normalized() if absf(back.y) < 0.95 else Vector3.RIGHT
	var up := aside.cross(back)
	for i in SPARKS:
		# Each a golden turn on from the last, so they fill the fan evenly.
		var turn := i * 2.4
		var wide := SPARK_WIDE * sqrt((i + 0.5) / SPARKS)
		var way := (back + (aside * cos(turn) + up * sin(turn)) * wide + Vector3.UP * 0.25).normalized()
		_flights.append(way * lerpf(SPARK_MPS.x, SPARK_MPS.y, fposmod(i * i * 0.137, 1.0)) + along * SPARK_ALONG)
	_fly(0.0)


func _spark_at(i: int) -> Vector3:
	return _sparks_from + _flights[i] * _sparks_age + Vector3.DOWN * SPARK_FALL * 0.5 * _sparks_age * _sparks_age


func _fly(delta: float) -> void:
	_sparks_age += delta
	if not is_instance_valid(_sparks):
		return
	_sparks.visible = _sparks_age < SPARK_S
	if not _sparks.visible:
		return
	var left := 1.0 - _sparks_age / SPARK_S
	for i in SPARKS:
		var way := _flights[i] + Vector3.DOWN * SPARK_FALL * _sparks_age
		var side := way.cross(Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
		var thick := SPARK_SIZE.y * sqrt(left)
		_sparks.multimesh.set_instance_transform(i, Transform3D(Basis(side * thick, side.cross(way).normalized() * thick, way.normalized() * SPARK_SIZE.x * (0.35 + 0.65 * left)), _spark_at(i)))


static func _spark_row() -> MultiMeshInstance3D:
	var row := MultiMesh.new()
	row.transform_format = MultiMesh.TRANSFORM_3D
	row.mesh = BoxMesh.new()
	row.instance_count = SPARKS
	var view := MultiMeshInstance3D.new()
	view.name = "CageSparks"
	view.top_level = true
	view.multimesh = row
	view.material_override = Palette.unshaded(Color(WHITE.r * SPARK_GLOW, WHITE.g * SPARK_GLOW, WHITE.b * SPARK_GLOW))
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	view.set_meta("no_shadow", true)
	view.set_meta("no_ink", true)
	view.visible = false
	return view


# One side: a post in the middle and one on its edge, held by the hoops. The next side brings the other edge.
static func _side() -> Mesh:
	var wide := 2.0 * OUT * tan(PI / SIDES)
	var box := BoxMesh.new()
	var st := SurfaceTool.new()
	for x: float in [0.0, wide * 0.5]:
		st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(BAR, TALL, BAR)), Vector3(x, TALL * 0.5, 0.0)))
	for share: float in HOOPS:
		st.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(wide, BAR * 1.4, BAR * 1.4)), Vector3(0.0, TALL * share, 0.0)))
	return st.commit()
