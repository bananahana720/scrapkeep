extends SceneTree

# The sound of a closed water tube (src/presentation/tube_sound.gd). Rules:
# - its files sit in the ambience register, and the water loops for 24 s with no join
# - from outside the water is heard at the ends and nothing else changes
# - inside, the water grows with the speed, the effects bus gains one room with its dry sound whole,
#   and the music goes dull
# - every ring of lamps is heard once, fewer than three a second at full speed
# - at the way out the air lets go once, the music opens and the bus is as it was
# Plant: a ball that stands still inside hears no ring.

const T := preload("res://tests/support/t.gd")
const TubeSound := preload("res://src/presentation/tube_sound.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")

const ROW := {"id": "tube", "from": [0, 0, 0], "heading_deg": 0, "bore": [4, 8], "mouth": [20, 11, 33.5], "lip": [12, 8, 40],
	"lead_m": 40, "turns": 1, "turn_m": 50, "tail_m": 30, "rise_deg": 0, "yaw_deg": 0, "bend_r": 45, "water": 35, "grip": 0.25}
const STEP_S := 1.0 / 60.0
const LOOP_RMS_DB := -25.5
const ONE_SHOT_PEAK_DB := -6.0


class FakeAudio:
	extends RefCounted
	var live_output := true
	var allow_spatial_without_live_output := false
	var closed_in := 0.0
	var heard := []

	func note_cue(_kind: String, sound: String, _db: float, _bus := "SFX") -> void:
		heard.append(sound)


class CountingTube:
	extends WaterTube
	var away_calls := 0

	func away(point: Vector3) -> float:
		away_calls += 1
		return super.away(point)


var t := T.new("tube_sound_test")
var audio := FakeAudio.new()
var sound: TubeSound
var tube: WaterTube
var bus := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id in ["SFX", "Ambient", "Music"]:
		if AudioServer.get_bus_index(id) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, id)
	bus = AudioServer.get_bus_index("SFX")
	_files()
	tube = WaterTube.new()
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(tube)
	tube.plan(ROW, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z))
	sound = TubeSound.new()
	root.add_child(sound)
	sound.setup(null, audio)
	sound.prepare()
	var effects := AudioServer.get_bus_effect_count(bus)

	# The next park builds under a hidden root. Its children still have visible set.
	stage.hide()
	_go(-60.0, -60.0, 0.0)
	t.check("the next park's mouth is silent", not sound.get_node("End0").playing)
	_go(60.0, 60.0, 0.0)
	t.eq("a parked tube cannot muffle the current park", audio.closed_in, 0.0)
	stage.show()
	_go(-400.0, -400.0, 0.0)
	t.check("far away nothing sounds", sound.get_children().all(func(p): return not p.playing))
	_go(-60.0, -60.0, 0.0)
	t.check("in front of the mouth its water is heard there", sound.get_node("End0").playing and not sound.get_node("Water").playing)
	t.eq("and the effects bus is as it was", AudioServer.get_bus_effect_count(bus), effects)

	_go(60.0, 60.0, 0.0)
	var slow: float = sound.get_node("Water").volume_db
	t.eq("plant: a ball that stands still inside hears no ring", audio.heard, [])
	audio.heard.clear()
	_go(-40.0, 60.0, 42.0)
	var water: AudioStreamPlayer = sound.get_node("Water")
	t.check("inside, the water is all round and louder with the speed", water.playing and water.volume_db > slow + 3.0, "%.1f, still %.1f" % [water.volume_db, slow])
	t.eq("the effects bus has one room", AudioServer.get_bus_effect_count(bus), effects + 1)
	var room := AudioServer.get_bus_effect(bus, 0) as AudioEffectReverb
	t.check("that takes nothing from a warning", room != null and room.dry == 1.0 and room.wet > 0.1)
	var dsp := MusicDsp.new()
	dsp.setup()
	for i in 60:
		dsp.step(STEP_S, {"closed": audio.closed_in})
	t.check("the music goes dull", dsp.lpf_hz < 3000.0, str(dsp.lpf_hz))

	_go(60.0, tube.course.total + 30.0, 42.0)
	var rings := audio.heard.count(TubeSound.RING)
	t.check("each ring is heard once", absi(rings - roundi((tube.course.total + 20.0) / WaterTube.LAMP_GAP_M)) <= 1, str(rings))
	t.check("fewer than three a second", 55.0 / WaterTube.LAMP_GAP_M < 3.0)
	t.eq("the air lets go once at the way out", audio.heard.count(TubeSound.OPEN), 1)
	t.eq("and nothing is shut in any more", audio.closed_in, 0.0)
	for i in 30:
		dsp.step(STEP_S, {"closed": audio.closed_in})
	t.check("the music is open again within half a second", dsp.lpf_hz > 20000.0, str(dsp.lpf_hz))
	_go(tube.course.total + 200.0, tube.course.total + 200.0, 0.0, 3.0)
	t.eq("and the effects bus is as it was again", AudioServer.get_bus_effect_count(bus), effects)
	_multi_and_idle_checks(stage, effects)
	_go(60.0, 60.0, 0.0)
	sound.free()
	t.eq("a stage that ends inside leaves the bus clean", AudioServer.get_bus_effect_count(bus), effects)
	tube.free()
	quit(t.verdict())


