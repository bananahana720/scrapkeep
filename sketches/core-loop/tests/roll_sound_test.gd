extends SceneTree

@warning_ignore_start("return_value_discarded")
@warning_ignore_start("integer_division")

# The ball's own voice while it rolls (src/presentation/roll_sound.gd). Rules:
# - silent at a standstill and in the air; a one-tick lift (a seam) makes no silence
# - louder with the speed, and its dent knocks once a turn on both sides of the handover
# - a heavy ball is lower and fuller
# - every ground has its own loop, one ground sounds after a change, firm cloud rolls as rock, concrete as concrete
# - at an even speed it sinks and comes back at a change; it steps back for a warning; it lies in the lane's bus
# - rolling fast into water splashes once where world_fx.gd follows no water, and not where it does
# - its files loop with no join and hold little below 95 Hz and between 1 and 5 kHz
# - Presentation makes it
# Plant: a file with a hum and a cut join fails both measures.

const T := preload("res://tests/support/t.gd")
const RollSound := preload("res://src/presentation/roll_sound.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")

const STEP_S := 1.0 / 60.0
const KINDS := [RollResponse.SAND, RollResponse.SLICK, RollResponse.TAILINGS, RollResponse.BASALT,
	RollResponse.CINDER, RollResponse.CLOUD, RollResponse.WATER, RollResponse.METAL]
const FFT_N := 4096
# Shares of a file's whole power. The belly's lowest ring is at 150 Hz; cinder and water have their grit above 5 kHz.
const LOW_SHARE := 0.03
const MID_SHARE := 0.12
# The join's step against the largest step inside the file.
const JOIN_SHARE := 1.0


class FakeAudio:
	extends RefCounted
	var live_output := true
	var allow_spatial_without_live_output := false
	var offset := 0.0
	var bed := ""

	func room_offset_of(_sound: String) -> float:
		return offset

	func weather_bed() -> String:
		return bed


class FakeState:
	extends RefCounted
	var velocity := Vector3.ZERO
	var grounded := true


class FakePlayer:
	extends RefCounted
	var state := FakeState.new()
	var held := false

	func frozen() -> bool:
		return held

	func shown_position() -> Vector3:
		return Vector3(18.0, 2.0, -40.0)


class FakeFlow:
	extends RefCounted

	var playing := true

	func in_play() -> bool:
		return playing


class FakeCtx:
	extends RefCounted
	var player := FakePlayer.new()
	var flow := FakeFlow.new()


var t := T.new("roll_sound_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: Variant in ["SFX", MixRows.REST_BUS]:
		if AudioServer.get_bus_index(id) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, id)
	_silence()
	_speed_and_weight()
	_grounds()
	_rest_and_room()
	_process_gate()
	_splashes()
	_files()
	var source := FileAccess.get_file_as_string("res://src/presentation/presentation.gd")
	t.check("Presentation makes it, adds it and sets it up", source.contains("RollSound.new()")
			and source.contains("add_child(roll_sound)") and source.contains("roll_sound.setup(ctx, audio, vfx.roll())"))
	quit(t.verdict())


func _make(ctx := FakeCtx.new(), audio := FakeAudio.new()) -> RollSound:
	var sound := RollSound.new()
	root.add_child(sound)
	sound.set_process(false)
	sound.setup(ctx, audio, RollResponse.new())
	return sound


func _go(sound: RollSound, speed: float, seconds := 0.6, touching := true) -> void:
	for i in maxi(1, roundi(seconds / STEP_S)):
		sound.step(STEP_S, speed, touching)


func _silence() -> void:
	var sound := _make()
	_go(sound, 0.0)
	t.eq("at a standstill nothing sounds", sound.sounding(), {})
	_go(sound, 20.0, 0.6, false)
	t.eq("in the air nothing sounds", sound.sounding(), {})
	_go(sound, 20.0)
	var level: float = sound.sounding().get("belly", [-99.0])[0]
	_go(sound, 20.0, STEP_S, false)
	t.check("a one-tick lift makes no silence", sound.heard == 1.0 and sound.sounding().has("belly")
			and absf(sound.sounding()["belly"][0] - level) < 0.1)
	_go(sound, 20.0, 0.3, false)
	t.eq("a jump does, and every loop stops", sound.sounding(), {})
	_go(sound, 20.0, 0.2)
	t.check("and it is back on landing", sound.sounding().has("belly"))
	_go(sound, 0.0)
	t.eq("a stop is silent again", sound.sounding(), {})
	sound.free()


