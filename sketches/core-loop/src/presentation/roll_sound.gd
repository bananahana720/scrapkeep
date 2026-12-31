extends Node

# The ball's own voice while it rolls. Three layers: its iron, lower and fuller the heavier it is; its dent, which
# knocks once for every turn of the ball and so counts its speed; and the ground under it. Air is silent, so leaving
# the ground is heard, and so is coming back. It is no message and no blow: it lies in the lane that steps back in a
# fight and for a warning, and at an even speed it sinks until something changes. The files come from tools/sound/roll.py.

const RollResponse := preload("res://src/presentation/roll_response.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A ground only the ear knows.
const CONCRETE := 100
const STREAMS := {
	"belly": preload("res://assets/audio/roll/roll_belly.wav"),
	"dent_slow": preload("res://assets/audio/roll/roll_dent_slow.wav"),
	"dent_fast": preload("res://assets/audio/roll/roll_dent_fast.wav"),
	RollResponse.SAND: preload("res://assets/audio/roll/roll_sand.wav"),
	RollResponse.SLICK: preload("res://assets/audio/roll/roll_slick.wav"),
	RollResponse.TAILINGS: preload("res://assets/audio/roll/roll_tailings.wav"),
	RollResponse.BASALT: preload("res://assets/audio/roll/roll_basalt.wav"),
	RollResponse.CINDER: preload("res://assets/audio/roll/roll_cinder.wav"),
	RollResponse.CLOUD: preload("res://assets/audio/roll/roll_cloud.wav"),
	RollResponse.WATER: preload("res://assets/audio/roll/roll_water.wav"),
	CONCRETE: preload("res://assets/audio/roll/roll_concrete.wav"),
	RollResponse.METAL: preload("res://assets/audio/roll/roll_metal.wav"),
}
# How loud the whole voice is. Every level below is measured from here.
const VOICE_DB := -1.0
const DB := {"belly": -3.0, "dent": -2.0, "ground": 0.0}
const SILENT_DB := -60.0
# Heard from FROM_MPS on; all of it at FULL_MPS, and SLOW_DB softer than that just above a standstill.
const FROM_MPS := 1.5
const FADE_IN_MPS := 2.0
const FULL_MPS := 40.0
const SLOW_DB := -10.0
const BELLY_PITCH := Vector2(0.8, 1.3)
const GROUND_PITCH := Vector2(0.75, 1.25)
# How many turns a second the two dent files were made at, and between which the one takes over from the other.
const SLOW_TURNS := 2.0
const FAST_TURNS := 5.0
const DENT_TURNS := {"dent_slow": SLOW_TURNS, "dent_fast": FAST_TURNS}
const OTHER_DENT := {"dent_slow": "dent_fast", "dent_fast": "dent_slow"}
const HANDOVER := Vector2(2.8, 3.8)
const DENT_PITCH_FLOOR := 0.45
const HEAVY_PITCH := 0.75
const HEAVY_DB := 4.0
const DRIFT_DB := 4.0
const DRIFT_PITCH := 0.18
const LANDING_DB := 4.0
# A seam in the ground lifts the ball for a moment without a jump. That is no silence.
const SEAM_S := 0.05
const UP_S := 0.06
const DOWN_S := 0.05
const GROUND_S := 0.08
# After so long at one speed on one ground it sinks by REST_DB, slowly, and comes back at once.
const STEADY_S := 6.0
const STEADY_MPS := 3.0
const REST_DB := -5.0
# How fast it steps back for a warning: quick, but no step in the loop.
const ROOM_DB_S := 120.0
const SINK_S := 4.0
# Water where world_fx.gd tracks none is a film over rock: less of a splash, and no second one sooner than this.
const SPLASH_DB := -4.0
const SPLASH_COOL_S := 1.0
const WAKE_S := 0.2

# 0 to 1: how much of the voice is there, and how far it has sunk.
var heard := 0.0
var rested := 0.0
var _audio: Variant
var _player: Variant
var _flow: Variant
var motion: RollResponse
var _voices: Dictionary[Variant, AudioStreamPlayer] = {}
var _grounds := {}
var _room_db := 0.0
var _air_s := 0.0
var _ground: int = RollResponse.SAND
var _splash_wait := 0.0
var _even_s := 0.0
var _even_mps := 0.0
var _even_kind := -1
var _rng := RandomNumberGenerator.new()


func setup(ctx: Variant, audio: Variant, roll: RollResponse) -> void:
	name = "RollSound"
	_player = ctx.player
	_flow = ctx.flow
	_audio = audio
	motion = roll


func _process(delta: float) -> void:
	if _player == null or not (_audio.live_output or _audio.allow_spatial_without_live_output):
		return
	# A room that plays the rolling ball itself keeps it.
	@warning_ignore("unsafe_method_access")
	var free: bool = _flow.in_play() and not _player.frozen() and _audio.weather_bed() != "hall_roll_bed"
	@warning_ignore("unsafe_method_access")
	step(delta, _player.state.velocity.length(), _player.state.grounded and free)


func step(delta: float, speed: float, touching: bool) -> void:
	_splash_wait -= delta
	if touching and speed >= WorldFx.SPLASH_SPEED and motion.kind == RollResponse.WATER and (_ground != RollResponse.WATER or _air_s > SEAM_S):
		_splash()
	_air_s = 0.0 if touching else _air_s + delta
	var share := smoothstep(FROM_MPS, FROM_MPS + FADE_IN_MPS, speed) if _air_s <= SEAM_S else 0.0
	heard = move_toward(heard, share, delta / (UP_S if share > heard else DOWN_S))
	_tire(delta, speed)
	@warning_ignore("unsafe_method_access")
	_room_db = move_toward(_room_db, _audio.room_offset_of("roll"), ROOM_DB_S * delta)
	var quick := clampf(speed / FULL_MPS, 0.0, 1.0)
	var level: float = VOICE_DB + linear_to_db(maxf(heard, 0.0001)) + SLOW_DB * (1.0 - sqrt(quick)) + REST_DB * rested \
			+ LANDING_DB * motion.compression + _room_db
	var heavy := lerpf(1.0, HEAVY_PITCH, motion.weight)
	_sound("belly", level + DB.belly + HEAVY_DB * motion.weight, lerpf(BELLY_PITCH.x, BELLY_PITCH.y, quick) * heavy)
	_turn(speed / (TAU * Tuning.RADIUS), level + DB.dent + 0.5 * HEAVY_DB * motion.weight)
	_tend_grounds(delta, level + DB.ground + DRIFT_DB * motion.drift,
			lerpf(GROUND_PITCH.x, GROUND_PITCH.y, quick) * (1.0 + DRIFT_PITCH * motion.drift))


func _splash() -> void:
	if _splash_wait > 0.0 or WorldFx.splashes():
		return
	_splash_wait = SPLASH_COOL_S
	@warning_ignore("unsafe_method_access")
	var at: Vector3 = _player.shown_position()
	var _voice := WorldFx.WorldSound.one_shot("ball_splash", get_parent(), at, SPLASH_DB)


func _tire(delta: float, speed: float) -> void:
	if heard <= 0.0 or absf(speed - _even_mps) > STEADY_MPS or motion.kind != _even_kind or motion.drift > 0.3:
		_even_mps = speed
		_even_kind = motion.kind
		_even_s = 0.0
	_even_s += delta
	rested = move_toward(rested, 1.0 if _even_s > STEADY_S else 0.0, delta / (SINK_S if _even_s > STEADY_S else WAKE_S))


func _turn(turns: float, level: float) -> void:
	var over := smoothstep(HANDOVER.x, HANDOVER.y, turns)
	# Slower than the file can be played, the knock would drop out of hearing: there it fades instead.
	var slow := pow(minf(1.0, turns / SLOW_TURNS / DENT_PITCH_FLOOR), 3.0)
	_sound("dent_slow", level + linear_to_db(maxf(cos(over * PI * 0.5) * slow, 0.0001)), maxf(turns / SLOW_TURNS, DENT_PITCH_FLOOR))
	_sound("dent_fast", level + linear_to_db(maxf(sin(over * PI * 0.5), 0.0001)), maxf(turns / FAST_TURNS, DENT_PITCH_FLOOR))


func _tend_grounds(delta: float, level: float, pitch: float) -> void:
	# In the air nothing is known of a ground: what fades out is the last one.
	if _air_s == 0.0:
		_ground = ground_heard()
	var now := _ground
	if heard > 0.0 and not _grounds.has(now):
		# The first ground after a silence is there at once: the voice itself fades in.
		_grounds[now] = 1.0 if _grounds.is_empty() else 0.0
	for kind: int in _grounds.keys():
		_grounds[kind] = move_toward(_grounds[kind], 1.0 if kind == now else 0.0, delta / GROUND_S)
		_sound(kind, level + linear_to_db(maxf(sin(_grounds[kind] * PI * 0.5), 0.0001)), pitch)
		if _grounds[kind] <= 0.0 or heard <= 0.0:
			var _gone := _grounds.erase(kind)


# The ground as the ear has it. The rock of the sky parks is drawn as cloud and concrete as metal: they roll as they are.
func ground_heard() -> int:
	if motion.paved:
		return CONCRETE
	return RollResponse.SLICK if motion.kind == RollResponse.CLOUD and motion.firm else motion.kind


# A loop starts somewhere in its middle, so no landing sounds like the one before.
func _sound(id: Variant, level: float, pitch: float) -> void:
	var on := level > SILENT_DB
	if not on and not _voices.has(id):
		return
	if not _voices.has(id):
		var made := AudioStreamPlayer.new()
		made.name = "Roll_%s" % id
		made.stream = looped(STREAMS[id])
		made.bus = MixRows.lane_bus("")
		add_child(made)
		_voices[id] = made
	var voice := _voices[id]
	voice.volume_db = maxf(level, SILENT_DB)
	voice.pitch_scale = pitch
	if on and not voice.playing:
		voice.play(_start_of(id, voice.stream.get_length()))
	elif not on and voice.playing:
		voice.stop()


# While one dent takes over from the other, both knock at the same moment of the turn.
func _start_of(id: Variant, length: float) -> float:
	var other: Variant = OTHER_DENT.get(id)
	if other == null or not _voices.has(other) or not _voices[other].playing:
		return _rng.randf() * length
	return fposmod(_voices[other].get_playback_position() * DENT_TURNS[other], 1.0) / DENT_TURNS[id]


static func looped(from: AudioStreamWAV) -> AudioStreamWAV:
	var out: AudioStreamWAV = from.duplicate()
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_begin = 0
	out.loop_end = roundi(from.get_length() * from.mix_rate)
	return out


# What sounds now, by its name or its ground: [level, pitch].
func sounding() -> Dictionary:
	var out := {}
	for id: Variant in _voices:
		if _voices[id].playing:
			out[id] = [_voices[id].volume_db, _voices[id].pitch_scale]
	return out
