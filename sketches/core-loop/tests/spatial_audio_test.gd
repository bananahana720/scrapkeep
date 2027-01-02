# PLANT --plant=stuck -> [after a warning that keeps its level]
extends SceneTree
# guards: src/presentation/audio.gd _on_player_blow
# guards: src/presentation/mix_rows.gd room_db
# guards: src/presentation/sfx_bank.gd whip_notes

# Exercises the spatial pool on Dummy with a live Camera3D and real THREAT_ROWS kinds.

const Game := preload("res://src/game.gd")
const Audio := preload("res://src/presentation/audio.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const WeatherAudio := preload("res://src/presentation/weather_audio.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")


class FakeThreat extends Node3D:
	signal went_live
	var attack_id := ""
	var owner_voice := ""
	var mechanic_tag := ""
	var pos := Vector3(20.0, 0.0, 0.0)

	func threat_kind() -> String:
		return "threat_lane"

	func threat_at() -> Vector3:
		return pos


var _game
var _cam: Camera3D
var _done := false
var _failures := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_cam = Camera3D.new()
	_cam.current = true
	root.add_child(_cam)


func _check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	var audio = _game.presentation.audio
	audio.sound_ready = true
	audio.allow_spatial_without_live_output = true
	_test_real_lunge_vs_twenty_crates(audio)
	_test_caisson_answer(audio)
	_test_hum_stops_on_live_and_death(audio)
	_test_room_ducking_on_spatial(audio)
	_test_five_chasers_keep_all_main_warnings(audio)
	_test_danger_cap_and_planted_fault(audio)
	_test_warning_keeps_its_level(audio)
	_test_far_attack_is_heard(audio)
	_test_blow_from_its_side(audio)
	_test_rail_fell(audio)
	_test_hung_machine(audio)
	_test_wear_trail(audio)
	_test_pack_calls(audio)
	_test_weather_beds_and_variants()
	audio.allow_spatial_without_live_output = false
	_finish()
	return false


func _reset_pool(audio) -> void:
	audio.reset_room_for_tests()
	audio.clear_sound_gap()
	audio.cue_log.clear()
	audio.lane_hums.clear()
	for s in audio.spatial_slots():
		var p: AudioStreamPlayer3D = s["player"]
		if is_instance_valid(p):
			p.stop()
		s["playing"] = false
		s["priority"] = 0
		s["sound"] = ""
		s["kind"] = ""
		s["seq"] = 0


func _test_real_lunge_vs_twenty_crates(audio) -> void:
	_reset_pool(audio)
	var ok_warn: bool = audio.play_at("threat_lane", Vector3(25.0, 0.0, 0.0), 0.0, 1.0, "SFX", String(EventKinds.THREAT_ROWS["threat_lane"]["sound"]))
	_check("real threat_lane warning starts on 16-slot pool", ok_warn and audio.spatial_pool_size() == 16, "pool=%d" % audio.spatial_pool_size())
	var warn_idx := -1
	var warn_seq := -1
	for i in audio.spatial_slots().size():
		var s: Dictionary = audio.spatial_slots()[i]
		if String(s["kind"]) == "threat_lane":
			warn_idx = i
			warn_seq = int(s["seq"])
			break
	_check("threat_lane keeps real THREAT_ROWS priority 2", warn_idx >= 0 and int(audio.spatial_slots()[warn_idx]["priority"]) == 2, "prio=%d" % (int(audio.spatial_slots()[warn_idx]["priority"]) if warn_idx >= 0 else -1))
	var mats := ["destructible_wood", "destructible_brick", "destructible_steel", "destructible_rock", "destructible_glass"]
	for i in 20:
		audio.clear_sound_gap()
		audio.play_at("destructible_shatter", Vector3(-15.0, 0.0, float(i)), 0.0, 1.0, "SFX", mats[i % mats.size()])
	var kept: bool = warn_idx >= 0 and String(audio.spatial_slots()[warn_idx]["kind"]) == "threat_lane" and int(audio.spatial_slots()[warn_idx]["seq"]) == warn_seq
	_check("real lunge warning survives 20 real destructible_shatter calls", kept)


func _test_caisson_answer(audio) -> void:
	_reset_pool(audio)
	var mouth := Vector3(-65, 0, 8)
	_game.events.caisson_knock.emit(mouth, 35.0)
	for i in 20:
		audio.clear_sound_gap()
		audio.play_at("destructible_shatter", Vector3.RIGHT * i, 0.0, 1.0, "SFX", "destructible_rock")
	var heard := false
	for slot in audio.spatial_slots():
		if slot.sound == "fleet_anvil" and slot.playing:
			heard = slot.player.global_position.is_equal_approx(mouth)
			_check("the knock uses warning range", slot.player.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED)
	_check("the answering knock stays at the mouth through breaking rock", heard)


func _test_hum_stops_on_live_and_death(audio) -> void:
	_reset_pool(audio)
	var t1 := FakeThreat.new()
	t1.add_to_group("threat")
	root.add_child(t1)
	audio.warn_threat_now(t1)
	var h1: Variant = audio.lane_hums.get(t1.get_instance_id(), null)
	_check("spatial hum handle stored in lane_hums", h1 is Dictionary and int(h1["slot"]) >= 0, str(h1))
	var s1_idx := int(h1["slot"]) if h1 is Dictionary else -1
	var h1_seq := int(h1["seq"]) if h1 is Dictionary else -1
	var h1_sound := String(h1["sound"]) if h1 is Dictionary else ""
	t1.went_live.emit()
	var s1_after: Dictionary = audio.spatial_slots()[s1_idx] if s1_idx >= 0 else {}
	var hum_gone: bool = not bool(s1_after.get("playing", false)) or int(s1_after.get("seq", -1)) != h1_seq or String(s1_after.get("sound", "")) != h1_sound
	_check("hum slot stops when threat goes live (replaced by threat_tear or idle)", s1_idx >= 0 and hum_gone and not audio.lane_hums.has(t1.get_instance_id()), str(s1_after))
	t1.free()

	_reset_pool(audio)
	var t2 := FakeThreat.new()
	t2.add_to_group("threat")
	root.add_child(t2)
	audio.warn_threat_now(t2)
	var h2: Variant = audio.lane_hums.get(t2.get_instance_id(), null)
	var s2_idx := int(h2["slot"]) if h2 is Dictionary else -1
	t2.tree_exiting.emit()
	_check("hum slot stops when enemy dies (tree_exiting)", s2_idx >= 0 and not bool(audio.spatial_slots()[s2_idx]["playing"]) and not audio.lane_hums.has(t2.get_instance_id()))
	t2.free()

	_reset_pool(audio)
	audio.play_at("destructible_shatter", Vector3(5.0, 0.0, 0.0), 0.0, 1.0, "SFX", "destructible_wood")
	var reused: Dictionary = audio.spatial_slots()[0]
	var fake_id := 987654321
	audio.lane_hums[fake_id] = {"slot": 0, "sound": String(reused["sound"]), "seq": int(reused["seq"]) - 1}
	audio.end_hum(fake_id)
	_check("end_hum refuses to stop a reused slot with a different seq", bool(audio.spatial_slots()[0]["playing"]))


func _test_room_ducking_on_spatial(audio) -> void:
	_reset_pool(audio)
	audio.play_at("destructible_shatter", Vector3(8.0, 0.0, 0.0), 0.0, 1.0, "SFX", "destructible_wood")
	var pre_p: AudioStreamPlayer3D = audio.spatial_slots()[0]["player"]
	var pre_vol := pre_p.volume_db
	audio.clear_sound_gap()
	audio.play("boss_attack_telegraphed")
	_check("already-playing spatial crate ducks when warning makes room", pre_p.volume_db < pre_vol - 5.0, "%.1f -> %.1f" % [pre_vol, pre_p.volume_db])
	audio.clear_sound_gap()
	audio.play_at("destructible_shatter", Vector3(-8.0, 0.0, 0.0), 0.0, 1.0, "SFX", "destructible_brick")
	var new_p: AudioStreamPlayer3D = audio.spatial_slots()[1]["player"]
	var expected_duck: float = audio.room_offset_of("destructible_brick", false)
	var base_new := float(audio.spatial_slots()[1]["base_db"])
	_check("new spatial crate during hold starts ducked by room offset", expected_duck < -5.0 and is_equal_approx(new_p.volume_db, base_new + expected_duck), "%.1f vs %.1f" % [new_p.volume_db, base_new + expected_duck])
	audio.reset_room_for_tests()
	_check("spatial crate volume restores after hold ends", is_equal_approx(pre_p.volume_db, pre_vol))


# Five at one moment on one side are one hum from the nearest, and it sounds until the last of them has struck. Five one after
# the other are five hums. Either way no chaser is ever without a sounding warning in the 16 slots.
func _test_five_chasers_keep_all_main_warnings(audio) -> void:
	for apart_s in [0.0, 0.2]:
		_reset_pool(audio)
		audio.clock += 20.0
		var threats: Array = []
		for i in 5:
			var t := FakeThreat.new()
			t.add_to_group("threat")
			t.pos = _game.player.shown_position() + Vector3(float(i - 2) * 4.0, 0.0, 20.0)
			t.attack_id = "E04"
			t.owner_voice = "destructible_scrap"
			t.mechanic_tag = "destructible_wood"
			root.add_child(t)
			threats.append(t)
			audio.clear_sound_gap()
			audio.warn_threat_now(t)
			audio.clock += apart_s
		var seqs := {}
		for i in threats.size():
			var left := threats.slice(i)
			for t in left:
				var h: Variant = audio.lane_hums.get(t.get_instance_id(), null)
				var slot: Dictionary = audio.spatial_slots()[int(h["slot"])] if h is Dictionary else {}
				_check("%.1f s apart, chaser %d of 5 has a sounding warning until it strikes" % [apart_s, threats.find(t) + 1],
					not slot.is_empty() and slot["player"].playing and int(slot["seq"]) == int(h["seq"]) and slot["sound"] == EventKinds.THREAT_ROWS["threat_lane"]["sound"])
				if h is Dictionary:
					seqs[int(h["seq"])] = true
			threats[i].tree_exiting.emit()
		_check("%.1f s apart they are %d" % [apart_s, seqs.size()], seqs.size() == (1 if apart_s == 0.0 else 5))
		for t in threats:
			t.free()


func _test_danger_cap_and_planted_fault(audio) -> void:
	var slots := [{"playing": true, "priority": 2, "seq": 1}]
	for i in range(1, 16):
		slots.append({"playing": true, "priority": 1, "seq": 10 + i})
	_check("selector spares priority-2 warning over priority-1 crate", Audio.pick_spatial_slot(slots, 1, false) == 1)
	_check("planted fault: blind steal would cut priority-2 warning", Audio.pick_spatial_slot(slots, 1, true) == 0)
	_check("danger capped at -4 dB from -12 dB raw", is_equal_approx(Audio.danger_distance_db(-12.0, true), -4.0))
	_reset_pool(audio)
	audio.play_at("boss_attack_telegraphed", Vector3(60.0, 0.0, 0.0), 0.0, 1.0, "SFX", "boss_telegraph")
	var p: AudioStreamPlayer3D = audio.spatial_slots()[0]["player"]
	_check("danger player disables extra 3D rolloff for stereo pan", p.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED)


func _test_warning_keeps_its_level(audio) -> void:
	var here: Vector3 = _game.player.shown_position()
	var player: AudioStreamPlayer3D = audio.spatial_slots()[0]["player"]
	var starts := {}
	for sound: String in ["leave_spot", "boss_telegraph"]:
		starts[sound] = [4.0, 60.0].map(func(gap: float) -> float:
			_reset_pool(audio)
			audio.play_at("threat_projectile", here + Vector3(gap, 0.0, 0.0), 0.0, 1.0, "SFX", sound, 2)
			return player.volume_db)
		if sound == "leave_spot":
			_check("a warning that keeps its level has no fade by the camera's distance", player.max_distance == 0.0 and player.attenuation_filter_db == 0.0,
				"%.0f m, %.0f dB" % [player.max_distance, player.attenuation_filter_db])
	_check("a warning that keeps its level starts as loud from 60 m as from 4 m", is_equal_approx(starts["leave_spot"][0], starts["leave_spot"][1]), str(starts["leave_spot"]))
	_check("another warning loses its 4 dB", is_equal_approx(starts["boss_telegraph"][0] - starts["boss_telegraph"][1], Audio.DANGER_FAR_DB), str(starts["boss_telegraph"]))
	for next: Array in [["boss_attack_telegraphed", "boss_telegraph"], ["destructible_shatter", "destructible_wood"]]:
		_reset_pool(audio)
		audio.play_at("threat_projectile", here, 0.0, 1.0, "SFX", "leave_spot", 2)
		_reset_pool(audio)
		audio.play_at(next[0], here, 0.0, 1.0, "SFX", next[1])
		if "--plant=stuck" in OS.get_cmdline_user_args():
			player.max_distance = 0.0
		_check("after a warning that keeps its level %s fades with distance as ever" % next[1],
			player.playing and player.max_distance == Audio.SPATIAL_MAX_M and player.attenuation_filter_db == Audio.SPATIAL_DULL_DB,
			"%.0f m, %.0f dB" % [player.max_distance, player.attenuation_filter_db])


# The engine's own fade runs from the camera to silence at SPATIAL_MAX_M. What a warning may lose by distance is the game's.
func _test_far_attack_is_heard(audio: Audio) -> void:
	var ball: PlayerBall = _game.player
	var here := ball.shown_position()
	var camera := root.get_camera_3d().global_position
	var player: AudioStreamPlayer3D = audio.spatial_slots()[0]["player"]
	for kind: String in EventKinds.THREAT_ROWS:
		var sound: String = EventKinds.THREAT_ROWS[kind]["sound"]
		if Audio.MixRows.keeps_level(sound):
			continue
		var heard: Array = [0.0, 40.0, 80.0, 110.0, 145.0].map(func(gap: float) -> float:
			_reset_pool(audio)
			var at := here + Vector3(gap, 0.0, 0.0)
			var _played: bool = audio.play_at(kind, at, 0.0, 1.0, "SFX", sound, 2)
			var left := 1.0 if player.max_distance == 0.0 else maxf(0.0, 1.0 - at.distance_to(camera) / player.max_distance)
			return player.volume_db + linear_to_db(maxf(left, 0.000001)))
		_check("%s is at most 4 dB softer from anywhere in the park" % sound, heard.all(func(db: float) -> bool: return db >= float(heard[0]) - Audio.DANGER_FAR_DB - 0.3),
			str(heard.map(func(db: float) -> float: return snappedf(db - float(heard[0]), 0.1))))


func _test_weather_beds_and_variants() -> void:
	WeatherAudio.reset_for_tests()
	var bundle := WeatherAudio.bake_bundle("monsoon_far_thunder")
	var bed: AudioStreamWAV = bundle.get("bed", null)
	var secs := float(bed.data.size() / 2) / float(bed.mix_rate) if bed != null else 0.0
	_check("monsoon plain bed is >= 24 s", secs >= 23.9, "%.2f s" % secs)
	var evts: Array = bundle.get("events", [])
	_check("monsoon thunder has >= 3 variants", evts.size() >= 3, "variants=%d" % evts.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var last := -1
	var repeated := false
	for i in 40:
		var nxt := WeatherAudio.pick_variant(rng, evts.size(), last)
		if nxt == last:
			repeated = true
		last = nxt
	_check("weather variants never repeat back-to-back", not repeated)


# A blow is heard from whoever dealt it, wherever the camera looks. One that costs nothing is a touch from there.
func _test_blow_from_its_side(audio) -> void:
	var run = _game.ctx.run
	var armour: bool = run.armor_mode
	run.armor_mode = false
	var ball: Vector3 = _game.player.shown_position()
	_cam.make_current()
	for yaw in [0.0, 2.0]:
		_cam.global_transform = Transform3D(Basis(Vector3.UP, yaw), ball + Vector3(0, 5, 9))
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			for case: Array in [[10.0, "hurt"], [4.0, "hurt_little"], [0.0, "blow_slid"]]:
				_reset_pool(audio)
				run.hp = run.max_hp
				var from: Vector3 = ball + _cam.global_basis * side * 0.8
				if case[0] > 0.0:
					run.damage(case[0], "test", {"from": from})
				else:
					_game.ctx.events.blow_glanced.emit(from)
				var placed: Array = audio.spatial_slots().filter(func(s): return s["playing"] and s["sound"] in ["hurt", "hurt_little", "blow_slid"])
				var heard: Vector3 = _cam.to_local(placed[0]["player"].global_position) if placed.size() == 1 else Vector3.ZERO
				_check("%s at yaw %.0f: a blow of %.0f is heard there, as %s" % [side, yaw, case[0], case[1]], placed.size() == 1 and placed[0]["sound"] == case[1]
					and heard.normalized().dot(side) > 0.99 and heard.length() < 6.0, "%d sounds, heard at %s" % [placed.size(), heard])
	_reset_pool(audio)
	var deflect: Callable = run.deflect_hook
	run.armor_mode = true
	run.deflect_hook = func(_source: String) -> bool: return true
	run.damage(4.0, "test", {"from": ball + _cam.global_basis * Vector3.LEFT * 0.8})
	run.deflect_hook = deflect
	run.armor_mode = false
	var ticks: Array = audio.spatial_slots().filter(func(s): return s["playing"] and s["sound"] == "armor_deflect")
	_check("a blow the armour takes whole ticks from its side too", ticks.size() == 1 and _cam.to_local(ticks[0]["player"].global_position).normalized().dot(Vector3.LEFT) > 0.99, str(ticks))
	_reset_pool(audio)
	run.hp = run.max_hp
	run.damage(10.0, "test")
	_check("a blow without a side still sounds, in the middle", audio.cue_log.any(func(c): return c[1] == "hurt" and c[2] == "now")
		and audio.spatial_slots().all(func(s): return not s["playing"] or s["sound"] != "hurt"), str(audio.cue_log))
	run.armor_mode = armour


# Ramming what will not give is heard where it happens: faster is louder and lower, and a slow touch is nothing.
# A mast that comes down is heard in the middle of where it lies, deeper than a crate of steel.
func _test_rail_fell(audio) -> void:
	_cam.make_current()
	var at: Vector3 = _cam.global_position + Vector3(0, 0, -8)
	_reset_pool(audio)
	_game.ctx.events.rail_fell.emit({"id": "test", "kind": "rail", "from": at + Vector3.LEFT * 12, "to": at + Vector3.RIGHT * 12, "width": 1.0, "floor": 14.0, "clear": false})
	var placed: Array = audio.spatial_slots().filter(func(s): return s["playing"] and s["sound"] in ["destructible_steel", "drop_thud"])
	_check("a fallen mast is heard as iron and ground, where it lies", placed.size() == 2
		and placed.all(func(s): return s["player"].global_position.is_equal_approx(at) and s["player"].pitch_scale < 0.8), str(placed))
	_reset_pool(audio)


# A machine that comes off what held it is heard there, and the two ways sound different. One that dies there is
# heard as a kill and not a second time.
func _test_hung_machine(audio) -> void:
	_cam.make_current()
	var at: Vector3 = _cam.global_position + Vector3(0, 0, -8)
	var heard := {}
	for how in ["torn", "let_go", "killed"]:
		_reset_pool(audio)
		_game.ctx.events.hung_machine_ended.emit("test", how, at)
		heard[how] = audio.spatial_slots().filter(func(s): return s["playing"] and s["player"].global_position.is_equal_approx(at)).map(func(s): return s["sound"])
	_check("a machine torn off or let go is heard where it was, each in its own way", heard == {"torn": ["zipline_snap"], "let_go": ["anchor_clunk"], "killed": []}, str(heard))
	_reset_pool(audio)


# A pack's call comes from the pack, and one call stands for the packs of its faction right behind it, but never for one
# that arrives close to the ball.
func _test_pack_calls(audio) -> void:
	_cam.make_current()
	_reset_pool(audio)
	var apart: float = audio.MixRows.PACK_CALL_APART_S
	var began: float = audio.clock
	var from := began + apart
	var ball: Vector3 = _game.player.shown_position()
	var near: Vector3 = ball + Vector3(audio.MixRows.PACK_CALL_NEAR_M - 1.0, 0, 0)
	var far: Vector3 = ball + Vector3(-audio.MixRows.PACK_CALL_NEAR_M - 1.0, 0, 0)
	var heard: Array = []
	for row in [["fleet", near, 0.0], ["fleet", far, apart - 0.1], ["swarm", far, apart - 0.1], ["fleet", far, apart + 0.1], ["fleet", far, 2.0 * apart], ["fleet", near, 2.0 * apart + 0.05]]:
		var before: int = audio.cue_log_total
		audio.clock = from + float(row[2])
		_game.ctx.events.pack_arrived.emit(row[0], row[1], ["chaser"])
		heard.append(audio.cues_since(before).filter(func(c): return c[0] == "pack_arrived").map(func(c): return c[2]))
	_check("outside a fight one pack call in %d s for each faction, and one more for a pack close to the ball" % apart, not audio.mix_state() in audio.MixRows.FIGHT_STATES
		and heard == [["now"], ["skip"], ["now"], ["now"], ["skip"], ["now"]], "%s: %s" % [audio.mix_state(), heard])
	var placed: Array = audio.spatial_slots().filter(func(s): return s["playing"] and s["sound"] == "fleet_motif").map(func(s): return s["player"].global_position)
	_check("each call comes from its pack", placed.size() == 3 and placed[0].is_equal_approx(near) and placed[1].is_equal_approx(far) and placed[2].is_equal_approx(near), str(placed))
	# The Reactor's call is also the tick of a vent that charges, and that is a warning: no call may hold it back.
	_reset_pool(audio)
	heard.clear()
	for step in ["vent", "pack", "vent", "vent", "pack"]:
		var before: int = audio.cue_log_total
		audio.clock += 1.0
		if step == "pack":
			_game.ctx.events.pack_arrived.emit("reactor", far, ["reactor"])
		else:
			_game.ctx.events.vent_charging.emit(far, 1.0)
		# The tick also makes room for itself, which is a line of its own in the log and no second sound.
		heard.append(audio.cues_since(before).filter(func(c): return c[0] in ["pack_arrived", "vent_charging"] and c[2] != "room").map(func(c): return [c[1], c[2]]))
	_check("only the Reactor's arrival waits, never its tick as a warning", heard.slice(0, 4).all(func(h): return h == [["reactor_tick", "now"]])
		and heard[4] == [["reactor_tick", "skip"]], str(heard))
	audio.engine.set_reactor_pedal(false)
	audio.clock = began
	_reset_pool(audio)


func _test_wear_trail(audio) -> void:
	_reset_pool(audio)
	_game.combat.wear_trail.patched.emit(Vector3.ZERO)
	var heard: Array = audio.cue_log.filter(func(c): return c[1] == "wear_sputter" and c[2] == "now")
	_check("each patch of worn scrap behind the ball sputters once", heard.size() == 1, str(audio.cue_log))
	_reset_pool(audio)


func _finish() -> void:
	_cam.queue_free()
	_game.free()
	print("spatial_audio_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
