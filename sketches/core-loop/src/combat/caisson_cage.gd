extends Node3D

# The iron cage round the Lamp Warden, as round a miner's lamp. While it stands shut a blow on him does not count: the
# cage rings white and shakes. When he can be struck its six sides fall open like petals, below his crown.

const Paint := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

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


func build(warden: Node3D) -> void:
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


# A fight begun anew has it round him again.
func stand() -> void:
	_gone = -1.0
	scale = Vector3.ONE
	visible = true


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
