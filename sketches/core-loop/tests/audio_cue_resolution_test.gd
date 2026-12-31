extends SceneTree

const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Roster := preload("res://src/combat/roster.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Rows := preload("res://src/presentation/rows.gd")
const Synth := preload("res://src/presentation/synth.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Callouts := preload("res://src/ui/callouts.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityState := preload("res://src/core/ability_state.gd")

# v2 W9, the ear: the running game plays W5's baked cues, resolved from the event, class
# and roster rows (SOUND-STORY sections 2, 3, 7 and 8; DESIGN-V2 section 11 ruling 3).
#   - Each class hears its own motif on the gauge release, the HUD's ready swell and a
#     break-free, from the class row's motif; the band takes the motif, not the class id.
#   - The Mind quotes the player's own class, once per adaptation.
#   - Each tool rings at its own pitch when it is back; the ultimate does not ring from the bar.
#   - Each hold kind sounds its own loop.
#   - The shop bell rings on a purchase; the reroll is the bench clank.
#   - Ancients never growl like the Fleet; each faction's pack arrives on its own cue.
#   - Moss's lines babble, non-silent, cached per line and key.
#   - A callout chimes as it appears.
# The cue log, not speakers.

const RELEASE := {"sable": "sable_arpeggio", "rivet": "rivet_hihat_roll", "kest": "kest_low_thump",
	"tarn": "tarn_latch_tear", "tally": "tally_balance_due", "cannon": "cannon_recall", "patch": "patch_splice_snap"}
const HOLDS := {"mag_pit": "hold_pit", "anchor_tether": "hold_tether", "air_net": "hold_net", "bola_wrap": "hold_bola",
	"gyro_drift": "hold_riser"}
const ARRIVALS := {"fleet": "fleet_motif", "reactor": "reactor_tick", "swarm": "swarm_lock", "mind": "mind_kest"}

class FakeCtx:
	extends RefCounted
	var events: Node
	var player = null
	var run = null
	var flow = null
	var spawner = null
	var calm = false

class FakeFlow:
	extends RefCounted
	func in_play() -> bool:
		return true

class FakeRun:
	extends RefCounted
	var run_time := 0.0

class FakeProfile:
	extends RefCounted
	var marks: Array = []
	func seen(id: String) -> bool:
		return id in marks
	func mark_seen(id: String) -> void:
		marks.append(id)

class FakePresentation:
	extends RefCounted
	var audio

class FakeGame:
	extends Node
	var events
	var flow
	var run
	var presentation

class FakeHud:
	extends Control
	var game

var _failures := 0
var _events
var _audio
var _game: FakeGame


func _initialize() -> void:
	_events = GameEvents.new()
	var ctx := FakeCtx.new()
	ctx.events = _events
	_audio = Audio.new()
	_audio.setup(ctx)
	_audio.bake_now()
	_game = FakeGame.new()
	_game.events = _events
	_game.flow = FakeFlow.new()
	_game.run = FakeRun.new()
	_game.presentation = FakePresentation.new()
	_game.presentation.audio = _audio
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	await _class_cues()
	_ready_notes()
	_holds()
	_station()
	await process_frame
	_arrivals()
	_babble()
	_callout()

	print("audio_cue_resolution_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	_audio.free()
	_events.free()
	quit(0 if _failures == 0 else 1)


func _class_cues() -> void:
	var heard: Array = []
	var ok := true
	for def in ClassDef.all():
		await process_frame
		var motif: String = def.motif
		# 2026-10-05 (alpha wave 16 cannon-look): every pilot has its own motif; no stand-in skip
		_events.run_started.emit(def.id)
		var band: String = _audio.engine.class_motif
		_events.gauge_released.emit(def.special_id, 1.0)
		var release := _last("gauge_released")
		var ready := _ready_swell()
		_events.hold_broken.emit("mag_pit", "jump")
		var broke := _last("hold_broken")
		_events.mind_adapted.emit("boost", "ab_boost")
		var quote := _last("mind_adapted")
		var telegraph: bool = _audio.play("threat", 0.0, 1.0, "SFX", "mind_" + motif)
		var candidates: Array = Rows.releases(motif)
		var mine: bool = band == motif and release == [RELEASE[motif], "now"] and ready == [motif + "_ready", "now"] \
			and broke == [motif + "_break", "now"] and quote == ["mind_" + motif, "now"] and not telegraph \
			and candidates == [RELEASE[motif]]
		ok = ok and mine
		heard.append("%s: band %s, release %s, ready %s, break %s, mind %s, telegraph quote again %s, release candidates %s"
			% [def.display_name, band, release, ready, broke, quote, telegraph, candidates])
	_check("each class hears its own motif", ok, "; ".join(heard))


# The HUD's ready swell, from the ability bar's own call site: a slot's cooldown ends.
func _ready_swell() -> Array:
	var hud := FakeHud.new()
	hud.game = _game
	var bar := AbilityBar.new()
	hud.add_child(bar)
	bar.update_slots([AbilitySlots.slot("overdrive_blast", "ab_rivet_special", "key_f", 0.4, 0, 1, "cooling")], Color.WHITE, "ring")
	bar.update_slots([AbilitySlots.slot("overdrive_blast", "ab_rivet_special", "key_f", 0.0, 1, 1, "ready")], Color.WHITE, "ring")
	hud.free()
	return _last("ability_ready")


# Each tool comes back alone: one ring, and no two on the same pitch.
func _ready_notes() -> void:
	var hud := FakeHud.new()
	hud.game = _game
	var bar := AbilityBar.new()
	hud.add_child(bar)
	var pitches := {}
	var audio: Audio = _audio
	for tool: String in [AbilityState.WEAPON, AbilityState.SPECIAL, AbilityState.LINE, AbilityState.SMASH, AbilityState.MOVEMENT, AbilityState.ULTIMATE]:
		audio.clear_sound_gap()
		var before := audio.cue_log_total
		for state: String in ["cooling", "ready"]:
			var entry := AbilitySlots.slot(tool, "ab_rivet_special", "key_f", 0.0, 1, 1, state)
			entry["slot"] = tool
			bar.update_slots([entry], Color.WHITE, "ring")
		for cue: Array in audio.cues_since(before):
			pitches[snappedf(cue[4], 0.001)] = tool
	hud.free()
	_check("each tool rings its own note, the ultimate none", pitches.size() == 5 and not AbilityState.ULTIMATE in pitches.values(), str(pitches))


func _holds() -> void:
	var ok := true
	var heard: Array = []
	for kind in HOLDS:
		_events.hold_started.emit(kind, Vector3.ZERO)
		var cue := _last("hold_started")
		ok = ok and cue == [HOLDS[kind], "now"]
		heard.append("%s -> %s" % [kind, cue])
	_check("each hold kind hears its own hold", ok, ", ".join(heard))


func _station() -> void:
	_audio.play("shop_bought", 0.0, 1.0, "UI")
	var bought := _last("shop_bought")
	_audio.play("shop_rerolled", 0.0, 1.0, "UI")
	var rerolled := _last("shop_rerolled")
	_check("station sounds play", bought == ["shop_bell", "now"] and rerolled == ["bench_clank", "now"],
		"a purchase rings %s; a reroll is %s" % [bought, rerolled])


func _arrivals() -> void:
	_events.run_started.emit("demolitions_caster")
	var growls: Array = []
	for kind in Roster.ANCIENTS + ["warden"]:
		var before: int = _audio.cue_log_total
		_events.enemy_spawned.emit(null, kind)
		for cue in _audio.cues_since(before):
			growls.append("%s: %s" % [kind, cue[1]])
	_events.enemy_spawned.emit(null, "chaser")
	var fleet := _last("enemy_spawned")
	var ok := growls.is_empty() and fleet == ["enemy_arrive", "now"]
	var heard: Array = []
	for faction in ARRIVALS:
		_events.pack_arrived.emit(faction, Vector3.ZERO, [])
		var cue := _last("pack_arrived")
		ok = ok and cue[0] == ARRIVALS[faction]
		heard.append("%s -> %s" % [faction, cue[0]])
	_check("ancients arrive in their own voice", ok,
		"ancient spawns made %s; a Fleet chaser growls %s; packs: %s" % [growls, fleet, ", ".join(heard)])


func _babble() -> void:
	var line: String = "Spillway valve holds steady. Line clear at the gate."
	var samples := SfxBank.babble(line, 1)
	var peak := 0.0
	for s in samples:
		peak = maxf(peak, absf(s))
	var seconds := samples.size() / float(SfxBank.RATE)
	_audio.speak("moss_beat", line, 1)
	var spoken := _last("moss_beat")
	var cached: int = _audio._babble.size()
	_audio.speak("moss_beat", line, 1)
	var again: int = _audio._babble.size()
	_audio.engine.key = 1
	_audio.speak("moss_beat", line, 1)
	var keyed: int = _audio._babble.size()
	_audio.engine.key = 0
	_check("Moss babbles", peak > 0.1 and seconds > 1.0 and spoken == ["babble", "now"] and again == cached and keyed == cached + 1,
		str([seconds, peak, spoken, cached, again, keyed]))


func _callout() -> void:
	var callouts := Callouts.new()
	callouts.game = _game
	callouts.profile = FakeProfile.new()
	root.add_child(callouts)
	callouts._show("callout_scrap")
	var cue := _last("callout_scrap")
	callouts.free()
	_check("a callout chimes as it appears", cue == ["callout_chime", "now"], "callout_scrap plays %s" % [cue])


# The last cue logged for a kind, as [sound, decision].
func _last(kind: String) -> Array:
	for i in range(_audio.cue_log.size() - 1, -1, -1):
		var cue: Array = _audio.cue_log[i]
		if cue[0] == kind:
			return [cue[1], cue[2]]
	return ["", "none"]


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
