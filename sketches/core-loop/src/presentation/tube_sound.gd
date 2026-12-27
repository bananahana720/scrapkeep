extends Node

# What a closed water tube does to the ear. Its water is heard at both ends from outside. Inside,
# that water is all round and grows with the speed, every sound gains the tube's own room, the music
# goes dull behind the iron, and each ring of lamps passes as a push of air. At the way out the air
# lets go and the music opens. Nothing here ever turns a sound of the game down.

const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const WaterTube := preload("res://src/world/water_tube.gd")

const WATER := "tube_water"
const RING := "tube_ring"
const OPEN := "tube_open"
const WATER_BUS := "Ambient"
const ROOM_BUS := "SFX"
const SLOW_DB := 1.0
const FAST_DB := 7.0
const SLOW_PITCH := 0.88
const FAST_PITCH := 1.12
const FAST_MS := 42.0
const RING_DB := -7.0
const RING_BY := 0.08
const OPEN_DB := 1.0
const OPEN_MS := 12.0
const END_DB := 3.0
const END_UNIT_M := 16.0
const END_REACH_M := 95.0
const CLOSE_S := 0.25
const ROOM_WET := 0.30
const ROOM_TAIL_S := 2.0
const SILENT_DB := -60.0
const QUIET := 0.001

# 0 in the open, 1 deep in a tube.
var closed := 0.0
var _audio
var _player
var _water: AudioStreamPlayer
var _ends: Array[AudioStreamPlayer3D] = []
var _once := {}
var _room: AudioEffectReverb
var _room_left := 0.0
var _tube: WaterTube
var _was_s := 0.0
var _shut := false
var _rng := RandomNumberGenerator.new()


func setup(player, audio) -> void:
	name = "TubeSound"
	_player = player
	_audio = audio


func _process(delta: float) -> void:
	if _player == null or not (_audio.live_output or _audio.allow_spatial_without_live_output):
		return
	var tubes := get_tree().get_nodes_in_group(WaterTube.GROUP)
	if tubes.is_empty() and _water == null:
		return
	if _water == null:
		prepare()
	step(delta, tubes, _player.shown_position(), _player.state.velocity.length())


func step(delta: float, tubes: Array, ball: Vector3, speed: float) -> void:
	var tube: WaterTube = null
	var best_away := INF
	for one: WaterTube in tubes:
		if not one.is_visible_in_tree():
			continue
		if tube == null:
			tube = one
			continue
		if best_away == INF:
			best_away = tube.away(ball)
		var away := one.away(ball)
		if away < best_away:
			tube = one
			best_away = away
	if tube == null and closed == 0.0 and _tube == null and _room == null and _room_left <= 0.0 and not _water.playing and not _ends[0].playing and not _ends[1].playing:
		if _audio.closed_in != 0.0:
			_audio.closed_in = 0.0
		return
	var share := tube.closed(ball) if tube != null else 0.0
	closed = move_toward(closed, share, delta / CLOSE_S)
	_audio.closed_in = closed
	_tend_water(speed)
	_tend_ends(tube, ball)
	_tend_room(delta)
	if tube == null or tube != _tube:
		_tube = tube
		_was_s = tube.metres(ball) if tube != null else 0.0
		_shut = false
		return
	var s := tube.metres(ball)
	_shut = share > 0.5 or _shut and s > -tube.course.mouth_m
	if absf(s - _was_s) > WaterTube.LAMP_GAP_M:
		_was_s = s
	if share > 0.0 and floorf(s / WaterTube.LAMP_GAP_M - 0.5) != floorf(_was_s / WaterTube.LAMP_GAP_M - 0.5):
		_play(RING, RING_DB + linear_to_db(clampf(speed / FAST_MS, 0.2, 1.0)), clampf(speed / FAST_MS, 0.7, 1.1))
	if s >= tube.course.total and _shut:
		_shut = false
		if speed > OPEN_MS:
			_play(OPEN, OPEN_DB, 1.0)
	_was_s = s


func prepare() -> void:
	_water = AudioStreamPlayer.new()
	_water.name = "Water"
	_water.stream = _load(WATER, true)
	_water.bus = WATER_BUS
	_water.volume_db = SILENT_DB
	add_child(_water)
	for i in 2:
		var end := AudioStreamPlayer3D.new()
		end.name = "End%d" % i
		end.stream = _water.stream
		end.bus = WATER_BUS
		end.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		end.volume_db = SILENT_DB
		add_child(end)
		_ends.append(end)
	for id in [RING, OPEN]:
		var one := AudioStreamPlayer.new()
		one.name = id.to_pascal_case()
		one.stream = _load(id, false)
		one.bus = ROOM_BUS
		one.max_polyphony = 3
		add_child(one)
		_once[id] = one


static func _load(id: String, loop: bool) -> AudioStreamWAV:
	return WorldSound.FoleyAudio.looped_wav(WorldSound.DIR + id + ".wav", loop)


func _tend_water(speed: float) -> void:
	var quick := clampf(speed / FAST_MS, 0.0, 1.0)
	_water.pitch_scale = lerpf(SLOW_PITCH, FAST_PITCH, quick)
	_sound(_water, linear_to_db(maxf(closed, QUIET)) + lerpf(SLOW_DB, FAST_DB, quick), closed > QUIET)


func _tend_ends(tube: WaterTube, ball: Vector3) -> void:
	for i in _ends.size():
		var level := -80.0
		if tube != null:
			_ends[i].global_position = tube.course.frame(-tube.course.mouth_m if i == 0 else tube.course.total).origin
			level = END_DB + WorldSound.falloff_db(_ends[i].global_position.distance_to(ball), END_UNIT_M, END_REACH_M)
			level += linear_to_db(maxf(1.0 - closed, QUIET))
		_sound(_ends[i], level, level > SILENT_DB)


# A loop starts somewhere in its middle, so its beginning is never the sound of going in.
func _sound(voice: Node, level: float, on: bool) -> void:
	voice.volume_db = maxf(level, SILENT_DB)
	if on and not voice.playing:
		voice.play(_rng.randf() * voice.stream.get_length())
	elif not on and voice.playing:
		voice.stop()


# The room is on the bus only while there is something to hear of it.
func _tend_room(delta: float) -> void:
	_room_left = ROOM_TAIL_S if closed > QUIET else _room_left - delta
	if _room_left <= 0.0:
		_drop_room()
		return
	if _room == null:
		var bus := AudioServer.get_bus_index(ROOM_BUS)
		if bus < 0:
			return
		_room = AudioEffectReverb.new()
		_room.room_size = 0.62
		_room.damping = 0.45
		_room.spread = 1.0
		_room.hipass = 0.08
		_room.predelay_msec = 22.0
		_room.predelay_feedback = 0.3
		_room.dry = 1.0
		_room.wet = 0.0
		AudioServer.add_bus_effect(bus, _room, 0)
	_room.wet = ROOM_WET * closed


func _drop_room() -> void:
	if _room == null:
		return
	var bus := AudioServer.get_bus_index(ROOM_BUS)
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == _room:
			AudioServer.remove_bus_effect(bus, i)
			break
	_room = null


func _play(id: String, level: float, pitch: float) -> void:
	var one: AudioStreamPlayer = _once[id]
	one.volume_db = level + _rng.randf_range(-1.0, 1.0)
	one.pitch_scale = pitch * _rng.randf_range(1.0 - RING_BY, 1.0 + RING_BY)
	one.play()
	_audio.note_cue("tube", id, one.volume_db, ROOM_BUS)


func _exit_tree() -> void:
	_drop_room()
	if _audio != null and is_instance_valid(_audio):
		_audio.closed_in = 0.0
