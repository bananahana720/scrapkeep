extends Node3D

# How a cache for a boost shows what it holds and what opens it. Its part hangs in a barred cage from an arm on the
# side wall, higher than the walls, so it is seen on the way in and still there when a plain roll has gone through.
# A plate bolted to each doorpost carries the boost's own picture in cream, two chevrons that point up the lane, into
# the cache. They stand higher than the ball and clear of the doorway. While a boost would open the cache the plates glow
# and the cage's latch stands up; a ball that comes without one makes the shut latch rattle and the cage swing.
# Nothing here is solid: the ball passes under the cage, and one that flies through it sets it swinging.

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const Lean := preload("res://src/core/lean.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const GROUP := "boost_locks"
const CAGE := "res://assets/models/world_one/rescue_cage.glb"
const CAGE_PARTS := ["CageFrame", "CageGate", "CageLatch"]
const CAGE_SCALE := 0.9
const CAGE_HIGH := 3.32 * CAGE_SCALE
# From the top of the walls to the cage's floor.
const CLEAR_M := 0.7
const CHAIN_M := 0.5
const PRIZE_SCALE := 1.35
const ARM_M := 2.6
const PLATE := Vector3(2.8, 3.2, 0.14)
# From the top of the walls up to the middle of a plate.
const PLATE_UP_M := 0.2
const PICTURE_M := 2.3
const PICTURE := "double_chevron"
# The chevrons keep a little light of their own, so they read as cream in the shade of the walls too.
const REST_LIT := 0.45
const LIT := 1.3
const LIT_S := 0.12
const LATCH_UP := PI * 0.5
const SWING_RAD := 0.5
const SWING_REACH := 2.0
const REST_S := 0.8
const RATTLE_RAD := 0.5
const RATTLE_HZ := 9.0
# The key stands at the plate only where a press still counts at the wall: this many seconds of rolling, and for a slow
# ball the stretch a boost from standing covers.
const ASK_S := 1.2
const ASK_NEAR_M := 16.0
const ASK_FAR_M := 50.0
const ASK_CONE := 0.7
# A boost counts for this long: enough from the far end of that stretch. The arrows can be read before the plates ask, so
# one made a little early counts from the moment they do, for what is left of it. One from farther off has run out by then.
# A sprint counts on for as long as it is held. The last share keeps it for a ball that is at the wall already.
const COUNTS_S := 1.6
const GRACE_S := 0.2
const ASKED_S := 0.1

var open := false

var _left := -GRACE_S
var _boosted_ago := INF
var _asked := 0.0
var _lit := 0.0
var _glow := -1.0
var _latch_up := INF
# From farther than this no ball is asked and none touches the cage.
var _sees_m := 0.0
var _rest := 0.0
var _hung: Node3D
var _gate: Node3D
var _latch: Node3D
var _prize: Node3D
var _key := Vector3.ZERO
var _half := 0.0
var _picture: StandardMaterial3D
var _swing: Lean


# On the cache `site`, whose front face stands at `face_z`, and whose side walls stand at `side_x` and end at `top`.
# The cage hangs `deep` behind the front with `prize` in it.
func setup(site: Node3D, prize: Node3D, side_x: float, top: float, deep: float, face_z: float) -> void:
	name = "BoostLock"
	site.add_child(self)
	add_to_group(GROUP)
	var iron := PropMeshes.weathered_material(Palette.CHARCOAL, 0.55, 0.55)
	var hang := Vector3(side_x - ARM_M, top + CLEAR_M + CAGE_HIGH + CHAIN_M, -deep)
	var post := hang.y - top + 0.8
	_pipe(self, iron, Vector3(side_x, top - 0.4 + post * 0.5, -deep), post, Vector3.ZERO)
	_pipe(self, iron, Vector3(side_x - ARM_M * 0.5, hang.y, -deep), ARM_M + 0.8, Vector3(0.0, 0.0, PI * 0.5))
	_pipe(self, iron, Vector3(side_x - ARM_M * 0.24, hang.y - ARM_M * 0.24, -deep), ARM_M * 0.68, Vector3(0.0, 0.0, -PI * 0.25))
	_hung = Node3D.new()
	_hung.name = "Hung"
	_hung.position = hang
	add_child(_hung)
	_pipe(_hung, iron, Vector3.DOWN * CHAIN_M * 0.5, CHAIN_M, Vector3.ZERO, 0.45)
	var cage := Node3D.new()
	cage.name = "Cage"
	cage.position = Vector3.DOWN * (CHAIN_M + CAGE_HIGH)
	cage.scale = Vector3.ONE * CAGE_SCALE
	_hung.add_child(cage)
	for part: String in CAGE_PARTS:
		var view := ModelKit.part(CAGE, CAGE_PARTS, part, cage)
		if not is_instance_valid(view):
			continue
		view.material_override = iron
		if part == "CageGate":
			_gate = view
		elif part == "CageLatch":
			_latch = view
			view.position = Vector3(0.0, 1.45, 1.6)
			view.material_override = Palette.solid(Palette.LEDGER_CREAM)
	_prize = prize
	prize.position = Vector3.DOWN * (CHAIN_M + CAGE_HIGH)
	prize.scale = Vector3.ONE * PRIZE_SCALE
	_hung.add_child(prize)
	_swing = Lean.new(_hung, SWING_RAD, hang)
	_picture = Palette.solid(Palette.LEDGER_CREAM).duplicate()
	_picture.emission_enabled = true
	_picture.emission = Palette.LEDGER_CREAM
	_picture.emission_energy_multiplier = FlashGuard.emit(REST_LIT)
	for side: float in [-1.0, 1.0]:
		var plate := _bolted_plate(iron)
		plate.position = Vector3(side * side_x, top + PLATE_UP_M, face_z + PLATE.z * 0.5)
		add_child(plate, true)
	_half = side_x
	_key = Vector3(0.0, top + PLATE_UP_M, face_z)
	_sees_m = ASK_FAR_M + _half + _key.length() + _hung.position.length() + SWING_REACH + Lean.LEAVE_M


# The player has just boosted.
func boost() -> void:
	_boosted_ago = 0.0
	_count_boost()


func _count_boost() -> void:
	if _asked > 0.0 and _boosted_ago < COUNTS_S and not open:
		_left = maxf(_left, COUNTS_S - _boosted_ago)


# Whether the ball would open the cache now: the plates glow.
func armed() -> bool:
	return _left > 0.0


func counts() -> bool:
	return _left > -GRACE_S


func swinging() -> bool:
	return not _swing.still()


# A ball came without a boost: the cage swings the way the ball rolls. False while it still rests from the last time.
func refuse(push: Vector3) -> bool:
	if open or _rest > 0.0:
		return false
	_rest = REST_S
	_swing.knock(push, 1.0)
	return true


# The part is on the pedestal now, or was taken long ago: the cage stands open and empty.
func give() -> void:
	open = true
	_left = -GRACE_S
	_picture.albedo_color = Palette.CHARCOAL
	_picture.emission_enabled = false
	_prize.visible = false
	remove_from_group(GROUP)
	if _gate != null:
		_gate.visible = false
	if _latch != null:
		_latch.visible = false


func step(delta: float, ball: Vector3, velocity: Vector3, sprints := false) -> void:
	_left = COUNTS_S if sprints and armed() else maxf(-GRACE_S, _left - delta)
	_boosted_ago += delta
	var far := ball.distance_squared_to(global_position) > _sees_m * _sees_m
	_asked = ASKED_S if not far and asks(ball, velocity) else _asked - delta
	_count_boost()
	_rest = maxf(0.0, _rest - delta)
	var touch := 0.0 if far else _swing.touched(ball - cage_place(), velocity, SWING_REACH, SWING_REACH)
	if touch > 0.0:
		_swing.knock(global_basis.inverse() * velocity, touch)
	_swing.step(delta)
	_lit = move_toward(_lit, 1.0 if armed() else 0.0, delta / LIT_S)
	# A material is told only what has changed: each word to it goes to the renderer.
	var glow := FlashGuard.emit(lerpf(REST_LIT, LIT, _lit))
	if glow != _glow:
		_glow = glow
		_picture.emission_energy_multiplier = glow
	if not open and _latch != null:
		var shakes := 0.0 if MotionPrefs.reduced_motion else RATTLE_RAD * _rest / REST_S * sin(_rest * RATTLE_HZ * TAU)
		var up := LATCH_UP * _lit + shakes * (1.0 - _lit)
		if up != _latch_up:
			_latch_up = up
			_latch.rotation.z = up


# Where the boost's key stands on the screen.
func sign_place() -> Vector3:
	return to_global(_key)


# The middle of the cage.
func cage_place() -> Vector3:
	return global_transform * (_hung.position + Vector3.DOWN * (CHAIN_M + CAGE_HIGH * 0.5))


# Whether a ball at `ball` that goes `way` comes up to the plates, near enough that a boost pressed now still counts.
func asks(ball: Vector3, way: Vector3) -> bool:
	var seen := to_local(ball)
	# Whoever comes up beside the middle of the doorway is asked too.
	var to := to_global(Vector3(clampf(seen.x, -_half, _half), _key.y, _key.z)) - ball
	if open or seen.z < 0.0 or to.length() > clampf(way.length() * ASK_S, ASK_NEAR_M, ASK_FAR_M):
		return false
	to.y = 0.0
	return way.length() < 1.0 or way.normalized().dot(to.normalized()) > ASK_CONE


func _bolted_plate(iron: Material) -> Node3D:
	var made := Node3D.new()
	made.name = "BoostPlate"
	_view(made, PropMeshes.cached_mesh("boost_lock_plate", _cut_plate), iron)
	var picture := _view(made, SignMeshes.plate(PICTURE, PICTURE_M), _picture)
	picture.name = "Picture"
	picture.position.z = PLATE.z * 0.5 + SignMeshes.SHEET_M * 0.5
	picture.rotation.z = PI * 0.5
	return made


static func _cut_plate() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, PLATE, 0.04)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			PropMeshes.bevel_box(st, Vector3(x * (PLATE.x * 0.5 - 0.28), y * (PLATE.y * 0.5 - 0.28), PLATE.z * 0.5), Vector3(0.26, 0.26, 0.16), 0.06)
	return st.commit()


static func _pipe(parent: Node3D, iron: Material, at: Vector3, length: float, turn: Vector3, thick := 1.3) -> void:
	var view := _view(parent, SignMeshes.pipe(), iron)
	view.position = at
	view.rotation = turn
	view.scale = Vector3(thick, length, thick)


static func _view(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	parent.add_child(view)
	return view