func _multi_and_idle_checks(stage: Node3D, effects: int) -> void:
	# Hiding the active tube mid-ride still fades closed_in down and preserves reverb tail before idling.
	_go(60.0, 60.0, 0.0)
	stage.hide()
	sound.step(STEP_S, [tube], Vector3(0.0, 0.0, 60.0), 0.0)
	t.check("hiding a tube mid-ride fades closed_in smoothly rather than freezing",
		audio.closed_in > 0.5 and audio.closed_in < 1.0, str(audio.closed_in))
	for _i in 24:
		sound.step(STEP_S, [tube], Vector3(0.0, 0.0, 60.0), 0.0)
	t.eq("hidden tube fade-out reaches zero closed_in", audio.closed_in, 0.0)
	t.check("water stops after hidden fade-out while reverb tail lingers",
		not sound.get_node("Water").playing and AudioServer.get_bus_effect_count(bus) == effects + 1)
	for _i in 140:
		sound.step(STEP_S, [tube], Vector3(0.0, 0.0, 60.0), 0.0)
	t.eq("reverb tail drops cleanly after hidden fade-out", AudioServer.get_bus_effect_count(bus), effects)
	audio.closed_in = 0.5
	sound.step(STEP_S, [tube], Vector3(0.0, 0.0, 60.0), 0.0)
	t.eq("idle fast path still zeroes stale audio.closed_in", audio.closed_in, 0.0)
	stage.show()

	# Nearest-tube selection, tie-breaking, and at-most-one away(ball) call per visible tube.
	var multi_stage := Node3D.new()
	root.add_child(multi_stage)
	var ctubes: Array = []
	for i in 4:
		var row := ROW.duplicate(true)
		row["id"] = "ctube_%d" % i
		row["from"] = [i * 100.0, 0, 0]
		var ct := CountingTube.new()
		multi_stage.add_child(ct)
		ct.plan(row, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z))
		ctubes.append(ct)

	sound.step(STEP_S, [ctubes[0]], Vector3(0.0, 0.0, -50.0), 0.0)
	t.eq("single visible tube skips away(ball)", ctubes[0].away_calls, 0)

	sound.step(STEP_S, ctubes, Vector3(200.0, 0.0, -50.0), 0.0)
	var total_calls := 0
	for ct: CountingTube in ctubes:
		total_calls += ct.away_calls
	var end0 := sound.get_node("End0") as AudioStreamPlayer3D
	t.eq("multi-tube step evaluates away(ball) once per tube", total_calls, ctubes.size())
	t.check("multi-tube step picks strictly nearest tube",
		end0.global_position.is_equal_approx((ctubes[2] as WaterTube).course.frame(-(ctubes[2] as WaterTube).course.mouth_m).origin))

	for ct: CountingTube in ctubes:
		ct.away_calls = 0
	sound.step(STEP_S, [ctubes[0], ctubes[1]], Vector3(50.0, 0.0, -50.0), 0.0)
	t.eq("equidistant tie evaluates away(ball) once per tube", ctubes[0].away_calls + ctubes[1].away_calls, 2)
	t.check("equidistant tie keeps the first tube",
		end0.global_position.is_equal_approx((ctubes[0] as WaterTube).course.frame(-(ctubes[0] as WaterTube).course.mouth_m).origin))
	multi_stage.free()


func _go(from: float, to: float, speed: float, seconds := 0.6) -> void:
	var steps := int(seconds / STEP_S) if speed <= 0.0 else ceili((to - from) / speed / STEP_S)
	for i in steps + 1:
		var s := lerpf(from, to, float(i) / steps)
		sound.step(STEP_S, [tube], tube.course.frame(s).origin if s > 0.0 else Vector3(0.0, 0.0, s), speed)


func _files() -> void:
	for id: String in [TubeSound.WATER, TubeSound.RING, TubeSound.OPEN]:
		var pcm := WorldSound.pcm(id)
		if not t.check("%s has its file" % id, pcm != null):
			continue
		var loops := id == TubeSound.WATER
		var peak := 0.0
		var sum := 0.0
		var count := pcm.data.size() / 2
		for i in range(0, count, 3):
			var v := pcm.data.decode_s16(i * 2) / 32768.0
			peak = maxf(peak, absf(v))
			sum += v * v
		var rms_db := linear_to_db(sqrt(sum * 3.0 / count))
		if loops:
			t.check("the water loops for 24 s or more at the ambience level", pcm.get_length() >= 24.0 and rms_db <= LOOP_RMS_DB, "%.1f s, %.1f dB" % [pcm.get_length(), rms_db])
			var frames := pcm.data.size() / 4
			var step := absf(pcm.data.decode_s16(0) - pcm.data.decode_s16((frames - 1) * 4)) / 32768.0
			t.check("with no step at the join", step < 0.05, str(step))
		else:
			t.check("%s peaks under the ambience ceiling" % id, linear_to_db(peak) <= ONE_SHOT_PEAK_DB, "%.1f" % linear_to_db(peak))
