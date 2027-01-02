extends SceneTree

const T := preload("res://tests/support/t.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")
const WavPeak := preload("res://tests/support/wav_peak.gd")
const Rows := preload("res://src/presentation/rows.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const JoltLayerAudio := preload("res://src/presentation/jolt_layer_audio.gd")

const PILOTS := ["sable", "rivet", "kest", "tarn", "tally", "cannon", "patch"]
const ACTIVES := [
	"active_cutting_torch", "active_glass_lance", "active_lift_pulse", "active_magnet_sling",
	"active_quake_knock", "active_scrap_rocket", "active_silo_battery", "active_slag_mortar",
]
const ELEMENT_ONSETS := {
	"frost": "ice_form",
	"galvanic": "zap_hum",
	"molten_slag": "slag_sizzle",
	"armor_plate": "armor_crack",
}

var _t := T.new("tom2_sound_foley_test")


static func _zcr_hz(buf: PackedFloat32Array) -> float:
	if buf.size() < 2:
		return 0.0
	var crossings := 0
	var prev := buf[0]
	for i in range(1, buf.size()):
		var cur := buf[i]
		if (prev <= 0.0 and cur > 0.0) or (prev >= 0.0 and cur < 0.0):
			crossings += 1
		prev = cur
	return 0.5 * float(crossings) * float(SfxBank.RATE) / float(buf.size())


static func _attack_ratio(buf: PackedFloat32Array) -> float:
	if buf.size() < 16:
		return 0.0
	var head_end := mini(buf.size(), Synth.seconds(0.08))
	var head := Synth.rms(buf.slice(0, head_end))
	var full := Synth.rms(buf)
	return head / maxf(full, 0.0001)


static func _signature(buf: PackedFloat32Array) -> Dictionary:
	return {
		"samples": buf.size(),
		"peak": Synth.peak(buf),
		"rms": Synth.rms(buf),
		"zcr_hz": _zcr_hz(buf),
		"attack_ratio": _attack_ratio(buf),
	}


static func _buffers_identical(a: PackedFloat32Array, b: PackedFloat32Array) -> bool:
	if a.size() != b.size():
		return false
	var step := maxi(1, a.size() / 256)
	for i in range(0, a.size(), step):
		if absf(a[i] - b[i]) > 0.0001:
			return false
	return true


static func validate_acoustic_set(renders: Dictionary) -> Array:
	var faults: Array = []
	var ids: Array = renders.keys()
	ids.sort()
	var sigs := {}
	for id in ids:
		var buf: PackedFloat32Array = renders[id]
		var sig := _signature(buf)
		sigs[id] = sig
		if buf.size() < 64 or float(sig["peak"]) < 0.1 or float(sig["rms"]) < 0.005:
			faults.append("%s: silent or degenerate (peak=%.4f rms=%.4f n=%d)" % [id, float(sig["peak"]), float(sig["rms"]), buf.size()])
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a_id := String(ids[i])
			var b_id := String(ids[j])
			var a_buf: PackedFloat32Array = renders[a_id]
			var b_buf: PackedFloat32Array = renders[b_id]
			if _buffers_identical(a_buf, b_buf):
				faults.append("%s and %s: duplicate waveform" % [a_id, b_id])
				continue
			var sa: Dictionary = sigs[a_id]
			var sb: Dictionary = sigs[b_id]
			var zcr_diff := absf(float(sa["zcr_hz"]) - float(sb["zcr_hz"]))
			var len_diff := absf(float(sa["samples"]) - float(sb["samples"])) / float(SfxBank.RATE)
			var env_diff := absf(float(sa["attack_ratio"]) - float(sb["attack_ratio"]))
			if zcr_diff < 12.0 and len_diff < 0.015 and env_diff < 0.03:
				faults.append("%s and %s: indistinguishable spectral/envelope profile" % [a_id, b_id])
	return faults


func _initialize() -> void:
	SfxBank.reset_for_tests()
	FoleyAudio.reset_for_tests()
	JoltLayerAudio.reset_for_tests()
	_check_patch_pilot()
	_check_actives()
	_check_projectile_vs_bat()
	_check_element_onsets()
	_check_world_foley()
	_check_planted_traps()
	SfxBank.reset_for_tests()
	FoleyAudio.reset_for_tests()
	JoltLayerAudio.reset_for_tests()
	quit(_t.verdict())


func _check_patch_pilot() -> void:
	var patch_cues := [
		"patch_splice_snap", "patch_ready", "patch_break", "mind_patch", "mind_wrong_patch",
		"near_miss_whip_patch", "pilot_unlocked_patch",
		"motif_accumulate_patch", "motif_line_patch", "motif_stinger_patch",
	]
	for id in patch_cues:
		_t.check("patch: %s has recipe and trim" % id, SfxBank.has_recipe(id) and SfxBank.plays_own(id))
		var wav := SfxBank.stream(id)
		_t.check("patch: %s bakes non-silent" % id, wav != null and WavPeak.of(wav) >= 0.1, id)
	for motif in ["patch", "line_splicer"]:
		_t.eq("patch (%s): class_motif resolves to patch_ready" % motif, Rows.resolve("class_motif", {"motif": motif}), "patch_ready")
		_t.eq("patch (%s): class_break resolves to patch_break" % motif, Rows.resolve("class_break", {"motif": motif}), "patch_break")
		_t.eq("patch (%s): motif_release resolves to patch_splice_snap" % motif, Rows.resolve("motif_release", {"motif": motif}), "patch_splice_snap")
		_t.eq("patch (%s): motif_accumulate resolves" % motif, Rows.resolve("motif_accumulate", {"motif": motif}), "motif_accumulate_patch")
		_t.eq("patch (%s): motif_line resolves" % motif, Rows.resolve("motif_line", {"motif": motif}), "motif_line_patch")
		_t.eq("patch (%s): motif_stinger resolves" % motif, Rows.resolve("motif_stinger", {"motif": motif}), "motif_stinger_patch")
	_t.check("patch: caller voice registered and non-silent", SfxBank.CALLERS.has("patch") and Synth.peak(SfxBank.samples(SfxBank.say_id("patch", "Splice holds."))) >= 0.1)
	_t.check("patch: MixRows preserves motif voice/gap budgets", MixRows.VOICE_LIMIT.get("motif_accumulate_patch", 0) == 1 and MixRows.MIN_GAP_MS.get("mind_patch", 0) == 600 and MixRows.MIN_GAP_MS.get("motif_line_patch", 0) == 60)

	var ready_set := {}
	var break_set := {}
	var mind_set := {}
	var whip_set := {}
	var release_set := {}
	for p in PILOTS:
		ready_set[p + "_ready"] = SfxBank.samples(p + "_ready")
		break_set[p + "_break"] = SfxBank.samples(p + "_break")
		mind_set["mind_" + p] = SfxBank.samples("mind_" + p)
		whip_set["near_miss_whip_" + p] = SfxBank.samples("near_miss_whip_" + p)
		var rel := Rows.release_of(p)
		_t.check("pilot %s has one release cue" % p, rel != "", p)
		release_set[rel] = SfxBank.samples(rel)
	_t.eq("all 7 pilots ready cues distinct", validate_acoustic_set(ready_set), [])
	_t.eq("all 7 pilots break cues distinct", validate_acoustic_set(break_set), [])
	_t.eq("all 7 pilots mind cues distinct", validate_acoustic_set(mind_set), [])
	_t.eq("all 7 pilots near-miss whip cues distinct", validate_acoustic_set(whip_set), [])
	_t.eq("all 7 pilots release cues distinct", validate_acoustic_set(release_set), [])


func _check_actives() -> void:
	var renders := {}
	for id in ACTIVES:
		_t.check("active: %s has recipe and trim" % id, SfxBank.has_recipe(id) and SfxBank.TRIM_DB.has(id))
		renders[id] = SfxBank.samples(id)
	_t.eq("all 8 pilot active abilities have distinct non-silent recipes", validate_acoustic_set(renders), [])


func _check_projectile_vs_bat() -> void:
	var whistle := SfxBank.samples("threat_whistle")
	var clang := SfxBank.samples("bat_return_clang")
	var clank := SfxBank.samples("clank")
	var snap := SfxBank.samples("rebound_spring_snap")
	_t.check("bat_return_clang has recipe, trim, and mix limits", SfxBank.has_recipe("bat_return_clang") and SfxBank.TRIM_DB.has("bat_return_clang") and MixRows.VOICE_LIMIT.has("bat_return_clang") and MixRows.MIN_GAP_MS.has("bat_return_clang"))
	var sig_w := _signature(whistle)
	var sig_c := _signature(clang)
	_t.check("projectile whistle vs bat-back clang have distinct spectral/envelope contrast",
		not _buffers_identical(whistle, clang) and float(sig_c["zcr_hz"]) != float(sig_w["zcr_hz"]) and float(sig_c["attack_ratio"]) > float(sig_w["attack_ratio"]),
		"whistle=%s clang=%s" % [str(sig_w), str(sig_c)])
	_t.eq("projectile and deflection cues are all distinct", validate_acoustic_set({
		"threat_whistle": whistle,
		"bat_return_clang": clang,
		"clank": clank,
		"rebound_spring_snap": snap,
	}), [])


func _check_element_onsets() -> void:
	var renders := {}
	for behaviour in ELEMENT_ONSETS:
		var want := String(ELEMENT_ONSETS[behaviour])
		_t.eq("element_sound(%s)" % behaviour, Rows.element_sound(behaviour), want)
		_t.check("element cue %s has recipe and trim" % want, SfxBank.has_recipe(want) and SfxBank.TRIM_DB.has(want))
		renders[want] = SfxBank.samples(want)
	_t.eq("elemental status onsets (frost, galvanic, molten slag, armor crack) are distinct", validate_acoustic_set(renders), [])


func _check_world_foley() -> void:
	var renders := {}
	var tunes := {}
	for world: int in [1, 2, 3, 4]:
		tunes[SfxBank.world_stinger(world)] = SfxBank.samples(SfxBank.world_stinger(world))
		var _likes := _t.eq("a gate and a lift of world %d sound like it" % world, _gate_and_lift({"world": world}), ["foley_w%d_gate" % world, "foley_w%d_contraption" % world])
		for id in _gate_and_lift({"world": world}):
			var _mixed := _t.eq("%s stands in a fight where the clank does: its part, down in a crowd, one voice, a gap" % id,
				[MixRows.fight_part("world_fact", id), id in MixRows.CROWD_SOUNDS, MixRows.VOICE_LIMIT.get(id), MixRows.MIN_GAP_MS.has(id)],
				[MixRows.fight_part("world_fact", "clank"), true, 1, true])
		for kind in FoleyAudio.WORLD_FOLEY_KINDS:
			var id := FoleyAudio.world_foley_id(world, kind)
			_t.check("world foley %s has recipe and trim" % id, SfxBank.has_recipe(id) and SfxBank.TRIM_DB.has(id))
			var wav := FoleyAudio.world_foley_stream(world, kind)
			_t.check("world foley %s streams non-silent" % id, wav != null and WavPeak.of(wav) >= 0.1)
			renders[id] = SfxBank.samples(id)
	var _own := _t.eq("each of 4 worlds has its own valve, gate and contraption", renders.size(), 12)
	_t.eq("all 12 valve/gate/contraption foley cues are distinct", validate_acoustic_set(renders), [])
	var _greeted := _t.eq("each of 4 worlds has its own arrival tune", tunes.size(), 4)
	var _apart := _t.eq("all 4 arrival tunes are distinct", validate_acoustic_set(tunes), [])
	var _clanks := _t.eq("with no world they clank", _gate_and_lift({"world": 0}) + _gate_and_lift({}), ["clank", "clank", "clank", "clank"])


func _gate_and_lift(context: Dictionary) -> Array[String]:
	return [Rows.sound("gate_unbarred", context), Rows.sound("lift_weighed", context)]


func _check_planted_traps() -> void:
	var silent := PackedFloat32Array()
	silent.resize(Synth.seconds(0.25))
	var silent_faults := validate_acoustic_set({"good": SfxBank.samples("bat_return_clang"), "planted_silent": silent})
	_t.check("planted silent trap caught", silent_faults.any(func(f): return String(f).contains("silent")), str(silent_faults))

	var dup_buf := SfxBank.samples("active_magnet_sling")
	var dup_faults := validate_acoustic_set({"active_magnet_sling": dup_buf, "active_slag_mortar": dup_buf})
	_t.check("planted duplicate-recipe trap caught", dup_faults.any(func(f): return String(f).contains("duplicate")), str(dup_faults))