func _speed_and_weight() -> void:
	var levels := []
	for speed: float in [3.0, 8.0, 20.0, 40.0]:
		var sound := _make()
		_go(sound, speed)
		levels.append(sound.sounding()["belly"][0])
		sound.free()
	t.check("louder with the speed", levels[0] < levels[1] and levels[1] < levels[2] and levels[2] < levels[3], str(levels))
	for speed: float in [8.0, 12.0, 16.0, 19.0, 22.0, 26.0, 32.0, 45.0]:
		var sound := _make()
		_go(sound, speed)
		var turns := speed / (TAU * Tuning.RADIUS)
		var heard := sound.sounding()
		var counts := []
		for id: String in ["dent_slow", "dent_fast"]:
			if heard.has(id):
				# Each dent file holds 24 turns.
				var file: AudioStreamWAV = RollSound.STREAMS[id]
				counts.append(heard[id][1] * 24.0 / file.get_length())
		t.check("at %d m/s the dent knocks once a turn" % int(speed), not counts.is_empty()
				and counts.all(func(c: float) -> bool: return absf(c - turns) < 0.01), "%s, wheel %.3f" % [counts, turns])
		sound.free()
	var light := _make()
	var heavy := _make()
	heavy.motion.weight = 1.0
	_go(light, 20.0)
	_go(heavy, 20.0)
	var a := light.sounding()
	var b := heavy.sounding()
	t.check("a heavy ball is lower", b["belly"][1] < a["belly"][1])
	t.check("and fuller", b["belly"][0] > a["belly"][0] + 1.0)
	light.free()
	heavy.free()


func _grounds_of(sound: RollSound) -> Array:
	return sound.sounding().keys().filter(func(id: Variant) -> bool: return id is int)


func _grounds() -> void:
	var paths := {}
	for kind: int in KINDS:
		if RollSound.STREAMS.has(kind):
			paths[RollSound.STREAMS[kind].resource_path] = true
	t.eq("every ground has its own stream", paths.size(), KINDS.size())
	var sound := _make()
	for kind: int in KINDS + [RollResponse.SAND]:
		sound.motion.set("kind", kind)
		_go(sound, 20.0, 0.3)
		t.eq("on ground %d only that ground sounds" % kind, _grounds_of(sound), [kind])
	var bus := MixRows.lane_bus("")
	t.check("it lies in the rest lane's bus", sound.get_child_count() > 0 and sound.get_children().all(func(p: AudioStreamPlayer) -> bool: return p.bus == bus), bus)
	sound.motion.kind = RollResponse.CLOUD
	sound.motion.firm = true
	_go(sound, 20.0, 0.3)
	t.eq("firm cloud rolls as rock", _grounds_of(sound), [RollResponse.SLICK])
	sound.motion.firm = false
	sound.motion.paved = true
	_go(sound, 20.0, 0.3)
	t.eq("concrete, drawn as metal, has a voice of its own", _grounds_of(sound), [RollSound.CONCRETE])
	# roll_response.gd forgets the ground in the air, and keeps the kind it is drawn as.
	sound.motion.paved = false
	var seen := {}
	for i in 6:
		_go(sound, 20.0, STEP_S, false)
		for id: int in _grounds_of(sound):
			seen[id] = true
	t.eq("in the air it fades out as the ground it left", seen.keys(), [RollSound.CONCRETE])
	_go(sound, 20.0, 0.1)
	_go(sound, 20.0, 0.3)
	t.eq("loose cloud rolls as cloud", _grounds_of(sound), [RollResponse.CLOUD])
	sound.free()


func _rest_and_room() -> void:
	var audio := FakeAudio.new()
	var sound := _make(FakeCtx.new(), audio)
	_go(sound, 20.0)
	var fresh: float = sound.sounding()["belly"][0]
	_go(sound, 20.0, RollSound.STEADY_S + RollSound.SINK_S + 1.0)
	var sunk: float = sound.sounding()["belly"][0]
	t.check("at an even speed it sinks", sunk < fresh - 3.0, "%.1f from %.1f" % [sunk, fresh])
	_go(sound, 26.0, 0.4)
	t.near("and is back at once at a change", sound.rested, 0.0, 0.01)
	_go(sound, 20.0)
	audio.offset = -9.0
	_go(sound, 20.0)
	t.near("it steps back for a warning", sound.sounding()["belly"][0], fresh - 9.0, 0.2)
	sound.free()


func _process_gate() -> void:
	var ctx := FakeCtx.new()
	var audio := FakeAudio.new()
	var sound := _make(ctx, audio)
	ctx.player.state.velocity = Vector3(20.0, 0.0, 0.0)
	for i in 20:
		sound._process(STEP_S)
	t.check("a frame of the game is heard", sound.sounding().has("belly"))
	ctx.player.held = true
	for i in 20:
		sound._process(STEP_S)
	t.eq("a frozen ball is silent", sound.sounding(), {})
	ctx.player.held = false
	ctx.flow.playing = false
	for i in 20:
		sound._process(STEP_S)
	t.eq("between two stages it is silent", sound.sounding(), {})
	ctx.flow.playing = true
	audio.bed = "hall_roll_bed"
	for i in 20:
		sound._process(STEP_S)
	t.eq("a room with its own rolling keeps it", sound.sounding(), {})
	sound.free()


