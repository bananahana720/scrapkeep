extends MultiMeshInstance3D
## The admiral's furnace breathes while he charges: soot from the funnel, one puff a breath, and the breath is heard from
## where he is. It quickens until he goes. On the run the soot hangs along the way he came and dust stands behind his
## wheels, so he can be found over the ball, past a mast and after he has gone by.

const PUFF := preload("res://assets/shaders/brindle_smoke.gdshader")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const PUFFS := 128
## Seconds between two breaths: at rest, and just before he goes.
const SLOW_S := 0.34
const QUICK_S := 0.08
## Metres between two puffs on the run.
const RUN_M := 1.5
const DUST_EVERY := 2
const SOOT := Color(0.05, 0.042, 0.04, 0.96)
const DUST := Color(0.62, 0.56, 0.49, 0.5)
const SOOT_S := 3.2
const DUST_S := 1.7
## Metres a puff climbs and half its width when grown. Over the ship the air is free in the picture from 8 to 14 m up,
## whatever stands before the hull, so the puffs are thick there and do not climb far beyond.
const REST := Vector2(9.0, 4.0)
const BURST := Vector2(14.0, 5.6)
const RUN := Vector2(7.0, 4.4)
const GROUND := Vector2(2.2, 2.8)
## The dust begins this far over the ground it is thrown up from.
const DUST_LIFT := 0.8
const WIND := Vector3(-3.4, 0.0, -0.7)
const BREATH := "res://assets/audio/world/steam_breath.wav"
const BREATH_DB := -9.0

var let_go := 0
var breaths := 0
var _clock := 0.0
var _until := 0.0
var _last := Vector3.INF
var _places := PackedVector3Array()
var _look := ShaderMaterial.new()
var _voice: AudioStreamPlayer3D


func _init() -> void:
	name = "ShipSmoke"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = PUFFS
	multimesh.custom_aabb = AABB(Vector3(-75, -5, -75), Vector3(150, 60, 150))
	_places.resize(PUFFS)
	_look.shader = PUFF
	_look.set_shader_parameter("erosion", FxLibrary.erosion_atlas())
	_look.set_shader_parameter("wind", WIND)
	material_override = _look
	clear()


func _ready() -> void:
	var stream := FoleyAudio.looped_wav(BREATH)
	if stream == null:
		return
	_voice = FoleyAudio.spatial_player("Breath", stream, FoleyAudio.sfx_bus(), BREATH_DB, 24.0, 160.0, self)
	_voice.max_polyphony = 4


# What is out drifts on after his last breath.
func _physics_process(delta: float) -> void:
	_clock += delta
	_look.set_shader_parameter("clock", _clock)


## Its box has to lie round the bowl, or the smoke goes out when the box is out of the picture.
func settle(bowl: Vector3) -> void:
	global_position = bowl


## Whether everything that can be seen of a puff let go at `at` lies in the box that is drawn.
func covers(at: Vector3) -> bool:
	return multimesh.custom_aabb.has_point(at - global_position)


func clear() -> void:
	_until = 0.0
	_last = Vector3.INF
	for i in PUFFS:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(-1000.0, 1.0, 0.0, 0.0))


## `effort` is 0 at rest and 1 at the moment he goes. On the run `tail` is the ground behind him, else Vector3.INF.
func breathe(delta: float, funnel: Vector3, effort: float, tail := Vector3.INF) -> void:
	if tail.is_finite():
		if _last.is_finite():
			_trail(funnel, tail)
		else:
			_last = funnel
			_breath(funnel, 1.0)
		return
	_last = Vector3.INF
	_until -= delta / (SLOW_S if MotionPrefs.reduced_motion else lerpf(SLOW_S, QUICK_S, effort))
	if _until > 0.0:
		return
	_until += 1.0
	_breath(funnel, effort)


## Where the last `count` puffs were let go, the newest last.
func trail(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(maxi(0, let_go - mini(count, PUFFS)), let_go):
		out.append(_places[i % PUFFS])
	return out


## Where his breath is heard from.
func heard_from() -> Vector3:
	return _voice.global_position if _voice != null else Vector3.INF


func _trail(funnel: Vector3, tail: Vector3) -> void:
	while _last.distance_to(funnel) >= RUN_M:
		var step := _last.direction_to(funnel) * RUN_M
		_last += step
		_puff(_last, SOOT, SOOT_S, RUN)
		if let_go % DUST_EVERY == 0:
			_puff(tail - (funnel - _last) + Vector3.UP * DUST_LIFT, DUST, DUST_S, GROUND)
		if let_go % 6 == 0:
			_say(funnel, 1.0)


func _breath(at: Vector3, effort: float) -> void:
	breaths += 1
	_puff(at, SOOT, SOOT_S, REST.lerp(BURST, effort))
	_say(at, effort)


func _say(at: Vector3, effort: float) -> void:
	if _voice == null or not _voice.is_inside_tree():
		return
	_voice.global_position = at
	_voice.pitch_scale = lerpf(1.5, 2.3, effort)
	_voice.volume_db = BREATH_DB + lerpf(-5.0, 3.0, effort)
	_voice.play()


func _puff(at: Vector3, colour: Color, seconds: float, size: Vector2) -> void:
	var i := let_go % PUFFS
	let_go += 1
	multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at - global_position))
	multimesh.set_instance_color(i, colour)
	multimesh.set_instance_custom_data(i, Color(_clock, seconds, size.x, size.y))
	_places[i] = at
