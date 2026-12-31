extends Node3D

# One of the Warden's own barrels waits beside the run. When the gate opens before the player's eyes, the
# water takes it up the curve a ball would ride and it smashes against the drum: that is how to hit it.
# A picture only. It has no body, holds no gate and costs the Warden nothing.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Barrel := preload("res://assets/models/world_one/yard_drum.glb")
const Broken := preload("res://assets/models/world_one/yard_drum_broken.glb")
const BossModel := preload("res://src/boss/boss_model.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

# After this long without a dent it is shown once more, until two pieces are broken.
const AGAIN := 40.0
# Twice the size of a yard barrel and in the drum's own yellow, so it reads from the far end of the yard.
const SCALE := 2.1
const HALF := 1.16 * SCALE
const RADIUS := 0.85 * SCALE
# It waits beside the lane's middle, where no ball that heads for the water has it in the way.
const ASIDE := 6.5
# With timber on its way down the run it waits outside and goes once the timber is through.
const ASIDE_TIMBER := 13.0
const FAR := 26.0
const ROLL := 14.0
const RIDE := 1.5
# Water that closes sooner than this after the ride no longer has time to carry it up.
const SPARE := 0.3
const SWING := 0.9
const NEAR := 5.0
# Farther off than this from the foot of the water nobody could make it out.
const SEES := 60.0
const PIECES := 4
const PIECE := 0.7
# A ball that rolls through the waiting barrel has its pieces right before the lens: small and soon gone.
const SPLINTER := 0.22
const SPLINTER_TIME := 0.3
const WRECK := 0.8

signal struck(at: Vector3)

enum {WAITS, RIDES, GONE}
var stage := WAITS
var shown := 0
var _next := 0.0
var _dry := 0.0
var _x := INF
var _tip := 0.0
var _yaw := 0.0
var _spin := 0.0
var _ride := 0.0
# Seconds since the blow on the drum, and since the barrel broke.
var _hit := INF
var _broke := INF
var _lasts := WRECK
var _whole: Node3D
var _wreck: Array[Node3D] = []
var _fly: Array[Vector3] = []


func _init() -> void:
	name = "Barrel"
	top_level = true
	_whole = _model(Barrel, Vector3.DOWN * HALF)
	for i in PIECES:
		_wreck.append(_model(Broken, Vector3.ZERO))
		_wreck[i].visible = false
		_fly.append(Vector3.ZERO)


func _model(scene: PackedScene, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	var item := scene.instantiate() as Node3D
	item.scale = Vector3.ONE * SCALE
	item.position = at
	pivot.add_child(item)
	for mesh: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		BossModel.colour_view(mesh)
	return pivot


# The barrel wears the drum's paint. Its staves are open, so both sides are drawn.
func wear(coat: BaseMaterial3D) -> void:
	var paint := coat.duplicate() as BaseMaterial3D
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.set_surface_override_material(0, paint)
	for piece in _wreck:
		LoosePaint.wear(piece)


func at() -> Vector3:
	return _whole.global_position


func pose(w, driver, dt: float) -> void:
	_hit += dt
	_broke += dt
	for i in PIECES:
		if _wreck[i].visible:
			_fly[i].y -= 26.0 * dt
			_wreck[i].position += _fly[i] * dt
			_wreck[i].rotate_x((4.0 + 2.0 * i) * dt)
			_wreck[i].visible = _broke < _lasts
	var count: Count = driver.count
	if count.dry < _dry:
		_next = AGAIN
		if stage != GONE:
			_away()
	_dry = count.dry
	if count.phase > 2 or w.fleet == null:
		if stage != GONE:
			_away()
		return
	var foot: Vector3 = driver.foot(w)
	if stage == GONE:
		var place := foot + Vector3.RIGHT * _aside(count)
		if count.dry < _next or count.live() or count.time > 0.5 or w.fleet.ctx.player.shown_position().distance_to(place) < 3.0 * NEAR:
			return
		stage = WAITS
		_whole.visible = true
		_ride = 0.0
		_yaw = 0.0
		_x = foot.x + _aside(count) + FAR
	var player = w.fleet.ctx.player
	var ball: Vector3 = player.shown_position()
	if stage == WAITS:
		_wait(w, foot, foot.x + _aside(count), dt)
		if ball.distance_to(at()) < NEAR:
			_break(Vector3.UP * 4.0, SPLINTER, SPLINTER_TIME)
		elif count.live() and _time_for_it(count) and count.dry >= _next \
				and not _rider(driver, ball - foot, player.planar_velocity()) and ball.distance_to(foot) < SEES and _seen(w):
			stage = RIDES
			shown += 1
		return
	_ride += dt
	var u := clampf(_ride / RIDE, 0.0, 1.0)
	var crest: Vector3 = driver.crest(w)
	var meet := Dam.CORE_RADIUS + RADIUS
	var up := lerpf(0.0, 1.0 - 0.7 * meet / Count.RUN, pow(u, 1.5))
	var was := _whole.global_position
	var here := Vector3(lerpf(_x, crest.x, smoothstep(0.0, 1.0, u)), 0.0, foot.z + Count.RUN * up)
	here.y = lerpf(foot.y, crest.y, up * up) + RADIUS
	_yaw = move_toward(_yaw, 1.0, dt * 4.0)
	_tip = move_toward(_tip, 1.0, dt * 4.0)
	_spin += (here.z - was.z) / RADIUS
	_set_down(here)
	if u >= 1.0 or here.distance_to(crest) <= meet:
		_hit = 0.0
		_break(Vector3(0, 5, -9), PIECE, WRECK)
		_next = count.dry + AGAIN
		struck.emit(here)


# Whether the ball is on the water or on its way to it. Nobody has to be shown what they are doing.
func _rider(driver, from_foot: Vector3, v: Vector3) -> bool:
	return driver.riding or (v.z > Count.SKIM * 0.8 and absf(from_foot.x) < 12.0 and from_foot.z > -30.0 and from_foot.z < Count.RUN)


func _seen(w) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera == null or (Dam.in_picture(w) and camera.is_position_in_frustum(at()))


func _aside(count: Count) -> float:
	return ASIDE_TIMBER if count.phase == 2 else ASIDE


func _time_for_it(count: Count) -> bool:
	var ran := count.time - Count.COUNT
	return ran < count.duration - RIDE - SPARE and (count.phase == 1 or ran > Dam.TIMBER_TIME)


# It rolls to the lane the count has chosen and stands up there.
func _wait(w, foot: Vector3, want: float, dt: float) -> void:
	if _x == INF:
		_x = want
	var was := _x
	_x = move_toward(_x, want, ROLL * dt)
	_spin -= (_x - was) / RADIUS
	_tip = move_toward(_tip, 1.0 if absf(want - _x) > 2.0 else 0.0, dt * 4.0)
	_set_down(Vector3(_x, w.terrain.height(_x, foot.z) + lerpf(HALF, RADIUS, _tip), foot.z))


func _set_down(here: Vector3) -> void:
	_whole.global_transform = Transform3D(Basis(Vector3.UP, _yaw * PI * 0.5) * Basis(Vector3.RIGHT, _tip * PI * 0.5)
		* Basis(Vector3.UP, _spin), here)


func _break(flies: Vector3, size: float, lasts: float) -> void:
	for i in PIECES:
		var side := 2.0 * i / (PIECES - 1) - 1.0
		_wreck[i].global_position = at() + Vector3(side * RADIUS, 0.0, 0.0)
		_wreck[i].rotation = Vector3(0.7 * i, 0.0, -side)
		_wreck[i].scale = Vector3.ONE * size
		_wreck[i].visible = true
		_fly[i] = flies + Vector3(side * 11.0, 3.0 * (i % 2), 0.0)
	_broke = 0.0
	_lasts = lasts
	Fx.burst(self, "brass_spark", at(), 24, Color("ffc078"), Vector3.UP, true)
	_away()


func _away() -> void:
	stage = GONE
	_whole.visible = false


# How far the drawn drum hangs down to meet the barrel, and how it swings back from the blow.
func meets(drum: Vector3, crest: Vector3, ball: Vector3) -> Vector3:
	var down := smoothstep(0.35, 0.9, _ride / RIDE) if stage == RIDES else 1.0 - smoothstep(0.0, SWING, _hit)
	# A rider meets the drum where it really is.
	down *= smoothstep(8.0, 18.0, drum.z - ball.z)
	return drum.lerp(Vector3(crest.x, crest.y, drum.z), down) + Vector3(0.0, 2.5, 4.0) * swing()


func swing() -> float:
	return sin(PI * clampf(_hit / SWING, 0.0, 1.0))


func blinks() -> bool:
	return _hit < 0.16 or (_hit > 0.32 and _hit < 0.48)