# Rolls from sand into water and stays there. Whether that splashed.
func _enters(sound: RollSound, speed: float, seconds := 0.1) -> bool:
	for kind: int in [RollResponse.SAND, RollResponse.WATER]:
		sound.motion.set("kind", kind)
		_go(sound, speed, seconds)
	var splash := root.get_node_or_null("WorldSound_ball_splash")
	if splash == null:
		return false
	splash.free()
	return true


func _splashes() -> void:
	# The checks above rolled into water too.
	for old in root.find_children("WorldSound_*", "", false, false):
		old.free()
	var sound := _make()
	t.check("slowly into a pool is no splash", not _enters(sound, 6.5))
	t.check("at 7 m/s it is one", _enters(sound, 7.0))
	t.check("the next pool within a second is silent", not _enters(sound, 20.0))
	_go(sound, 20.0, 2.0)
	t.check("staying in the water is silent", root.get_node_or_null("WorldSound_ball_splash") == null)
	for world: int in [1, 2]:
		var fx := WorldFx.install(root, world)
		t.eq("world %d: splashes here only where the water is not followed" % world, _enters(sound, 20.0, 1.2), world == 2)
		fx.free()
	sound.free()


func _files() -> void:
	for id: Variant in RollSound.STREAMS:
		var wav: AudioStreamWAV = RollSound.STREAMS[id]
		# The import packs the samples (QOA), so they are read from the source file, after its 44-byte header.
		var bytes := FileAccess.get_file_as_bytes(wav.resource_path)
		var x := PackedFloat32Array()
		x.resize((bytes.size() - 44) / 2)
		for i in x.size():
			x[i] = bytes.decode_s16(44 + i * 2) / 32768.0
		var loop := RollSound.looped(wav)
		var join := _join(x)
		t.check("%s loops whole with no join" % id, loop.loop_end == x.size() and join <= JOIN_SHARE, "%.2f" % join)
		var shares := _shares(x, wav.mix_rate)
		t.check("%s holds little below 95 Hz and at 1 to 5 kHz" % id, shares.x < LOW_SHARE and shares.y < MID_SHARE,
				"%.4f, %.4f" % [shares.x, shares.y])
	var bad := PackedFloat32Array()
	bad.resize(48000)
	for i in bad.size():
		# A 60 Hz hum that ends a quarter turn short.
		bad[i] = 0.3 * sin(TAU * 60.0 * (i + 0.5) / 24000.0 * (119.75 / 120.0))
	t.check("plant: a hum with a cut join fails both measures", _join(bad) > JOIN_SHARE and _shares(bad, 24000).x >= LOW_SHARE)


func _join(x: PackedFloat32Array) -> float:
	var most := 0.0
	for i in range(1, x.size()):
		most = maxf(most, absf(x[i] - x[i - 1]))
	return absf(x[0] - x[x.size() - 1]) / maxf(most, 0.00001)


# The shares of power below 95 Hz and from 1 to 5 kHz, from eight windows spread over the file.
func _shares(x: PackedFloat32Array, rate: int) -> Vector2:
	var low := 0.0
	var mid := 0.0
	var all := 0.0
	for w in 8:
		var from := (x.size() - FFT_N) * w / 7
		var re := PackedFloat64Array()
		var im := PackedFloat64Array()
		re.resize(FFT_N)
		im.resize(FFT_N)
		var j := 0
		for i in FFT_N:
			re[j] = x[from + i] * (0.5 - 0.5 * cos(TAU * i / FFT_N))
			var bit := FFT_N >> 1
			while j & bit:
				j ^= bit
				bit >>= 1
			j |= bit
		var size := 2
		while size <= FFT_N:
			var half := size / 2
			for k in half:
				var c := cos(TAU * k / size)
				var s := -sin(TAU * k / size)
				for at in range(k, FFT_N, size):
					var r := re[at + half] * c - im[at + half] * s
					var m := re[at + half] * s + im[at + half] * c
					re[at + half] = re[at] - r
					im[at + half] = im[at] - m
					re[at] += r
					im[at] += m
			size *= 2
		for k in FFT_N / 2:
			var p := re[k] * re[k] + im[k] * im[k]
			var hz := float(k) * rate / FFT_N
			all += p
			if hz < 95.0:
				low += p
			elif hz >= 1000.0 and hz < 5000.0:
				mid += p
	return Vector2(low, mid) / maxf(all, 0.000001)
