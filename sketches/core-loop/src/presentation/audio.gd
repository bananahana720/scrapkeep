extends Node

const AbilityState := preload("res://src/core/ability_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const TableRules := preload("res://src/world/table_rules.gd")
const OwnJobs := preload("res://src/core/own_jobs.gd")
const Activities := preload("res://src/world/activities.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Rows := preload("res://src/presentation/rows.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Synth := preload("res://src/presentation/synth.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const DullHit := preload("res://src/presentation/dull_hit.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const WarningQueue := preload("res://src/presentation/warning_queue.gd")
const Again := preload("res://src/presentation/again.gd")
const BossBreath := preload("res://src/presentation/boss_breath.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const WardenMusic := preload("res://src/presentation/warden_music.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Streak := preload("res://src/presentation/streak.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Thunder := preload("res://src/core/thunder.gd")
const ChainTune := preload("res://src/presentation/chain_tune.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Redline := preload("res://src/combat/redline.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Interactables := preload("res://src/world/interactables.gd")
const Companion := preload("res://src/core/companion.gd")
const SpillwayStory := preload("res://src/presentation/spillway_story.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneEar := preload("res://src/presentation/tune_ear.gd")
const SetDirector := preload("res://src/presentation/set_director.gd")
const SkillSounds := preload("res://src/presentation/skill_sounds.gd")
const DeckMoves := preload("res://src/presentation/deck_moves.gd")
const DeckFx := preload("res://src/presentation/deck_fx.gd")
const MusicArbiter := preload("res://src/presentation/music_arbiter.gd")
const MelodyLease := preload("res://src/presentation/melody_lease.gd")
const SfxBudget := preload("res://src/presentation/sfx_budget.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const HurtDull := preload("res://src/presentation/hurt_dull.gd")
const CHIRP_COOLDOWN := 0.75
const CHIRP_LOG_CAP := 256
const LOG_CAP := 2048
const SpecialAudio := preload("res://src/presentation/special_audio.gd")
const LandingTimes := preload("res://src/presentation/landing_times.gd")
const MenuSounds := preload("res://src/presentation/menu_sounds.gd")
var _menu_sounds := MenuSounds.new()
var _specials := {}
const PhaseMusic := preload("res://src/presentation/phase_music.gd")
var pack_available: Callable = PhaseMusic.available
var _phase_music_done := 0
# The packs (by manifest) whose written build has played in this fight attempt, and whether the
# attempt is a retry.
var _builds_played := {}
var _retry_attempt := false
var _stage_now := 0
var _champions := {}
var _champion_hyped := false
var _champion_euro := {}
const TuneMoments := preload("res://src/presentation/tune_moments.gd")
const WeatherAudio := preload("res://src/presentation/weather_audio.gd")
var tune_available: Callable = TuneMoments.available
var title_available: Callable = func(row: String) -> bool: return MusicRows.pack_on_disk(MusicRows.resolve(row)["ace_manifest"])
var _moments: Array = []
var _moment_seq := 0
var _moment_playing := ""
var _remixes := {}
var _remix_rng := RandomNumberGenerator.new()
var _warden_engaged := false
var _warden_fighting := false
var _warden_release: AceSequencer
var _roam := false
var _contract_par := false
var _in_pocket := false
var specials_heard: Array = []

const SPIN_ENERGY := [0.15, 0.5, 0.9]

signal tune_heard(id: String)
signal radio_yielded(reason: String)


const BUSES := MixRows.BUS_DB
const GEN_BUFFER := float(Harmony.BAR) / Harmony.RATE
const PLAY_AHEAD := nearest_po2(int(Harmony.RATE * 0.1)) - 1
const POLYPHONY := 32
# A voice on a lane carries its lane above the id its own player gave it.
const LANE_SHIFT := 48
const VOICE_LIMIT := SfxBank.VOICE_LIMIT
const MIN_GAP_MS := SfxBank.MIN_GAP_MS
const PRIORITY_DB := [-6.0, -3.0, 0.0, 0.0]
signal hit_on_beat(enemy: Node3D, kind: String)
# A blow took a phase off a Warden and the band drops again: how many seconds from now its first beat is heard.
# Once for each phase. A second phase that falls before the band is back sends a new time, and the earlier one no longer holds.
signal band_returns(in_s: float)
const ONBEAT_WINDOW_S := 0.08
const ONBEAT_SOUND := "onbeat_clap"
const ONBEAT_DB := -8.0
var beat_offset_hook := Callable()
const HOOK_BEAT_S := 60.0 / 129.0
var _onbeat_at := -(1 << 40)
signal skill_on_beat(kind: String, big: bool)
const SKILL_ANSWER_NOTES := 2
var _skill_answer_at := -(1 << 40)
const KILL_COMBO_WINDOW_MS := 1500
const ARMOR_SHED_BIG_FROM := 150.0
const ARMOR_SHED_FULL := 250.0
const MENU_STATES := ["title", "class_select", "summary", "dead"]
const WEAPON_PITCH := {"arc_caster": -3.0, "rapid_laser": 4.0, "claw_sweep": -5.0, "cannon_lane": -7.0,
	"gather_plate": 2.0, "link_clips": 3.0, "balance_due": 5.0}
const VOLUME_STEP := 0.1
const VAULT_KILL_SOUND := "vault_drop"

const LOCK_TICK_GAP := 0.25
const FAIL_GAP := 0.25
const DRY_TICK_GAP := 0.1
const CHAIN_STEPS := 5
const CHAIN_BITE_HOLD_S := 0.25
const CAUSE_RESOLVE_GAP := 4.0
const NOTE_SPACING := 0.14
const HUM_STATES := ["latched_world", "latched_body", "smash_committed"]
const HUM_FAR := 45.0
const HUM_NEAR := 3.0
const HUM_DB := 0.0
const THREAT_RELEASE := {"threat_lane": "threat_tear"}
const REV_SOUND := "stop_rev"
const LET_GO_SOUND := "anchor_clunk"
const BLASTS := ["bomb_blast_1", "bomb_blast_2", "bomb_blast_3"]
const BLOWS_TAKEN := ["blow_taken_1", "blow_taken_2"]
const REV_SECONDS := SfxBank.REV_SECONDS
const DANGER_SOUNDS := SfxBank.DANGER_SOUNDS
const LANDING_FALLBACK_MS := 2000
const LAUNCH_BUILD_SECONDS := 1.6
# A park left under shut spray for a boss's: the park's sting comes at once, and these as the view opens, this long after
# the ball has changed place: the roar once the sting's tail has died down, the boss's own sound on the next quarter of a
# beat from its time.
const OPENING_S := {"launched": 0.42, "boss_arena_entered": 0.53, "bay_jukebox": 1.1}
const OPENING_APART_S := 0.1
const OPENING_SHUT_S := 0.5
const KEYED_SOUNDS := SfxBank.KEYED_SOUNDS
const KEST_SOUNDS := SfxBank.KEST_SOUNDS
const LINE_CLAW_DRAG := {"sound": "line_claw_drag", "ratchet": "clank", "motif": "tarn", "step_seconds": 0.1}
const RIVET_LINE := {"punch": "rivet_line_punch", "arrive": "rivet_line_arrive", "motif": "rivet", "roll_step": 0.0625}
const POSTURE_QUARTER := 25.0
const GUARD_CRITICAL := 85.0
const GUARD_CRITICAL_REARM := 60.0
const BEACON_OPEN_DB := -4.0
const POSTURE_PHRASE := 0
const SHATTER_LOW := "chunk_low"
const EVENT_SECONDS := {"hold_the_relay": 18.0, "surge_run": 22.0, "scrap_stampede": 16.0}

const CHARACTER_KINDS := ["enemy_rebounded", "enemy_pinned", "vault_kicked", "gauge_charging", "gauge_released",
	"gauge_cancelled", "sprint_started", "cc_ignored", "cloak_started", "cloak_broken", "sticky_detonated",
	"rocket_jumped", "blink_used", "arc_slammed", "skid_smashed", "demo_slammed", "tree_picked"]
const ENEMY_KINDS := ["hold_broken", "hold_ended", "tenacity_gained",
	"shield_vaulted", "swarm_scattered", "mind_adapted", "weak_point_opened", "enemy_ringed_out"]

var ctx
var _posture_seen := {}
var _guard_steps := {}
var _guard_warned := {}
var _warden_charging := false
var _air_loud := 1.0
var _unwarned := {}
var engine: MusicEngine
var ace: AceSequencer
var ace_manifest := ""
const TITLE_ROTATION := ["title-a", "title"]
var _title_visits := 0
var _last_run_won := false
var _title_bed := "title-a"
var _camp_activities := {}
var title_row := "title"
var _on_title := false
const WON_SUMMARY_ROW := "summary"
var camp_open := false
var _ace_row_manifest := ""
var _ace_from := ""
var _render_from := -1
var ace_missing := ""
var _ace_failed := false
var _ace_verified_key := ""
var _ace_verified_ok := false
var _ace_task := -1
var _ace_slot: Array = []
var _ace_loaded_from := ""
var _ring_capacity := 0
var _output_delay := 0
# Godot headless Dummy audio driver pulls 4096 frames per period.
var queue_target := AceSequencer.QUEUE_TARGET
var _skips_seen := 0
var _ace_pumped_usec := 0
var _last_pump_usec := 0
var _ace_gap_usec := 0
var _park_held := false
const UNMUTE_RAMP := AceSequencer.STOP_RAMP
var _unmute_at := -1
var _ace_flight := false
var _handover_at := -1
var _release_answered := false
var _ace_arrival_stage := 0
var _ace_arrival_at := -1
# Where the last landing's drop was put. Only the band that waits for that drop takes over from a landing.
var _landing_at := -1
var _band_fade_start := -1
var _character_wired := {}
var _optional_listeners := {}
var _motif := ""
var _babble := {}
# Serialized because GDScript lazy operator cache is not thread-safe on concurrent cold calls.
var _babble_job := {}
var _babble_queue: Array = []
var _babble_asked := {}
var sound_ready := false
var _pitch_rng := RandomNumberGenerator.new()
var cue_log: Array = []
var _sound_priority := {}
# Whether a shot caused the sound when it was last started, and whether one made the last strike.
var _sound_by_shot := {}
var _struck_by_shot := false
var cue_log_total: int = 0
var cue_log_cap: int = LOG_CAP
var last_play_frame := -1
var _logged_pitch := -1.0
var _last_start_ok := true
var chirp_log: Array = []
var _chirp_last := {}
var volumes := {"Music": 0.8, "SFX": 1.0, "UI": 1.0}
var muted := false
var master_volume := 1.0
# False on Godot Dummy audio driver; quitting right after freeing a playing player leaks playback.
var live_output := true
var bakes_ahead := true

const ACE_STEM_BUSES := {"drums": "AceDrums", "bass": "AceBass", "other": "AceOther"}
const MUSIC_LIMITER_CEILING_DB := -0.5

var _music_player: AudioStreamPlayer
var _stinger_player: AudioStreamPlayer
var _music_pb: AudioStreamGeneratorPlayback
var _stinger_pb: AudioStreamGeneratorPlayback
var _ace_players := {}
var _ace_player_db := {}
var _ace_player_pool := {"drums": [], "bass": [], "other": []}
var _ace_lpf_state := {}
var _ace_shots_player: AudioStreamPlayer
var _ace_shots_pb: AudioStreamPlaybackPolyphonic
var _ace_shot_voices := {}
# The device time the live path counts its frames from, and the frames it has rendered since; the
# time is -1 until the live path anchors it.
var _ace_native_usec := -1
var _ace_native_frames := 0
# A test's stand-in for the audio device's clock, in microseconds; -1 when a real device plays.
var _stand_in_usec := -1
var _ace_stinger_primed := false
var _ace_landmark_primed := false
var _sfx: AudioStreamPlaybackPolyphonic
var lane_hums := {}
var _ui: AudioStreamPlaybackPolyphonic
var _sfx_player: AudioStreamPlayer
# By lane, in the order of MixRows.LANES: the players and what they play.
var _lane_players: Array[AudioStreamPlayer] = []
var _lanes: Array[AudioStreamPlaybackPolyphonic] = []
var _spatial_pool: Array[AudioStreamPlayer3D] = []
var _spatial_slots: Array[Dictionary] = []
var _spatial_roomed := {}
var _last_spatial_handle := {}
var _warnings := WarningQueue.new()
var _again := Again.new()
# What the last admitted sound is worth as a repeat (again.gd).
var _told := {"plays": true, "db": 0.0, "pitch": 1.0}
# Held voices on their way out: {speaker, slot, seq, left}.
var _releasing: Array[Dictionary] = []
const RELEASE_S := 0.06
const RELEASE_DB_S := 700.0
# An attack that is called off fades. One that strikes ends its warning at once, and that cut says so.
const CALLED_OFF_S := 0.1
var _spatial_seq := 0
var allow_spatial_without_live_output := false
var _weather_bed_player: AudioStreamPlayer
var _weather_event_pool: Array[AudioStreamPlayer3D] = []
var _weather_event_cursor := 0
var _weather_bed_id := ""
var _weather_base_bed := ""
var _weather_share := 1.0
var _weather_pitch := 1.0
var _weather_bed_target := 0.0
var _weather_bed_gain := 0.0
var _weather_bake_tasks := {}
var _weather_pending_bed := ""
var _weather_event_timer := 0.0
var _weather_last_variant := -1
var _weather_rng := RandomNumberGenerator.new()
var _hardware: Dictionary[String, AudioStreamPlayer3D] = {}
var _ui_player: AudioStreamPlayer
var _voices := {}
var _sfx_budget := SfxBudget.new()
var _melody_lease := MelodyLease.new()
var music_dsp := MusicDsp.new()
var hurt_dull := HurtDull.new()
# How far a tube shuts the ball in, 0 to 1 (tube_sound.gd).
var closed_in := 0.0
var _boss_arena_track := ""
var _last_start := {}
var clock := 0.0
var hum_on := false
var _line_was := ""
var hum_pitch := 1.0
var _chain_bite_ms := -100000.0
const STREAK_LAND_RUNG := 2
const STREAK_BAR_RUNG := 5
const STREAK_VOICE := "bell"
const STREAK_BODY := "keys"
const CHAIN_CRASH := "chain_crash"
const HOME_TRIAD := [62, 65, 69]
const DUNK_VOICE := "mallet"
const DUNK_STORED_MIDI := 81
const DUNK_SPENT_MIDI := 74
const DEATH_FALL := [56, 53, 50]
const DEATH_FALL_VOICE := "brass"
const SET_CHIME := [77, 81, 86]
const SET_CHIME_VOICES := {"arc": "clav", "frost": "bell"}
const SET_CHIME_DONE_VOICE := "beep"
const SET_CHIME_LEAD_S := 0.12
const SET_CHIME_DUCK := 0.6
const PILOT_QUOTE_BARS := 8
# Above this a line is said short: the ear belongs to the ball.
const CALL_ROLL_MPS := 6.0
const CALL_LEAD_S := 0.3
const CALL_DUCK := 0.6
var _calling := ""
var _streak_landed_ms := -100000
var _summary_due := -1
var _grid_key := ""
var _warm_grid_pending: Array[String] = []
var _hum_voice := -1
var _hum_lane: AudioStreamPlaybackPolyphonic
var _gates := {}
var _fired_this_run := {}
var _notes: Array = []
var _opening: Array = []
var _shut_until := -1.0
var scrap_streak := Streak.for_kind("scrap_collected")
var cog_streak := Streak.for_kind("cogs_collected")
var kill_streak := Streak.for_kind("enemy_killed")
var reclaim_streak := Streak.for_kind("armor_reclaim")
var _hull_seen := 0.0
var _shed_heard := false
var _beacon_rung := -1
var _gates_announced := false
var _heft_class := 1
var _unseal_ms := -100000
var _boss_phase := 1
var _weak_combo := 0
var _launch_armed := false
var _landing_theme := -1
var _entered_ms := -1
var _launch_stage := false
var drop_log: Array = []
var _ult_lift := false
var _ult_armed := false
const ULT_BAND_BACK := ["recall", "bail"]
const STAGE_BAND_MODES := ["level", "warden"]
var _ult_took_band := false
var _pressure := 0.0
var parameter_threat_weights := Vector2(0.8, 0.2)
var parameter_threat_range := 48.0
var _parameter_graph
var _parameter_map := ""
var _parameter_run := ""
var _parameter_armour_peak := 100.0
var _parameter_armour_built := false
var _parameter_armour_entered := false
var _parameter_armour_arena_entered := false
var _rival: Node3D
var _miniboss: Node3D
var _park_cues := {}
var _park_transport_snapshot := {}
var park_cue_late: Array[Dictionary] = []
var out_music := PackedVector2Array()

var _event_id := ""
var _event_started_ms := -1
var _event_progress_live := false
var _chase_lead0 := -1.0
var _weak_last := -100000
var _flow_queue: Array = []
var _overlay: Label
var _overlay_until := 0
var _virtual_usec := 0.0
var _by_steps := false
var _ear := TuneEar.new()
var _pack_ear := TuneEar.new()
var spinning := ""
# The packs the boss record on the jukebox plays in turn, and which of them plays.
var _spin_side: Array = []
var _spin_part := 0
var spin_detent := 2
var _spin_restore := Callable()
var _spin_replaced := false
var radio_hold := ""
var radio_pinned := false
var radio_silenced := false
var stillness := false
var _radio_args := []
var _radio_respin_due := false
var radio_finale := false
var _radio_boss := []

# What starts a pack, for its written build: any other start, a fight's opening arriving (a boss
# arena entered, a miniboss's tune at its spawn, a Champion joining), a harder phase arriving, a
# jukebox record put on (which plays its build every time, not once a fight attempt).
const _START_OTHER := 0
const _START_OPENING := 1
const _START_PHASE := 2
const _START_RECORD := 3

# How long before a part of a boss record ends the next one is put on, in samples.
const _SPIN_PART_AHEAD := 2 * Harmony.RATE

const _BAND_NONE := 0
const _BAND_STAGE := 1
const _BAND_FULL := 2

static var _bake_task := -1
static var _bake_workers := 0
static var _bake_prepared := false
static var _baked := false
static var _rest_task := -1
static var _opening_task := -1
static var _band_scope := _BAND_NONE
static var _band_want := _BAND_NONE


static func reset_for_tests() -> void:
	TuneMoments.reset_for_tests()
	PhaseMusic.reset_for_tests()
	MusicCredit.reset_for_tests()
	_reset_bakes()
	_baked = false
	_bake_workers = 0
	_bake_prepared = false
	_band_scope = _BAND_NONE
	_band_want = _BAND_NONE
	SkillSounds.reset_for_tests()
	SfxBank.reset_voice_sidecar()


func _init() -> void:
	_pitch_rng.seed = 0xA0D10


func _log_cue(entry: Array) -> void:
	cue_log_total += 1
	if cue_log_cap > 0:
		while cue_log.size() >= cue_log_cap:
			cue_log.pop_front()
	cue_log.push_back(entry)


func cues_since(mark: int) -> Array:
	var dropped := cue_log_total - cue_log.size()
	return cue_log.slice(maxi(mark - dropped, 0))


func reset_cue_log() -> void:
	cue_log.clear()
	cue_log_total = 0


## The lane of a cue: "warn", "hits", "shots" or "rest" (mix_rows.gd LANES), by the cause the sound was last started with.
func cue_lane(kind: String, sound: String) -> String:
	var lane := _lane_of(kind, sound)
	return "rest" if lane == "" else lane


## The priority the sound was last started with; before any start, that of the event kind.
func cue_priority(kind: String, sound: String) -> int:
	return int(_sound_priority.get(sound, _effective_priority(kind)))


func _lane_of(kind: String, sound: String) -> String:
	var shot: bool = (kind.begins_with("shot_") or _sound_by_shot.get(sound, false)) and fight_mix().has("shots")
	return MixRows.lane_of(sound, _is_telegraph(kind, sound) or sound.ends_with("_tell"), shot)


func _voices_of(id: int) -> AudioStreamPlaybackPolyphonic:
	var lane := id >> LANE_SHIFT
	return _sfx if lane == 0 else _lanes[lane - 1]


func _voice_live(id: int) -> bool:
	if id < 0 or _sfx == null:
		return false
	return _voices_of(id).is_stream_playing(id & ((1 << LANE_SHIFT) - 1))


func _voice_level(id: int, db: float) -> void:
	_voices_of(id).set_stream_volume(id & ((1 << LANE_SHIFT) - 1), db)


func _voice_halt(id: int) -> void:
	_voices_of(id).stop_stream(id & ((1 << LANE_SHIFT) - 1))


func _log_drop(entry: Array) -> void:
	if drop_log.size() >= LOG_CAP:
		drop_log.pop_front()
	drop_log.push_back(entry)


func _drawn_with_workers() -> bool:
	return bakes_ahead_on(AudioServer.get_driver_name(), AppShell.headless())


static func bakes_ahead_on(audio_driver: String, headless: bool) -> bool:
	return audio_driver != "Dummy" or not headless


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Audio"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	live_output = AudioServer.get_driver_name() != "Dummy" or not Engine.get_write_movie_path().is_empty()
	bakes_ahead = _drawn_with_workers()
	engine = MusicEngine.new()
	engine.warm_stingers = bakes_ahead
	skill_sounds.ahead = bakes_ahead
	if ctx.has_method("aim_forward"):
		engine.set_parameter_source(sample_run_parameters)
		engine.parameter_commit.connect(_commit_band_parameters)
	_music_player = _generator_player("Music", "MusicStream")
	_stinger_player = _generator_player(MusicDsp.STINGER_BUS, "StingerStream")
	_ace_shots_player = _poly_player("Music", "AceShots")
	_sfx_player = _poly_player(MixRows.lane_bus(""), "SfxVoices")
	_lane_players.clear()
	for lane in MixRows.LANES:
		var bus: String = MixRows.LANES[lane]["bus"]
		_lane_players.append(_poly_player(bus, bus + "Voices"))
	_ui_player = _poly_player("UI", "UiVoices")
	_make_overlay()
	_configure_voice_from_args()
	_connect_all(ctx.events)
	if ctx.get("deep_beat") != null:
		ctx.deep_beat.next_beat = next_beat
	var game: Object = ctx
	if game.get("on_beat"):
		MusicBeat.heard = beat_now
	_wire_rail()
	ace_manifest = MusicRows.resolve(title_now())["ace_manifest"]
	_ace_row_manifest = ace_manifest
	# A replay's radio meter follows the music sample clock from the first frame.
	if SimClock.ticks and ctx.dev:
		bake_now()
	else:
		_start_bake()
	_start_ace_load()
	read_ace_ahead(_music_row(1)["ace_manifest"])
	_flow_queue.append(["idle"])


static func sound_ids() -> Array:
	return _sound_ids()


static func _sound_ids() -> Array:
	var ids: Array = Rows.sound_ids()
	for kind in EventKinds.THREAT_ROWS:
		ids.append(EventKinds.THREAT_ROWS[kind]["sound"])
	for extra in ["womp", "build_riser", "vault_rise", "vault_drop", "synergy_hit"]:
		if not ids.has(extra):
			ids.append(extra)
	for id in SfxBank.TRIM_DB:
		if not id in ids:
			ids.append(id)
	for id in SfxBank.motif_cue_ids():
		if not id in ids:
			ids.append(id)
	for id in SfxBank.EVENT_CUES:
		if not id in ids:
			ids.append(id)
	for id in SpillwayStory.sting_ids():
		if not id in ids:
			ids.append(id)
	for midi in SfxBank.break_midis(POSTURE_PHRASE):
		ids.append(SfxBank.cause_note_id(midi))
	for cause in EventKinds.CAUSE_ROWS:
		for note in EventKinds.cause_motif(cause):
			var id := SfxBank.cause_note_id(Harmony.note_midi(String(note)))
			if not id in ids:
				ids.append(id)
	for id in _home_landing_ids():
		ids.append(id)
	for class_id in Harmony.CLASS_MOTIFS:
		var whip := SfxBank.whip_notes(class_id)
		for midi in [whip[1], whip[2]]:
			if not SfxBank.grid_note_id(whip[0], midi) in ids:
				ids.append(SfxBank.grid_note_id(whip[0], midi))
	for midi in [DUNK_STORED_MIDI, DUNK_SPENT_MIDI]:
		ids.append(SfxBank.grid_note_id(DUNK_VOICE, midi))
	for class_id: String in Harmony.CLASS_MOTIFS:
		for midi in ChainTune.notes(class_id):
			if not SfxBank.grid_note_id(ChainTune.SOLO, midi) in ids:
				ids.append(SfxBank.grid_note_id(ChainTune.SOLO, midi))
	for midi in DEATH_FALL:
		ids.append(SfxBank.grid_note_id(DEATH_FALL_VOICE, midi))
	return ids


static func _home_landing_ids() -> Array:
	var ids: Array = []
	var cap := int(EventKinds.juice("enemy_killed").get("chain_cap", 9))
	for rung in range(STREAK_LAND_RUNG, cap + 1):
		for id in _landing_ids(rung, HOME_TRIAD):
			if not id in ids:
				ids.append(id)
	return ids


static func _landing_ids(rung: int, tones: Array) -> Array:
	var last: int = SfxBank.KILL_POP_MIDI + Harmony.pentatonic_step(rung)
	var land := Harmony.tone_below(last, tones)
	var ids: Array = [SfxBank.grid_note_id(STREAK_VOICE, land), SfxBank.grid_note_id(STREAK_BODY, land - 12)]
	if rung >= STREAK_BAR_RUNG:
		ids.append(SfxBank.grid_note_id(STREAK_VOICE, last))
	return ids


static func _bake_one(index: int, jobs: Array[Callable], is_bank := false) -> void:
	if not SfxBank.bake_cancel and (not is_bank or _bake_workers > 0):
		OwnJobs.run(jobs[index])


func _start_bake(force_parallel := false) -> void:
	var workers := 4 if bakes_ahead or force_parallel else 1
	if _bake_task >= 0 and _bake_workers < workers:
		_reset_bank_task(true)
	if _bake_task < 0 and not _bank_ready():
		var want_prepare := bakes_ahead and not ace_verified()
		var jobs: Array[Callable] = []
		if want_prepare:
			jobs = MusicEngine.prepare_jobs()
		jobs.append_array(SfxBank.bake_jobs(_sound_ids()))
		_baked = jobs.is_empty()
		if not _baked:
			_bake_workers = workers
			_bake_prepared = want_prepare
			SfxBank.begin_worker_phase()
			Synth.begin_worker_phase()
			_bake_task = WorkerThreadPool.add_group_task(_bake_one.bind(jobs, true), jobs.size(), workers, true, "sound bank")
	if bakes_ahead and not ace_verified() and (_bake_prepared or MusicEngine.is_prepared()):
		_start_opening(2)


# A prompt Play can replace a background bank job. Other music workers stay live.
static func _reset_bank_task(cancel := false) -> void:
	if _bake_task >= 0:
		if cancel:
			_bake_workers = 0
		WorkerThreadPool.wait_for_group_task_completion(_bake_task)
		_bake_task = -1
		_bake_workers = 0
		_bake_prepared = false
		SfxBank.end_worker_phase()
		Synth.end_worker_phase()
		_baked = not SfxBank.bake_cancel and not cancel


func _bank_ready() -> bool:
	return _poll_bake() and (not bakes_ahead or ace_verified() or MusicEngine.is_prepared())


static func _poll_bake() -> bool:
	if _bake_task >= 0 and WorkerThreadPool.is_group_task_completed(_bake_task):
		_reset_bank_task()
	return _baked


func _start_ace_load() -> void:
	if ace_manifest == "" or _ace_task >= 0 or not _ace_slot.is_empty() or ace != null or _ace_failed or not ace_wanted():
		return
	_ace_loaded_from = ace_manifest
	_ace_slot = []
	_ace_task = WorkerThreadPool.add_task(_ace_loader(_ace_loaded_from, _ace_slot), true, "presentation ACE stems")


var _ace_ahead := {}


func read_ace_ahead(manifest: String) -> void:
	if manifest == "" or _ace_failed or _ace_ahead.has(manifest) or not ace_wanted() or AceSequencer.kept(manifest) \
			or "--ace-check" in OS.get_cmdline_args() or "--ace-check" in OS.get_cmdline_user_args():
		return
	_ace_ahead[manifest] = WorkerThreadPool.add_task(_ace_loader(manifest, []), true, "presentation ACE read-ahead")


func _read_ahead_after(stage: int) -> void:
	var stages = _music_stages()
	if stages.is_world_last(stage):
		var boss := _boss_track()
		if boss in MusicEngine.BOSS_TRACKS:
			read_ace_ahead(MusicRows.resolve(_boss_entry(boss))["ace_manifest"])
	if not stages.is_last(stage):
		var tune := level_tune(stage + 1, true)
		read_ace_ahead(MusicRows.resolve(tune)["ace_manifest"] if tune != "" else _music_row(stage + 1)["ace_manifest"])


func _read_ahead_phases(boss: String) -> void:
	var heavy := PhaseMusic.track_for_phase(boss, 2, pack_available)
	if heavy != "":
		read_ace_ahead(MusicRows.resolve(heavy)["ace_manifest"])
	var final_track := String(PhaseMusic.final_plan(boss, pack_available)["track"])
	if final_track != "":
		read_ace_ahead(MusicRows.resolve(final_track)["ace_manifest"])


func _settle_ace_ahead(wait := "") -> void:
	for manifest in _ace_ahead.keys():
		var task: int = _ace_ahead[manifest]
		if manifest == wait or WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			_ace_ahead.erase(manifest)


static func _ace_loader(manifest: String, slot: Array) -> Callable:
	return func(): slot.append(AceSequencer.new(manifest))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_settle_workers()
		for task in _ace_ahead.values():
			WorkerThreadPool.wait_for_task_completion(task)
		_ace_ahead.clear()
		music_dsp.reset()
		hurt_dull.stop()


func bake_opening_now() -> void:
	bake_now()
	if _opening_task >= 0:
		_reset_opening_task()
	else:
		MusicEngine.prepare_opening()
	warm_band_gaps()


func _ready_for_run() -> void:
	if not bakes_ahead:
		return
	if not sound_ready:
		bake_now()
	if not ace_verified():
		_reset_opening_task()


static func _start_opening(tasks := 3, high_priority := true, include_prepare := false) -> void:
	if _opening_task >= 0:
		return
	var jobs: Array[Callable] = []
	if include_prepare:
		jobs.append_array(MusicEngine.prepare_jobs())
	jobs.append_array(MusicEngine.opening_jobs())
	SfxBank.begin_worker_phase()
	Synth.begin_worker_phase()
	_opening_task = WorkerThreadPool.add_group_task(_bake_one.bind(jobs), jobs.size(), tasks, high_priority, "opening music")


static func _reset_opening_task() -> void:
	if _opening_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_opening_task)
		_opening_task = -1
		SfxBank.end_worker_phase()
		Synth.end_worker_phase()


static func _shift_voicing(voicing: Array, by: int) -> Array:
	if by == 0:
		return voicing
	var out := []
	for midi in voicing:
		out.append(int(midi) + by)
	return out


static func warm_band_gaps(include_weir := true) -> void:
	for midi in range(46, 62):
		if SfxBank.bake_cancel:
			return
		Synth.note("brass", midi)
	for midi in range(34, 76):
		if SfxBank.bake_cancel:
			return
		Synth.note("reese", midi)
		Synth.note("fbass", midi)
	for midi in range(34, 62):
		if SfxBank.bake_cancel:
			return
		Synth.note("sub", midi)
	var lists: Array = [Harmony.PROGRESSION, Harmony.CADENCE, Harmony.SLUICE, Harmony.WEIR] if include_weir else [Harmony.PROGRESSION, Harmony.CADENCE, Harmony.SLUICE]
	for list in lists:
		for chord in list:
			for shift in [0, 1]:
				if SfxBank.bake_cancel:
					return
				var voicing := _shift_voicing(chord["voicing"], shift)
				Synth.chord(voicing)
				Synth.pad_chord(voicing)
	for held in [[55, 57, 62, 64], [55, 57, 62, 64, 58]]:
		for shift in [0, 1]:
			if SfxBank.bake_cancel:
				return
			var v := _shift_voicing(held, shift)
			Synth.chord(v)
			Synth.pad_chord(v)


static func _bake_stage_and_gaps() -> void:
	MusicEngine.prepare_stage_band()
	warm_band_gaps(false)


static func _bake_rest_and_gaps() -> void:
	MusicEngine.prepare_rest()
	warm_band_gaps()


static func _poll_band_bakes(high_priority := true) -> void:
	if _band_want <= _band_scope:
		return
	if _rest_task >= 0:
		if not WorkerThreadPool.is_task_completed(_rest_task):
			return
		WorkerThreadPool.wait_for_task_completion(_rest_task)
		_rest_task = -1
		SfxBank.end_worker_phase()
		Synth.end_worker_phase()
	if SfxBank.bake_cancel:
		return
	_band_scope = _band_want
	SfxBank.begin_worker_phase()
	Synth.begin_worker_phase()
	if _band_scope == _BAND_STAGE:
		_rest_task = WorkerThreadPool.add_task(OwnJobs.run.bind(_bake_stage_and_gaps), false, "presentation stage band bake")
	else:
		_rest_task = WorkerThreadPool.add_task(OwnJobs.run.bind(_bake_rest_and_gaps), high_priority, "presentation band bake")


static func _request_band_bakes(scope: int, high_priority := true) -> void:
	_band_want = maxi(_band_want, scope)
	if _band_scope == _BAND_NONE:
		_start_opening(2 if _band_want == _BAND_STAGE else 3, high_priority, _bake_task < 0 and not MusicEngine.is_prepared())
	_poll_band_bakes(high_priority)


static func _start_band_bakes(high_priority := true) -> void:
	_request_band_bakes(_BAND_FULL, high_priority)


func _needs_full_band_for_stage(stage: int) -> bool:
	if _stage_theme(stage) == 2:
		return true
	var stages = _music_stages()
	if not stages.is_last(stage) and _stage_theme(stage + 1) == 2:
		return true
	return stages.is_world_last(stage) and String(stages.BOSS) != ""


func _start_initial_band_bakes() -> void:
	if ace_verified() and not _needs_full_band_for_stage(1):
		_request_band_bakes(_BAND_STAGE, false)
	else:
		_start_band_bakes(not ace_verified())


func _ensure_full_band_bakes() -> void:
	if bakes_ahead and _band_want < _BAND_FULL:
		_request_band_bakes(_BAND_FULL, not ace_verified())


func bake_now() -> void:
	_start_bake(true)
	_reset_bank_task()
	if not _bank_ready() and not SfxBank.bake_cancel:
		_start_bake(true)
		_reset_bank_task()
	_on_ready()


func _enter_tree() -> void:
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	if not get_viewport().gui_focus_changed.is_connected(_on_focus_changed):
		get_viewport().gui_focus_changed.connect(_on_focus_changed)
	if sound_ready and not (_ace_native_active() and engine.band_muted):
		_start_keepalive()


func _exit_tree() -> void:
	if MusicBeat.heard == beat_now:
		MusicBeat.heard = Callable()
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	if get_viewport().gui_focus_changed.is_connected(_on_focus_changed):
		get_viewport().gui_focus_changed.disconnect(_on_focus_changed)
	_stop_keepalive()
	_stop_ace_native()
	_settle_workers()
	_settle_weather_bakes()
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stop()
	_weather_bed_player = null
	_weather_event_pool.clear()
	_spatial_pool.clear()
	_spatial_slots.clear()
	_spatial_roomed.clear()
	_last_spatial_handle.clear()
	_warnings.clear()
	_releasing.clear()
	_sfx = null
	_hum_lane = null
	_lanes.clear()
	_sfx_budget.clear()
	music_dsp.reset()
	hurt_dull.stop()
	_voice_db.clear()
	_roomed.clear()
	_ui = null
	_music_pb = null
	_stinger_pb = null
	_ace_shots_pb = null


static func reset_band_tasks() -> void:
	_reset_opening_task()
	while _rest_task >= 0 or (not SfxBank.bake_cancel and _band_scope < _band_want):
		if _rest_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_rest_task)
			_rest_task = -1
			SfxBank.end_worker_phase()
			Synth.end_worker_phase()
		if not SfxBank.bake_cancel and _band_scope < _band_want:
			_poll_band_bakes()


static func _reset_bakes() -> void:
	SfxBank.bake_cancel = true
	_reset_bank_task()
	reset_band_tasks()
	_band_scope = _BAND_NONE
	_band_want = _BAND_NONE
	SfxBank.bake_cancel = false


func _settle_workers() -> void:
	var started := Time.get_ticks_msec()
	_stop_keepalive()
	_reset_bakes()
	if _ace_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ace_task)
		_ace_task = -1
	MusicEngine.settle_stingers()
	_settle_babble()
	skill_sounds.settle()
	if OS.is_stdout_verbose():
		print("AUDIO_SETTLE ms=%d" % (Time.get_ticks_msec() - started))


func _on_ready() -> void:
	if sound_ready:
		return
	sound_ready = true
	if bakes_ahead:
		_start_initial_band_bakes()
	_by_steps = SimClock.ticks
	_virtual_usec = _transport_usec()
	if ace_verified() and not SimClock.ticks:
		engine.band_muted = true
	if not live_output:
		return
	_sfx_player.play()
	_ui_player.play()
	_ace_shots_player.play()
	_sfx = _sfx_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_ui = _ui_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_ace_shots_pb = _ace_shots_player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	for player in _lane_players:
		player.play()
		_lanes.append(player.get_stream_playback() as AudioStreamPlaybackPolyphonic)
	_start_rings()
	if ace_wanted():
		print("ACE music: native bus mixer active (fallback generator ring %d frames)" % [_ring_capacity])
	_pump()
	if not (ace_verified() and not SimClock.ticks):
		_start_keepalive()


func _start_rings() -> void:
	_render_music(PLAY_AHEAD, ace != null and ace.active())
	_music_player.play()
	_stinger_player.play()
	_music_pb = _music_player.get_stream_playback()
	_stinger_pb = _stinger_player.get_stream_playback()
	_ring_capacity = _music_pb.get_frames_available()
	_output_delay = AceSequencer.GEN_LEAD + roundi(AudioServer.get_output_latency() * Harmony.RATE)
	if not (_music_pb.push_buffer(out_music) and _stinger_pb.push_buffer(engine.out_stinger)):
		push_warning("Music: the first block (%d frames) did not fit the %d-frame ring" % [out_music.size(), _ring_capacity])


# Lanes that leave the lows to others in a fight.
const LOWS_GIVEN_UP := ["warn", "shots"]


func _make_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, "Master")
		AudioServer.set_bus_volume_db(index, BUSES[bus])
		if bus == "SFX":
			AudioServer.add_bus_effect(index, _compressor(MixRows.SFX_COMP))
			AudioServer.add_bus_effect(index, _limiter(MixRows.SFX_CEILING_DB))
	# Before its lanes: a bus can only send to an earlier one.
	if AudioServer.get_bus_index(MixRows.OTHERS_BUS) < 0:
		AudioServer.add_bus()
		var others := AudioServer.bus_count - 1
		AudioServer.set_bus_name(others, MixRows.OTHERS_BUS)
		AudioServer.set_bus_send(others, "SFX")
	for lane in MixRows.LANES:
		var lane_name: String = MixRows.LANES[lane]["bus"]
		if AudioServer.get_bus_index(lane_name) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, lane_name)
		AudioServer.set_bus_send(index, MixRows.LANES[lane].get("send", "SFX"))
		if lane in LOWS_GIVEN_UP:
			AudioServer.add_bus_effect(index, AudioEffectLowShelfFilter.new())
	if AudioServer.get_bus_index(MixRows.REST_BUS) < 0:
		AudioServer.add_bus()
		var rest := AudioServer.bus_count - 1
		AudioServer.set_bus_name(rest, MixRows.REST_BUS)
		AudioServer.set_bus_send(rest, MixRows.OTHERS_BUS)
		for effect in [AudioEffectLowShelfFilter.new(), AudioEffectHighShelfFilter.new(), AudioEffectCompressor.new()]:
			AudioServer.add_bus_effect(rest, effect)
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		AudioServer.add_bus_effect(master, _compressor(MixRows.MASTER_COMP))
		AudioServer.add_bus_effect(master, _limiter(MixRows.MASTER_CEILING_DB))
	music_dsp.setup()
	hurt_dull.setup()
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0 and not _bus_has_limiter(music_bus):
		AudioServer.add_bus_effect(music_bus, _limiter(MUSIC_LIMITER_CEILING_DB))
	for stem in ACE_STEM_BUSES:
		var bus_name: String = ACE_STEM_BUSES[stem]
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Music")
		AudioServer.set_bus_volume_db(idx, 0.0)
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 20000.0
		lpf.resonance = 0.707
		AudioServer.add_bus_effect(idx, lpf)
		AudioServer.set_bus_effect_enabled(idx, 0, false)
	music_dsp.setup_stems(MixRows.FIGHT_MIXES["room"]["kick"])
	_fight_mix_set = ""
	tend_fight_mix()
	_apply_volumes()


var _fight_mix_set := ""


## The fight's mix in force, a row of MixRows.FIGHT_MIXES.
func fight_mix() -> Dictionary:
	return MixRows.FIGHT_MIXES[_fight_mix_set if _fight_mix_set != "" else "room"]


# Puts the row the tuning asks for on the buses. A row without `rest` lets those effects through as they are.
func tend_fight_mix() -> void:
	var tuning = ctx.get("tuning") if ctx != null else null
	var name: String = tuning.option(Tuning.FIGHT_MIX_KEY) if tuning != null else "room"
	if name == _fight_mix_set:
		return
	_fight_mix_set = name
	var row := fight_mix()
	_set_compressor(MixRows.effect_of("Master", "AudioEffectCompressor"), row["master_comp"])
	var bus := AudioServer.get_bus_index(MixRows.REST_BUS)
	for i in AudioServer.get_bus_effect_count(bus):
		if not AudioServer.get_bus_effect(bus, i) is AudioEffectCapture:
			AudioServer.set_bus_effect_enabled(bus, i, row.has("rest"))
	if row.has("rest"):
		var pressed: AudioEffectCompressor = MixRows.effect_of(MixRows.REST_BUS, "AudioEffectCompressor")
		_set_compressor(pressed, row["rest"]["warn_comp"])
		pressed.sidechain = MixRows.LANES["warn"]["bus"]
	_open_fight_room()


# 0 while warnings and shots play as they are, 1 in the middle of a fight.
var _fight_room := 0.0
# The same for the small effects, which also step back on the open road while the ball's own weapon fires.
var _rest_room := 0.0
var _shot_at := -100.0
var _room_wanted := false
# A test measures in one mix for as long as it likes: 1 holds that of a fight, 0 the one outside it, below 0 the game decides.
var held_pressure := -1.0


func fight_room() -> float:
	return _fight_room


## Lets the small effects step back as a fight begins, and come forward again after it.
func tend_fight_room(state: String, delta: float) -> void:
	_room_wanted = state in MixRows.FIGHT_STATES
	var rest: Dictionary = fight_mix().get("rest", {})
	if rest.is_empty():
		return
	var fight := _room_after(_fight_room, _room_wanted, rest, delta)
	var small := _room_after(_rest_room, _room_wanted or (state == "roam" and clock - _shot_at <= float(rest["gun_s"])), rest, delta)
	if fight != _fight_room or small != _rest_room:
		_fight_room = fight
		_rest_room = small
		_open_fight_room()


static func _room_after(room: float, wanted: bool, rest: Dictionary, delta: float) -> float:
	return move_toward(room, 1.0 if wanted else 0.0, delta / float(rest["in_s" if wanted else "out_s"]))


func _open_fight_room() -> void:
	for lane in LOWS_GIVEN_UP:
		var row: Dictionary = fight_mix().get(lane, {"hz": 300.0, "db": 0.0})
		var lows: AudioEffectFilter = MixRows.effect_of(MixRows.LANES[lane]["bus"], "AudioEffectLowShelfFilter")
		lows.cutoff_hz = float(row["hz"])
		lows.gain = MusicDsp.shelf_gain(float(row["db"]) * _fight_room)
	music_dsp.set_gap(fight_mix().get("music_gap", {}), _fight_room)
	var rest: Dictionary = fight_mix().get("rest", {})
	var bus := AudioServer.get_bus_index(MixRows.REST_BUS)
	AudioServer.set_bus_volume_db(bus, float(rest.get("db", 0.0)) * _rest_room + (blow_hush_db() if _hushed else 0.0))
	if rest.is_empty():
		return
	for end: Array in [["low", "AudioEffectLowShelfFilter"], ["high", "AudioEffectHighShelfFilter"]]:
		var shelf: AudioEffectFilter = MixRows.effect_of(MixRows.REST_BUS, end[1])
		var side: Dictionary = rest[end[0]]
		shelf.cutoff_hz = float(side["hz"])
		shelf.gain = MusicDsp.shelf_gain(float(side["db"]) * _rest_room)
	(MixRows.effect_of(MixRows.REST_BUS, "AudioEffectCompressor") as AudioEffectCompressor).ratio = lerpf(1.0, float(rest["warn_comp"]["ratio"]), _rest_room)


static func _bus_has_limiter(bus_idx: int) -> bool:
	for i in AudioServer.get_bus_effect_count(bus_idx):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectHardLimiter:
			return true
	return false


static func _compressor(row: Dictionary) -> AudioEffectCompressor:
	var comp := AudioEffectCompressor.new()
	_set_compressor(comp, row)
	return comp


static func _set_compressor(comp: AudioEffectCompressor, row: Dictionary) -> void:
	comp.threshold = float(row["threshold_db"])
	comp.ratio = float(row["ratio"])
	comp.attack_us = float(row["attack_us"])
	comp.release_ms = float(row["release_ms"])
	comp.gain = float(row["gain_db"])


static func _limiter(ceiling_db: float) -> AudioEffectHardLimiter:
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = ceiling_db
	return limiter


var mix_db := {}
var _focus_until := -1.0
var _boss_breath := BossBreath.new()
var _live_sfx := 0
var _live_ranks: Array[int] = [0, 0, 0]
var _small_at := -100.0
var _warned_at := -100.0
var _pack_called_at := {}
var _hard_blow_at := -100.0
var _live_frame := -1


func _tend_mix(delta: float) -> void:
	tend_fight_mix()
	var state := mix_state()
	tend_fight_room(state, delta)
	var focus := clock < _focus_until or _slowed
	var room := _drop_room_now()
	var arrival := ace.arrival if ace_playing() else 0.0
	var boss := _active_boss_track() if _flow_state == "boss" else ""
	var moved := false
	for bus in BUSES:
		var dip := minf(float(MixRows.FOCUS.get(bus, 0.0)) if focus else 0.0, _boss_breath.db(bus, clock))
		var want := MixRows.state_db(state, bus, boss) + MixRows.arrival_db(state, bus, arrival) + dip + float(room.get(bus, 0.0))
		var now := float(mix_db.get(bus, want))
		var next := MixRows.glide(now, want, delta, room.has(bus)) if mix_db.has(bus) else want
		if not mix_db.has(bus) or absf(next - now) > 0.001:
			moved = true
		mix_db[bus] = next
	if moved:
		_apply_volumes()
	music_dsp.step(delta, _dsp_state())


func tend_hurt(real_delta: float) -> void:
	if MixRows.in_play(_flow_state) and not (is_inside_tree() and get_tree().paused):
		hurt_dull.step(real_delta)
	else:
		hurt_dull.stop()


var _low_health := false


func _low_health_now() -> bool:
	var max_hp := float(ctx.run.max_hp) if ctx != null and ctx.run != null and ctx.run.get("max_hp") != null else 0.0
	return max_hp > 0.0 and MixRows.low_health_after(_low_health, float(ctx.run.hp) / max_hp)


func _dsp_state() -> Dictionary:
	_low_health = _low_health_now()
	var tension := 0.0
	if _launch_armed or _ult_armed:
		tension = 1.0
	elif ace_playing() and ace.mode == "warden" and ace.section == "telegraph":
		tension = 0.65
	return {
		"focus": clock < _focus_until,
		"slowed": _slowed,
		"low_hull": _low_health,
		"closed": closed_in,
		"build_tension": tension,
	}


var _drop_room := []


func _make_drop_room(at: int, band = null) -> void:
	var tuning = ctx.get("tuning") if ctx != null else null
	var name: String = tuning.option(Tuning.DROP_ROOM_KEY) if tuning != null else "off"
	if not MixRows.DROP_ROOM.has(name):
		_drop_room = []
		return
	var owner = band if band != null else (ace if ace_playing() else engine)
	if owner == null:
		_drop_room = []
		return
	var bar: int = ace.grid_bar if owner == ace else engine.bar_len()
	var from := at - int(MixRows.DROP_ROOM_LEAD_S * Harmony.RATE)
	_drop_room = [owner, from, at + MixRows.DROP_ROOM_BARS * bar, MixRows.DROP_ROOM[name]]


func _drop_room_now() -> Dictionary:
	if _drop_room.is_empty():
		return {}
	var owner = _drop_room[0]
	var valid: bool = (owner == ace and ace_playing()) or (owner == engine and engine != null)
	if owner == null or not valid:
		_drop_room = []
		return {}
	var heard := _heard_sample(owner.clock)
	if heard >= int(_drop_room[2]):
		_drop_room = []
		return {}
	return _drop_room[3] if heard >= int(_drop_room[1]) else {}


func _live_sfx_voices() -> int:
	var frame := Engine.get_process_frames()
	if frame != _live_frame:
		_live_frame = frame
		_live_sfx = 0
		_live_ranks = [0, 0, 0]
		if _sfx != null and not _voices.is_empty():
			var dead_sounds: Array[String] = []
			for sound in _voices:
				var ids: Array = _voices[sound]
				var w := 0
				for i in ids.size():
					var id: int = ids[i]
					if _voice_live(id):
						ids[w] = id
						w += 1
				if w == 0:
					dead_sounds.append(sound)
				else:
					if w < ids.size():
						ids.resize(w)
					_live_sfx += w
					_live_ranks[MixRows.rank_of(sound, sound in DANGER_SOUNDS)] += w
			for sound in dead_sounds:
				_voices.erase(sound)
		for slot in _spatial_slots:
			var p: AudioStreamPlayer3D = slot["player"]
			if is_instance_valid(p) and p.playing:
				_live_sfx += 1
				_live_ranks[MixRows.rank_of(slot["sound"], _is_telegraph(slot["kind"], slot["sound"]))] += 1
	return _live_sfx


# How far a sound steps back for what already sounds, by what it means to the player.
func _crowd_db(kind: String, sound: String) -> float:
	if not sound in MixRows.CROWD_SOUNDS:
		return 0.0
	_live_sfx_voices()
	var rank := MixRows.rank_of(sound, _is_telegraph(kind, sound))
	var above := 0
	for higher in range(rank + 1, _live_ranks.size()):
		above += _live_ranks[higher]
	return MixRows.crowd_db(rank, above, _live_ranks[rank])


func _is_telegraph(kind: String, sound: String) -> bool:
	# The caisson answer must carry across the bowl. Keep the music
	# stinger that uses the same anvil on its ordinary mix.
	return sound in DANGER_SOUNDS or EventKinds.THREAT_ROWS.has(kind) or (kind == "world_fact" and sound == "fleet_anvil")


func _focus() -> void:
	_focus_until = clock + float(MixRows.FOCUS["hold_s"])
	_melody_lease.bump_epoch()


const SLOW_KIND := "slow_motion"
var _slowed := false


func slowed(on: bool) -> void:
	if on == _slowed:
		return
	_slowed = on
	if is_inside_tree() and not get_tree().paused:
		play(SLOW_KIND, 0.0, 1.0, "SFX", "slow_dip" if on else "slow_rise")


func _generator_player(bus: String, node_name: String) -> AudioStreamPlayer:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = Harmony.RATE
	generator.buffer_length = GEN_BUFFER
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.stream = generator
	player.bus = bus
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


func _poly_player(bus: String, node_name: String) -> AudioStreamPlayer:
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = POLYPHONY
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.stream = poly
	player.bus = bus
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


func _on_focus_changed(_control: Control) -> void:
	_menu_sounds.focus_moved()


func note_menu_nav() -> void:
	_menu_sounds.nav_noted()


func _step_menu_sounds() -> void:
	var nav := false
	for action in MenuSounds.NAV:
		nav = nav or Input.is_action_pressed(action)
	for code in MenuSounds.WASD:
		nav = nav or Input.is_physical_key_pressed(code)
	var held := get_viewport().gui_get_focus_owner() != null
	for kind in _menu_sounds.step(nav, Input.is_action_pressed("ui_accept"), Input.is_action_pressed("ui_cancel"), held):
		match kind:
			"menu_move":
				play("menu_move", 0.0, 1.0, "UI", "menu_move", 0)
			"menu_confirm":
				play("menu_confirm", 0.0, 1.0, "UI", "menu_confirm", 1)
			"menu_back":
				play("menu_back", 0.0, 1.0, "UI", "menu_back", 1)


var _poll_step := 0
var _ear_accum := 0.0
var _mix_accum := 0.0
var _au_poll_pframe := 0
var _au_phys_ticks := 0
var _au_horde_accum := 0.0
var _au_poll_accum := 0.0
var _au_last_paused := false
const STALL_LEAD_FRAMES := 16384
const PUMP_SLICE_CAP := 2048
const WARM_PUMP_FRAME_CAP := 4096
const STAGE_WARM_PUMP_FRAMES := 8
const KEEPALIVE_SLEEP_MS := 20
const KEEPALIVE_STALL_USEC := 36000
const PRE_DRAW_STALL_USEC := 36000
const NODE_ADD_STALL_USEC := 36000
# The live path catches the music up with the device in chunks, as far as LIVE_REACH_FRAMES behind;
# past that it drops the rest and puts the band's players back at the band's place.
const LIVE_CHUNK_FRAMES := 16384
const LIVE_REACH_FRAMES := Harmony.RATE * 4
# The stinger and landmark rings take only a live pump's newest frames: the older frames of a longer
# pump were due while the frame stalled.
const LIVE_RING_FRAMES := 4096
# The smallest block a sound device takes, and what it plays in one frame of 60 a second.
const DEVICE_BLOCK := 512
@warning_ignore("integer_division")
const SLOW_FRAME := Harmony.RATE / 60
var _pump_mutex := Mutex.new()
var _keepalive_thread: Thread
var _keepalive_stop := false
var _draw_window_open := false
var _on_keepalive_thread := false
var _stage_warm_pumps := 0
var _last_pumped_frames := 0
var _node_add_ticks := 0
# The band was told of the fight that goes on.
var _fought := false
var _cached_run_parameters := {}
var _deferred_landmark_approach := -1.0


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.05)
	music_dsp.step_moments(real_delta)
	tend_hurt(real_delta)
	clock += delta
	if _deferred_landmark_approach >= 0.0:
		var deferred_approach := _deferred_landmark_approach
		_deferred_landmark_approach = -1.0
		landmark_moment(_landmark_id(), deferred_approach)
	_tend_weather(delta)
	advance_warnings(delta)
	if not _cannon_queue.is_empty():
		_step_cannon_cues()
	skill_sounds.tend()
	if not _ace_ahead.is_empty():
		_settle_ace_ahead()
	if not sound_ready:
		if not _bank_ready():
			_start_bake()
			if not _baked:
				return
		_on_ready()
	if _band_want < _BAND_FULL and bakes_ahead and not ace_wanted():
		_request_band_bakes(_BAND_FULL)
	_poll_band_bakes(not ace_verified())
	# A confirm or cancel can close the last menu before this frame is drawn.
	var pframe_poll := Engine.get_physics_frames()
	var phys_ticks := pframe_poll - _au_poll_pframe
	var ran_phys_poll := phys_ticks != 0
	_au_poll_pframe = pframe_poll
	_au_phys_ticks = phys_ticks
	var tree := get_tree() if is_inside_tree() else null
	var paused := tree != null and tree.paused
	if is_inside_tree() and not (_horde_on_cached and ran_phys_poll and _flow_state == "stage" and not paused):
		_step_menu_sounds()
	if not _warm_grid_pending.is_empty() and (not _horde_on_cached or not ran_phys_poll):
		engine.warm_stinger(String(_warm_grid_pending.pop_back()), engine.clock)
	var step_dt := delta
	var accum_cap := (0.110 if (live_output and phys_ticks >= 2) else 0.045) if ran_phys_poll else 0.014
	# A read ends when a worker gets to it, so on the tick clock it must not move the beat the music is pumped on.
	if _horde_on_cached and not _launch_armed and _cannon_queue.is_empty() and (SimClock.ticks or _ace_ahead.is_empty()):
		_au_horde_accum += delta
		if paused == _au_last_paused and _flow_queue.is_empty() and _au_horde_accum < accum_cap:
			if not _notes.is_empty():
				_play_due_notes()
			if hum_on or _line_was in HUM_STATES:
				_tend_hum()
			if live_output and not (ran_phys_poll and _can_defer_horde_pump()):
				_pump()
			return
		step_dt = _au_horde_accum
		_au_horde_accum = 0.0
	else:
		_au_horde_accum = 0.0
	_au_poll_accum += step_dt
	var poll_cap := 0.120 if (live_output and phys_ticks >= 2) else 0.048
	var allow_poll := not _horde_on_cached or (not ran_phys_poll and _au_poll_accum >= 0.020) or _au_poll_accum >= poll_cap
	var mid_poll := allow_poll and (_poll_step % (8 if _horde_on_cached else 4)) == 0
	var slow_poll := allow_poll and (_poll_step % (24 if _horde_on_cached else 8)) == (4 if _horde_on_cached else 0)
	if allow_poll:
		_poll_step += 1
		_au_poll_accum = 0.0
	_ear_accum += step_dt
	_mix_accum += step_dt / maxf(Engine.time_scale, 0.05)
	if paused != _au_last_paused:
		_au_last_paused = paused
		engine.pause_gain = 0.45 if paused else 1.0
		if ace != null:
			ace.pause_gain = engine.pause_gain
	if mid_poll:
		var r_node = ctx.get("root") if ctx != null else null
		if r_node != null and is_instance_valid(r_node):
			_horde_on_cached = bool(r_node.get_meta("horde_active", false))
		_tend_mix(_mix_accum)
		_mix_accum = 0.0
		_tend_room()
	_flush_flow()
	if mid_poll:
		_tend_kill_streak()
		tend_ball_chain()
	if slow_poll:
		_warm_grid_key()
	if not _notes.is_empty():
		_play_due_notes()
	if not _opening.is_empty():
		_play_opening(delta)
	tend_blow()
	tend_gun()
	if hum_on or _line_was in HUM_STATES:
		_tend_hum()
	if mid_poll:
		_tend_tally()
		_tend_cadence()
		_tend_site_flips()
	if slow_poll:
		_tend_specials()
	if mid_poll:
		_tend_kettle()
		_tend_heat()
	if slow_poll:
		_tend_champions()
		_tend_trade()
		_tend_moments()
		_follow_warden()
		_follow_escalation()
	if mid_poll:
		_tend_set()
		_tend_spin_side()
		_tend_ear(_ear_accum)
		_ear_accum = 0.0
		_tend_babble()
	if _launch_armed and _landing_theme >= 0 and SimClock.msec() - _entered_ms > LANDING_FALLBACK_MS:
		_land_drop()
	if not (live_output and _horde_on_cached and ran_phys_poll and not _launch_armed and _can_defer_horde_pump()):
		_pump()
	if _overlay != null and _overlay.visible and SimClock.display_msec() > _overlay_until:
		_overlay.visible = false


func _can_defer_horde_pump() -> bool:
	if _ace_native_active() and engine.band_muted:
		return false
	if not live_output or _music_pb == null or _stinger_pb == null or _park_held:
		return false
	if _ace_arrival_stage > 0 or _summary_due >= 0 or _handover_at >= 0:
		return false
	if ace != null and ace.lead_returned:
		return false
	var two_tick := _au_phys_ticks >= 2
	var min_queued := 1280 if two_tick else maxi(1664, queue_target - 1408)
	if (_ring_capacity - _music_pb.get_frames_available()) < min_queued:
		return false
	if (_ring_capacity - _stinger_pb.get_frames_available()) < min_queued:
		return false
	var max_gap := 28000 if two_tick else 20000
	if _last_pump_usec == 0 or (_device_usec() - _last_pump_usec) >= max_gap:
		return false
	return true


func music_lead_frames() -> int:
	if _flow_state in ["title", "class_select"]:
		return Harmony.BAR
	if _paused_now():
		return Harmony.BEAT * 2
	return PLAY_AHEAD if _launch_armed else queue_target


func _paused_now() -> bool:
	return _au_last_paused if _on_keepalive_thread else (is_inside_tree() and get_tree().paused)


func _start_keepalive() -> void:
	if not live_output or SimClock.ticks or _keepalive_thread != null or not is_inside_tree():
		return
	if not AppShell.headless():
		if not RenderingServer.frame_pre_draw.is_connected(begin_render_draw_window):
			RenderingServer.frame_pre_draw.connect(begin_render_draw_window)
		if not RenderingServer.frame_post_draw.is_connected(end_render_draw_window):
			RenderingServer.frame_post_draw.connect(end_render_draw_window)
	_keepalive_stop = false
	_draw_window_open = false
	SfxBank.begin_worker_phase()
	Synth.begin_worker_phase()
	_keepalive_thread = Thread.new()
	_keepalive_thread.start(_keepalive_loop)


func _stop_keepalive() -> void:
	_pump_mutex.lock()
	_keepalive_stop = true
	_draw_window_open = false
	_pump_mutex.unlock()
	if not AppShell.headless():
		if RenderingServer.frame_pre_draw.is_connected(begin_render_draw_window):
			RenderingServer.frame_pre_draw.disconnect(begin_render_draw_window)
		if RenderingServer.frame_post_draw.is_connected(end_render_draw_window):
			RenderingServer.frame_post_draw.disconnect(end_render_draw_window)
	if _keepalive_thread != null:
		if _keepalive_thread.is_started():
			_keepalive_thread.wait_to_finish()
		_keepalive_thread = null
		SfxBank.end_worker_phase()
		Synth.end_worker_phase()


func begin_render_draw_window() -> void:
	if _horde_on_cached or not _device_live() or not sound_ready or _keepalive_stop or (_ace_native_active() and engine.band_muted):
		return
	if not _flow_queue.is_empty():
		_flush_flow()
	if _last_pump_usec > 0 and ((_device_usec() - _last_pump_usec) >= PRE_DRAW_STALL_USEC or _stage_warm_pumps > 0):
		_pump_stall_cushion()
	_pump_mutex.lock()
	if not _keepalive_stop:
		_draw_window_open = true
	_pump_mutex.unlock()


func end_render_draw_window() -> void:
	if not _draw_window_open:
		return
	_pump_mutex.lock()
	_draw_window_open = false
	_pump_mutex.unlock()


func _keepalive_loop() -> void:
	while not _keepalive_stop:
		OS.delay_msec(KEEPALIVE_SLEEP_MS)
		if _keepalive_stop or _horde_on_cached or not _draw_window_open or not live_output or not sound_ready:
			continue
		var last := _last_pump_usec
		if last <= 0 or (_device_usec() - last) < KEEPALIVE_STALL_USEC:
			continue
		if not _pump_mutex.try_lock():
			continue
		if not _keepalive_stop and not _horde_on_cached and _draw_window_open and live_output and sound_ready:
			_on_keepalive_thread = true
			_pump_stall_cushion()
			_on_keepalive_thread = false
		_pump_mutex.unlock()


func _pump_stall_cushion() -> void:
	if not _device_live() or not sound_ready or _music_pb == null or _stinger_pb == null or (_ace_native_active() and engine.band_muted):
		return
	var ace_live := ace != null and ace.active()
	if ace != null and (ace_live or ace.lead_returned):
		if ace_live:
			ace.set_fight_floor(_ace_fight_floor())
		_answer_release()
	_hand_over_band()
	_release_grid()
	var gen_ace_live := ace_live and not _ace_native_active()
	var settle := false
	if not gen_ace_live:
		_skips_seen = _music_pb.get_skips()
		_ace_pumped_usec = 0
	else:
		var now := _device_usec()
		var gap := now - _ace_pumped_usec
		if _ace_pumped_usec == 0:
			settle = true
		elif _gap_is_stall(gap):
			_note_stall(gap)
			settle = true
		elif _park_held:
			_note_park_hold(gap)
			settle = true
		else:
			_ace_gap_usec = gap
			_deepen_on_skip()
		_ace_pumped_usec = now
	var target := maxi(music_lead_frames(), STALL_LEAD_FRAMES)
	for _slice in 8:
		var wanted := mini(AceSequencer.frames_to_pump(_music_pb, _ring_capacity, target), _stinger_pb.get_frames_available())
		var frames := wanted if _on_keepalive_thread else _park_render_limit(wanted)
		if frames <= 0:
			break
		_render_music(frames, gen_ace_live)
		_music_pb.push_buffer(out_music)
		_stinger_pb.push_buffer(engine.out_stinger)
		if frames < wanted:
			break
	# The band's players follow the cushion's frames as they follow a pump's; the keepalive thread
	# leaves them to the next pump.
	if not _on_keepalive_thread and (_ace_native_active() or not _ace_players.is_empty()):
		_sync_ace_native()
	_last_pump_usec = _device_usec()
	if settle:
		_skips_seen = _music_pb.get_skips()


# How much silence goes ahead of a sound in a ring that was empty: the device takes a whole block at once, and the next
# frame comes a frame later. With less, the sound breaks off right after it began.
func _ring_lead(frames: int) -> int:
	var block := DEVICE_BLOCK
	if _stand_in_usec < 0:
		block = maxi(block, roundi((AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()) * Harmony.RATE))
	return clampi(block + clampi(frames, SLOW_FRAME, 2 * SLOW_FRAME), 0, _ring_capacity - frames)


# The band plays on players of its own. The ring then holds only the hum of a landmark, if one is near.
func band_on_players() -> bool:
	return _ace_native_active() and engine.band_muted


func _ace_native_active() -> bool:
	return _device_live() and ace != null and ace.native_mode


# The live game's music paths run on a real device timed by the wall clock, or on a test's stand-in.
func _device_live() -> bool:
	return live_output and (not SimClock.ticks or _stand_in_usec >= 0)


func _device_usec() -> int:
	return _stand_in_usec if _stand_in_usec >= 0 else SimClock.device_usec()


# A test stands in for the audio device: the live game's music paths, the band's native players
# included, then run headless on a clock the test steps with advance_device(). No keepalive thread
# starts, so the test calls begin_render_draw_window() where the renderer would.
func stand_in_device() -> void:
	live_output = true
	_stand_in_usec = 0
	_ace_native_usec = _stand_in_usec
	_ace_native_frames = 0
	if ace != null:
		ace.native_mode = true
	if sound_ready and _music_pb == null:
		_start_rings()
	_play_stand_in_rings(0)


# The stand-in device plays the generator rings by its own clock: each ring restarts holding what
# the device has not yet played, paused so the engine's own mixer never drains it on the wall clock.
func _play_stand_in_rings(played: int) -> void:
	if _music_pb == null or _stinger_pb == null:
		return
	var music_left := _ring_capacity - _music_pb.get_frames_available() - played
	var stinger_left := _ring_capacity - _stinger_pb.get_frames_available() - played
	AudioServer.lock()
	_music_player.stop()
	_stinger_player.stop()
	_music_player.play()
	_stinger_player.play()
	_music_player.stream_paused = true
	_stinger_player.stream_paused = true
	AudioServer.unlock()
	_music_pb = _music_player.get_stream_playback()
	_stinger_pb = _stinger_player.get_stream_playback()
	for row in [[_music_pb, music_left], [_stinger_pb, stinger_left]]:
		if int(row[1]) > 0:
			var queued := PackedVector2Array()
			queued.resize(int(row[1]))
			(row[0] as AudioStreamGeneratorPlayback).push_buffer(queued)


# Moves the stand-in device's clock on, plays that much of the generator rings, then runs the
# frame's music pump unless the frame stalled. The stand-in keeps the rings' timing, not their sound.
func advance_device(usec: int, pump := true) -> void:
	if _stand_in_usec < 0:
		push_error("advance_device: no stand-in device; call stand_in_device() first")
		return
	var played := int((_stand_in_usec + usec) * Harmony.RATE / 1000000) - int(_stand_in_usec * Harmony.RATE / 1000000)
	_stand_in_usec += usec
	_play_stand_in_rings(played)
	if pump:
		_flush_flow()
		_pump()


func _acquire_ace_player(stem: String) -> AudioStreamPlayer:
	var pool: Array = _ace_player_pool.get(stem, [])
	if not pool.is_empty():
		return pool.pop_back() as AudioStreamPlayer
	var p := AudioStreamPlayer.new()
	p.bus = String(ACE_STEM_BUSES.get(stem, "Music"))
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	return p


func _release_ace_player(vid: int) -> void:
	var p: AudioStreamPlayer = _ace_players.get(vid)
	if p != null:
		p.stop()
		p.stream = null
		var stem := "other"
		for k in ACE_STEM_BUSES:
			if ACE_STEM_BUSES[k] == p.bus:
				stem = k
				break
		_ace_player_pool[stem].append(p)
	_ace_players.erase(vid)
	_ace_player_db.erase(vid)


func _stop_ace_native() -> void:
	for vid in _ace_players.keys():
		_release_ace_player(int(vid))
	if _ace_shots_pb != null:
		for sid in _ace_shot_voices:
			var poly_id: int = _ace_shot_voices[sid][0]
			if _ace_shots_pb.is_stream_playing(poly_id):
				_ace_shots_pb.stop_stream(poly_id)
	_ace_shot_voices.clear()
	for stem in ACE_STEM_BUSES:
		var idx := AudioServer.get_bus_index(ACE_STEM_BUSES[stem])
		if idx >= 0 and AudioServer.get_bus_effect_count(idx) > 0:
			AudioServer.set_bus_effect_enabled(idx, 0, false)
	_ace_lpf_state.clear()
	_ace_native_usec = -1
	_ace_stinger_primed = false
	_ace_landmark_primed = false


# Puts every band player back at its voice's place, after a stall the music could not catch up with.
func _seek_ace_native() -> void:
	var seeks: Array = []
	for v: AceSequencer.Voice in ace.voices + ace.fading:
		var p: AudioStreamPlayer = _ace_players.get(v.get_instance_id())
		if p != null and p.playing:
			seeks.append([p, _ace_stream_seconds(v)])
	AudioServer.lock()
	for item in seeks:
		(item[0] as AudioStreamPlayer).seek(float(item[1]))
	AudioServer.unlock()


# A band voice's place in its own stream, wrapped as its looping Ogg wraps: from its loop offset, or
# from its start when the offset lies past its end.
func _ace_stream_seconds(v: AceSequencer.Voice) -> float:
	var at := maxf(0.0, float(v.pos) / AceSequencer.RATE)
	var length := v.stream.get_length() if v.stream != null else 0.0
	if not v.loop or length <= 0.0 or at < length:
		return at
	var from := float(v.loop_offset) / AceSequencer.RATE
	if from >= length:
		from = 0.0
	return from + fposmod(at - from, length - from)


func _sync_ace_native() -> void:
	if not live_output:
		return
	if ace == null or not ace.native_mode:
		if not _ace_players.is_empty() or not _ace_shot_voices.is_empty():
			_stop_ace_native()
		return
	var live_voices := {}
	for v: AceSequencer.Voice in ace.voices:
		live_voices[v.get_instance_id()] = v
	for v: AceSequencer.Voice in ace.fading:
		live_voices[v.get_instance_id()] = v
	for vid in _ace_players.keys():
		if not live_voices.has(vid):
			_release_ace_player(int(vid))
	var to_start: Array = []
	for vid in live_voices:
		var v: AceSequencer.Voice = live_voices[vid]
		if v.stream == null:
			continue
		var db := -80.0 if v.effective_gain <= 0.00001 else linear_to_db(v.effective_gain)
		if not _ace_players.has(vid):
			var p := _acquire_ace_player(v.stem)
			p.stream = v.stream
			p.volume_db = db
			_ace_players[vid] = p
			_ace_player_db[vid] = db
			to_start.append([p, maxf(0.0, float(v.pos) / AceSequencer.RATE)])
		else:
			var prev_db: float = _ace_player_db[vid]
			if absf(db - prev_db) >= 0.05 or ((db <= -79.0) != (prev_db <= -79.0)):
				(_ace_players[vid] as AudioStreamPlayer).volume_db = db
				_ace_player_db[vid] = db
	if not to_start.is_empty():
		AudioServer.lock()
		for item in to_start:
			(item[0] as AudioStreamPlayer).play(float(item[1]))
		AudioServer.unlock()
	for stem in ACE_STEM_BUSES:
		var wet := 0.0
		var lp_hz := 0.0
		for v: AceSequencer.Voice in ace.voices:
			if v.stem == stem and v.wet > 0.005 and v.lp_hz > 0.0:
				wet = v.wet
				lp_hz = v.lp_hz
				break
		if wet <= 0.005:
			for v: AceSequencer.Voice in ace.fading:
				if v.stem == stem and v.wet > 0.005 and v.lp_hz > 0.0:
					wet = v.wet
					lp_hz = v.lp_hz
					break
		var want_on := wet > 0.005 and lp_hz > 0.0
		var want_hz := clampf(exp(lerpf(log(18000.0), log(maxf(lp_hz, 80.0)), wet)), 80.0, 20000.0) if want_on else 20000.0
		var prev: Array = _ace_lpf_state.get(stem, [false, 20000.0])
		if bool(prev[0]) != want_on or (want_on and absf(want_hz - float(prev[1])) > maxf(10.0, float(prev[1]) * 0.01)):
			var idx := AudioServer.get_bus_index(ACE_STEM_BUSES[stem])
			if idx >= 0 and AudioServer.get_bus_effect_count(idx) > 0:
				var lpf := AudioServer.get_bus_effect(idx, 0) as AudioEffectLowPassFilter
				if lpf != null:
					lpf.cutoff_hz = want_hz
				AudioServer.set_bus_effect_enabled(idx, 0, want_on)
			_ace_lpf_state[stem] = [want_on, want_hz]
	if _ace_shots_pb != null:
		var live_shots := {}
		for s: AceSequencer.Shot in ace.shots:
			var sid := s.get_instance_id()
			live_shots[sid] = s
			if s.at <= ace.clock and not s.triggered:
				s.triggered = true
				var sdb := -80.0 if s.effective_gain <= 0.00001 else linear_to_db(s.effective_gain)
				var poly_id := _ace_shots_pb.play_stream(DeckFx.wav_of(s.pcm), 0.0, sdb, 1.0, AudioServer.PLAYBACK_TYPE_DEFAULT, "Music")
				if poly_id >= 0:
					_ace_shot_voices[sid] = [poly_id, sdb]
			elif _ace_shot_voices.has(sid):
				var row: Array = _ace_shot_voices[sid]
				var poly_id: int = row[0]
				if _ace_shots_pb.is_stream_playing(poly_id):
					var sdb := -80.0 if s.effective_gain <= 0.00001 else linear_to_db(s.effective_gain)
					if absf(sdb - float(row[1])) >= 0.1:
						_ace_shots_pb.set_stream_volume(poly_id, sdb)
						row[1] = sdb
		for sid in _ace_shot_voices.keys():
			if not live_shots.has(sid):
				var poly_id: int = _ace_shot_voices[sid][0]
				if _ace_shots_pb.is_stream_playing(poly_id):
					_ace_shots_pb.stop_stream(poly_id)
				_ace_shot_voices.erase(sid)


func _pump(virtual_frames := -1) -> void:
	_guard_park_bookings()
	if _warden_release != null and (_warden_release != ace or ace.mode != "piece"):
		var returned := _warden_release == ace and ace.mode == "level"
		_warden_release = null
		if returned and radio_hold == "" and (level_tune(_stage_now) != "" or _table_leads()):
			_ace_stage(_stage_now, engine.next_bar())
	_give_back_from_table()
	if _ace_arrival_stage > 0 and _ace_arrival_at >= 0 and engine.clock > _ace_arrival_at and not engine.in_drop():
		var stage := _ace_arrival_stage
		var landed := _ace_arrival_at == _landing_at
		_ace_arrival_stage = 0
		_ace_arrival_at = -1
		_ace_return(stage, engine.next_bar())
		if landed and ace_playing() and ace.mode == "level":
			ace.arrive()
	var ace_live := ace != null and ace.active()
	if ace != null and (ace_live or ace.lead_returned):
		if ace_live:
			ace.set_fight_floor(_ace_fight_floor())
		_answer_release()
	_hand_over_band()
	_release_grid()
	if _summary_due >= 0 and engine.clock >= _summary_due:
		_ace_named(summary_row(false), engine.next_beat(), false, false)
	if not live_output:
		var now := _transport_now()
		var owed := virtual_frames if virtual_frames >= 0 else int((now - _virtual_usec) * Harmony.RATE / 1000000.0)
		if owed > 0 and (virtual_frames >= 0 or SimClock.ticks or owed >= 384):
			var requested := mini(owed, 8192)
			var frames := _park_render_limit(requested)
			var elapsed := (owed - requested + frames) * 1000000.0 / Harmony.RATE
			_virtual_usec += elapsed if SimClock.ticks else int(elapsed)
			if frames > 0:
				_render_music(frames, ace_live)
		return
	if _ace_native_active() and ace_live and engine.band_muted:
		if _keepalive_thread != null:
			_stop_keepalive()
		var now_usec := _device_usec()
		if _ace_native_usec < 0:
			_ace_native_usec = now_usec
			_ace_native_frames = 0
		var due := int((now_usec - _ace_native_usec) * Harmony.RATE / 1000000) - _ace_native_frames
		var frames := mini(due, LIVE_REACH_FRAMES)
		var beyond := frames < due
		if beyond:
			_ace_native_usec = now_usec
			_ace_native_frames = 0
		else:
			_ace_native_frames += maxi(frames, 0)
		if frames > 0:
			var heard := mini(frames, LIVE_RING_FRAMES)
			var quiet := frames - heard
			while quiet > 0:
				_render_step(mini(quiet, LIVE_CHUNK_FRAMES), true)
				quiet -= LIVE_CHUNK_FRAMES
			var from := engine.clock
			_render_step(heard, true)
			if _stinger_pb != null:
				if engine.stingers_live():
					var lead := _ring_lead(heard)
					if not _ace_stinger_primed and (_ring_capacity - _stinger_pb.get_frames_available()) < lead:
						var pad := PackedVector2Array()
						pad.resize(lead)
						_stinger_pb.push_buffer(pad)
					_stinger_pb.push_buffer(engine.out_stinger)
					_ace_stinger_primed = true
				else:
					_ace_stinger_primed = false
			if _music_pb != null:
				# A hand-over to the synth inside this pump: the synth's first frames, faded in, go to the
				# ring, and the next pump plays on from them.
				if not engine.band_muted:
					_fade_in_band(from, heard, engine.out_landmark)
					out_music = engine.out_music
					_music_pb.push_buffer(out_music)
				elif engine.landmark_live():
					var lead := _ring_lead(heard)
					if not _ace_landmark_primed and (_ring_capacity - _music_pb.get_frames_available()) < lead:
						var pad := PackedVector2Array()
						pad.resize(lead)
						_music_pb.push_buffer(pad)
					_music_pb.push_buffer(engine.out_landmark)
					_ace_landmark_primed = true
				else:
					_ace_landmark_primed = false
		_sync_ace_native()
		if beyond:
			_seek_ace_native()
		_stage_warm_pumps = 0
		_last_pumped_frames = 0
		_last_pump_usec = now_usec
		if _music_pb != null:
			_skips_seen = _music_pb.get_skips()
		return
	_ace_native_usec = -1
	if not engine.band_muted and _keepalive_thread == null and not (ace_verified() and ace == null and not _flow_queue.is_empty()):
		_start_keepalive()
	if _music_pb == null or _stinger_pb == null:
		return
	var gen_ace_live := ace_live and not _ace_native_active()
	var settle := false
	if not gen_ace_live:
		_skips_seen = _music_pb.get_skips()
		_ace_pumped_usec = 0
	else:
		var now := _device_usec()
		var gap := now - _ace_pumped_usec
		if _ace_pumped_usec == 0:
			settle = true
		elif _gap_is_stall(gap):
			_note_stall(gap)
			settle = true
		elif _park_held:
			_note_park_hold(gap)
			settle = true
		else:
			_ace_gap_usec = gap
			_deepen_on_skip()
		_ace_pumped_usec = now
	var target := music_lead_frames()
	var max_slices := 1
	if live_output and _stage_warm_pumps > 0:
		_stage_warm_pumps -= 1
		target = maxi(target, STALL_LEAD_FRAMES)
		max_slices = 8
	elif live_output and _horde_on_cached and _au_phys_ticks >= 2 and not _launch_armed and target == queue_target:
		target = maxi(1920, queue_target - 1024)
	var wanted := 0
	var frames := 0
	var pumped_total := 0
	for _slice in max_slices:
		wanted = mini(AceSequencer.frames_to_pump(_music_pb, _ring_capacity, target), _stinger_pb.get_frames_available())
		var frame_cap := PUMP_SLICE_CAP if max_slices == 1 else maxi(0, WARM_PUMP_FRAME_CAP - pumped_total)
		if wanted > frame_cap:
			wanted = frame_cap
		frames = _park_render_limit(wanted)
		if frames <= 0:
			break
		pumped_total += frames
		_render_music(frames, gen_ace_live)
		_music_pb.push_buffer(out_music)
		_stinger_pb.push_buffer(engine.out_stinger)
		if frames < wanted or (max_slices > 1 and pumped_total >= WARM_PUMP_FRAME_CAP):
			break
	_last_pumped_frames = pumped_total
	if _ace_native_active() or not _ace_players.is_empty():
		_sync_ace_native()
	_park_held = frames < wanted and (_ring_capacity - _music_pb.get_frames_available()) * 2 < queue_target
	_last_pump_usec = _device_usec()
	if settle:
		_skips_seen = _music_pb.get_skips()


func pump_telemetry() -> Dictionary:
	return {
		"warm_pumps": _stage_warm_pumps,
		"last_pumped_frames": _last_pumped_frames,
		"native_ace": _ace_native_active(),
		"music_queued": _ring_capacity - _music_pb.get_frames_available() if _music_pb != null else -1,
		"stinger_queued": _ring_capacity - _stinger_pb.get_frames_available() if _stinger_pb != null else -1,
		"band_players": _ace_players.size(),
		"band_players_off_ms": _band_players_off_ms(),
	}


# How far, in milliseconds, the band's player furthest from its voice's place plays from it.
func _band_players_off_ms() -> float:
	var worst := 0.0
	if ace == null:
		return worst
	for v: AceSequencer.Voice in ace.voices + ace.fading:
		var p: AudioStreamPlayer = _ace_players.get(v.get_instance_id())
		if p != null and p.playing:
			worst = maxf(worst, absf(p.get_playback_position() - _ace_stream_seconds(v)) * 1000.0)
	return worst


# When another clock counts the music's time (SimClock.ticks was switched), the music goes on from now.
func _transport_now() -> int:
	var now := _transport_usec()
	if _by_steps != SimClock.ticks:
		_by_steps = SimClock.ticks
		_virtual_usec = now
	return now


func _transport_usec() -> int:
	if SimClock.ticks:
		return int(Engine.get_physics_frames() * 1000000 / Engine.physics_ticks_per_second)
	return SimClock.device_usec()


# One step of the music clock, the same on the live path and the mixed one: whatever must be set
# before the engine renders is set here and nowhere else.
func _render_step(frames: int, ace_live: bool) -> PackedVector2Array:
	var from := engine.clock
	_unmute_for_handover(frames)
	_render_from = from
	engine.hold_parameters(_paused_now())
	engine.render(frames)
	_render_from = -1
	return _ace_render(frames, ace_live)


func _render_music(frames: int, ace_live: bool) -> void:
	var from := engine.clock
	var music := _render_step(frames, ace_live)
	_fade_in_band(from, frames, engine.out_landmark)
	# The band is in this ring only when it rendered into it. On its own players, or silent, it
	# renders nothing, whatever the caller asked for, and the ring takes the engine's music; as the band
	# comes in on its players, the synth fades out over the hum as it does under the band here.
	if music.is_empty():
		out_music = engine.out_music if _band_fade_start < 0 else _with_band(engine.out_landmark.duplicate(), from)
	elif engine.band_muted:
		out_music = music
	else:
		out_music = _with_band(music, from)
	if not music.is_empty() and engine.landmark_live():
		for i in frames:
			out_music[i] += engine.out_landmark[i]


func _commit_band_parameters(at: int, values: Dictionary, released: bool, lift: bool, reason: String) -> void:
	if ace != null:
		ace.commit_parameters(at, values, released and not _release_answered, lift, reason, {"phrase_step": engine._bar_step, "phrase": engine._parameter_phrase_due})
	if values.has("approach"):
		if _on_keepalive_thread:
			_deferred_landmark_approach = float(values["approach"])
		else:
			_deferred_landmark_approach = -1.0
			landmark_moment(_landmark_id(), float(values["approach"]))


func _hand_over_band() -> void:
	if not ace_playing():
		if ace == null and ace_verified() and not SimClock.ticks and not _flow_queue.is_empty():
			return
		_ace_flight = false
		_handover_at = -1
		_unmute_band()
		return
	if engine.band_muted or _handover_at >= 0:
		return
	if _band_fade_start < 0 or _band_fade_start > engine.clock:
		_band_fade_start = ace.sound_from()
	engine.band_muted = _band_fade_start >= 0 and engine.clock >= _band_fade_start + AceSequencer.STOP_RAMP


func _with_band(music: PackedVector2Array, from: int) -> PackedVector2Array:
	var band := engine.out_music
	var n := mini(music.size(), band.size())
	if _band_fade_start < 0:
		for i in n:
			music[i] += band[i] - engine.out_landmark[i]
		return music
	var inv := 1.0 / AceSequencer.STOP_RAMP
	for i in n:
		var g := clampf(1.0 - float(from + i - _band_fade_start) * inv, 0.0, 1.0)
		if g > 0.0:
			music[i] += (band[i] - engine.out_landmark[i]) * g
	return music


func _unmute_band(from := -1) -> void:
	_band_fade_start = -1
	if not engine.band_muted:
		return
	engine.band_muted = false
	_unmute_at = from if from >= 0 else engine.clock


func _unmute_for_handover(frames: int) -> void:
	if _handover_at >= 0 and engine.band_muted and engine.clock + frames > _handover_at - UNMUTE_RAMP:
		_unmute_band(_handover_at - UNMUTE_RAMP)


func _fade_in_band(from: int, frames: int, landmark := PackedVector2Array()) -> void:
	if _unmute_at < 0:
		return
	if from >= _unmute_at + UNMUTE_RAMP:
		_unmute_at = -1
		return
	var band := engine.out_music
	var n := mini(frames, band.size())
	for i in n:
		var g := clampf(float(from + i - _unmute_at) / UNMUTE_RAMP, 0.0, 1.0)
		if g >= 1.0:
			break
		var hum := Vector2.ZERO if landmark.is_empty() else landmark[i]
		band[i] = (band[i] - hum) * g + hum
	engine.out_music = band


# Godot audio buffer (512-1024 frames) is under half the queue.
func _gap_is_stall(gap_usec: int) -> bool:
	return gap_usec * Harmony.RATE * 2 > queue_target * 1000000


func _deepen_on_skip() -> void:
	_deepen_for(_music_pb.get_skips())


func _deepen_for(skips: int) -> void:
	if skips <= _skips_seen:
		return
	var took := skips - _skips_seen
	_skips_seen = skips
	if queue_target + 1024 <= mini(_ring_capacity, PLAY_AHEAD) - 1024:
		queue_target += 1024
		print("ACE music: the ring ran dry (%d skips) at frame %d, stage %d, %d ms since the last pump; queue target now %d frames" % [took, Engine.get_process_frames(), _stage_now, _ace_gap_usec / 1000, queue_target])


func _note_stall(gap_usec: int) -> void:
	var skips := _music_pb.get_skips()
	if skips > _skips_seen:
		print("ACE music: a %d ms gap between pumps outlasted the queue (%d skips) at frame %d, stage %d%s" % [gap_usec / 1000, skips - _skips_seen, Engine.get_process_frames(), _stage_now, ", launch armed" if _launch_armed else ""])
	_skips_seen = skips


func _note_park_hold(gap_usec: int) -> void:
	var skips := _music_pb.get_skips()
	if skips > _skips_seen:
		print("ACE music: a park cue's hold emptied the ring (%d skips) at frame %d, stage %d, %d ms since the last pump" % [skips - _skips_seen, Engine.get_process_frames(), _stage_now, gap_usec / 1000])
	_skips_seen = skips


# The band keeps the engine's clock on every render, a stall's cushion included. Through its own
# players it steps its voices, or only its clock while it is silent.
func _ace_render(frames: int, live: bool) -> PackedVector2Array:
	if ace == null:
		return PackedVector2Array()
	if ace.native_mode:
		if ace.active():
			ace.step_native(frames)
		else:
			ace.advance(frames)
		return PackedVector2Array()
	if live:
		return ace.render(frames).duplicate()
	ace.advance(frames)
	return PackedVector2Array()


func ace_wanted() -> bool:
	var tuning = ctx.get("tuning")
	return tuning != null and tuning.option(Tuning.MUSIC_KEY) == "ace"


func ace_verified() -> bool:
	if ctx == null or _ace_failed or not ace_wanted():
		return false
	var active_manifest := ace_manifest
	var stage_manifest := String(_music_row(1)["ace_manifest"])
	if active_manifest == "" or stage_manifest == "":
		return false
	var cache_key := "%s|%s|%s" % [active_manifest, stage_manifest, MusicRows.stem_dir]
	if cache_key != _ace_verified_key:
		_ace_verified_key = cache_key
		_ace_verified_ok = MusicRows.pack_on_disk(active_manifest) and MusicRows.pack_on_disk(stage_manifest)
	return _ace_verified_ok


func ace_ready() -> bool:
	if ace_manifest == "":
		return false
	if _ace_failed or not ace_wanted():
		_ensure_full_band_bakes()
		return false
	if ace != null and _ace_from == ace_manifest:
		return true
	var loaded: AceSequencer = null
	if _ace_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ace_task)
		_ace_task = -1
	if not _ace_slot.is_empty() and _ace_loaded_from == ace_manifest:
		loaded = _ace_slot[0]
	_ace_slot = []
	if loaded == null:
		_settle_ace_ahead(ace_manifest)
		loaded = AceSequencer.new(ace_manifest)
	if not loaded.ready():
		_ace_failed = true
		ace_missing = loaded.missing
		_ensure_full_band_bakes()
		push_warning("ACE music: missing %s; playing the synth engine instead" % ace_missing)
		return false
	if ace != null:
		var swap_ramp: int = clampi(int(ace.grid_beat * 1.5), AceSequencer.STOP_RAMP, int(AceSequencer.RATE * 0.8))
		loaded.take_over(ace, swap_ramp)
	ace = loaded
	ace.native_mode = _device_live()
	_ace_from = ace_manifest
	ace.clock = _render_from if _render_from >= 0 else engine.clock
	ace.set_breath(breath())
	ace.set_pump(DeckMoves.pump_for(deck_style()) if not ace.flat and bool(MusicArbiter.resolve(_arbiter_state())["allow_dj"]) else {})
	ace.ultimate_lift = _ult_lift
	_melody_lease.bump_epoch()
	_prime_band_parameters()
	return true


func _ace_fight_floor() -> float:
	if engine.mode != MusicEngine.PLAY or engine.track == "level":
		return 0.0
	if engine.track == "warden" and engine.section == "open" and engine._cadence_bar < 0:
		return 0.0
	return engine._floor()


func _prime_band_parameters() -> void:
	ace.set_fight_floor(_ace_fight_floor())
	ace.parameter_enabled = engine.parameter_source.is_valid()
	if ace.parameter_enabled:
		ace.parameters = engine.parameter_committed_values.duplicate()
		ace.parameter_released = engine.parameter_committed_released and not _release_answered
		ace._parameter_danger_floor = engine.parameter_committed_danger_floor
		ace.pressure = float(ace.parameters.get("threat", 0.0))
		ace.ultimate_lift = engine.ultimate_lift


var _music_warned := {}


func _warn_music_once(key: String, message: String) -> void:
	if _music_warned.has(key):
		return
	_music_warned[key] = true
	_emit_music_warning(message)


func _emit_music_warning(message: String) -> void:
	push_warning(message)


func _music_stages() -> Variant:
	var stages = ctx.get("stages") if ctx != null else null
	return stages if stages != null else MusicRows.StageDefs


func _music_row(stage: int) -> Dictionary:
	var stages = _music_stages()
	return MusicRows.resolve(stages.of(stage), "", stages)


func _stage_theme(stage: int) -> int:
	var stages = _music_stages()
	return MusicRows.stage_theme(stages.of(stage), stages)


func _boss_row() -> Dictionary:
	var world := _world_now()
	if world == 0:
		return {}
	var flow = ctx.get("flow")
	return flow.boss_row(world) if flow != null and flow.has_method("boss_row") else Worlds.boss_of(world)


func _boss_track() -> String:
	var track := str(_boss_row().get("music", "brindle"))
	if not track in MusicEngine.BOSS_TRACKS:
		_warn_music_once("boss_track_" + track, "music: boss track '%s' has no music yet; playing brindle" % track)
		return "brindle"
	return track


func _ace_package_for(stage: int) -> String:
	var manifest: String = _music_row(stage)["ace_manifest"]
	if manifest != "":
		return manifest.get_base_dir().get_file()
	var row: Dictionary = _music_stages().of(stage)
	var package := str(row.get("music", {}).get("ace", ""))
	if package != "":
		_warn_music_once("ace_" + package, "music: ACE package '%s' is not loadable; playing the synth band" % package)
	return ""


# Starts the stage's band at at. Returns the written build the start played, as _start_build does.
func _ace_stage(stage: int, at: int, fight := false, start := _START_OTHER, back_in_fight := false) -> Dictionary:
	if radio_hold != "":
		return {}
	var led := _table_phase if not fight and _table_leads() else ""
	_moment_playing = "" if fight or led != "" else TuneMoments.top(_moments, tune_available)
	if led != "" and at >= 0 and stage == _stage_now and _plays_parks_band() and (ace.mode == "level" or ace.table != ""):
		# The same pack goes on: a new start would go back to its first bar.
		ace.start_table(led, _table_share)
		return {}
	var tune := level_tune(stage, fight or led != "")
	var manifest: String = MusicRows.resolve(tune)["ace_manifest"] if tune != "" else _music_row(stage)["ace_manifest"]
	_select_ace_manifest(manifest)
	if (at < 0 and _launch_armed) or (_ace_flight and ace_playing()):
		_ace_arrival_stage = stage
		_ace_arrival_at = -1
		return {}
	_ace_arrival_stage = 0
	_ace_arrival_at = -1
	var band_bar := _band_bar()
	if (manifest != "" if tune != "" else _ace_package_for(stage) != "") and ace_ready():
		_ace_flight = false
		_handover_at = -1
		_prime_band_parameters()
		ace.table_share = _table_share
		var build := _start_build(at if at >= 0 else engine.clock, band_bar, start,
			func(begin: int, with_build: bool): ace.start_level(begin, fight, with_build, back_in_fight, led))
		engine.grid = ace
		_fit_engine_pivot()
		return build
	if _ace_flight and ace_playing():
		return {}
	_ensure_full_band_bakes()
	_ace_end(ace.grid_beat if ace_playing() else AceSequencer.STOP_RAMP)
	return {}


# Moves the engine's fight, while it still waits on its pivot, to where the band's pivot ends, so a
# Warden's band that pivots into the fight late, from the engage or long after it, lands on the
# engine's bar lines.
func _fit_engine_pivot() -> void:
	if ace_playing() and ace.pending.get("section", "") == "pivot":
		engine.fit_pivot(int(ace.pending["at"]) + ace.section_frames("pivot"))


# The band's next bar while the recorded band leads, read before a new pack replaces it; -1 otherwise.
func _band_bar() -> int:
	return ace.next_bar() if _on_ace_grid() else -1


# Starts the loaded pack at at through begin(at, with_build). An opening or a harder phase arriving
# plays the pack's written build once a fight attempt (never a retried attempt's opening), on the
# playing band's next bar (band_bar) when it leads. A record put on is no fight attempt: its build
# plays every time, at at. Returns {at, loop_at}: the frame the build really starts on (later than
# asked when the band needs its join) and the frame the loop body starts on; {} when no build plays.
func _start_build(at: int, band_bar: int, start: int, begin: Callable) -> Dictionary:
	var build := ace.build_frames
	if start == _START_OTHER or (start == _START_OPENING and _retry_attempt) or (start != _START_RECORD and _builds_played.has(_ace_from)):
		build = 0
	if build <= 0:
		begin.call(at, false)
		return {}
	if start != _START_RECORD:
		_builds_played[_ace_from] = true
		if band_bar >= 0:
			at = band_bar
	begin.call(at, true)
	var took := int(ace.pending.get("at", at))
	return {"at": took, "loop_at": took + build}


# A fight attempt starts: a stage entered or retried, a boss arena entered or retried.
func _new_attempt(retry: bool) -> void:
	_builds_played.clear()
	_retry_attempt = retry


func _select_ace_manifest(manifest: String) -> void:
	if manifest != _ace_row_manifest:
		if ace_manifest == _ace_row_manifest:
			ace_manifest = manifest
			_ace_failed = false
			ace_missing = ""
		_ace_row_manifest = manifest


func music_state() -> Dictionary:
	var zone := ""
	if ctx != null and ctx.get("run") != null:
		zone = lap_tune if _lap_rides else MusicRows.zone_id(int(ctx.run.stage), _music_stages())
	var pack := _ace_from.get_base_dir().get_file().replace("_", "-") if ace_playing() else ""
	return {"mode": MusicEngine.MODE_NAMES[engine.mode], "track": engine.track, "section": engine.section,
		"lounge": engine.lounge, "zone": zone, "pack": pack}


func _tend_ear(delta: float) -> void:
	if spinning != "":
		return
	var state := music_state()
	var id := _ear.listen(TuneRows.key_of(state), delta)
	if id != "":
		tune_heard.emit(id)
	# A finale can unlock a take without adding a second copy of its parent record.
	var pack := _pack_ear.listen(state.pack, delta)
	for record: String in TuneRows.FOUND_WITH.get(pack, []):
		tune_heard.emit(record)
	if pack == "" or not TuneRows.row(pack).is_empty() or ctx == null or ctx.get("root") == null:
		return
	var deck = ctx.root.get("radio_deck")
	if deck != null:
		for take in RadioTakes.takes():
			if take.found.on == "heard" and take.found.tune == pack:
				deck.find(take.id)


func knows_tune(id: String) -> void:
	_ear.knows(id)


# at: the frame the record starts on, now if it is left out.
func spin(id: String, live := false, row: Dictionary = {}, at := -1) -> bool:
	if row.is_empty():
		row = TuneRows.row(id)
	if row.is_empty() or not sound_ready:
		return false
	if not live:
		if not _spin_replaced:
			_spin_restore = engine.parameter_source
			_spin_replaced = true
		engine.set_parameter_source(func(): return {"threat": SPIN_ENERGY[spin_detent]})
	elif _spin_replaced:
		engine.set_parameter_source(_spin_restore)
		_spin_restore = Callable()
		_spin_replaced = false
	spinning = id
	_spin_side = []
	engine.cancel_pending()
	var start := maxi(at, engine.clock)
	if ace_playing():
		ace.set_bay(false)
	var source: Dictionary = row["source"]
	var kind := String(source["kind"])
	if kind == "menu":
		var won := bool(source.get("won", true))
		engine.schedule_mode(start, MusicEngine.IDLE)
		engine.menu_theme(source["pack"], won, start)
		_ace_named(id if MusicRows.take_manifest(id) != "" else String(source["pack"]), start, false, won)
		return true
	if kind == "boss" or (kind == "pack" and source.has("boss")):
		_ensure_full_band_bakes()
		var boss := String(source["boss"])
		engine.force_track(boss, MusicRows.stage_theme(boss), "1", true)
		var opening := String(source.get("pack", boss))
		_ace_named(opening, start, true, true, _START_OTHER if live else _START_RECORD)
		if not live:
			_spin_side = PhaseMusic.record_side(boss, opening, pack_available)
			_spin_part = 0
			_read_next_part()
		return true
	var zone := String(source["zone"])
	var zone_theme := MusicRows.stage_theme(zone)
	var miniboss: bool = source.get("pack", "") == "miniboss"
	if miniboss or zone_theme == 2:
		_ensure_full_band_bakes()
	engine.force_track("miniboss" if miniboss else ("warden" if kind == "warden" else "level"), zone_theme)
	if miniboss:
		_ace_named("miniboss", start, true, true, _START_OTHER if live else _START_RECORD)
		return true
	var tune: String = MusicRows.take_manifest(id) if kind == "pack" and id.begins_with("take-") else (MusicRows.ROWS.get(id, {}).get("ace_manifest", "") if kind == "pack" else "")
	_select_ace_manifest(tune)
	if tune == "" or not ace_ready():
		_select_ace_manifest(MusicRows.resolve(zone)["ace_manifest"])
	if ace_ready():
		_ace_flight = false
		_handover_at = -1
		_prime_band_parameters()
		var fight := kind == "warden" and at > engine.clock
		ace.start_level(start, fight)
		engine.grid = ace
		if kind == "warden" and not fight:
			ace.commit_warden()
	else:
		_ace_end()
	if kind == "lounge" or source.get("lounge", false):
		engine.set_lounge(true)
		if ace_playing():
			ace.set_bay(true)
	return true


# A boss's record at the jukebox plays the whole fight: each phase runs once to its last note, the next
# comes in on its build, and after the last phase the record goes round again.
func _tend_spin_side() -> void:
	if _spin_side.size() < 2 or not ace_playing() or not ace.pending.is_empty():
		return
	var end := ace.song_end()
	if end < 0 or end - ace.clock > _SPIN_PART_AHEAD:
		return
	_spin_part = (_spin_part + 1) % _spin_side.size()
	var _build := _ace_named(_spin_side[_spin_part], end, true, true, _START_RECORD)
	ace.let_go_at_start()
	_log_cue(["jukebox", _spin_side[_spin_part], "song_end", end, 1.0])
	_read_next_part()


func _read_next_part() -> void:
	if _spin_side.size() > 1:
		read_ace_ahead(MusicRows.resolve(_spin_side[(_spin_part + 1) % _spin_side.size()])["ace_manifest"])


func set_spin_detent(detent: int) -> void:
	spin_detent = clampi(detent, 0, SPIN_ENERGY.size() - 1)


func stop_spin() -> void:
	if spinning == "":
		return
	_release_spin()
	engine.cancel_pending()
	var at := engine.next_beat()
	engine.schedule_mode(at, MusicEngine.IDLE)
	engine.menu_theme("title", true, at)
	_menu_home(at)


func _release_spin() -> void:
	if spinning == "":
		return
	spinning = ""
	_spin_side = []
	if _spin_replaced:
		engine.set_parameter_source(_spin_restore)
		_spin_restore = Callable()
		_spin_replaced = false
	if ace_playing():
		ace.set_bay(false)


# after_song: the record waits for the last note of the one that plays. Without it, it cuts in at once.
func radio_play(id: String, record: String, pinned := false, after_song := false) -> bool:
	var parent := TuneRows.row(record)
	if parent.is_empty() or not sound_ready:
		return false
	if radio_finale and _in_boss_arena():
		return false
	var boss_before := _active_boss_track() if _in_boss_arena() else ""
	var play_id := record
	var row := parent
	if id != record and MusicRows.take_manifest(id) != "":
		var source: Dictionary = parent["source"].duplicate()
		if source["kind"] != "menu":
			source["kind"] = "pack"
			source["pack"] = id
		row = parent.duplicate()
		row["source"] = source
		play_id = id
	var at := _song_end() if after_song else -1
	var spun := spin(play_id, true, row, at)
	if at >= 0:
		ace.let_go_at_start()
	if not spun:
		return false
	radio_hold = id
	radio_pinned = pinned
	_tend_deck()
	if boss_before != "" and _radio_boss.is_empty():
		_radio_boss = ["boss_arena_entered", boss_before]
	_radio_args = [id, record, pinned]
	_radio_respin_due = false
	_log_cue(["radio", id, "needle", engine.clock, 1.0])
	return true


func _radio_respin() -> void:
	if _radio_args.size() == 3:
		radio_play(_radio_args[0], _radio_args[1], _radio_args[2])


# Seconds until the song on the radio has played to its last note: INF while none is known, 0 where no recorded band plays.
func radio_song_left() -> float:
	if radio_hold == "":
		return INF
	if not ace_playing():
		return 0.0
	var end := ace.song_end()
	return float(end - ace.clock) / Harmony.RATE if end >= 0 else INF


# The frame on which the playing song ends, or -1 without one.
func _song_end() -> int:
	return ace.song_end() if ace_playing() else -1


# after_song: the score waits for the last note of the song that plays. Without it, it is back on the next bar.
func radio_release(after_song := false) -> void:
	if radio_hold == "":
		return
	var held_boss := _active_boss_track()
	_radio_drop("")
	if not sound_ready or ctx == null or ctx.get("flow") == null or not ctx.flow.in_play():
		return
	var plan := MusicArbiter.resolve(_arbiter_state())
	if plan["owner"] in [MusicArbiter.OWNER_BOSS, MusicArbiter.OWNER_BOSS_FINALE] and held_boss in MusicEngine.BOSS_TRACKS:
		engine.cancel_track_changes()
		_begin_boss("boss_arena_entered", held_boss)
		engine.set_brindle_phase(_boss_phase)
		if _boss_phase > 1 or bool(plan["is_boss_finale"]):
			_phase_music_done = 1
			phase_music(_boss_phase)
		_log_cue(["radio", "score", "bar", engine.next_bar(), 1.0])
		return
	if _lap_rides:
		_lap_band(engine.next_bar())
		return
	if _stage_now <= 0:
		return
	engine.cancel_track_changes()
	if plan["owner"] == MusicArbiter.OWNER_WARDEN:
		engine.force_track("warden", _stage_theme(_stage_now))
	elif is_instance_valid(_miniboss):
		engine.force_track("level", _stage_theme(_stage_now))
		engine.begin_miniboss()
	else:
		engine.force_track("level", _stage_theme(_stage_now))
	_moment_playing = ""
	var at := _song_end() if after_song else -1
	_ace_return(_stage_now, at if at >= 0 else engine.next_bar())
	if at >= 0:
		ace.let_go_at_start()
	_log_cue(["radio", "score", "bar", at if at >= 0 else engine.next_bar(), 1.0])


func _radio_drop(reason: String) -> void:
	if radio_hold == "":
		return
	radio_hold = ""
	radio_pinned = false
	_radio_args = []
	_radio_boss = []
	_radio_respin_due = false
	_release_spin()
	if reason != "":
		radio_yielded.emit(reason)


func set_radio_silenced(on: bool) -> void:
	if radio_silenced == on:
		return
	radio_silenced = on
	_apply_volumes()


# Holds music and room tone at nothing, whatever the radio plans, until it is let go.
func set_stillness(on: bool) -> void:
	if stillness == on:
		return
	stillness = on
	_apply_volumes()


func score_tune_wanted() -> String:
	var top := TuneMoments.top(_moments, tune_available)
	if top != "":
		return top
	if _stage_now <= 0 or ctx == null or ctx.get("run") == null:
		return ""
	var zone := MusicRows.zone_id(_stage_now, _music_stages())
	return ("warden-" if _warden_engaged else "roam-") + zone


# The score plays a tune for something on the screen: a strong enemy, an event, a special.
func plays_for_something() -> bool:
	return radio_hold == "" and (_champion_hyped or _moment_playing != "" or _ult_armed)


func moment_live() -> bool:
	return TuneMoments.top(_moments, tune_available) != ""


# A miniboss's own tune is on: a record found in its fight is not put on. It is on its station from then on.
var miniboss_plays: bool:
	get: return _moments.any(func(m: Dictionary) -> bool: return m.kind == "miniboss" and tune_available.call(String(m.id)))


func tune_unheard(id: String) -> bool:
	return id != "" and not TuneRows.row(id).is_empty() and not _ear.heard(id)


func title_theme(theme: String) -> void:
	var row := _title_bed if theme == "A" else "title-" + theme.to_lower()
	if not MusicRows.ROWS.has(row) or not title_available.call(row):
		row = "title"
	if row == title_row:
		return
	title_row = row
	if _on_title and sound_ready:
		_ace_named(title_row, engine.next_bar())
		_on_title = true


func title_now() -> String:
	if title_row == "title" and _title_bed == "title-a" and title_available.call("title-a"):
		return "title-a"
	return title_row


func summary_row(won: bool) -> String:
	if won and not title_available.call(WON_SUMMARY_ROW) and title_available.call("title-c"):
		return "title-c"
	return "summary"


func camp_theme(open: bool) -> void:
	if camp_open == open:
		return
	camp_open = open
	_camp_activities.clear()
	if sound_ready and spinning == "" and radio_hold == "":
		_menu_home(engine.next_bar())


func camp_activity(id: String, active: bool) -> void:
	if not camp_open or active == _camp_activities.has(id):
		return
	if active:
		_camp_activities[id] = true
	else:
		_camp_activities.erase(id)
	if sound_ready and spinning == "" and radio_hold == "":
		_menu_home(engine.next_bar())


func _menu_home(at: int) -> void:
	if camp_open and title_available.call("camp"):
		_ace_named(TuneMoments.camp_tune(_camp_activities, tune_available), at)
		return
	_ace_named(title_now(), at)
	_on_title = true


# Starts the pack named id at at. Returns the written build the start played, as _start_build does.
func _ace_named(id: String, at: int, boss := false, won := true, start := _START_OTHER) -> Dictionary:
	_summary_due = -1
	_on_title = false
	_ace_arrival_stage = 0
	_ace_arrival_at = -1
	var manifest := MusicRows.resolve_manifest(MusicRows.take_manifest(id))
	var keep := manifest == _ace_from and ace_playing() and ace.mode == "menu"
	var band_bar := _band_bar()
	_select_ace_manifest(manifest)
	if ace_ready():
		# A queued menu carries the gains it was scheduled with. Rebuild it
		# if leaving play cleared the readings that shaped those gains.
		if keep and not boss and ace.parameters == engine.parameter_committed_values:
			return {}
		_ace_flight = false
		_handover_at = -1
		_prime_band_parameters()
		var build := {}
		if boss:
			build = _start_build(at, band_bar, start, ace.start_boss)
		else:
			ace.start_menu(at, won)
		engine.grid = ace
		return build
	_ensure_full_band_bakes()
	_ace_end(ace.grid_beat if ace_playing() else AceSequencer.STOP_RAMP)
	return {}


func _in_boss_arena() -> bool:
	if _flow_state == "boss":
		return true
	var flow_node = ctx.get("flow") if ctx != null else null
	return flow_node != null and flow_node.has_method("state_name") and String(flow_node.state_name()) == "boss"


func _active_boss_track() -> String:
	if not _radio_boss.is_empty():
		return String(_radio_boss[1])
	if _boss_arena_track != "":
		return _boss_arena_track
	if _in_boss_arena():
		return _boss_track()
	return ""


func _has_live_champion() -> bool:
	for id in _champions:
		if is_instance_valid(_champions[id]):
			return true
	return false


func _champion_pack_id() -> String:
	for id in _champion_euro:
		if _champions.has(id) and is_instance_valid(_champions[id]):
			var final_track := PhaseMusic.champion_final(pack_available, _overtime_ring > 0)
			if final_track != "":
				return final_track
	var champion := TuneMoments.remixed("champion", PhaseMusic.CHAMPION, _remixes, tune_available)
	if champion == PhaseMusic.CHAMPION and not pack_available.call(PhaseMusic.CHAMPION):
		return ""
	return champion


func _arbiter_state() -> Dictionary:
	var flow_node = ctx.get("flow") if ctx != null else null
	var in_play := true
	if flow_node != null and flow_node.has_method("in_play"):
		in_play = bool(flow_node.in_play())
	elif _flow_state != "":
		in_play = _flow_state in ["stage", "beacon", "gates", "launch", "boss"]
	var boss_active := _in_boss_arena() or _boss_arena_track != ""
	var sealed := flow_node != null and bool(flow_node.get("sealed"))
	return {
		"flow": _flow_state,
		"in_play": in_play,
		"boss_active": boss_active,
		"boss_track": _active_boss_track() if boss_active else "",
		"boss_finale": radio_finale or (boss_active and PhaseMusic.is_final(_boss_phase)),
		"launch_armed": _launch_armed,
		"warden_fighting": _warden_fighting,
		"warden_engaged": _warden_engaged,
		"warden_sealed": sealed,
		"ult_flight": _ult_armed and (_ult_took_band or _ace_flight),
		"radio_hold": radio_hold,
		"radio_pinned": radio_pinned,
		"champion_alive": _has_live_champion() and _champion_pack_id() != "",
		"moment_id": TuneMoments.top(_moments, tune_available),
		"miniboss_live": is_instance_valid(_miniboss),
		"stage": _stage_now,
	}


func _restore_champion_pack(at: int) -> bool:
	var pack := _champion_pack_id()
	if pack == "":
		return false
	_champion_hyped = true
	_ace_named(pack, at, true)
	return true


func _disarm_ultimate() -> void:
	_ult_armed = false
	_ult_took_band = false


func _ace_return(stage: int, at: int) -> void:
	var plan := MusicArbiter.resolve(_arbiter_state())
	match plan["owner"]:
		MusicArbiter.OWNER_WARDEN:
			_ace_stage(stage, at, true, _START_OTHER, true)
		MusicArbiter.OWNER_CHAMPION:
			if not _restore_champion_pack(at):
				_ace_stage(stage, at, false)
		MusicArbiter.OWNER_ULT, MusicArbiter.OWNER_LAUNCH, MusicArbiter.OWNER_DEAD:
			return
		_:
			_ace_stage(stage, at, false)


func _ult_band_stays_off() -> void:
	_ult_took_band = false
	_ace_arrival_stage = 0
	_ace_arrival_at = -1


func _ace_end(ramp := AceSequencer.STOP_RAMP) -> void:
	_ace_arrival_stage = 0
	_ace_arrival_at = -1
	engine.grid = null
	_ace_flight = false
	_handover_at = -1
	if ace != null and ace.mode != "off":
		ace.stop(ramp)
	_unmute_band()
	_release_grid()


func _ace_end_at(at: int) -> void:
	if not ace_playing():
		_ace_end()
		return
	_ace_arrival_stage = 0
	_ace_arrival_at = -1
	_ace_flight = false
	ace.cancel_shots()
	ace.set_pump({})
	ace.stop_at(at, AceSequencer.STOP_RAMP)
	_handover_at = at


func ace_playing() -> bool:
	return ace != null and ace.mode != "off"


# Applies the run's queued flow changes, then renders frames of music, in the order a frame does;
# for callers without live output that drive the transport themselves. With live output the live
# pump owns the transport, so this refuses.
func advance_music(frames: int) -> void:
	if live_output:
		push_error("advance_music: live output owns the music transport")
		return
	_flush_flow()
	var left := frames
	while left > 0:
		var chunk := mini(left, 4096)
		_pump(chunk)
		left -= chunk


func _answer_release() -> void:
	if _release_answered and not engine.parameters_released():
		_release_answered = false
	if not ace.lead_returned:
		return
	_release_answered = engine.parameters_released()
	ace.clear_release()
	ace.lead_returned = false


func _release_grid() -> void:
	if engine.grid != null and not ace_playing():
		engine.grid = null


func breath() -> String:
	return ctx.tuning.option(Tuning.BREATH_KEY) if ctx.tuning != null else "hard"


func set_breath(style: String) -> void:
	if ctx.tuning != null:
		ctx.tuning.set_option(Tuning.BREATH_KEY, style)
	if ace != null:
		ace.set_breath(breath())


func live_key() -> int:
	if not ace_playing():
		return engine.key
	return ace.key_at(_heard_sample(ace.clock))


# What a sound does to the music when it starts: nothing, unless the fight's mix has a row for it.
func _duck_for_sound(sound: String, priority: int) -> void:
	if priority >= 2:
		_duck_by("event_duck")
	if sound in DANGER_SOUNDS:
		_duck_danger_bass(0.45)


func _duck_by(key: String) -> void:
	var row: Array = fight_mix().get(key, [])
	if not row.is_empty():
		_duck(row[0], row[1])


func _duck_danger_bass(hold_s: float) -> void:
	if fight_mix().has("danger_bass"):
		engine.duck_bass(fight_mix()["danger_bass"], hold_s)


# A fanfare that marks a moment is heard over the whole band.
func _duck_for_moment(kind: String, hold_s: float, amount := 0.6) -> void:
	var row := fight_mix()
	if not row.has("moments") or kind in row["fight_moments"] or (not _room_wanted and kind in row["moments"]):
		_duck(amount, hold_s)


# The player's own hard hit takes the music's place for its blow, the more the harder it is.
func _kick_music(strength: float, from: String) -> void:
	var row: Dictionary = fight_mix().get("kick", {})
	if row.is_empty() or strength < float(row[from]):
		return
	var full := float(row["full_force"]) if from == "force_from" else 1.0
	var _opened := music_dsp.kick(row, clampf(inverse_lerp(float(row[from]), full, strength), 0.0, 1.0), band_on_players())


func _duck(amount: float, hold_seconds: float) -> void:
	engine.duck(amount, hold_seconds)
	if ace_playing():
		ace.duck(amount, hold_seconds)


# By voice: [sound, level, when it began, whether it is the body of a hard blow or its answer].
var _voice_db := {}
var _roomed := {}
var _room_for := ""
var _room_until_ms := -1
var _room_scanned_ms := -100000
var _cue_context := {"motif": "", "world": 0}
const HORDE_SFX_TICK_CAP := 2
const HORDE_MOOK_TICK_CAP := 1
const HORDE_GATED_ENEMY_KINDS := ["enemy_rebounded", "enemy_pinned", "swarm_scattered", "tenacity_gained",
	"shield_vaulted", "hold_broken", "hold_ended", "enemy_ringed_out"]
var _horde_tick_id := -1
var _horde_on_cached := false
var _horde_sfx_count := 0
var _horde_kind_counts := {}


func _make_room(kind: String, sound: String) -> void:
	if not MixRows.MAKE_ROOM.has(sound):
		return
	var row: Dictionary = MixRows.MAKE_ROOM[sound]
	var hold := float(row["hold_s"])
	var now_ms := SimClock.display_msec()
	if row.has("only") and now_ms < _room_until_ms and _room_for != sound:
		return
	if not row.has("only"):
		if now_ms < _room_until_ms and _room_for != "" and not MixRows.MAKE_ROOM.get(_room_for, {}).has("only"):
			if _room_for == sound:
				_room_until_ms = maxi(_room_until_ms, now_ms + int(hold * 1000.0))
				if _sfx != null and now_ms - _room_scanned_ms >= 150:
					_room_scanned_ms = now_ms
					_duck_voices_for_room(kind)
					_duck_spatial_for_room(kind)
				return
			if float(MixRows.MAKE_ROOM[_room_for]["db"]) < float(row["db"]):
				return
		_restore_roomed()
	_room_for = sound
	_room_until_ms = now_ms + int(hold * 1000.0)
	_tend_hardware()
	_room_scanned_ms = now_ms
	_log_cue([kind, sound, "room", engine.clock, hold, float(row["db"]), row.get("only", [])])
	_duck_spatial_for_room(kind)
	if _sfx != null:
		_duck_voices_for_room(kind)


func _duck_voices_for_room(kind: String) -> void:
	for id in _voice_db:
		var vrow: Array = _voice_db[id]
		var room := _room_offset(vrow[0])
		if room != 0.0 and not _roomed.has(id) and _voice_live(id):
			_roomed[id] = vrow[1]
			_voice_level(id, float(vrow[1]) + room)
			_log_gain(kind, vrow[0], "duck", vrow[2], room)


func _duck_spatial_for_room(kind: String) -> void:
	for i in _spatial_slots.size():
		var slot: Dictionary = _spatial_slots[i]
		var p: AudioStreamPlayer3D = slot["player"]
		if not is_instance_valid(p) or not p.playing or _spatial_roomed.has(i):
			continue
		var snd := String(slot["sound"])
		var room := _room_offset(snd)
		if room != 0.0:
			var base_vol := float(slot.get("base_db", p.volume_db))
			_spatial_roomed[i] = [base_vol, int(slot["seq"]), snd]
			p.volume_db = base_vol + room
			_log_gain(kind, snd, "duck", engine.clock, room)


func _on_enemy_attack_phase(facts: Dictionary) -> void:
	if sound_ready and String(facts.get("phase", "")) == "windup":
		if not _admit_horde_event("enemy_windup", 1):
			return
		_make_room("enemy_windup", "threat_window")


func room_state() -> Dictionary:
	return {"for": _room_for, "until_ms": _room_until_ms}


func room_offset_of(sound: String, sounding := true) -> float:
	return _room_offset(sound, sounding)


func reset_room_for_tests() -> void:
	_last_start.clear()
	_small_at = -100.0
	_warned_at = -100.0
	_pack_called_at.clear()
	_room_until_ms = -1
	_room_for = ""
	_restore_roomed()


# No sounds alive. With "full", a big crowd whose sounds of this tick are all taken.
func clear_crowd_for_tests(full := false) -> void:
	_live_sfx_voices()
	_live_ranks.fill(0)
	_horde_tick_id = int(Engine.get_process_frames()) if full else -1
	_horde_on_cached = full
	_horde_sfx_count = HORDE_SFX_TICK_CAP if full else 0


# The headless audio driver starts no effect voices: a test hands in a real player, and null when it is done.
func set_voices_for_tests(voices: AudioStreamPlaybackPolyphonic) -> void:
	_sfx = voices


func _room_offset(sound: String, sounding := true) -> float:
	if SimClock.display_msec() >= _room_until_ms:
		return 0.0
	return MixRows.room_db(_room_for, sound, sound in DANGER_SOUNDS, sounding)


# The answers that wait, one for each hard blow at most: [when the blow landed, place in the list, the call that plays it].
var _blow_answers := []
var _blow_answering := false


var _ball_blow_at := -100.0
var _last_blow_at := -100.0


# The Warden is beaten: when the ball's own blow did it, that blow gets the body only the last one has (MixRows.LAST_BLOW).
func _land_last_blow() -> void:
	if not _warden_fighting or clock - _ball_blow_at > MixRows.HARD_BLOW_S:
		return
	_last_blow_at = clock
	for sound in MixRows.LAST_BLOW["instead_of"]:
		stop(sound)
	play("enemy_struck", float(MixRows.LAST_BLOW["db"]), 1.0, "SFX", MixRows.LAST_BLOW["sound"])


# True when a hard blow of the ball that has just landed keeps this sound back, for later or for good.
func _blow_takes(kind: String, sound: String, part: Dictionary, again: Callable) -> bool:
	var row := MixRows.HARD_BLOW
	if sound in MixRows.LAST_BLOW["instead_of"] and clock - _last_blow_at <= MixRows.HARD_BLOW_S:
		_log_cue([kind, sound, "said", engine.clock, 1.0])
		return true
	if _blow_answering or clock - _hard_blow_at >= float(row["answer_s"]) or not _in_fight() or part.get("silent", false):
		return false
	var own := "%s/%s" % [kind, sound]
	var said: Array = row["said"]
	if sound in said or own in said:
		_log_cue([kind, sound, "said", engine.clock, 1.0])
		return true
	var place: int = row["answers"].find(sound)
	if place < 0 or own in row["unbroken"]:
		return false
	if _blow_answers.is_empty() or float(_blow_answers[-1][0]) != _hard_blow_at:
		_blow_answers.append([_hard_blow_at, place, again])
	elif place < int(_blow_answers[-1][1]):
		_blow_answers[-1] = [_hard_blow_at, place, again]
	_log_cue([kind, sound, "waits", engine.clock, 1.0])
	return true


func _land_hard_blow() -> void:
	_hard_blow_at = clock
	if not _in_fight():
		return
	for sound in MixRows.HARD_BLOW["cuts"]:
		stop(sound)
	_hushed = true


# What follows a hard blow: its answer, the way back of the small effects, the notes of an opened guard, and a weight class it won.
func tend_blow() -> void:
	while not _blow_answers.is_empty() and clock - float(_blow_answers[0][0]) >= float(MixRows.HARD_BLOW["answer_s"]):
		var again: Callable = _blow_answers.pop_front()[2]
		_blow_answering = true
		again.call()
		_blow_answering = false
	if _class_waits and clock >= _reward_until:
		_class_waits = false
		on_beat("heft_class_changed")
	if _hushed:
		_hushed = blow_hush_db() < 0.0
		_open_fight_room()
	if _chord_at >= 0.0 and clock >= _chord_at:
		_chord_at = -1.0
		_play_chord()


var _hushed := false
var _chord_at := -1.0


# The scene the blow belongs to is gone: nothing that still waits for it is heard in the next one.
func _forget_blow() -> void:
	_blow_answers.clear()
	_chord_at = -1.0


# A hit of the ball right after a hard one, before that one is answered, has its own thud too.
func _own_thud(kind: String, sound: String) -> bool:
	return kind == "enemy_struck" and sound in MixRows.HARD_BLOW["keeps_level"] and not _struck_by_shot and _recent_ms(sound) > 0 \
			and clock - _hard_blow_at < float(MixRows.HARD_BLOW["answer_s"]) and _in_fight()


# How far the small effects are turned down for the last hard blow.
func blow_hush_db() -> float:
	var row: Dictionary = MixRows.HARD_BLOW["hush"]
	var past := clock - _hard_blow_at - float(row["hold_s"])
	return float(row["db"]) * clampf(1.0 - past / float(row["back_s"]), 0.0, 1.0) if _in_fight() else 0.0


# How far a sound that starts now is turned down for the room another one holds.
func start_room_of(kind: String, sound: String) -> float:
	return 0.0 if _of_hard_blow(kind, sound) else _room_offset(sound, false)


# Whether a sound that starts now is the body of a hard blow of the ball. The last blow of a Warden's fight is one at any
# force, also when the fight is already over.
func _of_hard_blow(kind: String, sound: String) -> bool:
	if sound == MixRows.LAST_BLOW["sound"]:
		return true
	return kind == "enemy_struck" and sound in MixRows.HARD_BLOW["keeps_level"] and clock - _hard_blow_at <= MixRows.HARD_BLOW_S and _in_fight()


func _log_gain(kind: String, sound: String, how: String, start: int, db: float) -> void:
	_log_cue([kind, sound, how, engine.clock, start, db])


func _restore_roomed() -> void:
	if _sfx != null:
		for id in _roomed:
			if _voice_live(id):
				_voice_level(id, float(_roomed[id]))
				var voice: Array = _voice_db.get(id, ["", 0.0, -1])
				_log_gain(_room_for, voice[0], "restore", voice[2], 0.0)
	_roomed.clear()
	for i in _spatial_roomed:
		if i < _spatial_slots.size():
			var rec: Array = _spatial_roomed[i]
			var slot: Dictionary = _spatial_slots[i]
			var p: AudioStreamPlayer3D = slot["player"]
			if int(slot["seq"]) == int(rec[1]) and is_instance_valid(p) and p.playing:
				p.volume_db = float(rec[0])
				_log_gain(_room_for, String(rec[2]), "restore", engine.clock, 0.0)
	_spatial_roomed.clear()


func _hear_tool(id: String, phase: String, at: Vector3) -> void:
	_play_hardware("field_tool", Rows.sound("field_tool", {"tool": id, "phase": phase}), at, 1.0)


func _hear_splice(a: Vector3, b: Vector3) -> void:
	var at := Geometry3D.get_closest_point_to_segment(ctx.player.shown_position(), a, b)
	var pitch := clampf(1.24 - a.distance_to(b) * 0.009, 0.78, 1.16)
	_play_hardware("splice", "field_splice", at, pitch)


func _play_hardware(kind: String, sound: String, at: Vector3, pitch: float) -> void:
	if not live_output or sound.is_empty():
		return
	var stream := FoleyAudio.stream(sound)
	if stream == null:
		return
	var voice: AudioStreamPlayer3D = _hardware.get(kind)
	if voice == null:
		voice = FoleyAudio.spatial_player(kind, stream, FoleyAudio.sfx_bus(), -5.0, 32.0, 130.0)
		_hardware[kind] = voice
		add_child(voice)
	else:
		voice.stop()
		voice.stream = stream
	voice.global_position = at
	voice.pitch_scale = pitch
	_tend_hardware()
	voice.play()
	_log_cue([kind, sound, "spatial", engine.clock, voice.volume_db])


func _tend_hardware() -> void:
	for kind in _hardware:
		var level := (-9.0 if kind == "splice" else -5.0) + _room_offset("field_tool")
		var voice: AudioStreamPlayer3D = _hardware[kind]
		voice.volume_db = level
		voice.max_db = level


func _tend_room() -> void:
	_tend_hardware()
	if SimClock.display_msec() < _room_until_ms or _sfx == null:
		return
	_restore_roomed()
	if _voice_db.size() > 64:
		for id in _voice_db.keys():
			if not _voice_live(id):
				_voice_db.erase(id)


# How loud the column of rising air is that carries the ball, from 0 to 1. It gets quieter as the air tires.
func rising_air(loud: float) -> void:
	_air_loud = loud


# `shot`: the sound is of what a shot hit, not the ball; it takes the shots' lane.
func play(kind: String, db := 0.0, pitch := 1.0, bus := "SFX", sound_override := "", priority_override := -1, shot := false) -> bool:
	var sound: String = sound_override if sound_override != "" else Rows.sound(kind, cue_context())
	if kind.ends_with("_refused"):
		_menu_sounds.refused()
	var part := _fight_part(kind, sound, shot) if bus == "SFX" else {}
	sound = part.get("as", sound)
	if bus == "SFX" and _blow_takes(kind, sound, part, play.bind(kind, db + float(MixRows.HARD_BLOW["answer_db"]), pitch, bus, sound_override, priority_override, shot)):
		return false
	if not _admit(kind, sound, pitch, part, shot):
		return false
	db += float(_told["db"])
	pitch *= float(_told["pitch"])
	var tier := SfxBank.resolve(sound, pitch)
	db += story_duck_db(kind)
	var priority := Rows.priority(kind) if priority_override < 0 else priority_override
	_sound_priority[sound] = priority
	_sound_by_shot[sound] = shot
	var telegraph := _is_telegraph(kind, sound)
	if bus == "SFX":
		db += _crowd_db(kind, sound)
	var asked := pitch
	pitch = float(tier["pitch"])
	if sound in KEYED_SOUNDS or sound in KEST_SOUNDS:
		pitch *= Harmony.ratio(live_key())
		asked *= Harmony.ratio(live_key())
	_logged_pitch = asked if tier["id"] != sound else -1.0
	_last_start_ok = true
	_start(kind, sound, SfxBank.stream(tier["id"]), SfxBank.trim_db(tier["id"]) + PRIORITY_DB[priority] + db, pitch, bus)
	_logged_pitch = -1.0
	if not _last_start_ok:
		return false
	if telegraph:
		_focus()
		if EventKinds.THREAT_ROWS.has(kind) and not _warns_far:
			music_dsp.warn_gap()
	if bus == "SFX":
		_live_sfx += 1
		_live_ranks[MixRows.rank_of(sound, telegraph)] += 1
		if MixRows.MAKE_ROOM.has(sound):
			_make_room(kind, sound)
	_duck_for_sound(sound, priority)
	return true


const HEARD_NEAR_M := 10.0
const HEARD_FAR_M := 45.0
const HEARD_FAR_DB := -12.0
const DANGER_FAR_DB := 4.0
# An attack is warned of this much softer, and DANGER_FAR_DB more from afar, never less. It is what the engine's fade and
# its dulling took from a sound at the ball, 9 m from the ordinary camera: a hard blow stays louder than any of them.
const ATTACK_CAMERA_DB := 3.0
const SPATIAL_POOL_SIZE := 16
const SPATIAL_UNIT_M := 18.0
const SPATIAL_MAX_M := 140.0
# What a 3D player takes off its highs as it gets quieter, the engine's own default.
const SPATIAL_DULL_DB := -24.0
const WEATHER_EVENT_POOL_SIZE := 4


func _effective_priority(kind: String, priority_override := -1) -> int:
	if priority_override >= 0:
		return priority_override
	if EventKinds.THREAT_ROWS.has(kind):
		return int(EventKinds.THREAT_ROWS[kind]["priority"])
	return Rows.priority(kind)


static func pick_spatial_slot(slots: Array, incoming_priority: int, allow_blind_steal := false) -> int:
	for i in slots.size():
		if not bool(slots[i].get("playing", false)):
			return i
	var best_idx := -1
	var best_prio := 999
	var best_seq := 1 << 60
	for i in slots.size():
		var prio := int(slots[i].get("priority", 0))
		var seq := int(slots[i].get("seq", 0))
		if allow_blind_steal:
			if seq < best_seq:
				best_seq = seq
				best_idx = i
		elif prio <= incoming_priority:
			if prio < best_prio or (prio == best_prio and seq < best_seq):
				best_prio = prio
				best_seq = seq
				best_idx = i
	return best_idx


static func danger_distance_db(raw_distance_db: float, is_danger: bool) -> float:
	if is_danger:
		return maxf(-DANGER_FAR_DB, raw_distance_db)
	return raw_distance_db


# What a warning loses by its distance from the ball.
func _warning_distance_db(sound: String, at: Vector3) -> float:
	return 0.0 if MixRows.keeps_level(sound) else danger_distance_db(distance_db(at), true)


func spatial_pool_size() -> int:
	return _spatial_pool.size()


func spatial_slots() -> Array[Dictionary]:
	return _spatial_slots


func _ensure_spatial_pool() -> void:
	if not _spatial_pool.is_empty() or not is_inside_tree():
		return
	_spatial_slots.clear()
	for i in SPATIAL_POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.name = "SpatialSfx%d" % i
		p.bus = "SFX"
		p.unit_size = SPATIAL_UNIT_M
		p.max_distance = SPATIAL_MAX_M
		p.panning_strength = 1.6
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.autoplay = false
		add_child(p)
		_spatial_pool.append(p)
		_spatial_slots.append({"player": p, "playing": false, "priority": 0, "kind": "", "sound": "", "seq": 0, "base_db": 0.0})


func _sync_spatial_slots() -> void:
	for slot in _spatial_slots:
		var p: AudioStreamPlayer3D = slot["player"]
		slot["playing"] = is_instance_valid(p) and p.playing


func _play_spatial(kind: String, at: Vector3, sound: String, db: float, pitch: float, priority_override := -1, shot := false) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	if cam == null or (not live_output and not allow_spatial_without_live_output):
		return false
	_ensure_spatial_pool()
	if _spatial_pool.is_empty():
		return false
	_sync_spatial_slots()
	var priority := _effective_priority(kind, priority_override)
	_sound_priority[sound] = priority
	_sound_by_shot[sound] = shot
	var telegraph := _is_telegraph(kind, sound)
	var is_danger: bool = telegraph or sound in DANGER_SOUNDS
	var limit := int(VOICE_LIMIT.get(sound, MixRows.VOICE_DEFAULT))
	if EventKinds.THREAT_ROWS.has(kind) and sound == String(EventKinds.THREAT_ROWS[kind].get("sound", "")):
		limit = maxi(limit, 6)
	var same_indices: Array[int] = []
	for i in _spatial_slots.size():
		if bool(_spatial_slots[i]["playing"]) and String(_spatial_slots[i]["sound"]) == sound:
			same_indices.append(i)
	if same_indices.size() >= limit:
		same_indices.sort_custom(func(a: int, b: int) -> bool: return int(_spatial_slots[a]["seq"]) < int(_spatial_slots[b]["seq"]))
		var evict_idx := same_indices[0]
		if int(_spatial_slots[evict_idx]["priority"]) <= priority:
			var old_p: AudioStreamPlayer3D = _spatial_slots[evict_idx]["player"]
			if is_instance_valid(old_p):
				old_p.stop()
			_spatial_slots[evict_idx]["playing"] = false
			_spatial_roomed.erase(evict_idx)
	var chosen_idx := pick_spatial_slot(_spatial_slots, priority)
	if chosen_idx < 0:
		_log_cue([kind, sound, "skip", -1, pitch])
		return false
	var slot: Dictionary = _spatial_slots[chosen_idx]
	var chosen: AudioStreamPlayer3D = slot["player"]
	if not is_instance_valid(chosen):
		return false
	var crowd_adj := _crowd_db(kind, sound)
	var tier := SfxBank.resolve(sound, pitch)
	var use_pitch := float(tier["pitch"])
	if sound in KEYED_SOUNDS or sound in KEST_SOUNDS:
		use_pitch *= Harmony.ratio(live_key())
	var dist_adj := 0.0
	# Without rolloff a player still fades in a line from the camera to its `max_distance`, and dulls with its level. So a
	# danger loses up to DANGER_FAR_DB by its distance from the ball, and that fade on top. The warning of an attack has no
	# such fade: 110 m away it was 13 dB softer, and lost in the band. One that keeps its level loses neither. All of
	# them keep their side.
	var keeps := MixRows.keeps_level(sound)
	var unfaded := keeps or (is_danger and EventKinds.THREAT_ROWS.has(kind))
	chosen.max_distance = 0.0 if unfaded else SPATIAL_MAX_M
	chosen.attenuation_filter_db = 0.0 if unfaded else SPATIAL_DULL_DB
	if is_danger:
		chosen.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		dist_adj = _warning_distance_db(sound, at)
		if unfaded and not keeps:
			dist_adj -= ATTACK_CAMERA_DB
	else:
		chosen.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		chosen.unit_size = SPATIAL_UNIT_M
	var base_volume: float = SfxBank.trim_db(tier["id"]) + PRIORITY_DB[clampi(priority, 0, PRIORITY_DB.size() - 1)] + db + crowd_adj + dist_adj + story_duck_db(kind)
	var room := _room_offset(sound, false)
	_spatial_seq += 1
	slot["playing"] = true
	slot["priority"] = priority
	slot["kind"] = kind
	slot["sound"] = sound
	slot["seq"] = _spatial_seq
	slot["base_db"] = base_volume
	if room != 0.0:
		_spatial_roomed[chosen_idx] = [base_volume, _spatial_seq, sound]
	else:
		_spatial_roomed.erase(chosen_idx)
	chosen.global_position = at
	chosen.bus = MixRows.lane_bus(_lane_of(kind, sound))
	chosen.stream = SfxBank.stream(tier["id"])
	chosen.volume_db = base_volume + room
	chosen.pitch_scale = use_pitch
	chosen.play()
	_last_spatial_handle = {"slot": chosen_idx, "sound": sound, "seq": _spatial_seq}
	last_play_frame = Engine.get_process_frames()
	_log_cue([kind, sound, "now", engine.clock, use_pitch, base_volume + room])
	if room != 0.0:
		_log_gain(kind, sound, "duck", engine.clock, room)
	if telegraph:
		_focus()
		if EventKinds.THREAT_ROWS.has(kind) and not _warns_far:
			music_dsp.warn_gap()
	if MixRows.MAKE_ROOM.has(sound):
		_make_room(kind, sound)
	_duck_for_sound(sound, priority)
	return true


func play_at(kind: String, at: Vector3, db := 0.0, pitch := 1.0, bus := "SFX", sound_override := "", priority_override := -1, shot := false) -> bool:
	_last_spatial_handle = {}
	if bus == "SFX" and sound_ready and (live_output or allow_spatial_without_live_output) and is_inside_tree() and get_viewport() != null and get_viewport().get_camera_3d() != null:
		var sound: String = sound_override if sound_override != "" else Rows.sound(kind, cue_context())
		var part := _fight_part(kind, sound, shot)
		sound = part.get("as", sound)
		if _blow_takes(kind, sound, part, play_at.bind(kind, at, db + float(MixRows.HARD_BLOW["answer_db"]), pitch, bus, sound_override, priority_override, shot)):
			return false
		if sound != "" and _admit(kind, sound, pitch, part, shot):
			if _play_spatial(kind, at, sound, db + float(_told["db"]), pitch * float(_told["pitch"]), priority_override, shot):
				return true
			return false
	var extra_db := distance_db(at)
	var eff_sound: String = sound_override if sound_override != "" else Rows.sound(kind, cue_context())
	if eff_sound in DANGER_SOUNDS or _is_telegraph(kind, eff_sound):
		extra_db = _warning_distance_db(eff_sound, at)
	return play(kind, db + extra_db, pitch, bus, sound_override, priority_override, shot)


func _near_ball(at: Vector3, within_m: float) -> bool:
	var ball = ctx.player if ctx != null else null
	return ball != null and is_instance_valid(ball) and ball.has_method("shown_position") and at.distance_to(ball.shown_position()) <= within_m


func distance_db(at: Vector3) -> float:
	var ball = ctx.player if ctx != null else null
	if ball == null or not is_instance_valid(ball) or not ball.has_method("shown_position"):
		return 0.0
	var far := (at.distance_to(ball.shown_position()) - HEARD_NEAR_M) / (HEARD_FAR_M - HEARD_NEAR_M)
	return HEARD_FAR_DB * clampf(far, 0.0, 1.0)


# A mast of iron comes down flat: its body, and the ground under it.
func _on_rail_fell(rail: Dictionary) -> void:
	var middle: Vector3 = (rail["from"] + rail["to"]) * 0.5
	play_at("rail_fell", middle, 3.0, 0.62)
	play_at("rail_fell", middle, 2.0, 0.7, "SFX", "drop_thud")


# A machine comes off what held it: torn away by the ball's line, or let go once the ball is past. One that is
# killed there is heard as any other that dies.
func _on_hung_machine_ended(_holder: String, how: String, at: Vector3) -> void:
	if how == "torn":
		play_at("hung_machine_ended", at)
	elif how == "let_go":
		play_at("hung_machine_ended", at, 0.0, 1.0, "SFX", LET_GO_SOUND)


const WARDEN_FIGHT := "warden"

const STORY_KIND := "story_sting"
const STORY_DUCKED := ["run_started", "world_entered", "stage_entered", "rescue_completed", "beacon_unsealed"]
const STORY_DUCK_DB := -14.0
const STORY_HOLD_MS := 2500
var _story_until_ms := 0


func story_sting(sound: String) -> bool:
	_story_until_ms = SimClock.display_msec() + STORY_HOLD_MS
	return play(STORY_KIND, 0.0, 1.0, "SFX", sound)


func story_duck_db(kind: String) -> float:
	if kind in STORY_DUCKED and SimClock.display_msec() < _story_until_ms:
		return STORY_DUCK_DB
	return 0.0


func chirp(cue: String, now := -1.0) -> bool:
	var kind := String(Companion.CUES.get(cue, {}).get("chirp", ""))
	if kind == "":
		return false
	if now < 0.0:
		now = SimClock.display_msec() / 1000.0
	var fired: bool = not _chirp_last.has(cue) or now - float(_chirp_last[cue]) >= CHIRP_COOLDOWN
	chirp_log.append([cue, kind, String(EventKinds.UI_ROWS.get(kind, {}).get("sound", "")), now, fired])
	if chirp_log.size() > CHIRP_LOG_CAP:
		chirp_log.pop_front()
	if not fired:
		return false
	_chirp_last[cue] = now
	var sting := SfxBank.assist_sting_id(cue.trim_prefix("assist_"), _heft_class, _motif) if cue.begins_with("assist_") else ""
	if sting != "":
		on_beat(kind, 0.0, false, 1, sting)
		return true
	play(kind, 0.0, 1.0, "UI")
	return true


func speak(kind: String, text: String, beat: int) -> bool:
	if text == "" or not _admit(kind, "babble", 1.0):
		return false
	var live := live_key()
	var key := "%d|%d|%s" % [beat, live, text]
	if not _babble.has(key) and bakes_ahead:
		_babble_asked["%d|%s" % [beat, text]] = key
		_babble_queue.append([key, kind, text, beat, live])
		_next_babble()
		return true
	if not _babble.has(key):
		_babble[key] = Synth.to_wav(SfxBank.babble(text, beat, live))
	_start(kind, "babble", _babble[key], SfxBank.trim_db("babble"), 1.0, "SFX")
	return true


func babble_state(text: String, beat: int) -> String:
	var key: String = _babble_asked.get("%d|%s" % [beat, text], "%d|%d|%s" % [beat, live_key(), text])
	if _babble.has(key):
		return "ready"
	if String(_babble_job.get("key", "")) == key or _babble_queue.any(func(ask: Array): return ask[0] == key):
		return "rendering"
	return "none"


static func band_bakes() -> Dictionary:
	var pending := _band_scope < _band_want
	var held := _opening_task >= 0 or _rest_task >= 0 or pending
	var running := (_opening_task >= 0 and not WorkerThreadPool.is_group_task_completed(_opening_task)) \
		or (_rest_task >= 0 and not WorkerThreadPool.is_task_completed(_rest_task)) \
		or pending
	return {"held": held, "running": running, "scope": _band_scope, "want": _band_want}


static func _babble_task(text, beat, live, out: Array) -> void:
	out.append(SfxBank.babble(text, beat, live))


func _next_babble() -> void:
	if not _babble_job.is_empty() or _babble_queue.is_empty():
		return
	var ask: Array = _babble_queue.pop_front()
	var out: Array = []
	SfxBank.begin_worker_phase()
	Synth.begin_worker_phase()
	var task := WorkerThreadPool.add_task(_babble_task.bind(ask[2], ask[3], ask[4], out), true, "babble")
	_babble_job = {"key": ask[0], "kind": ask[1], "task": task, "out": out}


func _tend_babble() -> void:
	if _babble_job.is_empty() or not WorkerThreadPool.is_task_completed(_babble_job.task):
		return
	WorkerThreadPool.wait_for_task_completion(_babble_job.task)
	SfxBank.end_worker_phase()
	Synth.end_worker_phase()
	var key: String = _babble_job.key
	if not _babble.has(key) and not _babble_job.out.is_empty():
		_babble[key] = Synth.to_wav(_babble_job.out[0])
	if _babble.has(key) and not _babble_job.get("silent", false):
		_start(_babble_job.kind, "babble", _babble[key], SfxBank.trim_db("babble"), 1.0, "SFX")
	_babble_job = {}
	_next_babble()


func _settle_babble() -> void:
	if not _babble_job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_babble_job.task)
		SfxBank.end_worker_phase()
		Synth.end_worker_phase()
	_babble_job = {}
	_babble_queue.clear()


func _drop_babble() -> void:
	_babble_queue.clear()
	if not _babble_job.is_empty():
		_babble_job["silent"] = true


func call_in(kind: String, speaker: String, text: String) -> float:
	if text == "" or clock < float(_gates.get("call_in", -1000.0)) or clock < _focus_until or not _admit(kind, "babble", 1.0):
		return 0.0
	var step := grid_unit(4)
	var at := engine.clock + int(CALL_LEAD_S * Harmony.RATE)
	if SfxBank.caller_on_grid(speaker):
		at = next_grid(4, at)
	var rolling: bool = ctx != null and ctx.player != null and not ctx.player.frozen() and ctx.player.state.velocity.length() > CALL_ROLL_MPS
	var id := SfxBank.say_id(speaker, text, rolling)
	SfxBank.keep_said(id)
	engine.schedule_stinger_at(id, at, 0.0, false, step)
	var seconds := float(at - engine.clock) / Harmony.RATE + SfxBank.say_seconds(speaker, text, step, rolling)
	_gates["call_in"] = clock + seconds
	_calling = id
	_duck(CALL_DUCK, seconds)
	_log_cue([kind, "babble", "call", at, 1.0])
	return seconds


func call_end() -> void:
	if _calling == "" or clock >= float(_gates.get("call_in", -1000.0)):
		return
	engine.cancel_stinger(_calling)
	engine.free_duck()
	if ace_playing():
		ace.free_duck()
	_gates["call_in"] = clock
	_calling = ""
	_log_cue(["call_end", "babble", "now", engine.clock, 1.0])


func cue_context() -> Dictionary:
	if _cue_context["motif"] != _motif:
		_cue_context["motif"] = _motif
	_cue_context["world"] = _world_now()
	return _cue_context


# 0 without a run.
func _world_now() -> int:
	var stages = ctx.get("stages") if ctx != null else null
	var run = ctx.get("run") if ctx != null else null
	return int(stages.world_of(int(run.stage))) if stages != null and run != null else 0


func _admit_horde_event(kind: String, cap := HORDE_MOOK_TICK_CAP) -> bool:
	if not sound_ready:
		return true
	var tick_id := int(Engine.get_process_frames())
	if tick_id != _horde_tick_id:
		_horde_tick_id = tick_id
		_horde_sfx_count = 0
		_horde_kind_counts.clear()
		var root_node = ctx.get("root") if ctx != null else null
		_horde_on_cached = root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false))
	if not _horde_on_cached:
		return true
	var total_cap := 1 if _live_sfx_voices() >= 8 else HORDE_SFX_TICK_CAP
	if _horde_sfx_count >= total_cap:
		return false
	var count := int(_horde_kind_counts.get(kind, 0))
	if count >= cap:
		return false
	_horde_kind_counts[kind] = count + 1
	_horde_sfx_count += 1
	return true


func clear_sound_gap(sound := "") -> void:
	if sound == "":
		_last_start.clear()
		_small_at = -100.0
		_again.forget()
		_said_hits.clear()
	else:
		_last_start.erase(sound)


# The row a sound follows while a fight is on (mix_rows.gd FIGHT_PARTS), empty when it has none.
func _fight_part(kind: String, sound: String, shot := false) -> Dictionary:
	return MixRows.fight_part(kind, sound, shot) if _in_fight() else {}


# The answer to a hard blow belongs to the fight the blow landed in, even when that blow ended it.
func _in_fight() -> bool:
	return _blow_answering or mix_state() in MixRows.FIGHT_STATES


# Whether a hard blow of the ball has just landed, so what is told now is its work.
func by_hard_blow() -> bool:
	return clock - _hard_blow_at <= MixRows.HARD_BLOW_S and _in_fight()


# One place in every half beat for all small sounds, and none at the start of a warning.
func _has_place(part: Dictionary) -> bool:
	if part.get("silent", false):
		return false
	if part.get("hard", false):
		return by_hard_blow()
	if not part.get("share", false):
		return true
	if clock - _warned_at < MixRows.WARNING_FREE_S or clock - _small_at < float(grid_unit(2)) / Harmony.RATE:
		return false
	_small_at = clock
	return true


func _admit(kind: String, sound: String, pitch: float, part := {}, shot := false) -> bool:
	if not sound_ready or sound == "":
		_log_cue([kind, sound, "skip", -1, pitch])
		return false
	if _recent_ms(sound) < int(MIN_GAP_MS.get(sound, 0)) and not _own_thud(kind, sound):
		_log_cue([kind, sound, "skip", -1, pitch])
		return false
	if not _has_place(part):
		_log_cue([kind, sound, "skip", -1, pitch])
		return false
	_told = _again.next(sound, clock, shot or kind.begins_with("shot_"), _in_fight())
	if not _told["plays"]:
		_log_cue([kind, sound, "skip", -1, pitch])
		return false
	_last_start[sound] = roundi(clock * 1000.0)
	if _is_telegraph(kind, sound):
		_warned_at = clock
		_hush_answer()
	return true


func _start(kind: String, sound: String, stream: AudioStream, volume: float, pitch: float, bus: String) -> void:
	_last_start_ok = true
	var ui := bus == "UI"
	var playback := _ui if ui else _sfx
	if playback != null:
		var live_voice: Callable = _ui.is_stream_playing if ui else _voice_live
		var halt: Callable = _ui.stop_stream if ui else _voice_halt
		var cls := SfxBudget.voice_class(kind, _is_telegraph(kind, sound), bus)
		for old_id in _sfx_budget.reserve(cls, live_voice):
			halt.call(old_id)
		var live: Array = _voices.get(sound, [])
		var i := live.size() - 1
		while i >= 0:
			if not live_voice.call(int(live[i])):
				live.remove_at(i)
			i -= 1
		if live.size() >= int(VOICE_LIMIT.get(sound, MixRows.VOICE_DEFAULT)):
			halt.call(live.pop_front())
		var lane := 0 if ui or _lanes.is_empty() else MixRows.LANES.keys().find(_lane_of(kind, sound)) + 1
		if lane > 0:
			playback = _lanes[lane - 1]
		var room := 0.0 if ui else start_room_of(kind, sound)
		var id := playback.play_stream(stream, 0.0, volume + room, pitch, AudioServer.PLAYBACK_TYPE_DEFAULT, bus)
		_voices[sound] = live
		if id == AudioStreamPlaybackPolyphonic.INVALID_ID:
			_log_cue([kind, sound, "skip", -1, pitch if _logged_pitch < 0.0 else _logged_pitch, volume])
			_last_start_ok = false
			return
		id |= lane << LANE_SHIFT
		live.append(id)
		_sfx_budget.record(cls, id)
		if not ui:
			_voice_db[id] = [sound, volume, engine.clock]
			if room != 0.0:
				_roomed[id] = volume
				_log_gain(kind, sound, "duck", engine.clock, room)
	last_play_frame = Engine.get_process_frames()
	_log_cue([kind, sound, "now", engine.clock, pitch if _logged_pitch < 0.0 else _logged_pitch, volume])


func note_cue(kind: String, sound: String, volume: float, bus := "SFX") -> void:
	if engine == null:
		return
	var against := float(BUSES.get(bus, 0.0)) + float(mix_db.get(bus, 0.0)) - float(BUSES["SFX"]) - float(mix_db.get("SFX", 0.0))
	_log_cue([kind, sound, "now", engine.clock, 1.0, volume + against])


func stop(sound: String) -> void:
	if _sfx != null:
		for id in _voices.get(sound, []):
			if _voice_live(id):
				_voice_halt(id)
	_voices.erase(sound)


func _on_node_added(node: Node) -> void:
	if not (_ace_native_active() and engine.band_muted):
		_node_add_ticks += 1
		if not _horde_on_cached and live_output and sound_ready and not SimClock.ticks and (_node_add_ticks & 15) == 0 and _last_pump_usec > 0:
			if (_device_usec() - _last_pump_usec) >= NODE_ADD_STALL_USEC:
				_pump_stall_cushion()
	if not (node is Node3D) or node is MeshInstance3D or node is MultiMeshInstance3D or node is CPUParticles3D or node is GPUParticles3D or node is CollisionShape3D:
		return
	if (node is CharacterBody3D or node.is_in_group("enemy")) and node.has_signal("attack_phase") and not node.is_connected("attack_phase", _on_enemy_attack_phase):
		node.attack_phase.connect(_on_enemy_attack_phase)
	if node.has_method("threat_kind"):
		_warn_threat.call_deferred(node)


func warn_threat_now(node) -> void:
	_warn_threat(node)


func end_hum(node_id: int) -> void:
	_end_hum(node_id)


func _warn_threat(node) -> void:
	if not is_instance_valid(node) or not (node is Node):
		return
	var threat := node as Node
	if threat.is_queued_for_deletion() or not threat.is_inside_tree() or not threat.is_in_group("threat"):
		return
	var kind: String = threat.threat_kind()
	var row: Dictionary = EventKinds.THREAT_ROWS.get(kind, {})
	if row.is_empty():
		return
	var at_pos: Vector3 = threat.threat_at() if threat.has_method("threat_at") else Vector3.ZERO
	var has_pos: bool = threat.has_method("threat_at")
	var main_prio := int(row["priority"])
	var layer_prio := maxi(0, main_prio - 1)
	var base_db := _warning_db(kind, main_prio)
	var db: float = base_db - (_threat_distance_db(threat) if not has_pos else 0.0)
	var holds := kind in THREAT_RELEASE and threat.has_signal("went_live")
	var one := WarningQueue.attack(threat, at_pos, clock, float(threat.get("warn_seconds")) if threat.get("warn_seconds") is float else 1.0)
	one["chief"] = Roster.is_warden_or_boss(_struck_by(threat))
	if MixRows.COUNTDOWNS.has(row["sound"]):
		one["lands"] = clock + LandingTimes.lands_in(threat)
	# The mark of a blow alone knows where it lands and whether it still comes, so the last call goes by it, whoever
	# has warned of the blow.
	if has_pos and threat.has_method("seconds_until_hit"):
		_warnings.expect(one)
	var named := has_pos and _warnings.spoken_for(threat, at_pos, clock)
	var attack_id := String(threat.get("attack_id")) if threat.get("attack_id") is String else ""
	var warn_cue := EventKinds.attack_warn_cue(attack_id) if attack_id != "" else EventKinds.NONE
	if not named and has_pos and warn_cue != EventKinds.NONE and SfxBank.has_recipe(warn_cue):
		named = not _say_warning(kind, warn_cue, at_pos, base_db, main_prio, one).is_empty()
	var voice := {}
	var sounded := named
	if has_pos and (holds or not named):
		voice = _say_warning(kind, row["sound"], at_pos, base_db, main_prio, one, named)
		sounded = not voice.is_empty()
	elif not has_pos:
		sounded = play(kind, db, 1.0, "SFX", row["sound"], main_prio)
	var hum_handle: Variant = voice["handle"] if sounded and not voice.get("handle", {}).is_empty() else null
	if _live_sfx_voices() < 12:
		var added: Array[Dictionary] = []
		for layer in [threat.get("owner_voice"), threat.get("mechanic_tag")]:
			# In a fight one warning is one sound; only a layer that warns of something itself stays.
			if layer is String and layer != "" and (layer in DANGER_SOUNDS or not _in_fight()):
				if has_pos:
					if play_at(kind, at_pos, base_db, 1.0, "SFX", layer, layer_prio) and not _last_spatial_handle.is_empty():
						added.append(_last_spatial_handle.duplicate())
				else:
					play(kind, db, 1.0, "SFX", layer, layer_prio)
		if not added.is_empty() and threat.has_method("seconds_until_hit"):
			@warning_ignore("return_value_discarded")
			threat.tree_exiting.connect(_hush_layers.bind(threat, added, clock), CONNECT_ONE_SHOT)
	if main_prio >= 2 and fight_mix().has("event_duck"):
		engine.duck.callv(fight_mix()["event_duck"])
	if holds:
		if sounded:
			if hum_handle != null:
				lane_hums[threat.get_instance_id()] = hum_handle
			else:
				var voices: Array = _voices.get(row["sound"], [])
				lane_hums[threat.get_instance_id()] = voices.back() if not voices.is_empty() else -1
		threat.went_live.connect(_release_threat.bind(threat, kind), CONNECT_ONE_SHOT)
		threat.tree_exiting.connect(_end_hum.bind(threat.get_instance_id()), CONNECT_ONE_SHOT)


# What a machine adds to the warning of its mark goes with a mark that is called off, like the warning itself.
func _hush_layers(threat: Node, added: Array[Dictionary], heard: float) -> void:
	@warning_ignore("unsafe_method_access")
	if threat.seconds_until_hit(clock - heard) <= WarningQueue.CALLED_OFF_S:
		return
	for handle in added:
		if _spatial_voice(handle) != null:
			_stop_held_voice(handle, CALLED_OFF_S)


# The named warning of an attack, heard from its attacker. `tele` is its mark on the floor, when it has one: the general
# warning of that mark then stays away, and this one is as loud as that would have been. One that `peaks_at_end` is
# cut to its last `seconds` when the attack is nearer than the sound is long. `struck_by` names the machine's kind where
# no mark does. Returns the attack, for end_attack_warning().
func attack_warning(sound: String, attacker: Vector3, seconds: float, tele: Node = null, pitch := 1.0, db := 0.0, peaks_at_end := false, struck_by := "") -> Dictionary:
	var strikes: Vector3 = tele.threat_at() if tele != null and tele.has_method("threat_at") else attacker
	const KIND := "threat_projectile"
	var priority := int(EventKinds.THREAT_ROWS[KIND]["priority"])
	var one := WarningQueue.attack(tele, strikes, clock, seconds)
	one["named"] = true
	one["chief"] = Roster.is_warden_or_boss(struck_by if struck_by != "" else _struck_by(tele))
	var voice := _say_warning(KIND, sound, attacker, _warning_db(KIND, priority) + db, priority, one, false, pitch)
	if voice.is_empty():
		return one
	one["handle"] = voice["handle"]
	if peaks_at_end and voice["attacks"].size() == 1:
		_play_last(voice["handle"], seconds)
	return one


# Takes an attack out of its voice. The voice stops with the last attack it speaks for: at the blow, or in a short fade
# when the attack was `called_off`.
func end_attack_warning(one: Dictionary, called_off := false) -> void:
	var voice := _warnings.leave(one)
	if not voice.is_empty():
		_warnings.close(voice)
	# An attack that ran out its time has left the queue already, its sound may still be playing.
	var handle: Dictionary = one.get("handle", {}) if voice.is_empty() else voice["handle"]
	if handle.is_empty() or _warnings.voices().any(func(other: Dictionary) -> bool: return other["handle"] == handle):
		return
	if _spatial_voice(handle) != null:
		_stop_held_voice(handle, CALLED_OFF_S if called_off else RELEASE_S)


static func _struck_by(mark: Node) -> String:
	return String(mark.get("struck_by")) if mark != null and mark.get("struck_by") is String else ""


# A threat's own priority counts in full, where the table of kinds would lower it.
func _warning_db(kind: String, priority: int) -> float:
	return PRIORITY_DB[priority] - PRIORITY_DB[Rows.priority(kind)]


# The voice that speaks for this attack, its own or the one it joins. Empty when nothing sounds.
func _say_warning(kind: String, sound: String, at: Vector3, db: float, priority: int, one: Dictionary, under := false, pitch := 1.0) -> Dictionary:
	var ball = ctx.player if ctx != null else null
	var here: Vector3 = ball.shown_position() if ball != null and is_instance_valid(ball) and ball.has_method("shown_position") else at
	var voice := _warnings.voice_for(sound, at, here, clock, under, float(one.get("lands", 0.0)))
	if not voice.is_empty():
		voice["attacks"].append(one)
		_bring_nearer(voice, at)
		_log_cue([kind, sound, "joined", engine.clock, 1.0])
		return voice
	voice = _warnings.open(sound, at, one, clock, under)
	_order_warnings()
	voice["db"] = _warning_level(voice)
	_warns_far = MixRows.warning_far_db(float(voice["gap"]), sound) < float(MixRows.WARNING_FAR["db"]) * 0.5
	var sounds := play_at(kind, at, db + float(voice["db"]), pitch, "SFX", sound, priority)
	_warns_far = false
	if not sounds:
		_warnings.close(voice)
		return {}
	voice["handle"] = _last_spatial_handle.duplicate()
	if one.has("lands"):
		voice["skipped"] = _play_last(voice["handle"], float(one["lands"]) - clock)
	return voice


# A recording longer than the time there is starts late, so its end falls on the end of that time. Returns how late.
func _play_last(handle: Dictionary, seconds: float) -> float:
	var speaker := _spatial_voice(handle)
	var too_long := speaker.stream.get_length() - seconds if speaker != null else 0.0
	if too_long > 0.02:
		# A seek in the frame a 3D player starts in is lost.
		speaker.play(too_long)
	return maxf(0.0, too_long)


func _warning_level(voice: Dictionary) -> float:
	if voice["silent"]:
		return MixRows.COUNTDOWN_SILENT_DB
	var grown := 0.0
	if float(voice["lands"]) > 0.0:
		grown = MixRows.countdown_db(voice["sound"], clock - float(voice["started"]), float(voice["lands"]) - float(voice["started"]))
	var place := MixRows.warning_place_db(voice["sound"], voice["back"], voice["beneath"], voice["near"], voice["chief"], _fight_room)
	var far := MixRows.warning_far_db(float(voice["gap"]), voice["sound"])
	if voice["chief"]:
		far = maxf(far, float(MixRows.WARNINGS["chief_back_db"]))
	return grown + maxf(place, 0.0) + minf(minf(place, 0.0), far)


func warning_voices() -> Array[Dictionary]:
	return _warnings.voices()


var _last_call_at := -100.0
# Set while the warning of an attack that lands far off starts: the music makes no room for that one.
var _warns_far := false


# The last word before a blow: see MixRows.LAST_CALL.
func _call_strikes() -> void:
	if ctx == null or not is_instance_valid(ctx.player):
		return
	var ball: Node3D = ctx.player
	if not ball.has_method("shown_position"):
		return
	var where: Vector3 = ball.call("shown_position")
	var velocity: Vector3 = ball.call("planar_velocity")
	for at in _warnings.strikes(clock, where, velocity):
		if clock - _last_call_at < float(MixRows.LAST_CALL["apart_s"]):
			continue
		const KIND := "threat_projectile"
		if play_at(KIND, at, 0.0, 1.0, "SFX", MixRows.LAST_CALL["sound"], int(EventKinds.THREAT_ROWS[KIND]["priority"])):
			_last_call_at = clock


func advance_warnings(delta: float) -> void:
	_step_releases(delta)
	_call_strikes()
	if _warnings.voices().is_empty():
		return
	_order_warnings()
	for voice in _warnings.voices():
		var next := move_toward(float(voice["db"]), _warning_level(voice), float(MixRows.WARNINGS["step_db_s"]) * delta)
		_shift_voice(voice["handle"], next - float(voice["db"]))
		voice["db"] = next


# A held voice falls away from the moment it is let go, in a few frames, where a hard stop would click.
func _step_releases(delta: float) -> void:
	for i in range(_releasing.size() - 1, -1, -1):
		var one := _releasing[i]
		var speaker: AudioStreamPlayer3D = one["speaker"]
		one["left"] = float(one["left"]) - delta
		if not is_instance_valid(speaker) or int(one["seq"]) != int(_spatial_slots[int(one["slot"])]["seq"]):
			_releasing.remove_at(i)
		elif float(one["left"]) <= 0.0:
			speaker.stop()
			_releasing.remove_at(i)
		else:
			speaker.volume_db -= float(one["db_s"]) * delta


func _order_warnings() -> void:
	for one in _warnings.called_off(clock):
		end_attack_warning(one, true)
	var ball = ctx.player if ctx != null else null
	var here: bool = ball != null and is_instance_valid(ball) and ball.has_method("shown_position")
	var broken := _warnings.order(clock, ball.shown_position() if here else Vector3.ZERO, ball.planar_velocity() if here else Vector3.ZERO,
		func(voice: Dictionary) -> bool: return voice["handle"].is_empty() or _spatial_voice(voice["handle"]) != null)
	for voice in broken:
		_stop_held_voice(voice["handle"])


# One voice for several attackers is heard from the nearest.
func _bring_nearer(voice: Dictionary, at: Vector3) -> void:
	var speaker := _spatial_voice(voice["handle"])
	var ball = ctx.player if ctx != null else null
	if speaker == null or ball == null or not is_instance_valid(ball):
		return
	var here: Vector3 = ball.shown_position()
	if at.distance_to(here) >= (voice["from"] as Vector3).distance_to(here):
		return
	_shift_voice(voice["handle"], _warning_distance_db(voice["sound"], at) - _warning_distance_db(voice["sound"], voice["from"]))
	voice["from"] = at
	speaker.global_position = at


func _shift_voice(handle: Dictionary, db: float) -> void:
	var speaker := _spatial_voice(handle)
	if speaker == null or db == 0.0:
		return
	var idx := int(handle["slot"])
	_spatial_slots[idx]["base_db"] = float(_spatial_slots[idx]["base_db"]) + db
	if _spatial_roomed.has(idx):
		_spatial_roomed[idx][0] = float(_spatial_roomed[idx][0]) + db
	speaker.volume_db += db


# The player of a held voice while it still sounds, or null.
func _spatial_voice(handle: Dictionary) -> AudioStreamPlayer3D:
	var idx := int(handle.get("slot", -1))
	if idx < 0 or idx >= _spatial_slots.size():
		return null
	var slot: Dictionary = _spatial_slots[idx]
	var speaker: AudioStreamPlayer3D = slot["player"]
	return speaker if int(slot["seq"]) == int(handle["seq"]) and is_instance_valid(speaker) and speaker.playing else null


# The engine of a hit booked on a slow ball, from where the attacker is. It is
# pitched so its climb fills the warning, and stopped just before the hit.
var rev_hums := {}


func rev_start(id: int, at: Vector3, seconds: float) -> void:
	var pitch := clampf(REV_SECONDS / maxf(seconds, 0.3), 0.7, 1.8)
	# It is booked on the ball, so nothing stands between the two but the time.
	var struck: Vector3 = ctx.player.shown_position() if ctx != null and ctx.player != null else at
	var voice := _say_warning("threat_lane", REV_SOUND, at, 0.0, -1, WarningQueue.attack(null, struck, clock, seconds), false, pitch)
	if voice.is_empty():
		return
	var voices: Array = _voices.get(REV_SOUND, [])
	rev_hums[id] = voice["handle"] if not voice["handle"].is_empty() \
		else (voices.back() if not voices.is_empty() else -1)


func rev_stop(id: int) -> void:
	if not rev_hums.has(id):
		return
	var held: Variant = rev_hums[id]
	rev_hums.erase(id)
	if held in rev_hums.values():
		return
	_stop_held_voice(held)
	_log_cue(["threat_lane", REV_SOUND, "stop", engine.clock, 1.0])


func _release_threat(node: Node, kind: String) -> void:
	_end_hum(node.get_instance_id())
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var row: Dictionary = EventKinds.THREAT_ROWS[kind]
	var base_db := _warning_db(kind, int(row["priority"]))
	if node.has_method("threat_at"):
		play_at(kind, node.threat_at() as Vector3, base_db, 1.0, "SFX", THREAT_RELEASE[kind])
	else:
		play(kind, base_db - _threat_distance_db(node), 1.0, "SFX", THREAT_RELEASE[kind])


func _end_hum(node_id: int) -> void:
	if not lane_hums.has(node_id):
		return
	var held: Variant = lane_hums[node_id]
	lane_hums.erase(node_id)
	# One hum may speak for several lanes. It ends with the last of them.
	if held in lane_hums.values():
		return
	_stop_held_voice(held)
	_log_cue(["threat_lane", EventKinds.THREAT_ROWS["threat_lane"]["sound"], "stop", engine.clock, 1.0])


# A voice is held as its pool slot's handle, or as a stream id on the flat player.
func _stop_held_voice(entry: Variant, fade_s := RELEASE_S) -> void:
	if entry is Dictionary:
		var idx := int(entry.get("slot", -1))
		if idx >= 0 and idx < _spatial_slots.size():
			var slot: Dictionary = _spatial_slots[idx]
			if String(slot["sound"]) == String(entry.get("sound", "")) and int(slot["seq"]) == int(entry.get("seq", -1)):
				var p: AudioStreamPlayer3D = slot["player"]
				if is_instance_valid(p) and p.playing:
					# A slot of its own number, so nobody holds it any more and only a new voice can take it.
					_spatial_seq += 1
					slot["seq"] = _spatial_seq
					slot["priority"] = 0
					slot["sound"] = ""
					_releasing.append({"speaker": p, "slot": idx, "seq": _spatial_seq, "left": fade_s, "db_s": RELEASE_DB_S * RELEASE_S / fade_s})
				slot["playing"] = false
				_spatial_roomed.erase(idx)
	elif entry is int and _voice_live(int(entry)):
		_voice_halt(int(entry))


func _threat_distance_db(node: Node) -> float:
	if ctx == null or ctx.player == null or not node.has_method("threat_at"):
		return 0.0
	var gap: float = (node.threat_at() as Vector3).distance_to(ctx.player.shown_position())
	return 9.0 * clampf((gap - 20.0) / 40.0, 0.0, 1.0)


func on_beat(kind: String, db := 0.0, lane := false, repeats := 1, sound_override := "") -> int:
	var sound: String = sound_override if sound_override != "" else Rows.sound(kind, cue_context())
	if not sound_ready or sound == "":
		_log_cue([kind, sound, "skip", -1, 1.0])
		return -1
	var start := engine.schedule_stinger(sound, db + story_duck_db(kind), lane, repeats)
	var beats: int = SfxBank.STINGER_BEATS.get(sound, 1)
	var hold := float(start - engine.clock + beats * Harmony.BEAT) / Harmony.RATE
	_duck_for_moment(kind, hold)
	if sound in DANGER_SOUNDS:
		_duck_danger_bass(hold)
	if _is_telegraph(kind, sound):
		_focus_until = maxf(_focus_until, clock + float(start - engine.clock) / Harmony.RATE + float(MixRows.FOCUS["hold_s"]))
	_log_cue([kind, sound, "beat", start, 1.0])
	return start


func _connect_all(events) -> void:
	_wire_cannon(events)
	events.run_started.connect(func(class_id: String):
		_ready_for_run()
		_new_attempt(false)
		camp_open = false
		_last_run_won = false
		_camp_activities.clear()
		_reset_stage_music(false)
		_heft_class = 1
		_boss_phase = 1
		_phase_music_done = 0
		_hull_seen = 0.0
		_harm_at.clear()
		_parameter_armour_peak = 100.0
		_parameter_armour_built = false
		_parameter_armour_arena_entered = false
		_fired_this_run.clear()
		_notes.clear()
		_posture_seen.clear()
		_guard_steps.clear()
		_guard_warned.clear()
		_cadence_prev.clear()
		_visited_sites_seen.clear()
		_sync_rail_ids()
		_synth_form_state = "closed"
		_line_was = ""
		_motif = motif_of(class_id)
		skill_sounds.prepare(skill_jobs(_motif))
		engine.set_class_motif(_motif)
		engine.set_fleet_ticks(0)
		new_run_tunes()
		_flow_queue.append(["run"]))
	events.warden_engaged.connect(func(_stage: int): warden_took_band())
	events.activity_done.connect(func(id: String, at: Vector3):
		end_moment("event", id)
		if id == "cracked_cache":
			_play_site_flip("cracked_cache:%d,%d" % [roundi(at.x), roundi(at.z)])
		else:
			_play_site_flip("activity:%s:%d,%d" % [id, roundi(at.x), roundi(at.z)]))
	events.synergy_discovered.connect(func(id: String, _category: String, _first: bool):
		if TuneMoments.find_tune(id) == "":
			return
		if Engine.is_in_physics_frame() and is_inside_tree() and get_tree().root != null and bool(get_tree().root.get_meta("horde_active", false)):
			call_deferred("tune_found", id)
		else:
			tune_found(id))
	events.flow_changed.connect(_on_flow_changed)
	events.world_entered.connect(func(world: int): _flow_queue.append(["world", world]))
	events.stage_entered.connect(_on_stage_entered)
	events.stage_cleared.connect(func(stage: int): _flow_queue.append(["clear", stage]))
	events.run_ended.connect(func(won: bool):
		_forget_blow()
		_last_run_won = won
		_warden_release = null
		_set_pocket(false)
		engine.set_reactor_pedal(false)
		_boss_phase = 1
		_phase_music_done = 0
		_cadence_prev.clear()
		_visited_sites_seen.clear()
		_sync_rail_ids()
		_line_was = ""
		_stop_hum()
		_flow_queue.append(["end", won]))
	events.beacon_charge_changed.connect(_on_beacon)
	events.scrap_collected.connect(_on_scrap)
	events.cogs_collected.connect(_on_cogs)
	events.achievement_earned.connect(func(_id: String): play("achievement_earned"))
	events.rescue_completed.connect(func(quest: String):
		var world = ctx.root.get("world") if ctx.get("root") != null else null
		var rescue = world.get("rescue") if world != null else null
		var guest: bool = rescue != null and rescue.has_method("guest_in") and rescue.guest_in(quest) != ""
		if not guest and SpillwayStory.rescue_has_sting(quest):
			_story_until_ms = SimClock.display_msec() + STORY_HOLD_MS
		play("rescue_completed")
		_play_site_flip("cage:" + quest))
	SignalWire.listen_part_shown(events, _on_part_gained, func() -> Array: return ctx.run.parts.duplicate() if ctx.get("run") != null else [])
	_listen_optional(events, "hunt_closed", func(_pair_id: String): play("hunt_closed"))
	var _thrown: Variant = _listen_optional(events, "machine_thrown", _on_machine_thrown)
	var _loaded: Variant = _listen_optional(events, "machine_loaded", _on_machine_loaded)
	var _cashed: Variant = _listen_optional(events, "overflow_cashed", _on_overflow_cashed)
	events.player_blow.connect(_on_player_blow)
	events.player_hit.connect(_on_player_hit)
	events.blow_glanced.connect(_on_blow_glanced)
	@warning_ignore("unsafe_method_access")
	events.death_averted.connect(_on_death_averted)
	events.player_died.connect(_on_died)
	events.enemy_killed.connect(_on_kill)
	var bus: GameEvents = events
	var _table := bus.table_shot.connect(_on_table_shot)
	_table = bus.table_phase.connect(_on_table_phase)
	_table = bus.table_rises.connect(_on_table_rises)
	_table = bus.table_move.connect(_on_table_move)
	_table = bus.table_chain_ended.connect(_on_table_chain_ended)
	_table = bus.table_throw_paid.connect(_on_table_throw_paid)
	_table = bus.table_piece_paid.connect(_on_table_piece_paid)
	events.pack_offshift.connect(func(_kind: String, at: Vector3):
		if _admit_horde_event("pack_offshift", 1):
			play_at("pack_offshift", at))
	events.milestone_won.connect(func(_event_id: String): _flow_queue.append(["milestone"]))
	events.jumped.connect(func(air: bool): play("jumped", 0.0, Harmony.ratio(7.0) if air else 1.0))
	events.boosted.connect(func(_direction: Vector3): play("boosted"))
	events.dashed.connect(func(_direction: Vector3): play("dashed"))
	events.landed.connect(_on_landed)
	events.slammed.connect(_on_slammed)
	_connect_dunk()
	_connect_redline()
	events.mounted.connect(func(_at: Vector3, banked: float): play("mounted", 0.0, Harmony.ratio(minf(banked / 4.0, 7.0))))
	events.dismounted.connect(_on_dismounted)
	events.enemy_spawned.connect(_on_enemy_spawned)
	events.enemy_struck.connect(_on_struck)
	events.shot_fired.connect(_on_shot)
	events.special_used.connect(func(_special: String, _at: Vector3):
		play("special_used")
		skill_answer("special_used", null))
	events.gauge_released.connect(func(_id: String, _fraction: float): skill_answer("gauge_released", null))
	events.line_skill_fired.connect(func(_id: String, target: Node3D, _at: Vector3, _on: String):
		skill_answer("line_skill_fired", target))
	events.active_fired.connect(_on_active_fired)
	events.active_heat.connect(_on_active_heat)
	events.reward_offered.connect(_on_offered)
	events.reward_chosen.connect(func(_part: String): play("reward_chosen"))
	events.event_announced.connect(_on_event_announced)
	events.event_started.connect(_on_event_started)
	events.event_ended.connect(_on_event_ended)
	events.launched.connect(_on_launched)
	events.pressure_changed.connect(_on_pressure)
	events.run_started.connect(func(_class_id: String): _set_ult_lift(false))
	events.ultimate_ready.connect(_on_ultimate_ready)
	events.ultimate_started.connect(_on_ultimate_started)
	events.ultimate_peak.connect(_on_ultimate_peak)
	events.ultimate_landed.connect(_on_ultimate_landed)
	events.ultimate_cancelled.connect(_on_ultimate_cancelled)
	events.line_skill_loaded.connect(func(_id: String, _seconds: float): play("line_skill_loaded"))
	var _heard: Variant = _listen_optional(events, "core_loaded", _on_core_loaded)
	events.line_skill_fired.connect(_sable_bank)
	events.stage_content_cleared.connect(func(_reason: String): _sable_bank_wait = false)
	events.player_died.connect(func(): _sable_bank_wait = false)
	events.dismounted.connect(func(_v: Vector3):
		if _sable_bank_wait:
			_sable_bank_wait = false
			_sable_bank_sound())
	events.line_skill_fired.connect(_on_tarn_claw_drag)
	events.line_skill_fired.connect(_on_rivet_line_drive)
	_wire_tally(events)
	_wire_ultimate_beat()
	wire_optional()
	_wire_armor()


func wire_optional() -> void:
	var events = ctx.events
	_wire_armor()
	_wire_rail()
	_listen_optional(events, "beacon_unsealed", func(_stage: int):
		_broken_by_blow = by_hard_blow()
		_land_last_blow()
		_reward_until = clock + float(MixRows.HARD_BLOW["reward"]["until_s"]) if _broken_by_blow else -1.0
		_warden_fighting = false
		_flow_queue.append(["unseal"]))
	_listen_optional(events, "heft_class_changed", _on_heft_class)
	_listen_optional(events, "weight_lifted", _on_weight_lifted)
	_listen_optional(events, "heft_class_dropped", _on_heft_dropped)
	_listen_optional(events, "scrap_lost", func(amount: int, _at: Vector3, _total: int, _cause: String): play("scrap_lost", clampf(amount / 20.0, 0.0, 1.0) * 4.0 - 3.0))
	_listen_optional(events, "strike_deflected", _on_deflected)
	_listen_optional(events, "posture_changed", _on_posture_changed)
	_listen_optional(events, "threat_rose", func(tier: int):
		on_beat("threat_rose", minf(tier, 3) * 1.0)
		engine.set_fleet_ticks(tier)
		if ace_playing():
			ace.threat_rose(tier))
	_listen_optional(events, "vent_charging", func(at: Vector3, _seconds: float):
		if _is_warden_at(at):
			_warden_charging = true
			engine.parameter_danger("warden_charge")
		play("vent_charging")
		engine.set_reactor_pedal(true))
	_listen_optional(events, "vent_erupted", func(at: Vector3):
		if _is_warden_at(at):
			_warden_charging = false
		play("vent_erupted")
		engine.set_reactor_pedal(false))
	_listen_optional(events, "caisson_roof", func(at: Vector3):
		play_at("world_fact", at, 0.0, 1.0, "SFX", "cave_in_rumble", 2))
	_listen_optional(events, "caisson_knock", func(at: Vector3, speed: float):
		play_at("world_fact", at, lerpf(-9.0, 4.0, clampf(speed / 35.0, 0.0, 1.0)), 1.0, "SFX", "fleet_anvil", 2))
	_listen_optional(events, "rail_fell", _on_rail_fell)
	_listen_optional(events, "hung_machine_ended", _on_hung_machine_ended)
	_listen_optional(events, "world_fact", func(kind: String, at: Vector3):
		var row := EventKinds.world_row(kind)
		if kind in ["lightning_mark_landed", "crust_crack_landed"]:
			_duck_by("world_duck")
		if kind == "kindness_offered" and not row.is_empty():
			_play_kindness_chime(row)
		elif kind == "machine_calls":
			play_at("world_fact", at, 0.0, 1.0, "SFX", Rows.heard(row, cue_context()), int(row["priority"]))
		elif not row.is_empty():
			play("world_fact", float(row.get("db", 0.0)) + (linear_to_db(_air_loud) if kind == "thermal_ride" else 0.0), 1.0, "SFX", Rows.heard(row, cue_context()), int(row.get("priority", 0)))
		_set_world_fact(kind)
		if kind == "rogue_beaten_off" and _miniboss_survivor() == null:
			_end_miniboss()
		if kind == "cache_spent":
			_play_site_flip("cache_spent:%d,%d" % [roundi(at.x), roundi(at.z)])
		if kind == "bay_jukebox":
			jukebox_flipped()
		elif kind == "fabricator_used":
			fabricator_used())
	if ctx.get("build") != null and ctx.build.has_signal("shell_air_changed") and not ctx.build.shell_air_changed.is_connected(_on_shell_air):
		ctx.build.shell_air_changed.connect(_on_shell_air)
	_listen_optional(events, "interact_armed", func(family: String, _id: String, _at: Vector3):
		play("interact_armed", 0.0, 1.0, "SFX", Rows.heard(Interactables.sound(family, "arm"), cue_context())))
	_listen_optional(events, "field_tool", _hear_tool)
	if ctx.get("player") != null:
		_listen_optional(ctx.player, "line_spliced", _hear_splice)
	_listen_optional(events, "interact_fired", func(family: String, _id: String, _at: Vector3):
		play("interact_fired", 0.0, 1.0, "SFX", Rows.heard(Interactables.sound(family, "fire"), cue_context())))
	_listen_optional(events, "ambush_ended", func(_id: String, won: bool, _at: Vector3):
		play("ambush_ended", 0.0, 1.0, "SFX", Rows.heard(Interactables.sound("fight", "won" if won else "lost"), cue_context())))
	_listen_optional(events, "bet_resolved", func(_id: String, won: bool, _stake: int, _at: Vector3):
		play("bet_resolved", 0.0, 1.0, "SFX", Rows.heard(Interactables.sound("bet", "won" if won else "lost"), cue_context())))
	_listen_optional(events, "activity_done", func(id: String, _at: Vector3):
		if not Activities.RULES.get(id, {}).has("bundle"):
			play("activity_done", 0.0, 1.0, "SFX", Rows.heard(EventKinds.activity_row(id), cue_context())))
	_listen_optional(events, "core_gained", _on_core)
	_listen_optional(events, "drop_landed", func(_hits: int): play("drop_landed"))
	_listen_optional(events, "missed_drop", func(): play("missed_drop"), true)
	_listen_optional(events, "evolution_fired", func(_part: String): play("evolution_fired"))
	_listen_optional(events, "quick_break", func(_stage: int, _seconds: float, _at: Vector3): play("quick_break"))
	_listen_optional(events, "near_miss", _on_near_miss)
	_listen_optional(events, "machine_passed", func(at: Vector3): play_at("machine_passed", at))
	_listen_optional(events, "synergy_discovered", _on_synergy)
	_listen_optional(events, "line_state_changed", _on_line_state)
	_listen_optional(events, "hook_went_slack", _on_hook_slack)
	_listen_optional(events, "grapple_released", _stop_hum, true)
	_listen_optional(events, "hook_thrown_empty", func(): play("hook_thrown_empty", 0.0, Harmony.ratio(_pitch_rng.randf_range(-0.7, 0.7))))
	_listen_optional(events, "verb_failed", _on_verb_failed)
	_listen_optional(events, "cause_armed", _on_cause_armed)
	_listen_optional(events, "cause_fired", _on_cause_fired)
	_listen_optional(events, "interaction_found", func(): play("interaction_found"), true)
	_listen_optional(events, "element_resolved", func(_element: String, _material: String, behaviour: String, _at: Vector3):
		play("element_resolved", 0.0, 1.0, "SFX", Rows.element_sound(behaviour)))
	_listen_optional(events, "warden_engaged", func(engaged: int):
		_read_ahead_after(engaged)
		# An unpinned radio record gives the music back here. The changes it queued go with it, as
		# does every drop that would change the track, and the engine goes back to the stage's track,
		# so the stage's band and the engine pivot into the fight on one grid, as they do from the
		# stage itself. Play's lifts, stingers and cues, and a drop that keeps the track, still play.
		var radio_gives_back := radio_hold != "" and not radio_pinned and _stage_now > 0
		if radio_gives_back:
			_radio_drop("boss")
			engine.cancel_track_changes()
			engine.force_track("level", _stage_theme(_stage_now))
			# An ultimate in flight keeps the music, as it does from the stage: the stage's band
			# comes back once its drop has played.
			if _ult_armed:
				_ult_took_band = true
		_begin_boss("warden_engaged", "warden")
		engine.parameter_danger("warden_engaged")
		if ((ace_playing() and (ace.flat or _ace_from != _music_row(_stage_now).ace_manifest)) or (radio_gives_back and not _ult_armed)) and radio_hold == "" and _stage_now > 0 \
				and MusicArbiter.resolve(_arbiter_state())["owner"] == MusicArbiter.OWNER_WARDEN:
			_champion_hyped = false
			_moment_playing = ""
			_ace_stage(_stage_now, engine.next_bar(), true)
		elif ace_playing() and radio_hold == "":
			ace.commit_warden()
			_fit_engine_pivot()
		elif _ace_arrival_stage > 0 and _ace_arrival_at >= 0:
			var stage := _ace_arrival_stage
			_ace_arrival_stage = 0
			_ace_arrival_at = -1
			_ace_stage(stage, engine.next_bar(), true))
	_listen_optional(events, "boss_arena_entered", func():
		_set_pocket(false)
		_read_ahead_phases(_boss_track())
		_boss_phase = 1
		_phase_music_done = 0
		_disarm_launch()
		_begin_boss("boss_arena_entered", _boss_track(), _START_OPENING), true)
	var phase_args := _argc(events, "boss_phase_changed")
	if phase_args >= 1:
		_listen_optional(events, "boss_phase_changed", _on_boss_phase_with.unbind(phase_args - 1) if phase_args > 1 else _on_boss_phase_with)
	else:
		_listen_optional(events, "boss_phase_changed", _on_boss_phase, true)
	_listen_optional(events, "boss_defeated", func(): _on_boss_defeated(), true)
	_listen_optional(events, "quiet_scene", set_stillness)
	_listen_optional(events, "boss_attack_telegraphed", _on_boss_telegraph)
	_listen_optional(events, "attack_cued", _on_attack_cued)
	_listen_optional(events, "fight_phase_changed", _on_fight_phase)
	_listen_optional(events, "boss_weak_point_hit", _on_weak_point)
	_listen_optional(events, "boss_reeled", func(_at: Vector3, _scrap: int): play("boss_reeled"))
	_listen_optional(events, "event_progress", _on_event_progress)
	_listen_optional(events, "stage_content_cleared", func(reason: String):
		# A Continue into an arena starts its run in the same frame. The run's start, still queued, goes
		# first, so the arena's own armour measure and music come after it.
		if reason == "arena" and _flow_queue.any(func(item: Array): return item[0] == "run"):
			_flush_flow()
		_disarm_launch()
		_event_id = ""
		_chase_lead0 = -1.0
		_cadence_prev.clear()
		_visited_sites_seen.clear()
		_sync_rail_ids()
		# An arena starts its own armour measure, as a stage does, and a retry puts back the
		# latch the arena was entered with.
		if reason == "arena":
			_parameter_armour_peak = 100.0
			_parameter_armour_arena_entered = _parameter_armour_built
		elif reason == "arena_retry":
			_parameter_armour_peak = 100.0
			_parameter_armour_built = _parameter_armour_arena_entered
		if reason in ["arena", "arena_retry"]:
			_new_attempt(reason == "arena_retry")
			_boss_phase = 1
			_phase_music_done = 1 if reason == "arena_retry" else 0
			engine.parameters_arena_entered()
			engine.parameters_attempt_armour(_armour_reading())
			if ace != null:
				ace.clear_release()
				if ace.is_leaving():
					ace.come_back(grid_unit(4))
		if reason == "arena_retry" and sound_ready:
			engine.cancel_pending()
			engine.fill_into(engine.restart_boss(_boss_track()))
		engine.set_overcharge(0)
		if ctx.run.has_method("heft_class"):
			_heft_class = int(ctx.run.heft_class())
			engine.set_heft_lift(_heft_class - 1)
		if reason != "arena_retry" and sound_ready and engine.mode != MusicEngine.PLAY and engine.track == _boss_track():
			engine.cancel_pending()
			engine.restart_boss(_boss_track())
		play("stage_content_cleared"))
	_listen_optional(events, "hold_started", func(kind: String, _at: Vector3):
		play("hold_started", 0.0, 1.0, "SFX", Rows.sound("hold_started", cue_context().merged({"hold": kind}))))
	_listen_optional(events, "pack_arrived", _on_pack_arrived)
	for kind in CHARACTER_KINDS + ENEMY_KINDS:
		if events.has_signal(kind) and not _character_wired.has(kind):
			_character_wired[kind] = true
			if kind == "vault_kicked":
				events.connect(kind, _on_vault_kicked)
			elif kind == "sticky_detonated":
				events.connect(kind, _on_detonated)
			elif kind in HORDE_GATED_ENEMY_KINDS:
				events.connect(kind, _play_horde_gated.bind(kind).unbind(_argc(events, kind)))
			else:
				events.connect(kind, play.bind(kind).unbind(_argc(events, kind)))


# A pack calls from where it is. While no fight is on, one call stands for those of its faction that come soon after:
# they have their marker at the edge of the picture. One that arrives close to the ball always calls.
func _on_pack_arrived(faction: String, at: Vector3, _kinds: Array) -> void:
	var sound := Rows.sound("pack_arrived", cue_context().merged({"faction": faction}))
	if not _in_fight() and not _near_ball(at, MixRows.PACK_CALL_NEAR_M) and clock - float(_pack_called_at.get(faction, -INF)) < MixRows.PACK_CALL_APART_S:
		_log_cue(["pack_arrived", sound, "skip", -1, 1.0])
		return
	if play_at("pack_arrived", at, 0.0, 1.0, "SFX", sound):
		_pack_called_at[faction] = clock


func _play_horde_gated(kind: String) -> void:
	if _admit_horde_event(kind, 1):
		play(kind)


static func motif_of(class_id: String) -> String:
	var def: Resource = ClassDef.by_id(class_id)
	return String(def.motif) if def != null else class_id


# Never the same blast twice in a row.
func _on_detonated(_at: Vector3, _crit: bool) -> void:
	play("sticky_detonated", 0.0, 1.0, "SFX", _next_take(BLASTS))


var _takes := {}


# The next take of a sound that has several, so that none comes twice in a row.
func _next_take(takes: Array) -> String:
	var i := int(_takes.get(takes[0], -1)) + 1
	_takes[takes[0]] = i
	return takes[i % takes.size()]


func _on_vault_kicked(_at: Vector3, speed: float) -> void:
	play("vault_kicked", 0.0, Harmony.ratio(12.0 * clampf(speed / Augments.VAULT_CAP, 0.0, 1.0)))


func _listen_optional(events: Object, signal_name: String, callable: Callable, loose := false) -> bool:
	if not events.has_signal(signal_name):
		return false
	var key := "%d:%s" % [events.get_instance_id(), signal_name]
	if not _optional_listeners.has(key):
		_optional_listeners[key] = callable
	return _listen(events, signal_name, _optional_listeners[key], loose)


static func _listen(events: Object, signal_name: String, callable: Callable, loose := false) -> bool:
	if not events.has_signal(signal_name):
		return false
	var target := callable
	if loose:
		var argc := SignalWire.arg_count(events, signal_name)
		if argc > 0:
			target = callable.unbind(argc)
	if events.is_connected(signal_name, target):
		return true
	if _named_listener(callable):
		for connection in events.get_signal_connection_list(signal_name):
			var connected: Callable = connection["callable"]
			if _named_listener(connected) and connected.get_object() == callable.get_object() and connected.get_method() == callable.get_method():
				return true
	events.connect(signal_name, target)
	return true


static func _named_listener(callable: Callable) -> bool:
	var named := Callable(callable.get_object(), callable.get_method())
	var bound := callable.get_bound_arguments()
	if not bound.is_empty():
		named = named.bindv(bound)
	var unbound := callable.get_unbound_arguments_count()
	if unbound > 0:
		named = named.unbind(unbound)
	return callable == named


func _gate(key: String, gap: float) -> bool:
	if clock < float(_gates.get(key, -1000.0)):
		return false
	_gates[key] = clock + gap
	return true


func _grammar_cue(kind: String, sound: String, bus := "SFX", pitch := 1.0) -> bool:
	return play(kind, -PRIORITY_DB[Rows.priority(kind)], pitch, bus, sound)


func _on_chain_state(state: String, cause: String) -> void:
	match state:
		"chain_link":
			var chaser = ctx.get("player")
			var links: int = chaser.chain.links if chaser != null and chaser.get("chain") != null else 0
			if links < 2:
				return
			var sound := EventKinds.line_sound(state)
			if sound == EventKinds.NONE or sound == "":
				return
			var steps := mini(links - 1, CHAIN_STEPS)
			if _grammar_cue("line_state_changed", sound, "SFX", Harmony.ladder_ratio(SfxBank.BITE_MIDI, steps)):
				_chain_bite_ms = clock
		"chain_end":
			if cause == "paid":
				return
			var ender = ctx.get("player")
			if ender == null or ender.get("chain") == null or ender.chain.finished.is_empty():
				return
			if int(ender.chain.finished.back()["combo"]) < 2:
				return
			var sound := EventKinds.line_sound(state)
			if sound != EventKinds.NONE and sound != "":
				_grammar_cue("line_state_changed", sound)
		"chain_miss":
			var sound := EventKinds.line_sound(state)
			if sound != EventKinds.NONE and sound != "" and _gate("dry_tick", DRY_TICK_GAP):
				_grammar_cue("line_state_changed", sound)


# The end of the line whose sound the slack hook has just taken, or "". The event comes right before that end.
var _slack_end := ""


func _on_hook_slack(reason: String, at: Vector3) -> void:
	_slack_end = EventKinds.SLACK_ENDS.get(reason, "") if play_at("hook_went_slack", at) else ""


func _on_line_state(state: String, _target: Node3D, _at: Vector3, cause: String) -> void:
	if state.begins_with("chain_"):
		_on_chain_state(state, cause)
		return
	if state in HUM_STATES:
		_start_hum()
	else:
		_stop_hum()
	var docked := _line_was == "rewinding" and state != "rewinding"
	_line_was = state
	if docked:
		_grammar_cue("line_state_changed", EventKinds.line_sound("rewinding"))
	var told := state == _slack_end
	_slack_end = ""
	if state == "rewinding" or told:
		return
	var sound := EventKinds.line_sound(state)
	if sound == EventKinds.NONE or sound == "":
		return
	match state:
		"locked":
			var flow = ctx.get("flow") if ctx != null else null
			if flow != null and flow.has_method("plays_out") and flow.plays_out() or not _gate("lock_tick", LOCK_TICK_GAP):
				return
		"dry_fire":
			if not _gate("dry_tick", DRY_TICK_GAP):
				return
		"latched_body":
			if clock - _chain_bite_ms > CHAIN_BITE_HOLD_S:
				_grammar_cue("harpoon_bit", sound)
			else:
				_chain_bite_ms = -100000.0
			return
		"smash_lands":
			if _recent_ms(Rows.sound("slammed")) > int(MIN_GAP_MS.get(Rows.sound("slammed"), 60)):
				_grammar_cue("harpoon_smashed", sound)
			if _recent_ms("smash_crack") > int(MIN_GAP_MS.get("smash_crack", 60)):
				_grammar_cue("harpoon_smashed", "smash_crack")
			return
	_grammar_cue("line_state_changed", sound)


func _recent_ms(sound: String) -> int:
	return roundi(clock * 1000.0) - int(_last_start.get(sound, -100000))


func _on_verb_failed(verb: String, _reason: String, _at: Vector3) -> void:
	var sound := String(Bindings.VERBS.get(verb, {}).get("fail", EventKinds.NONE))
	if sound == EventKinds.NONE or sound == "":
		return
	if not _gate("fail:" + verb, FAIL_GAP):
		return
	if sound == "dry_tick" and not _gate("dry_tick", DRY_TICK_GAP):
		return
	_grammar_cue("verb_failed", sound)


func _on_cause_armed(id: String) -> void:
	for note in _notes:
		if note[1] == "cause_armed":
			return
	var motif := EventKinds.cause_motif(id)
	for i in mini(2, motif.size()):
		_notes.append([clock + NOTE_SPACING * i, "cause_armed", Harmony.note_midi(String(motif[i]))])
	_play_due_notes()


func _on_cause_fired(id: String, _target: Node3D, _at: Vector3) -> void:
	var motif := EventKinds.cause_motif(id)
	if motif.size() < 3:
		return
	var first := not _fired_this_run.has(id)
	_fired_this_run[id] = true
	if first:
		_gates["cause:" + id] = clock + CAUSE_RESOLVE_GAP
	elif not _gate("cause:" + id, CAUSE_RESOLVE_GAP):
		return
	var at := clock
	for note in _notes:
		if note[1] == "cause_armed":
			at = maxf(at, float(note[0]) + NOTE_SPACING)
	_notes.append([at, "cause_fired", Harmony.note_midi(String(motif[2]))])
	_play_due_notes()


func _play_due_notes() -> void:
	var waiting: Array = []
	for note in _notes:
		if note[0] > clock:
			waiting.append(note)
		elif sound_ready:
			play(note[1], -PRIORITY_DB[Rows.priority(note[1])], 1.0, "SFX", SfxBank.cause_note_id(note[2]))
	_notes = waiting


static func hum_ratio(gap: float) -> float:
	return pow(2.0, clampf((HUM_FAR - gap) / (HUM_FAR - HUM_NEAR), 0.0, 1.0))


func _start_hum() -> void:
	if not sound_ready:
		return
	if not hum_on:
		if _sfx != null:
			_hum_lane = _lanes[MixRows.LANES.keys().find("hits")] if not _lanes.is_empty() else _sfx
			_hum_voice = _hum_lane.play_stream(SfxBank.stream("line_hum"), 0.0, SfxBank.trim_db("line_hum") + HUM_DB, 1.0, AudioServer.PLAYBACK_TYPE_DEFAULT, "SFX")
			if _hum_voice == AudioStreamPlaybackPolyphonic.INVALID_ID:
				_log_cue(["line_state_changed", "line_hum", "skip", -1, 1.0])
				return
		hum_on = true
		_log_cue(["line_state_changed", "line_hum", "now", engine.clock, 1.0])
	_tend_hum()


func _stop_hum() -> void:
	if not hum_on:
		return
	hum_on = false
	if _sfx != null and _hum_voice != AudioStreamPlaybackPolyphonic.INVALID_ID and _hum_lane.is_stream_playing(_hum_voice):
		_hum_lane.stop_stream(_hum_voice)
	_hum_lane = null
	_hum_voice = -1
	hum_pitch = 1.0
	_log_cue(["line_state_changed", "line_hum", "stop", engine.clock, 1.0])


func _tend_hum() -> void:
	if ctx == null:
		return
	var player = ctx.get("player")
	if player == null or player.get("kit") == null:
		return
	var kit = player.kit
	var standing: bool = kit.hooked and not player.frozen()
	if not hum_on:
		if standing and _line_was in HUM_STATES:
			_start_hum()
		return
	if not standing:
		_stop_hum()
		return
	hum_pitch = hum_ratio(player.shown_position().distance_to(kit.anchor)) if kit.on_body else pow(2.0, player.swing_gain())
	if _hum_lane != null and _hum_voice != AudioStreamPlaybackPolyphonic.INVALID_ID:
		_hum_lane.set_stream_pitch_scale(_hum_voice, hum_pitch)


const SHELL_RISE_SEMITONES := 7.0
const SHELL_RETURN_SEMITONES := -5.0


func _on_shell_air(_factor: float, rose: bool) -> void:
	# Each physics change has its own edge, even when a short sprint ends inside the spring cooldown.
	var sound := Rows.heard(EventKinds.world_row("shell_air_shift"), cue_context())
	if sound != "":
		clear_sound_gap(sound)
	play("world_fact", 0.0, Harmony.ratio(SHELL_RISE_SEMITONES if rose else SHELL_RETURN_SEMITONES), "SFX", sound)


func park_transport(stage_s: float) -> Dictionary:
	_sync_park_deadlines()
	if sound_ready:
		_flush_flow()
	var origin: int = engine.next_bar()
	var bar: int = engine.next_bar(origin + 1) - origin
	_park_transport_snapshot = {"bar_s": float(bar) / Harmony.RATE,
		"bar_origin_s": stage_s + float(origin - engine.clock) / Harmony.RATE,
		"origin": origin}
	_remap_suspended_park_cues()
	return {"bar_s": _park_transport_snapshot.bar_s, "bar_origin_s": _park_transport_snapshot.bar_origin_s}


func _park_stage_suspended() -> bool:
	return get_tree().paused


func _remap_suspended_park_cues() -> void:
	if _park_stage_suspended():
		return
	for event_id in _park_cues:
		var cue: Dictionary = _park_cues[event_id]
		if not cue.get("remap", false):
			continue
		var state := _park_event_state(event_id)
		if state.is_empty():
			continue
		cue.landing_s = float(state.due_s)
		cue.transport = _park_transport_snapshot.duplicate()
		var mapped := _park_sample_at(cue.landing_s, cue.transport)
		var bar := roundi(float(cue.transport.bar_s) * Harmony.RATE)
		cue.due = int(cue.transport.origin) + ceili(float(mapped - int(cue.transport.origin)) / bar) * bar
		if engine.grid != null:
			cue.due = engine.next_bar(maxi(mapped, engine.clock))
		cue.after_land = mapped < engine.clock or int(cue.due) != mapped
		cue.remap = false


func _park_sample_at(landing_s: float, snapshot: Dictionary) -> int:
	return int(snapshot.origin) + roundi((landing_s - float(snapshot.bar_origin_s)) * Harmony.RATE)


func _update_park_deadline(event_id: String, cue: Dictionary, state: Dictionary) -> void:
	if float(state.due_s) == float(cue.landing_s):
		return
	engine.cancel_park_drop(event_id)
	cue.landing_s = float(state.due_s)
	cue.transport = _park_transport_snapshot.duplicate()
	cue.due = _park_sample_at(cue.landing_s, cue.transport)
	cue.booked = false
	cue.after_land = false


func _sync_park_deadlines() -> void:
	for event_id in _park_cues:
		var state := _park_event_state(event_id)
		if not state.is_empty() and not _park_cues[event_id].get("remap", false):
			_update_park_deadline(event_id, _park_cues[event_id], state)


func _restore_park_drop(event_id: String, cue: Dictionary) -> void:
	if cue.booked or cue.get("remap", false):
		return
	if cue.get("after_land", false):
		var state := _park_event_state(event_id)
		var director = _park_director()
		if state.is_empty() or director == null or state.phase != director.LIVE:
			return
		cue.due = engine.next_bar()
		cue.after_land = false
	if int(cue.due) < engine.clock:
		if park_cue_late.size() >= LOG_CAP:
			park_cue_late.pop_front()
		park_cue_late.append({"id": event_id, "due": cue.due, "clock": engine.clock})
		return
	_book_park_drop(event_id, cue)
	cue.booked = true


func _park_director() -> Variant:
	if ctx == null or ctx.get("root") == null:
		return null
	var world = ctx.root.get("world")
	return world.events if world != null else null


func _park_event_state(event_id: String) -> Dictionary:
	var director = _park_director()
	if director != null:
		for state in director.park_states():
			if state.row.id == event_id and not state.weather:
				return state
	return {}


func _park_event_row(event_id: String) -> Dictionary:
	var state := _park_event_state(event_id)
	if not state.is_empty():
		return state.row
	if ctx == null or ctx.get("terrain") == null:
		return {}
	var map = ctx.terrain.map()
	if not "park" in map:
		return {}
	for row in map.park.get("event_rows", []):
		if row.id == event_id:
			return row
	return {}


func _on_event_announced(event_id: String, seconds: float, _at: Vector3) -> void:
	var state := _park_event_state(event_id)
	var row := _park_event_row(event_id)
	if row.is_empty():
		if seconds > 0.0:
			on_beat("event_announced")
		else:
			_unwarned[event_id] = true
		return
	if sound_ready:
		_flush_flow()
	engine.cancel_park_cue(event_id)
	var options := {"theme": engine.theme, "motif": _motif,
		"stage": MusicRows.zone_id(_stage_now, _music_stages()) if _stage_now > 0 else "",
		"ancient":MusicRows.ANCIENT_VOICES.get(row.effect.get("miniboss", ""), "reactor")}
	var lead := roundi(seconds * Harmony.RATE)
	var landing_s := -1.0
	if not state.is_empty():
		var fact: Dictionary = _park_director().park_fact(state, "announced")
		landing_s = float(fact.landing_s)
		lead = roundi((landing_s - float(fact.time_s)) * Harmony.RATE)
	_set_incoming_at = clock + float(lead) / Harmony.RATE
	_park_cues[event_id] = {"row": row, "options": options, "due": engine.clock + lead,
		"landing_s": landing_s, "booked": true, "transport": _park_transport_snapshot.duplicate()}
	if landing_s >= 0.0 and not _park_transport_snapshot.is_empty():
		_park_cues[event_id].due = _park_sample_at(landing_s, _park_transport_snapshot)
	engine.park_cue(row.music_cue.telegraph, lead, engine.clock, options,
		PRIORITY_DB[Rows.priority("event_announced")], event_id)
	_book_park_drop(event_id, _park_cues[event_id])
	_duck_for_moment("event_announced", seconds)


func _book_park_drop(event_id: String, cue: Dictionary) -> void:
	engine.park_cue(cue.row.music_cue.land, 0, cue.due, cue.options,
		PRIORITY_DB[Rows.priority("event_started")], event_id)


func _guard_park_bookings() -> void:
	if _park_cues.is_empty():
		return
	var director = _park_director()
	if director == null:
		return
	for event_id in _park_cues.keys():
		var cue: Dictionary = _park_cues[event_id]
		var state := _park_event_state(event_id)
		if state.is_empty() or state.phase not in [director.ANNOUNCED, director.LIVE]:
			engine.cancel_park_cue(event_id)
			_park_cues.erase(event_id)
			continue
		if state.phase == director.ANNOUNCED and _park_stage_suspended():
			engine.cancel_park_drop(event_id)
			cue.booked = false
			cue.remap = true
			continue
		if cue.get("remap", false):
			continue
		_update_park_deadline(event_id, cue, state)
		if state.phase == director.LIVE:
			_restore_park_drop(event_id, cue)
			continue
		var safe: bool = director.park_clear_for_cue(state, ctx.player.ball_position(), ctx.player.state.velocity)
		if not safe:
			engine.cancel_park_drop(event_id)
			cue.booked = false
		else:
			_restore_park_drop(event_id, cue)


func _park_render_limit(frames: int) -> int:
	if _park_cues.is_empty() or _on_keepalive_thread:
		return frames
	var director = _park_director()
	if director == null or _park_stage_suspended():
		return frames
	for owner in _park_cues:
		var state := _park_event_state(owner)
		var cue: Dictionary = _park_cues[owner]
		if not state.is_empty() and state.phase == director.ANNOUNCED and not state.holding \
			and not cue.get("remap", false) and not cue.get("after_land", false):
			frames = mini(frames, maxi(0, int(cue.due) - engine.clock))
	return frames


func _park_event_land(event_id: String) -> bool:
	if not _park_cues.has(event_id):
		return false
	var cue: Dictionary = _park_cues[event_id]
	var state := _park_event_state(event_id)
	if not state.is_empty():
		_update_park_deadline(event_id, cue, state)
	_restore_park_drop(event_id, cue)
	_park_cues.erase(event_id)
	return true


func _on_event_started(event_id: String) -> void:
	begin_moment("event", event_id, TuneMoments.event_tune(event_id))
	if _park_event_land(event_id) or _unwarned.erase(event_id):
		return
	on_beat("event_started")
	if event_id in EVENT_SECONDS:
		_event_id = event_id
		_event_started_ms = SimClock.display_msec()
		_event_progress_live = false


func _on_event_ended(event_id: String, outcome: String) -> void:
	end_moment("event", event_id)
	if not _park_event_row(event_id).is_empty():
		engine.cancel_park_cue(event_id)
		_park_cues.erase(event_id)
		return
	var participatory := event_id == _event_id and engine.track == "level"
	_event_id = ""
	if not participatory or not sound_ready:
		# What only ended because its park was left says nothing over the boss's arrival.
		if clock >= _shut_until:
			on_beat("event_ended", -6.0 if outcome != "won" else 0.0)
		return
	if outcome == "won":
		var at := engine.resolve_event(true)
		if at >= 0:
			engine.schedule_stinger_at(Rows.sound("milestone_won"), at)
			_log_cue(["event_ended", Rows.sound("milestone_won"), "beat", at, 1.0])
	else:
		engine.resolve_event(false)
		_log_cue(["event_ended", "settle", "bar", engine.next_bar(), 1.0])


func _on_event_progress(event_id: String, fraction: float) -> void:
	if event_id != _event_id or not sound_ready:
		return
	_event_progress_live = true
	if engine.track != "level":
		return
	engine.escalate(clampf(fraction, 0.0, 1.0), false)


func _on_flow_changed(state: String) -> void:
	if state == "title" and _flow_state != "title":
		_title_bed = TITLE_ROTATION[_title_visits % TITLE_ROTATION.size()]
		if _last_run_won and title_available.call("title-c"):
			_title_bed = "title-c"
		elif not title_available.call(_title_bed):
			_title_bed = "title-a"
		_last_run_won = false
		_title_visits += 1
		title_theme("A")
		set_weather("")
	_flow_state = state
	if state != "boss":
		# A silent scene ends with the fight it belongs to, however the player left it.
		set_stillness(false)
	if engine != null:
		engine.landmark_hum_held = state in ["boss", "victory"]
	if state != "title" and radio_hold == "":
		_release_spin()
	if state in MENU_STATES:
		_forget_blow()
		_class_waits = false
		play("flow_changed", 0.0, 1.0, "UI")
	if state == "title" or state == "class_select":
		_flow_queue.append(["idle"])
	elif state == "lap" and lap_tune != "":
		_flow_queue.append(["lap"])
	elif state == "summary" and _lap_rides:
		_flow_queue.append(["lap_over"])
	if state == "boss" and sound_ready and engine.mode != MusicEngine.PLAY:
		engine.schedule_mode(engine.next_beat(), MusicEngine.PLAY)


var _flow_state := ""
var _combat := false
var lap_tune: String = MusicRows.LAP_TUNE
# The ride after a won run plays its own tune.
var _lap_rides := false
# What the ride's band reads: the whole band, whatever the last fight left of hull and armour.
const LAP_READING := {"threat": 1.0}


# Nothing of the run's last stage or fight answers for the ride, so none of it can take its band.
func _begin_lap() -> void:
	_lap_rides = true
	# The run's end, flushed just before, may have written over the state the ride set.
	if _flow_state == "victory":
		_flow_state = "lap"
	_stage_now = 0
	_moments.clear()
	_moment_playing = ""
	_pressure = 0.0
	_combat = false
	_set_pocket(false)
	engine.parameters_ride_started(LAP_READING if engine.parameter_source.is_valid() else {})
	if radio_hold == "":
		_lap_band(engine.next_bar())


func _lap_band(at: int) -> void:
	engine.cancel_track_changes()
	engine.schedule_restart(at, MusicEngine.PLAY, MusicRows.stage_theme(lap_tune))
	_ace_named(lap_tune, at)
	if ace_playing():
		ace.start_level(at)


func _end_lap() -> void:
	_lap_rides = false
	_radio_drop("flow")
	engine.cancel_track_changes()
	engine.parameters_left_play()
	var at := engine.next_bar()
	engine.schedule_mode(at, MusicEngine.IDLE)
	engine.menu_theme("summary", true, at)
	_ace_named(summary_row(true), at, false, true)


func mix_state() -> String:
	_combat = MixRows.combat_after(_combat, _pressure if held_pressure < 0.0 else held_pressure)
	var lounge := engine != null and engine.lounge
	return MixRows.resolve(_flow_state, camp_open, engine.track if engine != null else "level", _boss_phase, lounge, _combat, _last_run_won)


# Builds a bed on a worker, so that it can start at once later.
func prepare_weather(sound_id: String) -> void:
	_queue_weather_bake(sound_id)


func weather_bed() -> String:
	return _weather_bed_id


func set_weather(sound_id: String) -> void:
	if sound_id == _weather_bed_id:
		return
	_weather_bed_id = sound_id
	shape_weather(1.0, 1.0)
	_weather_last_variant = -1
	if sound_id == "" or not WeatherAudio.has_bed(sound_id) or not is_inside_tree():
		_weather_pending_bed = ""
		_weather_bed_target = 0.0
		_weather_event_timer = 0.0
		return
	if not WeatherAudio.is_cached(sound_id):
		_weather_pending_bed = sound_id
		_queue_weather_bake(sound_id)
		return
	_weather_pending_bed = ""
	_activate_weather_bed(sound_id)


func _activate_weather_bed(sound_id: String) -> void:
	if _weather_bed_player == null:
		_weather_bed_player = AudioStreamPlayer.new()
		_weather_bed_player.name = "WeatherBed"
		_weather_bed_player.bus = "Ambient"
		_weather_bed_player.volume_db = -60.0
		add_child(_weather_bed_player)
	_weather_bed_player.stream = WeatherAudio.cached_bed(sound_id)
	if live_output and _weather_bed_player.stream != null:
		_weather_bed_player.play()
	_weather_bed_target = db_to_linear(WeatherAudio.bed_db(sound_id))
	var spec := WeatherAudio.event_spec(sound_id)
	if not spec.is_empty():
		_weather_event_timer = _weather_rng.randf_range(float(spec["min_s"]) * 0.4, float(spec["max_s"]) * 0.7)
	else:
		_weather_event_timer = 0.0


static func _weather_bake_job(sound_id: String, out: Array) -> void:
	out.append(WeatherAudio.bake_bundle(sound_id))


func _queue_weather_bake(sound_id: String) -> void:
	if sound_id == "" or not WeatherAudio.has_bed(sound_id) or WeatherAudio.is_cached(sound_id) or _weather_bake_tasks.has(sound_id):
		return
	var out: Array = []
	var task_id := WorkerThreadPool.add_task(OwnJobs.run.bind(_weather_bake_job.bind(sound_id, out)), false, "weather_bake")
	_weather_bake_tasks[sound_id] = {"task": task_id, "out": out}


func _poll_weather_bakes() -> void:
	if _weather_bake_tasks.is_empty():
		return
	var done: Array[String] = []
	for id in _weather_bake_tasks:
		var job: Dictionary = _weather_bake_tasks[id]
		if WorkerThreadPool.is_task_completed(int(job["task"])):
			WorkerThreadPool.wait_for_task_completion(int(job["task"]))
			var out: Array = job["out"]
			if not out.is_empty():
				WeatherAudio.store_baked(id, out[0] as Dictionary)
			done.append(id)
	for id in done:
		_weather_bake_tasks.erase(id)
		if id == _weather_pending_bed and WeatherAudio.is_cached(id):
			_weather_pending_bed = ""
			_activate_weather_bed(id)


func _settle_weather_bakes() -> void:
	for id in _weather_bake_tasks:
		var job: Dictionary = _weather_bake_tasks[id]
		WorkerThreadPool.wait_for_task_completion(int(job["task"]))
		var out: Array = job["out"]
		if not out.is_empty():
			WeatherAudio.store_baked(id, out[0] as Dictionary)
	_weather_bake_tasks.clear()


# How much of the bed is heard, and at what pitch, until the next bed.
func shape_weather(share: float, pitch: float) -> void:
	_weather_share = share
	_weather_pitch = pitch


func clear_weather() -> void:
	set_weather(_weather_base_bed)


func _ensure_weather_event_pool() -> void:
	if not _weather_event_pool.is_empty() or not is_inside_tree():
		return
	for i in WEATHER_EVENT_POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.name = "WeatherEvent%d" % i
		p.bus = "Ambient"
		p.unit_size = 24.0
		p.max_distance = 120.0
		p.panning_strength = 1.4
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.autoplay = false
		add_child(p)
		_weather_event_pool.append(p)


func _fire_weather_event(sound_id: String) -> void:
	var streams := WeatherAudio.cached_events(sound_id)
	var spec := WeatherAudio.event_spec(sound_id)
	if streams.is_empty() or spec.is_empty() or not live_output or not is_inside_tree():
		return
	_ensure_weather_event_pool()
	if _weather_event_pool.is_empty():
		return
	var p := _weather_event_pool[_weather_event_cursor]
	_weather_event_cursor = (_weather_event_cursor + 1) % _weather_event_pool.size()
	var idx := WeatherAudio.pick_variant(_weather_rng, streams.size(), _weather_last_variant)
	_weather_last_variant = idx
	var ball = ctx.player if ctx != null else null
	var origin: Vector3 = ball.shown_position() if ball != null and is_instance_valid(ball) and ball.has_method("shown_position") else Vector3.ZERO
	var angle := _weather_rng.randf_range(0.0, TAU)
	var dist := _weather_rng.randf_range(float(spec["min_m"]), float(spec["max_m"]))
	p.global_position = origin + Vector3(cos(angle) * dist, _weather_rng.randf_range(2.0, 12.0), sin(angle) * dist)
	p.stream = streams[idx] as AudioStreamWAV
	p.volume_db = float(spec["db"]) + _weather_rng.randf_range(-1.5, 1.5)
	p.pitch_scale = _weather_rng.randf_range(0.93, 1.07)
	p.play()


func _tend_weather(delta: float) -> void:
	_poll_weather_bakes()
	if _weather_bed_player != null:
		var bed_rate := delta / (WeatherAudio.FADE_IN_S if _weather_bed_target > _weather_bed_gain else WeatherAudio.FADE_OUT_S)
		_weather_bed_gain = move_toward(_weather_bed_gain, _weather_bed_target, maxf(bed_rate, 0.0))
		_weather_bed_player.volume_db = linear_to_db(maxf(_weather_bed_gain * _weather_share, 0.0001))
		_weather_bed_player.pitch_scale = _weather_pitch
		if _weather_bed_gain <= 0.0002 and _weather_bed_target <= 0.0 and _weather_bed_player.playing:
			_weather_bed_player.stop()
	if _weather_bed_id != "" and _weather_pending_bed == "" and _weather_event_timer > 0.0:
		_weather_event_timer -= delta
		if _weather_event_timer <= 0.0:
			_fire_weather_event(_weather_bed_id)
			var spec := WeatherAudio.event_spec(_weather_bed_id)
			if not spec.is_empty():
				_weather_event_timer = _weather_rng.randf_range(float(spec["min_s"]), float(spec["max_s"]))


func _reset_stage_music(retry: bool) -> void:
	_weather_base_bed = ""
	_weather_pending_bed = ""
	_weather_event_timer = 0.0
	_weather_last_variant = -1
	clear_weather()
	_roam = retry
	_table_phase = ""
	_table_owes = false
	_pressure = 0.0
	_combat = false
	_contract_par = false
	_overtime_ring = 0
	_warden_release = null
	_warden_engaged = false
	_warden_fighting = false
	_champions.clear()
	_champion_euro.clear()
	_champion_hyped = false
	_moments.clear()
	_moment_seq = 0
	_moment_playing = ""
	_set_pocket(false)


func _on_stage_entered(stage: int, retry: bool) -> void:
	_forget_blow()
	# Each stage attempt measures the armour against its own peak. A retry puts the run back at this
	# stage's entrance, with the armour it had built by then.
	_parameter_armour_peak = 100.0
	_parameter_armour_arena_entered = false
	if retry:
		_parameter_armour_built = _parameter_armour_entered
	else:
		_parameter_armour_entered = _parameter_armour_built
	_drop_babble()
	_new_attempt(retry)
	_stage_now = stage
	_boss_arena_track = ""
	_boss_phase = 1
	_phase_music_done = 0
	_cadence_prev.clear()
	_visited_sites_seen.clear()
	_sync_rail_ids()
	_reset_stage_music(retry)
	_set_incoming_at = -1.0
	_posture_seen.clear()
	_guard_steps.clear()
	_guard_warned.clear()
	engine.parameters_stage_entered()
	engine.parameters_attempt_armour(_armour_reading())
	for event_id in _park_cues:
		engine.cancel_park_cue(event_id)
	_park_cues.clear()
	_park_transport_snapshot.clear()
	_line_was = ""
	sync_ult_lift.call_deferred()
	engine.set_overcharge(0)
	if retry:
		_disarm_launch()
	elif _launch_armed:
		_landing_theme = _stage_theme(stage)
		_entered_ms = SimClock.msec()
		_launch_stage = true
	if ctx.run.has_method("heft_class"):
		_heft_class = int(ctx.run.heft_class())
		engine.set_heft_lift(_heft_class - 1)
	_beacon_rung = -1
	_gates_announced = false
	scrap_streak.reset()
	cog_streak.reset()
	kill_streak.reset()
	ball_chain = 0
	_hush_answer()
	reclaim_streak.reset()
	_streak_landed_ms = kill_streak.last_ms
	engine.set_fleet_ticks(0)
	engine.set_reactor_pedal(false)
	_event_id = ""
	_flow_queue.append(["stage", stage, retry])
	if live_output and not SimClock.ticks and not (_ace_native_active() and engine.band_muted):
		_stage_warm_pumps = STAGE_WARM_PUMP_FRAMES
		if sound_ready and _last_pump_usec > 0 and (_device_usec() - _last_pump_usec) >= PRE_DRAW_STALL_USEC:
			_pump_stall_cushion()
	if _needs_full_band_for_stage(stage):
		_ensure_full_band_bakes()
	_apply_base_weather()
	_warm_park_risers.call_deferred(stage)


func _apply_base_weather() -> void:
	if ctx == null or ctx.get("terrain") == null:
		return
	var map = ctx.terrain.map()
	if not "park" in map:
		return
	var run_seed := int(ctx.run.get("seed")) if ctx.get("run") != null and ctx.run.get("seed") != null else 1
	_weather_rng.seed = hash("weather_run:%d:%d" % [run_seed, _stage_now])
	for weather in map.park.get("weather_rows", []):
		var sid := String(weather.sound)
		if sid != "":
			_queue_weather_bake(sid)
		if weather.get("trigger", {}).get("on", "") == "always" and sid != "":
			_weather_base_bed = sid
			set_weather(_weather_base_bed)


func _warm_park_risers(stage: int) -> void:
	if ctx == null or ctx.get("terrain") == null:
		return
	var map = ctx.terrain.map()
	if not "park" in map:
		return
	var zone := MusicRows.zone_id(stage, _music_stages())
	var ids: Array[String] = []
	for row in map.park.get("event_rows", []):
		var cue := String(row.get("music_cue", {}).get("telegraph", ""))
		var sound := SfxBank.stinger_id(zone, cue)
		if cue != "" and not sound in ids and SfxBank.file_exists(sound):
			ids.append(sound)
	engine.warm_samples(ids)


func _on_beacon(fraction: float) -> void:
	var rung := 10 if fraction >= 1.0 else int(fraction * 8.0)
	if rung <= _beacon_rung:
		return
	_beacon_rung = rung
	play("beacon_charge_changed", 2.0 if rung == 10 else 0.0, Harmony.ratio(Harmony.pentatonic_step(rung)))


const BESIDE_M := 5.0
var _blow_from := Vector3.INF
# What the last blow cost, negative once it was heard. The same number the picture uses.
var _blow_cost := -1.0
var _little_hurts: Array[float] = []
# When each source last hurt the ball, and when the harm that goes on was last heard.
var _harm_at := {}
var _harm_heard_at := -100.0


# A marked blow is felt in the shell under whatever the hit sounds like: dull and close, never the crack of our own.
func _on_player_blow(blow: Dictionary) -> void:
	# One the armour took whole has no side to show, but it is still heard from somewhere.
	_blow_from = blow["side"] if blow["side"].is_finite() else blow["from"]
	_blow_cost = float(blow["hull"])
	if blow["marked"]:
		_side_play("player_blow", 0.0, 1.0, "SFX", _next_take(BLOWS_TAKEN))


# Where to put a sound so that it comes from the side of `from`, close by and whole: beside the
# ear, not out at the dealer. INF when the blow has no side.
func beside(from: Vector3) -> Vector3:
	var ball = ctx.get("player") if ctx != null else null
	var ear := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not from.is_finite() or ball == null or ear == null:
		return Vector3.INF
	var side: Vector3 = (from - ball.shown_position()) * Vector3(1, 0, 1)
	return ear.global_position + side.normalized() * BESIDE_M if side.length() > 0.01 else Vector3.INF


# From the side of whoever dealt the last blow.
func _side_play(kind: String, db := 0.0, pitch := 1.0, bus := "SFX", sound := "", priority := -1) -> void:
	var at := beside(_blow_from)
	if at.is_finite():
		play_at(kind, at, db, pitch, bus, sound, priority)
	else:
		play(kind, db, pitch, bus, sound, priority)


func _on_death_averted(_hp: float) -> void:
	@warning_ignore("return_value_discarded")
	play("death_averted")


func _on_blow_glanced(from: Vector3) -> void:
	_blow_from = from
	_side_play("blow_glanced")


func _on_player_hit(amount: float, source: String) -> void:
	var goes_on := _harm_goes_on(amount, source)
	_harm_at[source] = clock
	if not goes_on:
		_harm_heard_at = clock
	var cost := _blow_cost if _blow_cost >= 0.0 else amount
	_blow_cost = -1.0
	if _armor_on():
		var hull := float(ctx.run.metrics.get("hull_damage", 0.0))
		var took := hull if hull < _hull_seen else hull - _hull_seen
		_hull_seen = hull
		var shed := _shed_heard
		_shed_heard = false
		if took <= 0.0001 or cost <= 0.0:
			if goes_on and shed:
				_tell_harm()
			elif not goes_on and not shed:
				_side_play("armor_deflect", 0.0, 1.0, "SFX", "armor_deflect")
			return
	var bad := DamageRule.hurt(cost, _ordinary_hit(), ctx.run.took_last_health()) == DamageRule.Hurt.LOT  # gone-name-ok
	# A harm that lasts is one hurt, not one with every tick.
	if bad or not goes_on:
		hurt_dull.start(bad, _low_health_now() and music_dsp.closes_when_low())
	if bad:
		_side_play("player_hit")
	elif goes_on:
		_tell_harm()
	else:
		_side_play("player_hit", _little_hurt_db(), 1.0, "SFX", "hurt_little", 1)


# Whether this is one more tick of a harm that lasts, and not a hit (MixRows.HURT_GOES_ON).
func _harm_goes_on(amount: float, source: String) -> bool:
	var row: Dictionary = MixRows.HURT_GOES_ON["sources"].get(source, MixRows.HURT_GOES_ON)
	return amount <= float(row["tick_hp"]) * ChallengeDials.blow_size() and _harm_at.has(source) and clock - float(_harm_at[source]) <= float(row["within_s"])


func _tell_harm() -> void:
	var row: Dictionary = MixRows.HURT_GOES_ON
	if clock - _harm_heard_at < float(row["every_s"]):
		return
	_harm_heard_at = clock
	_side_play("player_hit", float(row["db"]), 1.0, "SFX", row["sound"], 1)


func _ordinary_hit() -> float:
	var run = ctx.get("run")
	return LandingBook.ordinary_hit(int(run.stage) if run != null else 1)


func _little_hurt_db() -> float:
	var row: Dictionary = MixRows.HURT
	if not _little_hurts.is_empty() and clock - _little_hurts[-1] >= float(row["pause_s"]):
		_little_hurts.clear()
	_little_hurts = _little_hurts.filter(func(at): return clock - at < float(row["again_s"]))
	var db := maxf(float(row["again_db"]) * _little_hurts.size(), float(row["least_db"]))
	_little_hurts.append(clock)
	return db


func _armor_on() -> bool:
	var run = ctx.get("run")
	return run != null and bool(run.get("armor_mode"))


func _wire_armor() -> void:
	var run = ctx.get("run")
	if run != null and run.has_signal("armor_hit") and not run.armor_hit.is_connected(_on_armor_hit):
		run.armor_hit.connect(_on_armor_hit)
	var combat = ctx.get("spawner")
	var trail = combat.get("wear_trail") if combat != null else null
	if trail != null and not trail.patched.is_connected(_on_wear_patch):
		trail.patched.connect(_on_wear_patch)
	var build = ctx.get("build")
	var field = build.get("scrap") if build != null else null
	if field != null and field.has_signal("recovered") and not field.recovered.is_connected(_on_spill_recovered):
		field.recovered.connect(_on_spill_recovered)


func _on_armor_hit(removed: float, _spill: int, source: String) -> void:
	_shed_heard = true
	if _harm_goes_on(removed / ctx.run.scrap_per_hp, source):
		return
	var size := clampf(removed / ARMOR_SHED_FULL, 0.0, 1.0)
	var sound := "armor_shed_small" if removed < ARMOR_SHED_BIG_FROM * 0.4 else ("armor_shed_big" if removed >= ARMOR_SHED_BIG_FROM else "armor_shed")
	play("armor_hit", lerpf(-2.0, 2.0, size), Harmony.ratio(lerpf(2.0, -3.0, size)), "SFX", sound)


func _on_wear_patch(_at: Vector3) -> void:
	play("wear_patch", 0.0, 1.0, "SFX", "wear_sputter")


func _on_spill_recovered(value: int) -> void:
	var rung: int = reclaim_streak.bump(SimClock.display_msec())
	play("armor_reclaim", clampf(value / 8.0, 0.0, 1.0) * 1.5 - 1.0, Harmony.ratio(Harmony.pentatonic_step(rung)))


func _on_scrap(amount: int, _at: Vector3, _total: int) -> void:
	var rung: int = scrap_streak.bump(SimClock.msec())
	if not _admit_horde_event("scrap_collected", 1):
		return
	var combat_duck := -4.0 if _combat else 0.0
	var gain_db := lerpf(-3.5, -1.0, clampf(float(amount) / 5.0, 0.0, 1.0)) + combat_duck
	gain_db += _pitch_rng.randf_range(-3.0, 0.0)
	play("scrap_collected", gain_db, Harmony.ratio(Harmony.pentatonic_step(rung)))


func _on_cogs(amount: int, _total: int) -> void:
	var rung: int = cog_streak.bump(SimClock.display_msec())
	if not _admit_horde_event("cogs_collected", 1):
		return
	var combat_duck := -4.5 if _combat else -1.0
	var gain_db := lerpf(-4.0, -1.5, clampf(float(amount) / 5.0, 0.0, 1.0)) + combat_duck
	gain_db += _pitch_rng.randf_range(-3.0, 0.0)
	play("cogs_collected", gain_db, Harmony.ratio(Harmony.pentatonic_step(rung)))


func _on_enemy_spawned(enemy: Node3D, kind: String) -> void:
	if enemy != null and enemy.has_signal("attack_phase") and not enemy.is_connected("attack_phase", _on_enemy_attack_phase):
		enemy.attack_phase.connect(_on_enemy_attack_phase)
	if SpecialAudio.is_special(kind):
		special_spawned(enemy, kind)
		return
	if enemy != null and (enemy.has_meta("elite_affix") or (enemy.get("affix") is Dictionary and not enemy.affix.is_empty())):
		_champion_joined(enemy)
	var boss := is_miniboss(kind)
	if not Roster.is_ancient(Roster.faction_of(kind)) and (boss or _admit_horde_event("enemy_spawned", 1)):
		play("enemy_spawned", 3.0 if boss else 0.0, Harmony.ratio(-5.0) if boss else 1.0)
	if boss:
		_miniboss = enemy
		if enemy != null and enemy.has_method("fight_left"):
			_rival = enemy
	if boss and sound_ready and radio_hold == "":
		engine.begin_miniboss()
	if boss and enemy != null:
		var key := str(enemy.get_instance_id())
		enemy.tree_exiting.connect(end_moment.bind("miniboss", key), CONNECT_ONE_SHOT)
		enemy.tree_exiting.connect(_on_miniboss_gone.bind(enemy), CONNECT_ONE_SHOT)
		begin_moment("miniboss", key, miniboss_tune(kind), _START_OPENING, kind)
		_read_harder_ahead(kind, enemy)


func special_spawned(enemy: Node3D, name: String) -> void:
	if enemy == null or not is_instance_valid(enemy) or not SpecialAudio.is_special(name):
		return
	var id := enemy.get_instance_id()
	if _specials.has(id):
		return
	var player: AudioStreamPlayer3D = null
	if sound_ready:
		player = SpecialAudio.presence_player(name)
		enemy.add_child(player)
	_specials[id] = {"node": enemy, "name": name, "player": player}
	on_beat("special_spawn", 0.0, false, 1, SpecialAudio.cue(name, "spawn"))
	if enemy.has_signal("special_tell"):
		enemy.connect("special_tell", func(moment: String): if moment == "tell": special_tell(enemy))
	if enemy.has_signal("dispatched"):
		enemy.connect("dispatched", func(_add = null): special_drop(enemy))
	if enemy.has_signal("died"):
		enemy.connect("died", func(_a = null, _b = null): special_broken(enemy))
	enemy.tree_exiting.connect(_special_gone.bind(id), CONNECT_ONE_SHOT)


func special_tell(enemy: Node3D) -> bool:
	var row: Dictionary = _specials.get(enemy.get_instance_id(), {})
	if row.is_empty():
		return false
	return play("special_tell", 0.0, 1.0, "SFX", SpecialAudio.cue(row["name"], "tell"))


func special_drop(enemy: Node3D) -> int:
	var row: Dictionary = _specials.get(enemy.get_instance_id(), {})
	if row.is_empty():
		return -1
	return on_beat("special_drop", SpecialAudio.DROP_DB, false, 1, SpecialAudio.cue(row["name"], "drop"))


func special_broken(enemy: Node3D) -> bool:
	var id := enemy.get_instance_id()
	var row: Dictionary = _specials.get(id, {})
	if row.is_empty():
		return false
	_specials.erase(id)
	var player = row["player"]
	if player != null and is_instance_valid(player):
		player.stop()
	return play("special_break", 0.0, 1.0, "SFX", SpecialAudio.cue(row["name"], "break", SpecialAudio.rammed(enemy)))


func _special_gone(id: int) -> void:
	_specials.erase(id)


func _tend_specials() -> void:
	if _specials.is_empty():
		specials_heard = []
		return
	var from := Vector3.ZERO
	var player = ctx.get("player") if ctx != null else null
	if player != null and player.has_method("shown_position"):
		from = player.shown_position()
	var distances := {}
	for id in _specials.keys():
		var row: Dictionary = _specials[id]
		if not is_instance_valid(row["node"]):
			_specials.erase(id)
			continue
		distances[id] = (row["node"] as Node3D).global_position.distance_to(from)
	specials_heard = SpecialAudio.heard(distances)
	for id in _specials:
		var p = _specials[id]["player"]
		if p == null or not is_instance_valid(p):
			continue
		var loud: bool = id in specials_heard
		if loud and not p.playing:
			p.play()
		elif not loud and p.playing:
			p.stop()


func _begin_boss(kind: String, music: String, start := _START_OTHER) -> void:
	if not sound_ready:
		return
	if kind == "boss_arena_entered":
		radio_finale = false
		_champion_hyped = false
		_synth_form_state = "closed"
	if music in MusicEngine.BOSS_TRACKS:
		_boss_arena_track = music
		_ensure_full_band_bakes()
	if radio_hold != "":
		if radio_pinned:
			if clock < _shut_until:
				play_as_it_opens(kind)
			else:
				on_beat(kind, 0.0, true)
			_radio_boss = [kind, music]
			return
		_radio_drop("boss")
	var pack := _boss_entry(music) if music in MusicEngine.BOSS_TRACKS else ""
	if engine.track == music or engine.mode != MusicEngine.PLAY:
		engine.cancel_track_changes()
		var again := engine.restart_boss(music)
		_phase_music_done = 1
		var replayed := _ace_named(pack, again, true, true, start) if pack != "" else {}
		_log_cue([kind, "restart", "beat", again, 1.0])
		_log_loop(kind, pack, replayed)
		return
	var at := engine.begin_boss(music)
	if at < 0:
		return
	_phase_music_done = 1
	var build := _ace_named(pack, at, true, true, start) if pack != "" else {}
	at = int(build.get("at", at))
	if clock < _shut_until:
		play_as_it_opens(kind)
	else:
		var sound := Rows.sound(kind)
		if sound != "":
			engine.schedule_stinger_at(sound, at)
		_log_cue([kind, sound, "bar", at, 1.0])
	_log_loop(kind, pack, build)


# Names, in the cue log, the frame a pack's loop body starts on after the written build it played.
func _log_loop(kind: String, pack: String, build: Dictionary) -> void:
	if not build.is_empty():
		_log_cue([kind, pack, "loop", int(build["loop_at"]), 1.0])


func _on_boss_phase() -> void:
	_boss_phase += 1
	_trigger_boss_phase(_boss_phase)


func _on_boss_phase_with(phase) -> void:
	var next := int(phase)
	if String(_boss_row().get("pack", "")) != "":
		if next > 1:
			_own_band_drops()
		return
	if next <= 1:
		_boss_phase = maxi(next, 1)
		_set_boss_phase_section(_boss_phase)
		phase_music(_boss_phase)
		return
	if next <= _boss_phase:
		return
	_boss_phase = next
	_trigger_boss_phase(_boss_phase)


# A boss with a band of its own ("pack" in its row) keeps it through its phases, and with it its mix: no other pack and no
# sting. The band is silent under the blow that ends a phase, and its drop falls on the first bar after that.
func _own_band_drops() -> void:
	if not _own_band_answers():
		return
	var at: int = ace.follow_guard(0.0, false, true, _heard_sample(ace.clock) + int(PHASE_BLOW_S * Harmony.RATE), 1)
	if at >= 0:
		_log_cue(["boss_phase_music", "own_drop", "bar", at, 1.0])
		_make_drop_room(at)


# For a fight without a guard: its band steps back ("telegraph"), holds its breath ("open") or plays on ("closed").
func band_stands(state: String) -> void:
	if _own_band_answers() and ace.mode == "warden" and ace.warden_state != state:
		ace.set_warden_state(state)


func _own_band_answers() -> bool:
	var game: Object = ctx
	var tuning: Object = game.get("tuning") if game != null else null
	return radio_hold == "" and ace_playing() and tuning != null and tuning.call("option", Tuning.WARDEN_FORM_KEY) == "form"


func _set_boss_phase_section(phase: int) -> void:
	if engine == null:
		return
	var boss := engine.track
	if phase <= PhaseMusic.LAST_PHASE and boss in MusicEngine.BOSS_TRACKS:
		engine.set_boss_state("%s:%d" % [boss, clampi(phase, 1, PhaseMusic.LAST_PHASE)])
	else:
		engine.set_brindle_phase(phase)


func _trigger_boss_phase(phase: int) -> void:
	_set_boss_phase_section(phase)
	if phase == Worlds.boss_quiet_phase(engine.track if engine.track in MusicEngine.BOSS_TRACKS else _active_boss_track()):
		_phase_music_done = maxi(_phase_music_done, phase)
		band_walks_out()
		return
	if engine != null and (MusicRows.phase_rockfall(engine.track) or MusicRows.phase_rockfall(_boss_arena_track)):
		_duck(0.45, 0.85)
		play("boss_phase_changed", 2.0, 0.86, "SFX", "rockfall_boom")
		play("boss_phase_changed", 1.0, 0.8, "SFX", "crater_crump_sub_boom")
	var plan := phase_music(phase, true)
	if plan.has("at"):
		_clash_at("boss_phase_changed", int(plan["at"]))
	else:
		on_beat("boss_phase_changed")


func _clash_at(kind: String, at: int) -> int:
	var sound := Rows.sound(kind, cue_context())
	if not sound_ready or sound == "":
		_log_cue([kind, sound, "skip", -1, 1.0])
		return -1
	engine.schedule_stinger_at(sound, at, story_duck_db(kind))
	var beats: int = SfxBank.STINGER_BEATS.get(sound, 1)
	var hold := float(maxi(at - engine.clock, 0) + beats * Harmony.BEAT) / Harmony.RATE
	_duck_for_moment(kind, hold)
	if sound in DANGER_SOUNDS:
		_duck_danger_bass(hold)
	_log_cue([kind, sound, "beat", at, 1.0])
	return at


# Starts the boss phase's pack. A phase arriving plays the pack's written build, once a fight
# attempt; any other start comes in on the loop body. A last phase whose pack brings a build plays
# no canned riser and starts on the next bar. The plan's loop_at is the frame the loop body starts on.
func phase_music(phase: int, arriving := false) -> Dictionary:
	var boss := engine.track
	if PhaseMusic.is_final(phase) and sound_ready:
		if radio_hold != "":
			var held_kind := String(_radio_boss[0]) if not _radio_boss.is_empty() else "boss_arena_entered"
			var held_boss := _active_boss_track()
			if held_boss in MusicEngine.BOSS_TRACKS:
				_radio_drop("finale")
				_begin_boss(held_kind, held_boss)
				_phase_music_done = 1
				boss = held_boss
		radio_finale = true
	if radio_hold != "":
		return {}
	if not boss in MusicEngine.BOSS_TRACKS and (_in_boss_arena() or _boss_arena_track != ""):
		boss = _active_boss_track()
	if not sound_ready or phase <= _phase_music_done or not ace_wanted():
		return {}
	if not boss in MusicEngine.BOSS_TRACKS:
		return {}
	_phase_music_done = phase
	if PhaseMusic.is_final(phase):
		var plan := PhaseMusic.final_plan(boss, pack_available)
		var final_track := String(plan["track"])
		if final_track == "":
			return {}
		var built := _brings_build(final_track)
		var hype: bool = plan["hype"] and not built
		var drop_at := engine.next_bar()
		if not built:
			var when := PhaseMusic.drop_plan(engine.clock, drop_at, _bar_len(), Harmony.RATE)
			drop_at = int(when["drop"])
			if hype:
				engine.schedule_stinger_at("hype_drop", int(when["start"]))
				_log_cue(["boss_phase_music", "hype_drop", "beat", int(when["start"]), 1.0])
		var final_start := _start_phase_pack(final_track, drop_at, _START_PHASE if arriving else _START_OTHER)
		var lift := Worlds.boss_finale_lift(boss)
		if lift > 0:
			_log_cue(["boss_phase_music", "mind_finale_lift", "bar", final_start["at"], Harmony.ratio(float(lift))])
		return {"track": final_track, "hype": hype, "at": final_start["at"], "loop_at": final_start["loop_at"], "lift_semitones": lift}
	var track := PhaseMusic.track_for_phase(boss, phase, pack_available)
	if track == "" or not pack_available.call(track):
		return {}
	var started := _start_phase_pack(track, engine.next_bar(), _START_PHASE if arriving else _START_OTHER)
	return {"track": track, "hype": false, "at": started["at"], "loop_at": started["loop_at"]}


# Starts a boss phase's pack on the band's bar at, unless the band already plays it. Returns {at,
# loop_at}: the frame a written build really starts on (at, unless the band's join moved it), and
# the frame the loop body starts on (at, unless a written build plays first).
func _start_phase_pack(track: String, at: int, start: int) -> Dictionary:
	var build := _ace_named(track, at, true, true, start) if not _band_plays(track) else {}
	at = int(build.get("at", at))
	_log_cue(["boss_phase_music", track, "bar", at, 1.0])
	_log_loop("boss_phase_music", track, build)
	return {"at": at, "loop_at": int(build.get("loop_at", at))}


# Whether a last phase's pack brings its own written build in place of the canned riser.
func _brings_build(track: String) -> bool:
	return AceSequencer.build_frames_of(MusicRows.take_manifest(track)) > 0


func _band_plays(id: String) -> bool:
	return ace_playing() and _ace_from == MusicRows.resolve_manifest(MusicRows.take_manifest(id))


func _champion_joined(enemy: Node3D) -> void:
	var id := enemy.get_instance_id()
	if _champions.has(id):
		return
	_champions[id] = enemy
	var on_exit := _champion_gone.bind(id)
	if not enemy.tree_exiting.is_connected(on_exit):
		if enemy.has_signal("died"):
			enemy.connect("died", func(_a = null, _b = null): _champion_gone(id))
		enemy.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)
	if _champion_hyped or not sound_ready or not ace_wanted() or engine.track != "level":
		return
	if MusicArbiter.resolve(_arbiter_state())["owner"] != MusicArbiter.OWNER_CHAMPION:
		return
	var champion := _champion_pack_id()
	if champion == "":
		return
	_set_pocket(false)
	_champion_hyped = true
	var at := engine.next_bar()
	var build := _ace_named(champion, at, true, true, _START_OPENING)
	_log_cue(["champion_joined", champion, "bar", int(build.get("at", at)), 1.0])
	_log_loop("champion_joined", champion, build)


func _champion_gone(id: int) -> void:
	if not _champions.has(id):
		return
	_champions.erase(id)
	_champion_euro.erase(id)
	if _champions.is_empty() and _champion_hyped:
		_champion_hyped = false
		if _stage_now > 0 and engine.track == "level":
			var owner := String(MusicArbiter.resolve(_arbiter_state())["owner"])
			if owner in [MusicArbiter.OWNER_STAGE, MusicArbiter.OWNER_MOMENT]:
				_ace_stage(_stage_now, engine.next_bar())
				_log_cue(["champion_gone", "stage", "bar", engine.next_bar(), 1.0])


func new_run_tunes() -> void:
	_moments.clear()
	_moment_playing = ""
	if ctx != null and ctx.get("root") != null and bool(ctx.root.get("test_mode")):
		_remixes = {}
		return
	_remix_rng.randomize()
	_remixes = TuneMoments.roll_remixes(_remix_rng)
	if not _remixes.is_empty():
		_log_cue(["tune_remixes", ",".join(_remixes.values()), "run", engine.clock, 1.0])


# The run's rolled remixes, keyed by the slot each one replaces.
func set_remixes(rolled: Dictionary) -> void:
	_remixes = rolled.duplicate()


func level_tune(stage: int, fight := false) -> String:
	if fight:
		return ""
	var top := TuneMoments.top(_moments, tune_available)
	if top != "":
		return top
	var stages = _music_stages()
	var tune := TuneMoments.stage_tune(MusicRows.zone_id(stage, stages), _run_modifiers(), _remixes, tune_available)
	if tune == "" and _roam:
		var roam := MusicRows.roam_pack_for_stage(stage, stages)
		if roam != "" and pack_available.call(roam):
			return roam
	return tune


func _run_modifiers() -> Array:
	var build = ctx.get("build") if ctx != null else null
	var clock = build.get("clock") if build != null else null
	var tags: Array = clock.tags() if clock != null and clock.has_method("tags") else []
	return ["par"] + tags if _contract_par else tags


func _boss_entry(music: String) -> String:
	var own := String(_boss_row().get("pack", ""))
	if own != "" and pack_available.call(own):
		return own
	return TuneMoments.remixed(music, PhaseMusic.entry_track(music, pack_available), _remixes, tune_available)


func begin_moment(kind: String, key: String, id: String, start := _START_OTHER, fight_id := "") -> void:
	if id == "" or (_warden_fighting and kind in TuneMoments.NOT_IN_A_FIGHT):
		return
	end_moment(kind, key, false)
	_moment_seq += 1
	var until := -1
	if kind in TuneMoments.ONE_PASS:
		until = engine.next_bar() + TuneMoments.pass_frames(id)
	_moments.append({"id": id, "kind": kind, "fight_id": fight_id, "key": key, "seq": _moment_seq, "until": until})
	_refresh_moment(false, {id: start})


func end_moment(kind: String, key := "", refresh := true) -> void:
	var before := _moments.size()
	_moments = _moments.filter(func(m): return not (m.kind == kind and (key == "" or m.key == key)))
	if refresh and _moments.size() != before:
		_refresh_moment()


# Plays the moment on top. arriving names, by pack, the start of a moment that arrives now.
func _refresh_moment(fight := false, arriving := {}) -> void:
	if radio_hold != "" or not sound_ready or not ace_wanted() or _champion_hyped or _stage_now <= 0:
		return
	if not engine.track in ["level", "miniboss"]:
		return
	var want := "" if fight or _table_leads() else TuneMoments.top(_moments, tune_available)
	if want == _moment_playing:
		return
	# The cadence of a paid peak is heard out. `_give_back_from_table` brings the tune then.
	if _table_owes and ace != null and ace.table == AceSequencer.TABLE_PAID and not _moments.any(func(m: Dictionary) -> bool: return m.kind == "miniboss"):
		return
	_moment_playing = want
	var at := engine.next_bar()
	var build := _ace_stage(_stage_now, at, fight, int(arriving.get(want, _START_OTHER)))
	_log_cue(["tune_moment", want if want != "" else "stage", "bar", int(build.get("at", at)), 1.0])
	_log_loop("tune_moment", want, build)


func _tend_moments() -> void:
	_tend_rival_tune()
	for m in _moments:
		if (m.kind == "fabricator" and not _breather_allowed()) or (int(m.until) >= 0 and engine.clock >= int(m.until)):
			end_moment(m.kind, m.key)
			return


func activity_cue(activity_id: String, phase: String) -> void:
	if phase == "telegraph":
		begin_moment("event", activity_id, TuneMoments.activity_tune(activity_id))
	elif phase == "end":
		end_moment("event", activity_id)


func jukebox_flipped() -> void:
	if camp_open:
		if not TuneRows.shut("secret-after-hours", ctx.get("profile"), _sitting()):
			camp_activity("bay_jukebox", not _camp_activities.has("bay_jukebox"))
		return
	if _moments.any(func(m): return m.kind == "jukebox" and m.key == "bay_jukebox"):
		end_moment("jukebox", "bay_jukebox")
	elif not TuneRows.shut("secret-after-hours", ctx.get("profile"), _sitting()):
		begin_moment("jukebox", "bay_jukebox", "secret-after-hours")


func _sitting() -> bool:
	var tuning = ctx.get("tuning")
	return tuning != null and tuning.sitting()


func _breather_allowed() -> bool:
	return not _warden_fighting and _warden_release == null and not _champion_hyped and not _in_boss_arena() and not _combat \
		and engine.track == "level" and not _moments.any(func(m): return m.kind in ["miniboss", "event"])


func _set_pocket(active: bool) -> void:
	if _in_pocket != active:
		_in_pocket = active
		engine.set_lounge(active)
	if ace != null and ace.in_bay != active:
		ace.set_bay(active)


func _tend_trade() -> void:
	if _stage_now <= 0 or spinning != "" or radio_hold != "" or camp_open:
		return
	var active := TradePockets.overtime_active(ctx.get("run"))
	if active != _contract_par:
		_contract_par = active
		# A paid peak's cadence is heard out; `_give_back_from_table` starts the tune after it.
		if _warden_release == null and ace_wanted() and not (ace != null and ace.table == AceSequencer.TABLE_PAID) and MusicArbiter.resolve(_arbiter_state()).owner == MusicArbiter.OWNER_STAGE:
			_ace_stage(_stage_now, engine.next_bar())
	var world = ctx.root.get("world") if ctx.get("root") != null else null
	var activities = world.get("activities") if world != null else null
	var reach := Interactables.REACH + (1.0 if _in_pocket else 0.0)
	_set_pocket(activities != null and _breather_allowed() and engine.mode == MusicEngine.PLAY
		and activities.near_trade_counter(ctx.player.shown_position(), reach))


func fabricator_used() -> void:
	if not _breather_allowed():
		return
	begin_moment("fabricator", "fabricator_used", TuneMoments.tune_for("fabricator", "fabricator_used"))


func tune_found(discovery_id: String) -> void:
	begin_moment("find", discovery_id, TuneMoments.find_tune(discovery_id))


func warden_took_band() -> void:
	_set_pocket(false)
	_warden_engaged = true
	_warden_fighting = true
	_synth_form_state = "closed"
	_moments.clear()
	if _champion_hyped:
		_champion_hyped = false
		_moment_playing = ""
		if radio_hold == "" and sound_ready and ace_wanted() and _stage_now > 0:
			_ace_stage(_stage_now, engine.next_bar(), true)
		return
	_refresh_moment(true)


func landmark_moment(landmark_id: String, approach: float) -> void:
	var id := TuneMoments.landmark_tune(landmark_id)
	if id == "":
		return
	var holding := _moments.any(func(m): return m.kind == "landmark")
	var hold := TuneMoments.landmark_holds(approach, holding, _warden_engaged)
	if hold and not holding:
		begin_moment("landmark", landmark_id, id)
	elif holding and not hold:
		end_moment("landmark")


func _landmark_id() -> String:
	if ctx == null or ctx.get("terrain") == null or not ctx.terrain.has_method("map"):
		return ""
	var map = ctx.terrain.map()
	if map == null or not "park" in map or not map.park is Dictionary:
		return ""
	return String(map.park.get("landmark", {}).get("id", ""))


func _tend_champions() -> void:
	var final_track := PhaseMusic.champion_final(pack_available, _overtime_ring > 0)
	if not _champion_hyped or final_track == "":
		return
	for id in _champions.keys():
		var enemy = _champions[id]
		if not is_instance_valid(enemy) or _champion_euro.has(id):
			continue
		if PhaseMusic.champion_in_final_third(_num(enemy, "hp", 1.0), _num(enemy, "max_hp", 1.0)):
			if MusicArbiter.resolve(_arbiter_state())["owner"] != MusicArbiter.OWNER_CHAMPION:
				return
			_champion_euro[id] = true
			var at := engine.next_bar()
			if not _brings_build(final_track):
				var when := PhaseMusic.drop_plan(engine.clock, at, _bar_len(), Harmony.RATE)
				engine.schedule_stinger_at("hype_drop", int(when["start"]))
				at = int(when["drop"])
			var build := _ace_named(final_track, at, true, true, _START_PHASE)
			_log_cue(["champion_final", final_track, "bar", int(build.get("at", at)), 1.0])
			_log_loop("champion_final", final_track, build)
			return


static func _argc(events: Object, signal_name: String) -> int:
	return SignalWire.arg_count(events, signal_name) if events.has_signal(signal_name) else -1


func _on_boss_defeated() -> void:
	_ensure_full_band_bakes()
	_radio_drop("victory")
	radio_finale = false
	_boss_arena_track = ""
	_boss_phase = 1
	_phase_music_done = 0
	if _played_off or bool(_boss_row().get("quiet_end", false)):
		_played_off = false
		return
	on_beat("boss_defeated", 0.0, true)
	engine.victory()


func _on_miniboss_gone(enemy: Node) -> void:
	if enemy != _miniboss or engine == null or engine.track == "miniboss":
		return
	var survivor := _miniboss_survivor()
	if survivor != null and survivor != enemy:
		_miniboss = survivor
		return
	_miniboss = null
	engine.drop_pending_track("miniboss")


func _miniboss_survivor() -> Node3D:
	var spawner = ctx.get("spawner") if ctx != null else null
	var pool: Array = []
	if spawner != null and spawner.get("spatial_hash") != null and spawner.spatial_hash.size() > 0:
		pool = spawner.spatial_hash.all()
	elif is_inside_tree():
		pool = get_tree().get_nodes_in_group("enemy")
	for enemy in pool:
		if is_instance_valid(enemy) and is_miniboss(String(enemy.get("kind"))) and not enemy.is_dead() and enemy.get("leaving") != true:
			return enemy
	return null


static func is_miniboss(kind: String) -> bool:
	return kind == "miniboss" or Rogue.ROWS.has(kind)


static func miniboss_tune(kind: String) -> String:
	var anthem := String(Rogue.ROWS.get(kind, {}).get("anthem", ""))
	return anthem if TuneMoments.TUNES.has(anthem) else "miniboss"


# Its fight is won: the tune ends on its own last bar.
func _end_miniboss() -> void:
	if is_instance_valid(_miniboss):
		var key := str(_miniboss.get_instance_id())
		end_moment("miniboss", key)
	if engine.track == "miniboss":
		engine.miniboss_drop()
		_miniboss = null


func _on_kill(_kind: String, _at: Vector3, _value: int) -> void:
	var killed_kind := _kind
	if Rogue.ROWS.has(killed_kind) and _site_markers() == null:
		_play_site_flip("rogue:" + killed_kind)
	if is_miniboss(_kind) and _miniboss_survivor() != null:
		_miniboss = _miniboss_survivor()
		_kind = ""
	if is_miniboss(_kind):
		_end_miniboss()
	if _kind == "vault":
		play("enemy_killed", 2.0, 1.0, "SFX", VAULT_KILL_SOUND)
	var now_ms := SimClock.msec()
	var rung: int = kill_streak.bump(now_ms)
	if not _admit_horde_event("enemy_killed", 1):
		return
	play("enemy_killed")
	# One melody at a time: while the ball's tune runs, a kill does not climb its own ladder, nor land it afterwards.
	if ball_sings():
		_streak_landed_ms = now_ms
		return
	if rung >= STREAK_LAND_RUNG and _admit_horde_event("kill_warm", 1):
		_warm_landing(rung)
	if rung >= 1 and _live_sfx_voices() < 8:
		var tiers: Array = SfxBank.TIER_CUES["kill_chain_tier"]
		play("enemy_killed", 0.0, 1.0, "SFX", tiers[mini(rung, tiers.size()) - 1])


func _on_ace_grid() -> bool:
	return ace != null and engine.grid == ace and ace.mode != "off" and ace.section != ""


func skill_answer(kind: String, target: Node3D) -> Array:
	if absf(beat_offset_s()) > ONBEAT_WINDOW_S or engine.clock - _skill_answer_at < grid_unit(2):
		return []
	_skill_answer_at = engine.clock
	var big := big_foe(target)
	var motif := Harmony.motif_or_first(_motif if _motif != "" else Harmony.CLASS_MOTIFS[0])
	var cells: Array = motif["cells"]
	if not big:
		cells = cells.slice(0, SKILL_ANSWER_NOTES)
	var unit := grid_unit(4)
	var start := next_grid(4)
	var booked := []
	for cell in cells:
		var at := start + int(cell[0]) * unit
		_note_at("skill_on_beat", String(motif["voice"]), int(cell[1]), at)
		booked.append([String(motif["voice"]), int(cell[1]), at])
	if big and motif.has("band"):
		var last: Array = cells[cells.size() - 1]
		var midi := int(last[1]) + int(motif.get("band_octave", 0))
		var at := start + int(last[0]) * unit
		_note_at("skill_on_beat", String(motif["band"]), midi, at, SfxBank.GRID_UNDER_DB)
		booked.append([String(motif["band"]), midi, at])
	skill_on_beat.emit(kind, big)
	return booked


func big_foe(target: Node3D) -> bool:
	if ctx != null and "boss" in ctx and ctx.boss != null and ctx.boss.has_method("active") and ctx.boss.active():
		return true
	if not is_instance_valid(target):
		return false
	return target.has_meta("elite_pack") or target == _miniboss or target.get("boss") != null \
			or (ctx != null and ctx.flow != null and ctx.flow.get("warden") == target)


# Frames in a beat of the music play is timed against: the band's while it leads, the synth's
# while it plays; 0 while neither does.
func _playing_beat() -> int:
	if _on_ace_grid():
		return ace.grid_beat
	return engine.beat_len() if engine.mode == MusicEngine.PLAY else 0


func grid_unit(per_beat: int) -> int:
	return maxi(1, (ace.grid_beat if _on_ace_grid() else engine.beat_len()) / per_beat)


func next_grid(per_beat: int, from := -1) -> int:
	# Round the division inside one beat. Repeating a rounded eighth drifts on odd beat lengths.
	var beat := grid_unit(1)
	var origin: int = ace.origin if _on_ace_grid() else engine.grid_origin
	var at := maxi(engine.clock, from)
	var phase := posmod(at - origin, beat)
	var division := ceili(float(phase * per_beat) / beat)
	return at - phase + division * beat / per_beat


var _reward_until := -1.0
var _broken_by_blow := false
# A weight class won before the reward's time is over: it is heard after it.
var _class_waits := false


# Where the reward of the blow that ended a Warden's fight goes in the stinger lane (MixRows.HARD_BLOW, "reward").
func blow_reward_at() -> int:
	var row: Dictionary = MixRows.HARD_BLOW["reward"]
	var blow := _heard_sample(engine.clock) - roundi((clock - _hard_blow_at) * Harmony.RATE)
	var least := maxi(engine.clock, blow + ceili(float(row["from_s"]) * Harmony.RATE))
	var beat := engine.next_beat(least)
	if row["on"] == "beat":
		return beat
	var bar := engine.next_bar(least)
	var half := (engine.next_bar(bar + 1) - bar) / 2
	var at := bar - half if bar - half >= least else bar
	return at if at <= blow + roundi(float(row["until_s"]) * Harmony.RATE) else beat


# The next beat of the music at least lead_s away: in how many seconds it is heard, and its place
# in the stinger lane (-1 while there is no sound). In silence nobody hears a beat to wait for, so
# it is lead_s itself, always the same.
func next_beat(lead_s: float) -> Dictionary:
	if not sound_ready or engine == null:
		return {"in_s": lead_s, "at": -1}
	var heard := _heard_sample(engine.clock)
	var at := heard + ceili(lead_s * Harmony.RATE)
	if _playing_beat() != 0 and music_heard():
		at = next_grid(1, at)
	return {"in_s": float(at - heard) / Harmony.RATE, "at": at}


# Plays a sound exactly at a place next_beat() gave, or at once when there was none.
func book(kind: String, sound: String, at: int, db := 0.0) -> void:
	if at < 0:
		play(kind, db, 1.0, "SFX", sound)
		return
	engine.schedule_stinger_at(sound, at, PRIORITY_DB[Rows.priority(kind)] + db, true)
	_log_cue([kind, sound, "grid", at, 1.0])


# Takes back every booking of this sound. One that is heard already fades out.
func unbook(sound: String) -> void:
	if engine != null:
		engine.cancel_stinger(sound)


func dip(amount: float, hold_s: float) -> void:
	_duck(amount, hold_s)


func warm(sounds: Array[String]) -> void:
	engine.warm_samples(sounds)


func _bar_len() -> int:
	return ace.grid_bar if _on_ace_grid() else engine.bar_len()


func _play_kindness_chime(row: Dictionary) -> int:
	var sound := Rows.heard(row, cue_context())
	if sound == "":
		_log_cue(["world_fact", sound, "skip", -1, 1.0])
		return -1
	var priority := int(row.get("priority", 1))
	if engine != null and engine.mode == MusicEngine.PLAY:
		if not _admit("world_fact", sound, 1.0):
			return -1
		var unit := grid_unit(4)
		var at := next_grid(4)
		if clock < _focus_until:
			var earliest := engine.clock + ceili((_focus_until - clock) * Harmony.RATE)
			while at < earliest:
				at += unit
		engine.schedule_stinger_at(sound, at, PRIORITY_DB[priority])
		_log_cue(["world_fact", sound, "grid", at, 1.0])
		return at
	if clock < _focus_until:
		_log_cue(["world_fact", sound, "skip", -1, 1.0])
		return -1
	play("world_fact", 0.0, 1.0, "SFX", sound, priority)
	return engine.clock if engine != null else -1


func _note_at(kind: String, voice: String, midi: int, at: int, db := 0.0, home := false) -> void:
	var id := SfxBank.grid_note_id(voice, midi)
	engine.schedule_stinger_at(id, at, db + PRIORITY_DB[Rows.priority(kind)], home)
	_log_cue([kind, id, "grid", at, 1.0])


func _landing_tones(at: int) -> Array:
	return HOME_TRIAD if ace_playing() else engine.chord_at(at)["tones"]


func _warm_landing(rung: int) -> void:
	var due: int = engine.clock + kill_streak.window_ms * Harmony.RATE / 1000
	for at in [due, due + 4 * grid_unit(1)]:
		for id in _landing_ids(rung, _landing_tones(at)):
			engine.warm_stinger(id, at)
		if rung >= STREAK_BAR_RUNG and clock >= float(_gates.get("pilot_quote", -1000.0)):
			engine.warm_stinger(_pilot_quote_id(), at, false, grid_unit(4))


func _warm_grid_key() -> void:
	var motif: String = _motif if _motif != "" else Harmony.CLASS_MOTIFS[0]
	var now := "%d:%s" % [engine.stinger_key(engine.clock), motif]
	if now == _grid_key:
		return
	_grid_key = now
	var whip := SfxBank.whip_notes(motif)
	var ids: Array[String] = [SfxBank.grid_note_id(whip[0], whip[1]), SfxBank.grid_note_id(whip[0], whip[2]),
		SfxBank.grid_note_id(DUNK_VOICE, DUNK_STORED_MIDI), SfxBank.grid_note_id(DUNK_VOICE, DUNK_SPENT_MIDI)]
	var row := Harmony.motif_or_first(motif)
	for cell in row["cells"]:
		ids.append(SfxBank.grid_note_id(String(row["voice"]), int(cell[1])))
	if row.has("band") and not row["cells"].is_empty():
		var last: Array = row["cells"][row["cells"].size() - 1]
		ids.append(SfxBank.grid_note_id(String(row["band"]), int(last[1]) + int(row.get("band_octave", 0))))
	if _horde_on_cached:
		_warm_grid_pending = ids
		return
	_warm_grid_pending.clear()
	for id in ids:
		engine.warm_stinger(id, engine.clock)


func _tend_kill_streak() -> void:
	if kill_streak.length == 0 or kill_streak.last_ms == _streak_landed_ms or kill_streak.live(SimClock.msec()):
		return
	_streak_landed_ms = kill_streak.last_ms
	if not ball_sings() and kill_streak.rung >= STREAK_LAND_RUNG and sound_ready and engine.mode == MusicEngine.PLAY:
		land_streak(kill_streak.rung)


func land_streak(rung: int) -> int:
	var last: int = SfxBank.KILL_POP_MIDI + Harmony.pentatonic_step(rung)
	var long := rung >= STREAK_BAR_RUNG
	var at := engine.next_bar() if long else engine.next_beat()
	if long:
		var hold := next_grid(4)
		if at - hold >= grid_unit(2):
			_note_at("enemy_killed", STREAK_VOICE, last, hold, SfxBank.GRID_UNDER_DB)
		engine.schedule_stinger_at(CHAIN_CRASH, at, PRIORITY_DB[Rows.priority("enemy_killed")], true)
		_log_cue(["enemy_killed", CHAIN_CRASH, "bar", at, 1.0])
	var land := Harmony.tone_below(last, _landing_tones(at))
	_note_at("enemy_killed", STREAK_VOICE, land, at)
	_note_at("enemy_killed", STREAK_BODY, land - 12, at, SfxBank.GRID_UNDER_DB)
	if long:
		_quote_pilot(at + grid_unit(1))
	return at


func _quote_pilot(at: int) -> void:
	if not _gate("pilot_quote", pilot_quote_gap()):
		return
	var id := _pilot_quote_id()
	engine.schedule_stinger_at(id, at, PRIORITY_DB[Rows.priority("enemy_killed")], false, grid_unit(4))
	_log_cue(["enemy_killed", id, "quote", at, 1.0])


func pilot_quote_gap() -> float:
	return float(PILOT_QUOTE_BARS * 4 * grid_unit(1)) / Harmony.RATE


func _pilot_quote_id() -> String:
	return SfxBank.pilot_quote_id(_motif if _motif != "" else Harmony.CLASS_MOTIFS[0])


func set_complete(element: String) -> int:
	if not sound_ready or engine.mode != MusicEngine.PLAY:
		return -1
	var voice: String = SET_CHIME_VOICES.get(element, SET_CHIME_VOICES["frost"])
	var eighth := grid_unit(2)
	var first := next_grid(2)
	while first - engine.clock < int(SET_CHIME_LEAD_S * Harmony.RATE):
		first += eighth
	for i in SET_CHIME.size():
		var done: bool = i == SET_CHIME.size() - 1
		_note_at("synergy_discovered", SET_CHIME_DONE_VOICE if done else voice, SET_CHIME[i], first + i * eighth,
			0.0 if done else SfxBank.GRID_UNDER_DB)
	_duck_for_moment("synergy_discovered", float(first + SET_CHIME.size() * eighth - engine.clock) / Harmony.RATE, SET_CHIME_DUCK)
	return first


func _on_near_miss(_kind: String, _at: Vector3) -> void:
	if not play("near_miss"):
		return
	var notes := SfxBank.whip_notes(_motif if _motif != "" else Harmony.CLASS_MOTIFS[0])
	var at := next_grid(4)
	_note_at("near_miss", notes[0], notes[1], at)
	_note_at("near_miss", notes[0], notes[2], at + grid_unit(4))


func _on_died() -> void:
	_forget_blow()
	_line_was = ""
	_cadence_prev.clear()
	_sync_rail_ids()
	_stop_hum()
	hurt_dull.stop()
	play("player_died")
	_flow_queue.append(["dead"])


# The harder the ball hits, the further it stands above everything else.
const HARD_HIT_DB := 4.0


func _on_slammed(_at: Vector3, strength: float, flatness: float) -> void:
	if strength < 0.05:
		return
	var clamped_strength := clampf(strength, 0.0, 1.0)
	var above := HARD_HIT_DB * clamped_strength
	_kick_music(clamped_strength, "slam_from")
	play("slammed", lerpf(-8.0, 0.0, clamped_strength) + above, lerpf(1.1, 0.9, clampf(strength - 0.5, 0.0, 1.0)))
	var weight := clamped_strength * lerpf(0.5, 1.0, clampf(flatness, 0.0, 1.0))
	# In a fight core_slam is the body and smash_crack the edge.
	if not _in_fight():
		play("slammed", lerpf(-12.0, 0.0, weight) + above, Harmony.ratio(lerpf(0.0, -5.0, weight)), "SFX", "womp")
	if strength >= 0.75 and flatness >= 0.5:
		play("slammed", lerpf(-6.0, -1.5, clamped_strength) + above, lerpf(1.06, 0.94, clamped_strength), "SFX", "smash_crack")


# Plays a sound now, or, when the ball is just leaving for a boss under shut spray, in its turn as the view opens.
func play_as_it_opens(kind: String, bus := "SFX") -> void:
	if _leaves_shut():
		_opening.append([clock + OPENING_S[kind], kind, bus])
		_opening.sort()
	else:
		play(kind, 0.0, 1.0, bus)


func _leaves_shut() -> bool:
	if ctx != null and ctx.flow != null and ctx.flow.has_method("opens_on_boss") and ctx.flow.opens_on_boss():
		_shut_until = clock + OPENING_SHUT_S
	return clock < _shut_until


# One at a time and in their order, however slow the frames are. A pause holds them back.
func _play_opening(delta: float) -> void:
	if _paused_now():
		for item in _opening:
			item[0] += delta
		_shut_until += delta
		return
	if ctx != null and ctx.flow != null and not ctx.flow.in_play():
		_opening.clear()
		return
	if _opening[0][0] > clock:
		return
	var now: Array = _opening.pop_front()
	if now[1] == "boss_arena_entered":
		_clash_at(now[1], next_grid(4))
	else:
		play(now[1], 0.0, 1.0, now[2])
	for item in _opening:
		item[0] = maxf(item[0], clock + OPENING_APART_S)


func _on_launched(_velocity: Vector3) -> void:
	play_as_it_opens("launched")
	if not sound_ready or engine.mode != MusicEngine.PLAY or engine.track == _boss_track():
		return
	_ult_armed = false
	_ult_band_stays_off()
	if ace_playing() and ace.mode == "piece":
		_ace_flight = true
		_launch_armed = true
		_landing_theme = -1
		_launch_stage = false
		return
	if ace_playing():
		_ace_end(ace.grid_beat)
	engine.start_build(LAUNCH_BUILD_SECONDS, true)
	_launch_armed = true
	_landing_theme = -1
	_launch_stage = false


func _on_landed(impact: float) -> void:
	play("landed", lerpf(-12.0, 2.0, clampf(impact / 30.0, 0.0, 1.0)), lerpf(1.1, 0.85, clampf(impact / 30.0, 0.0, 1.0)))
	if _launch_armed and _landing_theme >= 0:
		_land_drop()


func _land_drop() -> void:
	var touchdown := engine.clock
	if _radio_respin_due:
		_radio_respin_due = false
		_radio_respin()
	var at := engine.drop_now(4, 0.85, {}, _landing_theme if radio_hold == "" else -1)
	if _ace_arrival_stage > 0:
		_ace_arrival_at = at
		_landing_at = at
	_log_drop([touchdown, at])
	if _ace_flight:
		_ace_flight = false
		if ace_playing():
			ace.stop_at(at, ace.grid_beat)
			_handover_at = at
	_log_cue(["landed", "drop", "beat", at, 1.0])
	_launch_armed = false
	_landing_theme = -1


func _wire_ultimate_beat() -> void:
	var spawner = ctx.get("spawner") if ctx != null else null
	if spawner == null or spawner.get("ultimate") == null:
		return
	spawner.ultimate.stakes.note = sable_note
	spawner.ultimate.beat_seconds = func() -> float:
		return float(_playing_beat()) / Harmony.RATE if sound_ready else 0.0


func pressure_now() -> float:
	return _pressure


func ace_pressure() -> float:
	return _pressure + (AceSequencer.ULTIMATE_STEP if _ult_lift else 0.0)


func _set_ult_lift(on: bool) -> void:
	_ult_lift = on
	engine.set_ultimate_lift(on)
	if ace != null and (not ace.parameter_enabled or not ace.active()):
		ace.set_ultimate_lift(on)


func sync_ult_lift() -> void:
	var player = ctx.get("player") if ctx != null else null
	if player == null or player.abilities.meter == null:
		return
	var full: bool = player.abilities.meter.full()
	if full != _ult_lift:
		_set_ult_lift(full)


func _on_ultimate_ready(_id: String) -> void:
	_set_ult_lift(true)
	on_beat("ultimate_ready")


func _on_ultimate_started(_id: String, _path: String, _from: Vector3, _to: Vector3, seconds: float) -> void:
	play("ultimate_started")
	if not sound_ready or engine.mode != MusicEngine.PLAY:
		return
	if engine.track == _boss_track() and not _id.begins_with("cannon_"):
		return
	# An ultimate started while another is in flight, or while the band waits out a landing drop, takes
	# the stage's band over, to bring back once this one lands.
	var waiting := _ace_arrival_stage > 0 and _ace_arrival_at >= 0
	var took := (_ult_armed and _ult_took_band) or waiting
	if waiting:
		_ace_arrival_stage = 0
		_ace_arrival_at = -1
	_ult_armed = true
	_ult_took_band = took
	if ace_playing() and ace.mode == "piece":
		_ace_flight = true
		return
	if ace_playing():
		var stage_band: bool = ace.mode in STAGE_BAND_MODES
		_ace_end(ace.grid_beat)
		_ult_took_band = stage_band
	engine.start_build(seconds, true)


func _on_ultimate_peak(id: String, _at: Vector3) -> void:
	if id.begins_with("cannon_"):
		cannon_motif("cannon_peak", false, false, 12)
	elif id in ["windhover", "air_raid", "minelayer"]:
		kest_cue("ultimate_peak", "raid_kest_stinger")
	elif id in ["cable_run", "ball_lightning", "outpost"]:
		on_beat("ultimate_peak", PRIORITY_DB[Rows.priority("ultimate_peak")], false, 1, String(SABLE_SOUNDS["sable_peak"]))
	else:
		on_beat("ultimate_peak")


func kest_cue(kind: String, sound: String, grid := "beat", pitch := 1.0) -> int:
	var keyed_pitch := pitch * Harmony.ratio(live_key())
	if not _admit(kind, sound, keyed_pitch):
		return -1
	var priority_db: float = PRIORITY_DB[Rows.priority(kind)]
	var gain: float = SfxBank.trim_db(sound) + priority_db
	if grid == "now":
		_start(kind, sound, SfxBank.stream(sound), gain, keyed_pitch, "SFX")
		return engine.clock
	var at := next_grid(2) if grid == "eighth" else engine.next_beat()
	engine.schedule_stinger_at(sound, at, priority_db)
	# The notes of a roll come one after the other: they are no moment of their own.
	if grid != "eighth" or not fight_mix().has("moments"):
		_duck_for_moment(kind, float(at - engine.clock + SfxBank.STINGER_BEATS.get(sound, 1) * grid_unit(1)) / Harmony.RATE)
	_log_cue([kind, sound, grid, at, keyed_pitch, gain])
	return at


func kest_roll(note: int) -> int:
	return kest_cue("ultimate_peak", "tick_kest_%d" % note, "eighth")


func _on_ultimate_landed(_id: String, _at: Vector3, _hits: int, _damage: float) -> void:
	play("ultimate_landed")
	if _id.begins_with("cannon_"):
		cannon_motif("cannon_landing", false, true)
	if _id in ["windhover", "air_raid", "minelayer"]:
		kest_cue("ultimate_landed", "raid_kest_boom")
	if _ult_armed:
		var touchdown := engine.clock
		var at := touchdown
		# Inside a drop that changes the track, a Warden's break or a kill's, the landing plays no drop of
		# its own: that drop is its payoff, and the drop's ending still runs. The ultimate's build ends
		# here when that drop already plays.
		if not engine.track_drop_ahead():
			if _id.begins_with("cannon_"):
				engine._add_action(at, {"type": "drop", "bars": 4, "weight": 0.85, "then": {}, "theme": -1, "set": {"ult": false}})
			else:
				at = engine.drop_now(4, 0.85, {}, -1, {"ult": false})
			_log_drop([touchdown, at])
			_log_cue(["ultimate_landed", "drop", "beat", at, 1.0])
		else:
			engine.end_open_build()
		if _ace_flight:
			_ace_flight = false
			if ace_playing():
				ace.stop_at(at, ace.grid_beat)
				_handover_at = at
		if _ult_took_band and _stage_now > 0 and _ace_arrival_stage == 0 and not ace_playing() and engine.track in STAGE_BAND_MODES:
			_ace_arrival_stage = _stage_now
			_ace_arrival_at = at
		_ult_took_band = false
		_ult_armed = false
	_set_ult_lift(false)


func _on_ultimate_cancelled(_id: String, _reason: String, refunded: bool) -> void:
	play("ultimate_cancelled")
	if _ult_armed:
		_ult_armed = false
		if _ace_flight:
			_ace_flight = false
			_ace_end(ace.grid_beat if ace_playing() else AceSequencer.STOP_RAMP)
		engine.cancel_build()
		if _ult_took_band and _stage_now > 0 and _reason in ULT_BAND_BACK and not ace_playing() and engine.track in STAGE_BAND_MODES:
			_ace_return(_stage_now, engine.next_bar())
		_ult_took_band = false
	if not refunded:
		_set_ult_lift(false)


func _disarm_launch() -> void:
	_ace_arrival_stage = 0
	_ace_arrival_at = -1
	if _ace_flight:
		_ace_end(ace.grid_beat if ace_playing() else AceSequencer.STOP_RAMP)
	if _launch_armed:
		engine.cancel_build()
	_launch_armed = false
	_landing_theme = -1
	_launch_stage = false


func _follow_warden() -> void:
	if engine.track != "warden" or engine.section == "drop":
		return
	if ctx.flow == null or not ctx.flow.has_method("warden_integrity"):
		return
	engine.warden_charge(1.0 - float(ctx.flow.warden_integrity()))


func _follow_escalation() -> void:
	if not sound_ready or engine.mode != MusicEngine.PLAY:
		return
	match engine.track:
		"miniboss":
			if is_instance_valid(_miniboss) and ctx.spawner != null and ctx.spawner.has_method("integrity_of"):
				engine.escalate(1.0 - float(ctx.spawner.integrity_of(_miniboss)))
		"brindle", "waking", "mind":
			_follow_brindle()
		"level":
			if _event_id != "" and not _event_progress_live:
				var seconds: float = EVENT_SECONDS.get(_event_id, 20.0)
				engine.escalate(clampf((SimClock.display_msec() - _event_started_ms) / 1000.0 / seconds, 0.0, 1.0), false)


func _follow_brindle() -> void:
	var boss = ctx.get("boss")
	if boss == null or not is_instance_valid(boss):
		return
	if engine.section == "chase":
		var scooter = boss.get("scooter")
		if scooter is Node3D and is_instance_valid(scooter) and boss.has_method("scooter_landed") and boss.scooter_landed():
			var lead: float = (scooter as Node3D).global_position.distance_to(ctx.player.shown_position())
			if _chase_lead0 < 0.0:
				_chase_lead0 = maxf(lead, 1.0)
			engine.chase(clampf(1.0 - lead / _chase_lead0, 0.0, 1.0))
		return
	if boss.has_method("music_state"):
		var state: Dictionary = boss.music_state()
		if not state.is_empty():
			var next_phase := int(state.get("phase", _boss_phase))
			if next_phase > _boss_phase and next_phase <= 4:
				_boss_phase = next_phase
				_set_boss_phase_section(_boss_phase)
				phase_music(_boss_phase, true)
			engine.brindle_hp(float(state["in_phase"]), bool(state["held"]), float(state["phase_seconds"]))
		return


static func _num(object: Object, property: String, fallback: float) -> float:
	var value = object.get(property)
	return float(value) if value is int or value is float else fallback


func _on_dismounted(velocity: Vector3) -> void:
	if velocity.length() < 1.0:
		play("dismounted", -8.0, 0.75)
		return
	play("dismounted", 0.0, Harmony.ratio(clampf(velocity.length() / 5.0, 0.0, 7.0)))


# Dull: the armour does not give. A bright crack: it gives way.
const ARMOUR_ANSWERS := {"resisted": "armor_holds", "weak": "armor_gives"}


func _answer_armour(enemy: Node3D, shot: bool) -> void:
	var answer: String = ARMOUR_ANSWERS.get(String(enemy.get_meta("armour_read", "")), "") if is_instance_valid(enemy) else ""
	if answer != "":
		play_at("enemy_struck", enemy.global_position, 0.0, 1.0, "SFX", answer, -1, shot)


# The hit changes nothing. Its only sound is the dull answer when it is told as deflected.
func _is_futile(enemy: Node3D) -> bool:
	return ctx != null and DullHit.futile(ctx, enemy)


# What the hits of this picture have said, each kind with the force of its hardest. Many land in one, and the ear hears each
# kind once: a second start of the same sound within its shortest gap is never let through. So the others of its kind are not
# worked out at all, unless one is harder.
var _said_hits := {}
var _said_at := -1.0


func _hit_is_said(kind: String, hard: bool, force: float) -> bool:
	if _said_at != clock:
		_said_at = clock
		_said_hits.clear()
	var saying := [kind, hard]
	if force <= float(_said_hits.get(saying, -INF)):
		return true
	_said_hits[saying] = force
	return false


func _is_hard_blow(kind: String, force: float) -> bool:
	return force >= MixRows.HARD_BLOW_FORCE and (kind in MixRows.BODY_STRIKES
			or (kind == "pin" and clock - _hard_blow_at >= MixRows.THROWN_BLOW_GAP_S))


func _on_struck(enemy: Node3D, kind: String, force: float) -> void:
	var shot := not kind in MixRows.BALL_STRIKES
	_struck_by_shot = shot
	if _is_futile(enemy):
		return
	var hard := _is_hard_blow(kind, force)
	if kind in MixRows.BODY_STRIKES:
		_ball_blow_at = clock
		_chain_ball_hit()
	if hard:
		_land_hard_blow()
	_answer_armour(enemy, shot)
	# The notes of a vault have no gap, each one rises.
	var vault: bool = is_instance_valid(enemy) and enemy.get("kind") == "vault"
	if not vault and _hit_is_said(kind, hard, force):
		return
	if kind == "synergy" or (_horde_on_cached and not hard and kind in ["arc", "pin", "fusion", "item_proc"]):
		if _admit_horde_event("synergy_hit", 1):
			var syn_step := Harmony.pentatonic_step(_pitch_rng.randi() % 4) - 12.0
			play("enemy_struck", -11.0, Harmony.ratio(syn_step), "SFX", "synergy_hit", -1, shot)
		return
	if vault:
		play("enemy_struck", -2.0, Harmony.ratio(lerpf(0.0, 9.0, 1.0 - _integrity(enemy))), "SFX", "vault_rise")
		return
	# A machine thrown this hard lands like the ball itself. A softer one is a small hit.
	var contact := hard or kind in MixRows.BODY_STRIKES
	# A horde lets few small sounds into one picture. The ball's own blow is never the one left out.
	if not contact and not _admit_horde_event("enemy_struck", 1):
		return
	var db := lerpf(-6.0, 1.0, clampf(force / 30.0, 0.0, 1.0)) if contact else -5.0 + (Thunder.gun_db() if shot else 0.0)
	if contact and _in_fight():
		db = MixRows.blow_db(force)
	var sound := "" if contact or not _in_fight() else MixRows.LIGHT_HIT
	if hard and _in_fight() and MixRows.HARD_BLOW["own_pitch"]:
		play("enemy_struck", db, 1.0, "SFX", sound, -1, shot)
	elif _on_posture_fight(enemy):
		play("enemy_struck", db, _posture_note_ratio(enemy), "SFX", sound, -1, shot)
	else:
		play("enemy_struck", db, (1.0 if contact else 1.15) * _warden_ladder(enemy), "SFX", sound, -1, shot)
	if contact:
		_kick_music(force, "force_from")
	if contact and _live_sfx_voices() < 6:
		_grown_layers(db)
	elif not contact and _live_sfx_voices() < 8 and kind in ["arc", "runner", "turret", "sticky", "claw", "ledger", "cannon"]:
		var active_weapon := String(_weapon_cadence().get("weapon", ""))
		if active_weapon == "" and ctx != null and ctx.run != null and ctx.run.class_def != null:
			active_weapon = String(ctx.run.class_def.weapon_id)
		var profile := WeaponFeelRegistry.profile_for(active_weapon)
		if profile != null and profile.impact_crunch_sfx_id != "" and SfxBank.has_recipe(profile.impact_crunch_sfx_id):
			var imp_sfx: String = profile.impact_crunch_sfx_id
			var _thud := play("weapon_impact", -6.0, _pitch_rng.randf_range(0.96, 1.05), "SFX", imp_sfx, 1)
	_pay_beat(enemy, kind)


# How many hits of the ball follow each other.
var ball_chain := 0
var _ball_chain_at := -100.0


func _pilot_tune() -> String:
	return _motif if _motif != "" else Harmony.CLASS_MOTIFS[0]


# The first hit of a chain says nothing more than it did. Each one after it is the next note of the pilot's tune.
func _chain_ball_hit() -> void:
	if not Thunder.on:
		return
	var gap := clock - _ball_chain_at
	if gap < Thunder.CHAIN_GAP_S:
		return
	ball_chain = ball_chain + 1 if gap <= Thunder.CHAIN_S else 1
	_ball_chain_at = clock
	var midi := ChainTune.note(_pilot_tune(), ball_chain)
	if midi >= 0:
		var under := Thunder.TUNE_WARNED_DB if clock - _warned_at < Thunder.ANSWER_CLEAR_S else 0.0
		@warning_ignore("return_value_discarded")
		play("enemy_struck", Thunder.TUNE_DB + under, Harmony.ratio(live_key()), "SFX", SfxBank.grid_note_id(ChainTune.SOLO, midi))


# The notes of the band's answer that may still be due.
var _answer_ids: Array[String] = []
var _answer_until := 0


func answer_due() -> int:
	return _answer_ids.size()


func _hush_answer() -> void:
	for id in _answer_ids:
		engine.cancel_stinger(id)
	_answer_ids.clear()


# Whether the ball's own hits hold the melody now, or the band still answers them.
func ball_sings() -> bool:
	return Thunder.on and ((ball_chain > 0 and clock - _ball_chain_at <= Thunder.CHAIN_S) or (answer_due() > 0 and engine.clock < _answer_until))


# When a long chain is over, the band plays what is left of the tune, on the beat. A warning just before leaves it out.
func tend_ball_chain() -> void:
	@warning_ignore("unsafe_method_access")
	if answer_due() > 0 and not (Thunder.on and engine.mode == MusicEngine.PLAY and ctx.flow != null and ctx.flow.in_play()):
		_hush_answer()
	if ball_chain == 0 or clock - _ball_chain_at <= Thunder.CHAIN_S:
		return
	var links := ball_chain
	ball_chain = 0
	if not Thunder.on or links < Thunder.ANSWER_FROM or not sound_ready or engine.mode != MusicEngine.PLAY:
		return
	if clock - _warned_at < Thunder.ANSWER_CLEAR_S:
		return
	var start := next_grid(2)
	_answer_ids.clear()
	for cell: Array in ChainTune.answer(_pilot_tune(), links):
		_answer_ids.append(SfxBank.grid_note_id(ChainTune.SOLO, int(cell[1])))
		_answer_until = start + (int(cell[0]) + 1) * grid_unit(4)
		_note_at("enemy_struck", ChainTune.SOLO, int(cell[1]), start + int(cell[0]) * grid_unit(4), Thunder.ANSWER_DB)


# The ball broke a crowd: the lowest blow there is, then the small sounds step back for a moment.
func crowd_broken() -> void:
	@warning_ignore("return_value_discarded")
	play("enemy_struck", float(Thunder.CROWD["bass_db"]), 1.0, "SFX", String(Thunder.CROWD["bass"]))
	_make_room("enemy_killed", Thunder.HUSH)


const GROWN_LAYERS := [[2, "grown_sub"], [3, "grown_crack"], [4, "grown_tail"], [4, "grown_rattle"]]


func _grown_layers(db: float) -> void:
	var heft := _heft_class
	if ctx != null and ctx.run != null and ctx.run.has_method("heft_class"):
		heft = int(ctx.run.heft_class())
	for layer in GROWN_LAYERS:
		if heft >= int(layer[0]):
			play("enemy_struck", db, 1.0, "SFX", layer[1])


func _pay_beat(enemy: Node3D, kind: String) -> void:
	if engine.clock - _onbeat_at < grid_unit(2) or absf(beat_offset_s()) > ONBEAT_WINDOW_S:
		return
	_onbeat_at = engine.clock
	var stab := SfxBank.rendered(ONBEAT_SOUND)
	if stab != null:
		_start("hit_on_beat", ONBEAT_SOUND, stab, PRIORITY_DB[Rows.priority("enemy_struck")] + ONBEAT_DB + float(_again.next(ONBEAT_SOUND, clock)["db"]), 1.0, "SFX")
	else:
		_log_cue(["hit_on_beat", ONBEAT_SOUND, "absent", engine.clock, 1.0])
	hit_on_beat.emit(enemy, kind)


# The renderer can be a bar ahead of the speakers. Only live playback has a queue.
func _heard_sample(rendered: int) -> int:
	if not live_output or _music_pb == null:
		return rendered
	if _ace_native_active() and engine.band_muted:
		return rendered - roundi(AudioServer.get_output_latency() * Harmony.RATE)
	var queued := _ring_capacity - _music_pb.get_frames_available()
	var elapsed := roundi(AudioServer.get_time_since_last_mix() * Harmony.RATE)
	return rendered - maxi(queued - elapsed, 0) - _output_delay


func _heard_grid_offset() -> int:
	if _on_ace_grid():
		var heard := _heard_sample(ace.clock)
		return heard - ace.origin_at(heard)
	return _heard_sample(engine.clock) - engine.synth_next_bar()


func bar_since_s() -> float:
	if not sound_ready or muted or radio_silenced or volumes["Music"] <= 0.0:
		return INF
	if engine.band_muted and not _on_ace_grid():
		return INF
	return float(posmod(_heard_grid_offset(), _bar_len())) / Harmony.RATE


# The bar the player hears: {"bar": its seconds, "at": seconds into it}, or empty when no music is heard.
func heard_bar() -> Dictionary:
	var at := bar_since_s()
	return {} if at == INF else {"bar": float(_bar_len()) / Harmony.RATE, "at": at}


# A band that has walked out or played its boss off still counts its bars, but nobody hears it.
func music_heard() -> bool:
	return bar_since_s() != INF and (not _on_ace_grid() or ace.is_heard())


# Books an unpitched sound `ahead` seconds from now, on the nearest beat of whatever music is heard.
func book_on_beat(sound: String, ahead: float, db := 0.0) -> int:
	if not sound_ready or engine == null:
		return -1
	var at := _heard_sample(engine.clock) + roundi(ahead * Harmony.RATE)
	if bar_since_s() != INF:
		var beat := grid_unit(1)
		var origin: int = ace.origin_at(at) if _on_ace_grid() else engine.synth_next_bar()
		at = origin + roundi(float(at - origin) / beat) * beat
	at = maxi(at, engine.clock)
	engine.schedule_stinger_at(sound, at, db, true)
	return at


# How long the blow that ends a phase is heard: `crater_crump_sub_boom` as low as great_show.gd plays it.
const PHASE_BLOW_S := 1.0

const PLAY_OFF_LEAD_S := 0.9
const PLAY_OFF: Array[Dictionary] = [{"drums": 0.0}, {"drums": 0.0, "bass": 0.0}, {"drums": 0.0, "bass": 0.0, "other": 0.4},
	{"drums": 0.0, "bass": 0.0, "other": 0.0}]

var _played_off := false


# The band leaves a bar at a time: the drums, then the bass, then the rest over two bars. Nothing is cut short.
# `leaves` is who goes first, second and last.
func band_walks_out(leaves: Array[String] = ["drums", "bass", "other"]) -> void:
	if not ace_playing():
		return
	var bar := _bar_len()
	var at := engine.next_bar()
	ace.leave_at(at, {leaves[0]: 0.0}, bar / 8)
	ace.leave_at(at + bar, {leaves[0]: 0.0, leaves[1]: 0.0}, bar / 2)
	ace.leave_at(at + 2 * bar, {leaves[0]: 0.0, leaves[1]: 0.0, leaves[2]: 0.0}, 2 * bar)
	_log_cue(["boss_phase_music", "walks_out", "bar", at, 1.0])


# A band that had walked out plays its boss off: it is back at once, and on each of the next half bars a part of it
# stops, the last of it on the last one. Returns when each stop is heard, in seconds from now; nothing without a band.
func band_plays_off() -> Array[float]:
	var stops: Array[float] = []
	if not ace_playing() or radio_hold != "":
		return stops
	var half := _bar_len() / 2
	var heard := _heard_sample(engine.clock)
	var at := engine.next_bar() - 2 * half
	while at < maxi(heard + roundi(PLAY_OFF_LEAD_S * Harmony.RATE), engine.clock + grid_unit(1)):
		at += half
	ace.come_back(grid_unit(4))
	for left: Dictionary in PLAY_OFF:
		ace.leave_at(at, left, grid_unit(2))
		stops.append(float(at - heard) / Harmony.RATE)
		at += half
	_played_off = true
	_log_cue(["boss_defeated", "plays_off", "bar", at - half, 1.0])
	return stops


# Seconds since the last beat and seconds in a beat, ZERO while no music keeps time. Turned down it still keeps time:
# the machines show the beat, so a player who hears nothing plays the same game.
func beat_now() -> Vector2:
	if beat_offset_hook.is_valid():
		var off: float = beat_offset_hook.call()
		return Vector2(fposmod(off, HOOK_BEAT_S), HOOK_BEAT_S) if off != INF else Vector2.ZERO
	if not sound_ready or _playing_beat() == 0:
		return Vector2.ZERO
	var beat := grid_unit(1)
	return Vector2(posmod(_heard_grid_offset(), beat), beat) / Harmony.RATE


func beat_offset_s() -> float:
	if beat_offset_hook.is_valid():
		return beat_offset_hook.call()
	if not sound_ready or _playing_beat() == 0:
		return INF
	var beat := grid_unit(1)
	var since := posmod(_heard_grid_offset(), beat)
	return float(since - beat if 2 * since > beat else since) / Harmony.RATE


func _on_posture_fight(enemy: Node3D) -> bool:
	if ctx.flow == null or not is_instance_valid(enemy):
		return false
	if ctx.flow.get("warden") != enemy and enemy.get("boss") == null:
		return false
	return enemy.has_method("fight") and enemy.fight() == "posture"


func _on_core_loaded(_at: Vector3) -> void:
	var _voice: Variant = play("core_loaded")


func _posture_note_ratio(enemy: Node3D) -> float:
	var midis := SfxBank.break_midis(POSTURE_PHRASE)
	var quarter := clampi(int(enemy.posture() / POSTURE_QUARTER), 0, midis.size() - 1)
	return Harmony.ratio(midis[quarter] - Harmony.HOME)


func _on_posture_changed(enemy: Node3D, posture: float, staggered: bool) -> void:
	if not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	var seen: Array = _posture_seen.get(id, [false, BossPosture.CHUNKS])
	var chunks: int = enemy.chunks_left()
	_posture_seen[id] = [staggered, chunks]
	if staggered and not seen[0]:
		_stagger_chord()
		_cut_charge()
		if _flow_state == "boss":
			_boss_breath.opened(_active_boss_track(), _boss_phase, clock)
	var shattered := chunks < int(seen[1])
	_guard_warning(enemy, posture, staggered)
	if shattered:
		if by_hard_blow():
			_chord_at = -1.0
		play("posture_changed", 6.0, 1.0, "SFX", Rows.heard(EventKinds.state_row("chunk_shatter"), cue_context()))
		play("posture_changed", 6.0, 1.0, "SFX", SHATTER_LOW)
	if _is_form_fight(enemy) and chunks > 0:
		var fell := _guard_step_fell(enemy, bool(seen[0]) and not staggered)
		_follow_warden_form(posture, staggered, (fell or (shattered and chunks > 0)) and not staggered)


func _is_form_fight(enemy: Node3D) -> bool:
	if not is_instance_valid(enemy):
		return false
	if ctx != null and ctx.flow != null and ctx.flow.get("warden") == enemy:
		return true
	return enemy.get("boss") != null and (engine.track in MusicEngine.BOSS_TRACKS or _active_boss_track() in MusicEngine.BOSS_TRACKS)


func _guard_warning(enemy: Node3D, posture: float, staggered: bool) -> void:
	if not _on_posture_fight(enemy):
		return
	var id := enemy.get_instance_id()
	if staggered or posture < GUARD_CRITICAL_REARM:
		_guard_warned.erase(id)
		return
	if posture >= GUARD_CRITICAL and not _guard_warned.has(id):
		if play("guard_critical"):
			_guard_warned[id] = true


func _guard_step_fell(enemy: Node3D, stagger_ended: bool) -> bool:
	var left: int = enemy.phase_chunks_left() if enemy.has_method("phase_chunks_left") else enemy.chunks_left()
	var id := enemy.get_instance_id()
	var lowest := int(_guard_steps.get(id, BossPosture.CHUNKS))
	_guard_steps[id] = left if stagger_ended else mini(lowest, left)
	return left < lowest and left > 0


func _follow_warden_form(posture: float, staggered: bool, landed: bool) -> void:
	var tuning = ctx.get("tuning") if ctx != null else null
	if tuning == null or radio_hold != "":
		return
	var on_ace := ace_playing()
	var on_synth := sound_ready and engine != null and engine.mode == MusicEngine.PLAY and (engine.track == "warden" or engine.track in MusicEngine.BOSS_TRACKS)
	if not on_ace and not on_synth:
		return
	if tuning.option(Tuning.WARDEN_FORM_KEY) != "form":
		_warden_posture = 0.0
		_warden_staggered = false
		if on_ace:
			ace.follow_guard(0.0, false, false)
		if on_synth:
			_reset_synth_form()
		return
	_warden_posture = posture
	_warden_staggered = staggered
	var ace_at := -1
	if on_ace:
		var after: Dictionary = WardenMusic.PHASE_RETURN
		var from := _heard_sample(ace.clock) + int(float(after["wait_s"]) * Harmony.RATE) if landed and by_hard_blow() else -1
		ace_at = ace.follow_guard(posture, staggered, landed, from, int(after["per_bar"]))
		if ace_at >= 0:
			_log_cue(["warden_form", "drop", "beat", ace_at, 1.0, 0.0])
			band_returns.emit(float(ace_at - _heard_sample(ace.clock)) / Harmony.RATE)
			_make_drop_room(ace_at)
			_tend_deck()
			deck_moves.on_drop(ace, ace_at, deck_style())
	if on_synth:
		var synth_at := _follow_synth_form(posture, staggered, landed)
		if synth_at >= 0 and ace_at < 0:
			_log_cue(["warden_form", "drop", "beat", synth_at, 1.0, 0.0])
			band_returns.emit(float(synth_at - _heard_sample(engine.clock)) / Harmony.RATE)
			_make_drop_room(synth_at, engine)


func _reset_synth_form() -> void:
	if _synth_form_state == "open":
		engine.hold_dominant(false)
		if engine.track == "warden" and engine.section == "open":
			engine.warden_section("build")
	elif _synth_form_state == "telegraph":
		engine.cancel_build("synth_form")
	_synth_form_state = "closed"


func _follow_synth_form(posture: float, staggered: bool, landed: bool) -> int:
	var prev := _synth_form_state
	var state := AceSequencer.guard_state(prev, posture, staggered)
	_synth_form_state = state
	if landed:
		engine.hold_dominant(false)
		if engine.track == "warden" or (engine.track in MusicEngine.BOSS_TRACKS and engine.section in ["1", "2", "3"]):
			return engine.drop_now(4, 0.9)
		return -1
	if state == "open":
		if prev != "open":
			if engine.track == "warden":
				engine.warden_section("open")
			engine.hold_dominant(true)
		return -1
	if prev == "open":
		engine.hold_dominant(false)
		if engine.track == "warden":
			engine.warden_section("build")
	elif prev == "telegraph" and state == "closed":
		engine.cancel_build("synth_form")
	if state == "telegraph":
		var tight := clampf((posture - AceSequencer.GUARD_TIGHT) / (100.0 - AceSequencer.GUARD_TIGHT), 0.0, 1.0)
		if engine.track == "warden":
			engine.warden_charge(lerpf(MusicEngine.WARDEN_BUILD_FROM, 1.0, tight), "synth_form")
		elif engine.track in MusicEngine.BOSS_TRACKS:
			engine.brindle_hp(clampf(posture / 100.0, 0.0, 1.0), true, tight, "synth_form")
	return -1


# A fender drum: the deep skin, always the same, and over it rubber and spring, one step up the music's own scale for
# each flag. The music steps back for the length of the blow. The chord comes under the last.

func fender_struck(rung: int, at: Vector3, whole: bool) -> void:
	var key := Harmony.ratio(live_key())
	var step := Harmony.ratio(Harmony.pentatonic_step(rung))
	_duck_by("fender_duck")
	_kick_music(1.0, "slam_from")
	play_at("drop_landed", at, 6.0, 1.0, "SFX", "fender_skin")
	play_at("drop_landed", at, 6.0, key * step, "SFX", "drop_thud")
	# The spring is a keyed sound: the mixer puts it in the music's key.
	play_at("shell_air_shift", at, 3.0, step, "SFX", "shell_spring")
	if whole:
		for midi in SfxBank.break_midis(POSTURE_PHRASE):
			play("posture_changed", 4.0, key, "SFX", SfxBank.cause_note_id(midi))


# The giant flipper swings: a low stroke, then one step up the scale for each machine on the bat. Three bring the chord.
func flipper_struck(rung: int, at: Vector3, whole: bool) -> void:
	_duck_by("fender_duck")
	if rung == 0:
		var _stroke := play_at("drop_landed", at, 4.0, 1.0, "SFX", "slam_boom")
		return
	var _heard := play_at("drop_landed", at, 3.0, Harmony.ratio(live_key()) * Harmony.ratio(Harmony.pentatonic_step(rung - 1)), "SFX", "clank")
	if whole:
		_play_chord()


# A vault bolt leaves its socket: iron on iron, one step up the scale for each. The door brings the chord.
func vault_struck(rung: int, at: Vector3, whole: bool) -> void:
	_duck_by("fender_duck")
	var _heard := play_at("drop_landed", at, 3.0, Harmony.ratio(live_key()) * Harmony.ratio(Harmony.pentatonic_step(maxi(0, rung))), "SFX", "clank")
	if whole:
		_kick_music(1.0, "slam_from")
		var _slam := play_at("drop_landed", at, 6.0, 1.0, "SFX", "slam_boom")
		_play_chord()


func _play_chord() -> void:
	var key := Harmony.ratio(live_key())
	for midi in SfxBank.break_midis(POSTURE_PHRASE):
		play("posture_changed", 6.0, key, "SFX", SfxBank.cause_note_id(midi))


func _stagger_chord() -> void:
	if _in_fight():
		var beat := _playing_beat()
		_chord_at = clock + (float(beat - posmod(_heard_grid_offset(), beat)) / Harmony.RATE if beat > 0 else float(MixRows.HARD_BLOW["chord_s"]))
	else:
		_play_chord()
	play("posture_changed", 6.0, 1.0, "SFX", Rows.heard(EventKinds.state_row("open"), cue_context()))


func _is_warden_at(at: Vector3) -> bool:
	if ctx == null or ctx.flow == null:
		return false
	var warden = ctx.flow.get("warden")
	return is_instance_valid(warden) and warden.global_position.is_equal_approx(at)


func _cut_charge() -> void:
	if not _warden_charging:
		return
	_warden_charging = false
	var sound := Rows.sound("vent_charging", cue_context())
	stop(sound)
	engine.set_reactor_pedal(false)
	_log_cue(["posture_changed", sound, "stop", engine.clock, 1.0, 0.0])


func _warden_ladder(enemy: Node3D) -> float:
	if ctx.flow == null or not is_instance_valid(enemy) or ctx.flow.get("warden") != enemy:
		return 1.0
	return Harmony.ratio(Harmony.pentatonic_step(int((1.0 - _integrity(enemy)) * 6.0)))


func _integrity(enemy: Node3D) -> float:
	if ctx.spawner != null and ctx.spawner.has_method("integrity_of"):
		return float(ctx.spawner.integrity_of(enemy))
	return 1.0


func _connect_dunk() -> void:
	var dunk = ctx.player.get("dunk") if ctx != null and ctx.get("player") != null else null
	if dunk == null:
		return
	dunk.stored.connect(func(_record: Dictionary):
		if play("slammed", -4.0, Harmony.ratio(7.0), "SFX", "smash_whistle"):
			_note_at("slammed", DUNK_VOICE, DUNK_STORED_MIDI, next_grid(4)))
	dunk.spent.connect(func(_record: Dictionary, _enemy: Node3D):
		if play("slammed", 0.0, 1.0, "SFX", "smash_crack"):
			_note_at("slammed", DUNK_VOICE, DUNK_SPENT_MIDI, next_grid(4)))


const REDLINE_RUNGS := [0.0, 2.0, 7.0, 9.0]
var _redline_band := 0


func _connect_redline() -> void:
	var redline = ctx.player.get("redline") if ctx != null and ctx.get("player") != null else null
	if redline == null:
		return
	redline.changed.connect(func(value: float, band: int):
		if band > _redline_band:
			play("slammed", -6.0, Harmony.ratio(REDLINE_RUNGS[band]), "SFX", "smash_whistle")
		if band >= HOT_BAND and _redline_band < HOT_BAND:
			_cool_due = false
			play("slammed", -2.0, 1.0, "SFX", "heat_rise")
		elif band < HOT_BAND and _redline_band >= HOT_BAND:
			_cool_due = value > 0.0
		_redline_band = band)
	redline.detonated.connect(func(_at: Vector3, _force: float):
		play("slammed", 2.0, Harmony.ratio(-5.0), "SFX", "smash_crack"))
	redline.cooked_off.connect(func(_at: Vector3, _force: float):
		play("slammed", 0.0, Harmony.ratio(-7.0), "SFX", "smash_crack"))


const HOT_BAND := 2
var _cool_due := false


func _tend_heat() -> void:
	var redline = ctx.player.get("redline") if ctx != null and ctx.get("player") != null else null
	if redline == null:
		return
	if _cool_due:
		_cool_due = false
		play("slammed", 0.0, 1.0, "SFX", "heat_cool")


var _kettle_on := false


func _tend_kettle() -> void:
	var redline = ctx.player.get("redline") if ctx != null and ctx.get("player") != null else null
	var left: float = redline.fuse_left() if redline != null else -1.0
	var due := left > 0.0 and left <= Redline.KETTLE_S
	var sounding: bool = _kettle_on and _sfx != null and Array(_voices.get("heat_kettle", [])).any(_voice_live)
	if due and not sounding:
		_kettle_on = play("slammed", 0.0, 1.0, "SFX", "heat_kettle")
	elif not due and _kettle_on and left <= 0.0:
		_kettle_on = false
		stop("heat_kettle")


func _on_active_fired(active_id: String, _at: Vector3, _count: int) -> void:
	var sound := "active_" + active_id
	play("active_fired", 0.0, 1.0, "SFX", sound if SfxBank.has_recipe(sound) else "")


func _on_machine_thrown(_enemy: Node3D, _from: Vector3, _way: Vector3, in_time: bool) -> void:
	var _voice: Variant = play("machine_thrown", 0.0, 1.0, "SFX", "throw_beat" if in_time else "throw_plain")


# One step higher for each machine more.
func _on_machine_loaded(_enemy: Node3D, count: int) -> void:
	var _voice: Variant = play("machine_loaded", 0.0, pow(2.0, (count - 1) / 4.0))


func _on_overflow_cashed(_active_id: String, pieces: int) -> void:
	var _voice: Variant = play("overflow_cashed", 0.0, 1.0, "SFX", "overflow_cash_%d" % clampi(pieces, 1, 4))


func _on_active_heat(active_id: String, _at: Vector3, fraction: float) -> void:
	var sound := "active_%s_heat" % active_id
	if SfxBank.has_recipe(sound):
		play("active_fired", lerpf(-8.0, 0.0, fraction), Harmony.ratio(lerpf(0.0, 12.0, fraction)), "SFX", sound)


var _cadence_shot_frame := -1
var _shot_alt := 0


func _on_shot(weapon_id: String, _from: Vector3, _to: Vector3) -> void:
	_shot_at = clock
	var frame := Engine.get_physics_frames()
	if frame != _cadence_shot_frame:
		_cadence_shot_frame = frame
		_tend_cadence()
	if not _admit_horde_event("shot_fired", 2 if _live_sfx_voices() < 8 else 1):
		return
	var profile := WeaponFeelRegistry.profile_for(weapon_id)
	if profile == null or profile.fire_sfx_id == "" or not SfxBank.has_recipe(profile.fire_sfx_id):
		var cents := _pitch_rng.randf_range(-25.0, 25.0) / 100.0
		var pitch := Harmony.ratio(WEAPON_PITCH.get(weapon_id, 0.0) + cents)
		if _gun_in_rhythm():
			_gun_shot(pitch)
		else:
			play("shot_fired", Thunder.gun_db(), pitch)
		return
	var snap := _weapon_cadence()
	var last_shot := String(snap.get("last_shot", ""))
	var sfx_id: String = profile.fire_sfx_id
	var db: float = profile.fire_db_offset
	var semi := 0.0
	if last_shot == "misfire" and profile.vent_misfire_sfx_id != "" and SfxBank.has_recipe(profile.vent_misfire_sfx_id):
		sfx_id = profile.vent_misfire_sfx_id
		semi -= 1.0
	elif last_shot in ["hot", "charged", "overcharge", "beat_3", "paid", "audit_close", "rail", "snap", "snap_airburst", "phase_snap", "short_circuit"]:
		if profile.power_fire_sfx_id != "" and not profile.power_fire_sfx_id.begins_with("cadence_") and SfxBank.has_recipe(profile.power_fire_sfx_id):
			sfx_id = profile.power_fire_sfx_id
		else:
			db += 1.2
			semi += 0.75
	_shot_alt = (_shot_alt + 1) % 2
	if profile.alt_shot_semitones != 0.0 and _shot_alt == 1:
		semi += profile.alt_shot_semitones
	var jitter := maxf(0.0, profile.pitch_jitter_cents)
	if jitter > 0.0:
		semi += _pitch_rng.randf_range(-jitter, jitter) / 100.0
	var _fired := play("shot_fired", db + Thunder.gun_db(), Harmony.ratio(semi), "SFX", sfx_id)


var _gun_at := -100.0
var _gun_first_at := -100.0
var _gun_pitch := 1.0
var _gun_voice := ""
var _gun_phase := -1
var _gun_ready_at := -100.0


func _gun_in_rhythm() -> bool:
	return not MixRows.GUN.is_empty() and _in_fight()


func _gun_shot(pitch: float) -> void:
	if clock - _hard_blow_at < float(MixRows.HARD_BLOW["gun_s"]):
		return
	var paused := clock - _gun_at > float(MixRows.GUN["pause_s"])
	_gun_at = clock
	_gun_pitch = pitch
	var own: Array = MixRows.GUN["own"].get(String(_weapon_cadence().get("trigger", "")), [])
	var voice: String = _gun_voice if _gun_voice in own else ("" if own.is_empty() else own[0])
	_gun_voice = ""
	if not paused:
		return
	_gun_first_at = clock
	if voice == "":
		var _plain := play("shot_fired", Thunder.gun_db(), pitch)
	else:
		play(voice, float(MixRows.GUN["first_db"]) + Thunder.gun_db())


# The shots after the first are heard as one click a beat, between two beats, for as long as they go on.
func tend_gun() -> void:
	var beat := grid_unit(1)
	if clock - _gun_at > float(beat) / Harmony.RATE or not _gun_in_rhythm():
		_gun_phase = -1
		return
	var before := _gun_phase
	_gun_phase = posmod(_heard_grid_offset(), beat)
	if before < 0 or before >= beat / 2 or _gun_phase < beat / 2 or clock - _gun_first_at < float(MixRows.GUN["clear_s"]):
		return
	if clock - _hard_blow_at < float(MixRows.HARD_BLOW["gun_s"]) or clock - _gun_ready_at < float(beat) / Harmony.RATE * 0.5:
		return
	play("shot_fired", float(MixRows.GUN["stream_db"]) + Thunder.gun_db(), _gun_pitch)


func _on_offered(_offers: Array) -> void:
	if _gates_announced:
		return
	_gates_announced = true
	_flow_queue.append(["gates"])


# The step a Warden leaves sounds like a new weight class, once, also when the class is the highest already.
func _on_weight_lifted(_heft: float) -> void:
	_heft_class = int(ctx.run.heft_class())
	engine.set_heft_lift(_heft_class - 1)
	if clock < _reward_until:
		_class_waits = true
	else:
		on_beat("heft_class_changed")


func _on_heft_class(heft_class: int, _heft: float) -> void:
	engine.set_heft_lift(heft_class - 1)
	if heft_class > _heft_class and clock < _reward_until:
		_class_waits = true
	elif heft_class > _heft_class:
		on_beat("heft_class_changed")
	elif heft_class < _heft_class:
		_class_waits = false
		on_beat("heft_class_changed", 0.0, false, 1, "class_down")
	_heft_class = heft_class


func _on_heft_dropped(heft_class: int, _heft: float) -> void:
	on_beat("heft_class_dropped")
	engine.set_heft_lift(heft_class - 1)
	_heft_class = heft_class


const BRINDLE_TELEGRAPHS := {
	"crane_sweep": "tele_crane_sweep", "slag_ring_a": "tele_slag_ring", "slag_ring_b": "tele_slag_ring",
	"slag_ring_inner": "tele_slag_ring", "charge": "tele_charge", "charge_wall": "tele_charge_wall", "eject": "tele_eject",
}


func _on_boss_telegraph(attack_id: String, seconds_until: float) -> void:
	_boss_breath.warned()
	if engine.track == "warden":
		engine.parameter_danger("boss_attack_telegraphed")
	var urgency := Harmony.ratio(lerpf(3.0, 0.0, clampf(seconds_until / 1.5, 0.0, 1.0)))
	var sound_override := String(BRINDLE_TELEGRAPHS.get(attack_id, ""))
	if sound_override == "":
		var warn_cue := EventKinds.attack_warn_cue(attack_id)
		if warn_cue != EventKinds.NONE and SfxBank.has_recipe(warn_cue):
			sound_override = warn_cue
	var boss_node: Node3D = ctx.get("boss") as Node3D if ctx != null else null
	if boss_node != null and is_instance_valid(boss_node):
		play_at("boss_attack_telegraphed", boss_node.global_position, 0.0, urgency, "SFX", sound_override)
	else:
		play("boss_attack_telegraphed", 0.0, urgency, "SFX", sound_override)
	if sound_ready and not MixRows.MAKE_ROOM.has(sound_override):
		_make_room("boss_attack_telegraphed", "boss_telegraph")


func _on_fight_phase(fight_id: String, phase: int, _phases: int) -> void:
	if fight_id == WARDEN_FIGHT:
		if phase >= 2:
			engine.parameter_danger("warden_engaged")
			_log_cue(["fight_phase_changed", fight_id, "phase", engine.clock, float(phase)])
		return
	if phase < 2 or PhaseMusic.BOSS_SYNTH_THEME.has(fight_id):
		return
	_turn_miniboss(fight_id, null)


# The music of this miniboss's fight turns to its harder half.
func _turn_miniboss(fight_id: String, enemy: Node3D) -> void:
	var arriving := {}
	for m in _moments:
		if m.kind == "miniboss" and m.fight_id == fight_id:
			var harder := _harder_tune(fight_id, enemy)
			if harder != "" and harder != m.id:
				m.id = harder
				arriving[harder] = _START_PHASE
	if not arriving.is_empty():
		_refresh_moment(false, arriving)


# The tune of the harder half of a miniboss's fight. One that is met twice may have another the second time.
func _harder_tune(kind: String, enemy: Node3D) -> String:
	var tune := "miniboss" + PhaseMusic.HEAVY
	if Rogue.ROWS.has(kind):
		var met := enemy != null and enemy.has_method("harder_anthem")
		tune = String(enemy.call("harder_anthem")) if met else String(Rogue.ROWS[kind]["anthem_heavy"])
	return tune if tune_available.call(tune) else ""


func _read_harder_ahead(kind: String, enemy: Node3D) -> void:
	var harder := _harder_tune(kind, enemy) if ace_wanted() else ""
	if harder != "":
		read_ace_ahead(MusicRows.resolve(harder)["ace_manifest"])


# A rival has no second phase: it leaves, or comes back for the whole fight. Its music turns at the half of each.
func _tend_rival_tune() -> void:
	if not is_instance_valid(_rival) or _rival.get("leaving") == true:
		return
	var kind := String(_rival.get("kind"))
	if _rival.get("started") == true:
		_read_harder_ahead(kind, _rival)
	if _rival.call("in_harder_half") == true:
		_turn_miniboss(kind, _rival)


func _on_attack_cued(_fight_id: String, attack_id: String, seconds_until: float) -> void:
	var warn_cue := EventKinds.attack_warn_cue(attack_id)
	var pitch := Harmony.ratio(lerpf(2.0, 0.0, clampf(seconds_until / 1.2, 0.0, 1.0))) if seconds_until > 0.0 else 1.0
	if warn_cue != EventKinds.NONE and SfxBank.has_recipe(warn_cue):
		play("attack_cued", 0.0, pitch, "SFX", warn_cue)
		if sound_ready and not MixRows.MAKE_ROOM.has(warn_cue):
			_make_room("attack_cued", "threat_window")
	else:
		play("attack_cued", 0.0, pitch)


# A weak point is hit inside the strike that hits it; the cockpit and the scooter sound only when something gives way.
func _on_weak_point(point_id: String) -> void:
	var now := SimClock.display_msec()
	_weak_combo = mini(_weak_combo + 1, 7) if now - _weak_last < KILL_COMBO_WINDOW_MS else 0
	_weak_last = now
	var shot := _struck_by_shot and not point_id in ["cockpit", "scooter"]
	play("boss_weak_point_hit", 0.0, Harmony.ratio(Harmony.pentatonic_step(_weak_combo)), "SFX", "", -1, shot)


func _on_deflected(enemy: Node3D, kind: String, punch: float, plating: float) -> void:
	var shot := not kind in MixRows.BALL_STRIKES
	if not _admit_horde_event("strike_deflected", 1):
		return
	if _is_futile(enemy):
		play_at("strike_deflected", enemy.global_position, 0.0, 1.0, "SFX", ARMOUR_ANSWERS["resisted"], -1, shot)
		return
	var closeness := clampf(punch / maxf(plating, 1.0), 0.0, 1.0)
	play("strike_deflected", 0.0, Harmony.ratio(lerpf(-7.0, 0.0, closeness)) * _warden_ladder(enemy), "SFX", "", -1, shot)


func _on_core(_source: String, _at: Vector3, count: int) -> void:
	play("core_gained", 0.0, Harmony.ratio(Harmony.pentatonic_step(maxi(count - 1, 0))))
	engine.set_overcharge(count)


# The half that closes a hunted pair is heard once: when it locks.
func _on_part_gained(part_id: String, _source: String, held: Array) -> void:
	if not Hunts.closes(part_id, held):
		play("part_gained")


func _on_synergy(id: String, _category: String, first_time: bool) -> void:
	if Hunts.has(id):
		return
	on_beat("synergy_discovered", 0.0 if first_time else -6.0)


func sample_run_parameters() -> Dictionary:
	if _on_keepalive_thread:
		return _cached_run_parameters
	if ctx.run == null or ctx.player == null or ctx.flow == null or not ctx.flow.in_play():
		_cached_run_parameters = {}
		return {}
	if _lap_rides:
		_cached_run_parameters = LAP_READING.duplicate()
		return _cached_run_parameters
	var at: Vector3 = ctx.player.shown_position()
	var forward: Vector3 = ctx.aim_forward()
	var enemies: Array = []
	var spawner = ctx.get("spawner")
	if spawner != null and spawner.get("spatial_hash") != null and spawner.spatial_hash.size() > 0:
		enemies = spawner.spatial_hash.query_radius(at, parameter_threat_range)
	elif is_inside_tree():
		enemies = get_tree().get_nodes_in_group("enemy")
	var values := {"threat": run_threat(at, forward, enemies, parameter_threat_weights, parameter_threat_range)}
	var fights := _blows_traded()
	if not fights:
		values["threat"] = minf(values["threat"], MixRows.WAITING_THREAT)
	elif not _fought:
		engine.parameters_fight_met()
	_fought = fights
	values["speed"] = ctx.player.speed_fraction()
	values["chain"] = chain_fader(int(ctx.player.chain.combo) if ctx.player.get("chain") != null else 0)
	var map_id: String = ctx.flow.stage_def().get("map", "")
	if map_id != _parameter_map:
		_parameter_map = map_id
		_parameter_graph = null
		var path := "res://assets/park/%s/graph.bin" % map_id
		if map_id.begins_with("park_") and FileAccess.file_exists(path):
			_parameter_graph = Activities.shared_graph(path)
	if _parameter_graph != null:
		var span: float = _parameter_graph.d_landmark(_parameter_graph.spawn_node)
		var remaining: float = _parameter_graph.d_landmark(at)
		if span > 0.0 and is_finite(remaining):
			values["approach"] = clampf(1.0 - remaining / span, 0.0, 1.0)
	values.merge(_armour_reading())
	_cached_run_parameters = values
	return values


# The run's armour against this attempt's peak, as the parameter source reads it: {"armour": value},
# or {} while the run has built no armour to lose or the engine reads no parameters. It reads the run
# alone, so a new attempt can measure it before the flow is back in play.
func _armour_reading() -> Dictionary:
	if ctx.run == null or not engine.parameter_source.is_valid():
		return {}
	if ctx.run.run_id != _parameter_run:
		_parameter_run = ctx.run.run_id
		_parameter_armour_peak = 100.0
		_parameter_armour_built = false
	if not ctx.run.armor_mode:
		return {}
	_parameter_armour_peak = maxf(_parameter_armour_peak, ctx.run.mass)
	var armour: float = ctx.run.mass / _parameter_armour_peak
	# A run reads as low on armour only once it has built some to lose.
	_parameter_armour_built = _parameter_armour_built or armour >= MusicEngine.ARMOUR_STRIP_AT
	return {"armour": armour} if _parameter_armour_built else {}


# Machines that stand or work near the ball are no fight yet, however many (screen_busy.gd says what is one).
func _blows_traded() -> bool:
	var game: Object = ctx
	var busy: Node = game.get("screen_busy")
	return busy == null or bool(busy.call("fighting"))


static func chain_fader(links: int) -> float:
	return clampf(float(links - 1) / 3.0, 0.0, 1.0)


static func run_threat(at: Vector3, forward: Vector3, enemies: Array, weights := Vector2(0.8, 0.2), radius := 48.0) -> float:
	var safe := 1.0
	var total := maxf(weights.x + weights.y, 0.001)
	var r_max := maxf(radius, 0.001)
	var r_sq := r_max * r_max
	var fwd := forward.normalized()
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.has_method("is_dead") or enemy.is_dead():
			continue
		var offset: Vector3 = enemy.global_position - at
		var len_sq := offset.length_squared()
		if len_sq >= r_sq:
			continue
		var dist := sqrt(len_sq)
		var proximity := 1.0 - dist / r_max
		var facing := maxf(0.0, fwd.dot(offset / dist)) if dist > 0.0001 else 0.0
		var value := proximity * (weights.x + weights.y * facing) / total
		safe *= 1.0 - value
	return 1.0 - safe


func _on_pressure(pressure: float) -> void:
	_pressure = pressure
	_log_cue(["pressure_changed", "music_pressure", "music", engine.clock, 1.0])
	if not engine.parameter_source.is_valid():
		engine.set_pressure(pressure)
	if ace_playing() and not engine.parameter_source.is_valid():
		ace.set_pressure(pressure)


func _flush_flow() -> void:
	if _flow_queue.is_empty():
		return
	var burst := _flow_queue
	_flow_queue = []
	var kinds := burst.map(func(item: Array): return item[0])
	if "run" in kinds or "idle" in kinds or "stage" in kinds:
		_summary_due = -1
		_lap_rides = false
	for item in burst:
		match item[0]:
			"run":
				_radio_drop("flow")
				_disarm_launch()
				_disarm_ultimate()
				_boss_arena_track = ""
				engine.cancel_pending()
				engine.parameters_run_started()
				# A Continue starts its run on the stage it resumes, entered in the same burst.
				var first := 1
				for other in burst:
					if other[0] == "stage" and not other[2]:
						first = other[1]
				var start := on_beat("run_started", 0.0, true)
				if start >= 0:
					engine.schedule_restart(start, MusicEngine.PLAY, _stage_theme(first))
				_ace_stage(first, start)
			"world":
				on_beat("world_entered", 0.0, true, 1, SfxBank.world_stinger(item[1]))
			"stage":
				var stage: int = item[1]
				var retry: bool = item[2]
				if not retry and "run" in kinds:
					continue
				if radio_hold != "":
					on_beat("stage_entered", 0.0, true, clampi(stage, 1, 4))
					if not retry and _launch_stage:
						_launch_stage = false
						_radio_respin_due = true
					else:
						_radio_respin()
					continue
				if not retry and _launch_stage:
					_launch_stage = false
					_ace_stage(stage, -1)
					continue
				if retry:
					engine.cancel_pending()
					var back := engine.retry_restart(MusicEngine.PLAY, _stage_theme(stage))
					_ace_stage(stage, back)
					engine.schedule_stinger_at(Rows.sound("stage_entered"), back)
					_log_cue(["stage_entered", Rows.sound("stage_entered"), "beat", back, 1.0])
					continue
				var start := on_beat("stage_entered", 0.0, true, clampi(stage, 1, 4))
				if start >= 0:
					engine.schedule_restart(start, MusicEngine.PLAY, _stage_theme(stage))
				_ace_stage(stage, start)
			"clear":
				if "end" in kinds:
					_disarm_launch()
					continue
				var start := _clash_at("stage_cleared", next_grid(4)) if clock < _shut_until else on_beat("stage_cleared", 0.0, true)
				if start >= 0 and not _launch_armed:
					engine.schedule_cadence(start)
			"end":
				_radio_drop("flow")
				_disarm_ultimate()
				_boss_arena_track = ""
				var won: bool = item[1]
				_last_run_won = won
				if won:
					_flow_state = "victory"
					read_ace_ahead(MusicRows.take_manifest(lap_tune))
				_streak_landed_ms = kill_streak.last_ms
				var held := _handover_at if not won and "dead" in kinds and ace_playing() else -1
				if held < 0:
					_ace_end()
				var start := on_beat("run_ended", 0.0, true) if won else -1
				if start >= 0:
					engine.schedule_cadence(start + Harmony.BAR)
					engine.schedule_mode(start + Harmony.BAR * 3, MusicEngine.IDLE)
					engine.menu_theme("summary", true, start + Harmony.BAR * 3)
					_ace_named(summary_row(true), start + Harmony.BAR * 3, false, true)
				else:
					var at := engine.next_beat()
					engine.schedule_mode(at, MusicEngine.IDLE)
					if sound_ready:
						engine.menu_theme("summary", won, at)
						if held >= 0:
							_summary_due = held
						else:
							_ace_named(summary_row(won), at, false, won)
			"dead":
				_radio_drop("flow")
				_disarm_launch()
				_disarm_ultimate()
				_boss_arena_track = ""
				engine.cancel_pending()
				_streak_landed_ms = kill_streak.last_ms
				var at := engine.death_break()
				_ace_end_at(at)
				if sound_ready:
					for i in DEATH_FALL.size():
						_note_at("player_died", DEATH_FALL_VOICE, DEATH_FALL[i], at + i * grid_unit(2), SfxBank.DEATH_FALL_DB, true)
			"lap":
				_begin_lap()
			"lap_over":
				_end_lap()
			"idle":
				_radio_drop("flow")
				_disarm_ultimate()
				_new_attempt(false)
				engine.parameters_left_play()
				_boss_arena_track = ""
				var at := engine.next_beat()
				engine.schedule_mode(at, MusicEngine.IDLE)
				if sound_ready:
					engine.menu_theme("title", true, at)
					_menu_home(at)
			"unseal":
				_release_answered = false
				_ult_band_stays_off()
				engine.parameters_warden_broken()
				_unseal_ms = SimClock.display_msec()
				if ace_playing():
					ace.warden_broken()
					if ace.mode == "piece":
						_warden_release = ace
				_roam = true
				if engine.track == "warden" and sound_ready:
					var at := engine.unseal_drop()
					var stinger_db := story_duck_db("beacon_unsealed")
					var alone := _broken_by_blow
					if alone:
						at = blow_reward_at()
					engine.schedule_stinger_at(Rows.sound("beacon_unsealed"), at, stinger_db)
					_log_cue(["beacon_unsealed", Rows.sound("beacon_unsealed"), "beat", at, 1.0])
					if alone:
						continue
					var opened := Rows.heard(EventKinds.state_row("beacon_open"))
					engine.schedule_stinger_at(opened, at, stinger_db + BEACON_OPEN_DB)
					_log_cue(["beacon_open", opened, "beat", at, 1.0])
				else:
					engine.drop_pending_track("warden")
					on_beat("beacon_unsealed", 0.0, true)
			"gates":
				if "unseal" in kinds or SimClock.display_msec() - _unseal_ms < 2500:
					continue
				on_beat("reward_offered", 0.0, true)
			"milestone":
				on_beat("milestone_won", 0.0, true)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_MINUS:
			nudge("Music", -VOLUME_STEP)
		KEY_EQUAL:
			nudge("Music", VOLUME_STEP)
		KEY_BRACKETLEFT:
			nudge("SFX", -VOLUME_STEP)
		KEY_BRACKETRIGHT:
			nudge("SFX", VOLUME_STEP)
		KEY_M:
			muted = not muted
			_apply_volumes()
			_show_mixer()
		KEY_F6:
			if not ctx.dev:
				return
			engine.boss_pivot = not engine.boss_pivot
			_show_text("Boss tempo: %s (F6)" % ("129 by metric modulation" if engine.boss_pivot else "four on the floor held at 172"))
		_:
			return
	get_viewport().set_input_as_handled()


func nudge(bus: String, amount: float) -> void:
	volumes[bus] = clampf(snappedf(volumes[bus] + amount, 0.01), 0.0, 1.0)
	if bus == "SFX":
		volumes["UI"] = volumes["SFX"]
	_apply_volumes()
	_show_mixer()
	play("flow_changed", 0.0, Harmony.ratio(Harmony.pentatonic_step(int(volumes[bus] * 8.0))), "UI")


func _apply_volumes() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_linear(master_idx, master_volume)
		AudioServer.set_bus_mute(master_idx, muted)
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		var level := float(volumes.get(bus, volumes["SFX"]))
		AudioServer.set_bus_volume_linear(index, level * db_to_linear(BUSES[bus] + float(mix_db.get(bus, 0.0))))
		AudioServer.set_bus_mute(index, muted or (radio_silenced and bus == "Music") or (stillness and bus in ["Music", "Ambient"]))


func set_muted(on: bool) -> void:
	muted = on
	_apply_volumes()


func set_volume(bus: String, level: float) -> void:
	if bus == "Master" or bus == "Overall":
		master_volume = clampf(snappedf(level, 0.01), 0.0, 1.0)
		_apply_volumes()
		return
	if not volumes.has(bus):
		return
	volumes[bus] = clampf(snappedf(level, 0.01), 0.0, 1.0)
	if bus == "SFX":
		volumes["UI"] = volumes["SFX"]
	_apply_volumes()


func _make_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_overlay = Label.new()
	_overlay.add_theme_font_size_override("font_size", 18)
	_overlay.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_overlay.add_theme_constant_override("outline_size", 8)
	_overlay.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_overlay.position = Vector2(-360.0, -60.0)
	_overlay.visible = false
	layer.add_child(_overlay)


func _show_text(text: String) -> void:
	if _overlay == null:
		return
	_overlay.text = text
	_overlay.visible = true
	_overlay_until = SimClock.display_msec() + 2200


func _show_mixer() -> void:
	if _overlay == null:
		return
	if muted:
		_overlay.text = "Sound muted (M)"
	else:
		_overlay.text = "Music %d%%  (- =)    Effects %d%%  ([ ])    M mutes" % [roundi(volumes["Music"] * 100.0), roundi(volumes["SFX"] * 100.0)]
	_overlay.visible = true
	_overlay_until = SimClock.display_msec() + 1600


const SABLE_SOUNDS := {"sable_bank": "vault_rise", "sable_ratchet": "pylon_plant", "sable_peak": "sable_arpeggio"}
const SABLE_NOTES := [62, 65, 69, 72, 76, 74, 77, 81, 84, 88, 86]
var sable_note_log: Array = []
var _sable_bank_wait := false


func _sable_bank(id: String, _target: Node3D, _at: Vector3, _on: String) -> void:
	if id != "bank_shot":
		return
	if ctx.player.kit.line_state == Augments.LINE_SMASH:
		_sable_bank_wait = true
	else:
		_sable_bank_sound()


func _sable_bank_sound() -> void:
	var speed: float = ctx.player.state.velocity.length()
	var pitch := Harmony.ratio(12.0 * clampf(speed / 45.0, 0.0, 1.0) + mini(5, maxi(0, ctx.player.chain.combo - 1)))
	play("line_skill_fired", 0.0, 1.0, "SFX", SABLE_SOUNDS["sable_ratchet"])
	play("line_skill_fired", 0.0, pitch, "SFX", SABLE_SOUNDS["sable_bank"])


func sable_note(kind: String, number: int) -> void:
	var midi: int = 62 if kind in ["rain", "sentry"] else SABLE_NOTES[clampi(number - 1, 0, SABLE_NOTES.size() - 1)]
	var at := engine.next_beat() if engine.mode == MusicEngine.PLAY else engine.clock
	sable_note_log.append({"kind": kind, "number": number, "sample": at, "midi": midi})
	if sound_ready:
		if engine.mode == MusicEngine.PLAY:
			var id := SfxBank.cause_note_id(midi)
			if _admit("ultimate_peak", id, 1.0):
				engine.schedule_stinger_at(id, at, PRIORITY_DB[Rows.priority("ultimate_peak")])
		else:
			play("ultimate_peak", 0.0, Harmony.ratio(live_key()), "SFX", SfxBank.cause_note_id(midi))


const CANNON_CUES := {
	"cannon_live": {"row": "special_used"},
	"cannon_call": {"row": "special_used"},
	"cannon_weapon": {"row": "shot_fired"},
	"cannon_recoil": {"row": "dashed"},
	"cannon_smash": {"row": "slammed"},
	"cannon_line": {"row": "line_skill_fired"},
	"cannon_lost": {"row": "line_skill_fired"},
	"cannon_line_live": {"row": "line_skill_fired"},
	"cannon_peak": {"row": "ultimate_peak"},
	"cannon_landing": {"row": "ultimate_landed"},
	"cannon_recital": {"row": "synergy_discovered"},
	"cannon_answer": {"row": "mind_adapted"},
	"mind_quiet_gun_phase": {"row": "boss_phase_changed"},
	"mind_quiet_gun_fall": {"row": "boss_defeated"},
	"ending_cannon": {"row": "run_ended"},
}
var cannon_log: Array = []
var _cannon_queue: Array = []
var _cannon_threat_at := -INF
var skill_sounds := SkillSounds.new()


func _wire_cannon(events) -> void:
	events.mind_adapted.connect(_cannon_answer)
	events.boss_attack_telegraphed.connect(func(_id: String, _warn: float): _cannon_threat_at = clock)
	events.run_started.connect(func(_id: String): _cannon_queue.clear())


func _cannon_beat_delay() -> float:
	var delay := float(engine.next_beat() - engine.clock) / Harmony.RATE
	if clock - _cannon_threat_at <= 0.2:
		delay += float(grid_unit(1)) / Harmony.RATE
	return maxf(0.0, delay)


func cannon_family(family: String, onbeat := false, kind := "cannon_live") -> void:
	var note := Harmony.family_note(family)
	if note < 0:
		return
	_cannon_cue(kind, [note], _cannon_beat_delay() if onbeat else 0.0)


# One note more of the phrase for every shot of a park's table in one chain, the whole phrase at its top.
func _on_table_shot(_id: String, _at: Vector3, mult: int) -> void:
	cannon_line(mult)


# A move of the ball climbs the same phrase as a shot. Losing the moves falls silent. A pot that a blow takes comes down
# the phrase, note after note and an octave lower; one that is banked lands on all its notes at once.
func _on_table_move(kind: String, steps: int) -> void:
	if kind == TableRules.LOST:
		_cannon_cue("cannon_lost", _lost_notes(), 0.0, false)
	elif kind != "":
		cannon_line(steps)


# What the park's table does now, and how near its mode is to the peak. The band follows both.
var _table_phase := ""
var _table_share := 0.0
# Whether the last chain paid or, in a peak, whether any part of it did: a banked pot, a throw through a shot and the fetched piece count.
var _table_paid := false
# The table has let go of the band, whose own tune for this place is not back yet.
var _table_owes := false
# Whether a park's tune is one long loop, by its manifest.
var _one_loop := {}


# The mode answers with the whole phrase on the next beat, its peak with the same an octave up. The band builds through
# the mode and drops at the peak.
func _on_table_phase(phase: String) -> void:
	_table_phase = phase
	if phase == TableRules.MODE:
		_table_share = 0.0
		cannon_motif("cannon_live", true)
		_band_to_table()
	elif phase == TableRules.PEAK:
		_table_share = 1.0
		_table_paid = false
		cannon_motif("cannon_peak", true, false, 12)
		_drop_at_peak()
	elif ace != null and ace.table != "":
		ace.end_table(_table_paid)
		_table_owes = true


func _on_table_rises(share: float) -> void:
	_table_share = share
	if ace != null:
		ace.raise_table(share)


# Whether the band is the table's to lead. A Warden, a champion, a mini-boss, the radio and an ultimate come first.
func _table_leads() -> bool:
	return _table_phase != "" and not _park_is_one_loop() and not _moments.any(func(m: Dictionary) -> bool: return m.kind == "miniboss") \
		and MusicArbiter.resolve(_arbiter_state())["owner"] in [MusicArbiter.OWNER_STAGE, MusicArbiter.OWNER_MOMENT]


# A park whose tune is one long loop has no build or drop for the table to lead, so what plays there plays on.
func _park_is_one_loop() -> bool:
	var manifest := String(_music_row(_stage_now)["ace_manifest"])
	if not _one_loop.has(manifest):
		_one_loop[manifest] = AceSequencer.flat_of(manifest)
	return _one_loop[manifest]


func _plays_parks_band() -> bool:
	return ace_playing() and not ace.flat and _ace_from == String(_music_row(_stage_now)["ace_manifest"])


func _band_to_table() -> void:
	if not sound_ready or not ace_wanted() or _warden_release != null or not _table_leads():
		return
	# The drop of an ultimate is heard out; the band that comes in after it is the table's.
	if _ace_arrival_stage > 0 and _ace_arrival_at >= 0:
		return
	@warning_ignore("return_value_discarded")
	_ace_stage(_stage_now, engine.next_bar())


func _drop_at_peak() -> void:
	if not sound_ready or not _table_leads() or not _plays_parks_band():
		return
	var at: int = ace.drop_table()
	if at < 0:
		return
	_log_cue(["table_phase", "drop", "beat", at, 1.0, 0.0])
	_make_drop_room(at)
	_tend_deck()
	deck_moves.on_drop(ace, at, deck_style())


# A landmark, an event or the road home may have a tune of its own, which waited for the table.
func _give_back_from_table() -> void:
	if not _table_owes or (ace != null and ace.table != ""):
		return
	_table_owes = false
	if _table_phase == "" and radio_hold == "" and ace_playing() and ace.mode == "level" and level_tune(_stage_now) != "":
		@warning_ignore("return_value_discarded")
		_ace_stage(_stage_now, engine.next_bar())


# A chain that pays ends on the phrase as one chord. One that pays nothing just goes out.
func _on_table_chain_ended(_mult: int, pay: float) -> void:
	_table_paid = pay > 0.0 or (_table_paid and _table_phase == TableRules.PEAK)
	if pay > 0.0:
		cannon_motif("cannon_landing", false, true)


func _on_table_throw_paid(pay: float) -> void:
	_table_paid = _table_paid or pay > 0.0


func _on_table_piece_paid() -> void:
	_table_paid = true


static func _lost_notes() -> Array:
	var notes := Harmony.motif_notes("cannon").map(func(note: int) -> int: return note - 12)
	notes.reverse()
	return notes


func cannon_line(combo: int) -> void:
	var notes := Harmony.motif_notes("cannon")
	if combo < 5:
		_cannon_cue("cannon_line", [notes[clampi(combo - 1, 0, 3)]])
	else:
		_cannon_cue("cannon_line", notes, 0.0, false)


func cannon_motif(kind: String, onbeat := false, chord := false, octave := 0) -> void:
	var notes := Harmony.motif_notes("cannon").map(func(note): return int(note) + octave)
	_cannon_cue(kind, notes, _cannon_beat_delay() if onbeat else 0.0, chord)


func _cannon_answer(_habit: String, _icon: String) -> void:
	if _motif != "cannon":
		return
	var quote := SfxBank.stream("mind_cannon")
	var delay: float = quote.get_length() / Harmony.ratio(live_key()) + float(grid_unit(1)) / Harmony.RATE
	_cannon_cue("cannon_answer", Harmony.motif_notes("cannon"), delay, false)


func _cannon_cue(kind: String, notes: Array, delay := 0.0, chord := true) -> void:
	var row := {"kind": kind, "notes": notes, "due": clock + delay, "chord": chord}
	if delay > 0.0:
		skill_sounds.ask(["chimes", notes, chord])
		_cannon_queue.append(row)
	else:
		_cannon_play(row)


func _cannon_play(row: Dictionary) -> void:
	var notes: Array = row["notes"]
	var kind: String = CANNON_CUES[row["kind"]]["row"]
	var sound := Rows.sound(kind, cue_context())
	var db: float = SfxBank.trim_db(sound) + PRIORITY_DB[Rows.priority(kind)]
	var pitch := Harmony.ratio(live_key())
	cannon_log.append({"kind": row["kind"], "row": kind, "sound": sound, "notes": notes.duplicate(), "at": clock, "due": row["due"], "db": db, "chord": row["chord"]})
	if not _admit(kind, sound, pitch):
		return
	skill_sounds.want([["chimes", notes, row["chord"]]], func(stream: AudioStream): _start(kind, sound, stream, db, pitch, "SFX"),
		_left_out.bind(kind, sound, db))


# The sound of a hit that was not ready in time is not played late.
func _left_out(kind: String, sound: String, db: float) -> void:
	_log_cue([kind, sound, "late", engine.clock, 1.0, db])


# Every sound of notes a pilot's skills can ask for. The Quiet Gun answers any pilot with the cannon's chimes.
func skill_jobs(motif: String) -> Array:
	var chimes := Harmony.motif_notes("cannon")
	var cannon: Array = chimes.map(func(note): return ["chimes", [note], true])
	cannon.append_array([["chimes", chimes, false], ["chimes", chimes.map(func(note): return int(note) + 12), false], ["chimes", chimes, true], ["chimes", _lost_notes(), false]])
	var jobs: Array = []
	var own: String = Harmony.motif(motif).get("skill_sounds", "")
	match own:
		"punch":
			var notes: Array = Harmony.motif_notes(RIVET_LINE["motif"])
			for combo in CHAIN_STEPS + 1:
				jobs.append_array(punch_jobs(combo))
			jobs.append_array([["note", "clav", int(notes.back())], ["hat"]])
		"claw":
			jobs.append(_claw_job())
		"clips":
			for cue in TALLY_CUES:
				for lift in (CHAIN_STEPS + 1 if cue == "tally_clip" else 1):
					for step in TALLY_CUES[cue]["steps"].size():
						jobs.append(["clip", TALLY_CUES[cue]["sound"], _tally_midi(cue, step, lift), cue == "tally_total"])
	return cannon + jobs if own == "chimes" else jobs + cannon


func _step_cannon_cues() -> void:
	if _cannon_queue.is_empty():
		return
	var waiting: Array = []
	for row in _cannon_queue:
		if clock + 0.000001 >= float(row["due"]):
			_cannon_play(row)
		else:
			waiting.append(row)
	_cannon_queue = waiting


func _on_tarn_claw_drag(id: String, _target: Node3D, _at: Vector3, _on: String) -> void:
	if id != "claw_drag":
		return
	var pitch := Harmony.ratio(live_key() + Harmony.pentatonic_step(clampi(int(ctx.player.chain.combo) - 1, 0, CHAIN_STEPS)))
	if _admit("line_skill_fired", "line_claw_drag", pitch):
		var db: float = SfxBank.trim_db("line_claw_drag") + PRIORITY_DB[Rows.priority("line_skill_fired")]
		skill_sounds.want([_claw_job()], func(stream: AudioStream): _start("line_skill_fired", "line_claw_drag", stream, db, pitch, "SFX"),
			_left_out.bind("line_skill_fired", "line_claw_drag", db))


func _claw_job() -> Array:
	return ["claw", LINE_CLAW_DRAG["ratchet"], Harmony.motif_notes(LINE_CLAW_DRAG["motif"]), LINE_CLAW_DRAG["step_seconds"]]


# The note and the hit of Rivet's punch, a step higher with each one in a chain.
func punch_jobs(combo: int) -> Array:
	var home := int(Harmony.motif_notes(RIVET_LINE["motif"])[0])
	var stab := Harmony.scale_shift(home, combo, Harmony.PENTATONIC)
	return [["note", "clav", stab], ["hit", stab - home]]


func _on_rivet_line_drive(id: String, _target: Node3D, _at: Vector3, on: String) -> void:
	if not id in AbilityState.LINE_DRIVES or ctx == null:
		return
	var spawner = ctx.get("spawner")
	var kit = spawner.get_node_or_null("RivetKit") if spawner != null else null
	var cue: Dictionary = kit.last_cue if kit != null else {}
	var pitch := Harmony.ratio(live_key())
	var sound: String = RIVET_LINE["punch"] if on == "body" else RIVET_LINE["arrive"]
	if not _admit("line_skill_fired", sound, pitch):
		return
	var db: float = SfxBank.trim_db(sound) + PRIORITY_DB[Rows.priority("line_skill_fired")]
	var play := func(stream: AudioStream): _start("line_skill_fired", sound, stream, db, pitch, "SFX")
	var drop := _left_out.bind("line_skill_fired", sound, db)
	if on == "body":
		var delay := float(cue.get("delay", 0.0))
		skill_sounds.want(punch_jobs(clampi(int(ctx.player.chain.combo) - 1, 0, CHAIN_STEPS)),
			func(note: Dictionary, hit: Dictionary): play.call(SkillSounds.punch(note, hit, delay, pitch)), drop)
		return
	var seconds := float(cue.get("seconds", 0.0))
	skill_sounds.want([["note", "clav", int(Harmony.motif_notes(RIVET_LINE["motif"]).back())], ["hat"]],
		func(note: Dictionary, hat: Dictionary): play.call(SkillSounds.roll(note, hat, RIVET_LINE["roll_step"], seconds, pitch)), drop)


const TALLY_CUES := {
	"tally_plate": {"kind": "special_used", "sound": "plate_tally", "steps": [-12]},
	"tally_clip": {"kind": "line_skill_fired", "sound": "clip_tally", "steps": [0, 2, 3]},
	"tally_stroke": {"kind": "ultimate_peak", "sound": "stroke_tally", "steps": [0, 2, 3, 5]},
	"tally_total": {"kind": "ultimate_landed", "sound": "stroke_tally", "steps": [12]},
	"tally_settle": {"kind": "ultimate_landed", "sound": "settle_tally", "steps": [0, 3, 5, 7, 10, 12, 15, 17, 19, 22]},
}
const TALLY_PIECES := ["plate_return", "plate_audit", "plate_flywheel"]
const TALLY_SIXTEENTHS := 4.0
const TALLY_HOME_BPM := 172.0
var _tally_notes: Array = []
var _tally_beat := -1


func _wire_tally(events) -> void:
	events.special_used.connect(func(id: String, _at: Vector3):
		if id == "gather_plate":
			_tally_cue("tally_plate", 0))
	events.line_skill_fired.connect(func(id: String, _target: Node3D, _at: Vector3, _on: String):
		if not id in ["link_clips", "link_double"]:
			return
		var combat = ctx.get("spawner") if ctx != null else null
		var clips: int = int(combat.last_card.get("hits", 1)) if combat != null else 1
		var lift := clampi(int(ctx.player.chain.combo) - 1, 0, CHAIN_STEPS)
		for i in clampi(clips, 1, TALLY_CUES["tally_clip"]["steps"].size()):
			_tally_cue("tally_clip", i, lift, i))
	events.ultimate_peak.connect(func(id: String, _at: Vector3):
		if id in TALLY_PIECES:
			for i in TALLY_CUES["tally_stroke"]["steps"].size():
				_tally_cue("tally_stroke", i, 0, i))
	events.ultimate_landed.connect(func(id: String, _at: Vector3, _hits: int, _damage: float):
		if not id in TALLY_PIECES:
			return
		_tally_cue("tally_total", 0)
		var combat = ctx.get("spawner") if ctx != null else null
		var settles: int = int(combat.tally_last_settle.get("settles", 0)) if combat != null else 0
		for i in mini(settles, TALLY_CUES["tally_settle"]["steps"].size()):
			_tally_cue("tally_settle", i, 0, i + 1))


# Seconds in a tally sixteenth: a quarter of the beat of the music play is timed against.
func sixteenth_seconds() -> float:
	var beat := _playing_beat() if engine != null else 0
	return (float(beat) / Harmony.RATE if beat > 0 else 60.0 / TALLY_HOME_BPM) / TALLY_SIXTEENTHS


func _tally_cue(cue: String, step: int, lift := 0, slot := 0) -> void:
	var row: Dictionary = TALLY_CUES[cue]
	var note := [clock + slot * sixteenth_seconds(), row["kind"], row["sound"], _tally_midi(cue, step, lift), cue == "tally_total"]
	if slot == 0:
		_tally_play(note)
	else:
		skill_sounds.ask(["clip", note[2], note[3], note[4]])
		_tally_notes.append(note)


func _tally_midi(cue: String, step: int, lift: int) -> int:
	var steps: Array = TALLY_CUES[cue]["steps"]
	var semis: int = int(steps[step % steps.size()])
	if lift != 0:
		semis = Harmony.scale_shift(Harmony.HOME + semis, lift, Harmony.DORIAN) - Harmony.HOME
	return 62 + semis


func _tend_tally() -> void:
	var combat = ctx.get("spawner") if ctx != null else null
	if combat != null and combat.get("ultimate") != null and combat.get("tally_piece") != null:
		var ult = combat.ultimate
		if ult.phase() == "flight" and String(combat.tally_piece) != "":
			var beat: int = ult.current_beat()
			if beat != _tally_beat and beat > 0:
				_tally_cue("tally_stroke", beat - 1)
			_tally_beat = beat
		else:
			_tally_beat = -1
	var waiting: Array = []
	for note in _tally_notes:
		if float(note[0]) > clock:
			waiting.append(note)
		else:
			_tally_play(note)
	_tally_notes = waiting


func _tally_play(note: Array) -> void:
	var kind := String(note[1])
	var sound := String(note[2])
	var pitch := Harmony.ratio(live_key())
	if not _admit(kind, sound, pitch):
		return
	var db: float = SfxBank.trim_db(sound) + PRIORITY_DB[Rows.priority(kind)]
	skill_sounds.want([["clip", sound, int(note[3]), bool(note[4])]], func(stream: AudioStream): _start(kind, sound, stream, db, pitch, "SFX"),
		_left_out.bind(kind, sound, db))


var set_director := SetDirector.new()
var deck_moves := DeckMoves.new()
var _warden_posture := 0.0
var _warden_staggered := false
var _synth_form_state := "closed"
var _set_bar_at := -1
var _overtime_ring := 0
var _set_incoming_at := -1.0
var _set_answer := ""
var _set_answer_at := -1


func set_director_on() -> bool:
	var tuning = ctx.get("tuning") if ctx != null else null
	return tuning != null and tuning.option(Tuning.SET_DIRECTOR_KEY) == "on"


func deck_style() -> String:
	var tuning = ctx.get("tuning") if ctx != null else null
	return tuning.option(Tuning.DECK_KEY) if tuning != null else "off"


func _tend_deck() -> void:
	var allow := ace_playing() and not ace.is_leaving() and not ace.flat and _handover_at < 0 and bool(MusicArbiter.resolve(_arbiter_state())["allow_dj"])
	# The deck reads the way to a peak as it reads a guard: its risers grow over the last half.
	var led := ace != null and ace.table != ""
	deck_moves.tend(ace, {"style": deck_style(), "allow": allow, "posture": 45.0 + 60.0 * ace.table_share if led else _warden_posture, "staggered": not led and _warden_staggered})


# One look of the set director for a check that steps the music itself: the bar it has booked, -1 when it rests.
func step_set_for_tests() -> int:
	_tend_set()
	return _set_bar_at


func _tend_set() -> void:
	_tend_deck()
	if not ace_playing() or ace.is_leaving() or not ace.mode in ["level", "warden", "piece"] or ace.section == "" or ace.table != "" or not set_director_on() or _lap_rides:
		_drop_set_answer()
		if _set_bar_at >= 0:
			_set_bar_at = -1
			set_director.reset()
		return
	if _set_answer != "" and _set_answer_spoiled():
		_drop_set_answer()
		ace.invalidate_trims(grid_unit(4))
	var at: int = ace.next_bar()
	if at == _set_bar_at or at - ace.clock > ace.grid_bar / 2:
		return
	_set_bar_at = at
	var room := set_room(at)
	var plan := set_director.read(room)
	var ramp := grid_unit(4)
	if plan.answer != "" and not engine.stinger_ready(SfxBank.SET_ANSWER + plan.answer, at, false, ramp):
		set_director.take_back()
		return
	var coming := set_director.coming(room)
	if not coming.is_empty():
		SfxBank.forget_melodies(SfxBank.SET_ANSWER, coming)
	for id in coming:
		engine.warm_stinger(SfxBank.SET_ANSWER + id, at + ace.grid_bar, false, ramp)
	if not plan.trims.is_empty() or plan.sweep > 0.0:
		ace.trim_bar(at, plan.trims, ace.grid_bar, ramp, plan.sweep, ace.trim_epoch)
	if plan.answer != "":
		_set_answer = SfxBank.SET_ANSWER + plan.answer
		_set_answer_at = at
		_melody_lease.book(_set_answer, at)
		engine.schedule_stinger_at(_set_answer, at, PRIORITY_DB[1], false, ramp)
		_log_cue(["set_answer", _set_answer, "grid", at, 1.0, PRIORITY_DB[1] + SfxBank.trim_db(_set_answer)])
	if plan.move != "hold":
		_log_cue(["set_move", plan.move, plan.mood, at, 1.0])


func _set_answer_spoiled() -> bool:
	var allowed := bool(MusicArbiter.resolve(_arbiter_state())["allow_dj"]) and not ace.flat
	var spoiled := _melody_lease.should_preempt({
		"answer_id": _set_answer,
		"answer_at": _set_answer_at,
		"clock_samples": ace.clock,
		"bar_samples": ace.grid_bar,
		"allowed": allowed,
		"warning": clock < _focus_until or _warden_charging,
		"busy": _set_busy(),
		"ace_mode": ace.mode,
		"ace_section": ace.section,
		"pending_section": String(ace.pending.get("section", "")),
	})
	if ace.clock >= _set_answer_at + ace.grid_bar:
		_set_answer = ""
	return spoiled


func _drop_set_answer() -> void:
	if _set_answer != "":
		engine.cancel_stinger(_set_answer)
		var at: int = ace.clock if ace != null else (engine.clock if engine != null else 0)
		_log_cue(["set_answer_dropped", _set_answer, "grid", at, 1.0])
		_set_answer = ""
		_melody_lease.release()


func _set_busy() -> bool:
	var quoted := float(_gates.get("pilot_quote", -1000.0)) - pilot_quote_gap()
	return clock < float(_gates.get("call_in", -1000.0)) or clock - quoted < 2.0 * float(ace.grid_bar) / Harmony.RATE


func set_room(at: int) -> Dictionary:
	var room := sample_run_parameters()
	room["sample"] = at
	if _hull_seen <= 0.0:
		room.erase("armour")
	room["pressure"] = _pressure
	room["heat"] = _redline_band
	room["overtime"] = _overtime_ring > 0
	room["overtime_ring"] = _overtime_ring
	match ace.mode:
		"piece":
			room["fight"] = "piece"
		"warden":
			room["fight"] = ace.section if ace.section in ["open", "drop"] else ace.warden_state
	if ace.section in ace.PROTECTED:
		room["fight"] = "directed"
	if ace.section == "main" and ace.mode != "piece":
		room["fight"] = "anthem"
	room["warning"] = clock < _focus_until or _warden_charging
	room["busy"] = _set_busy()
	if _set_incoming_at > clock:
		var bar_s := float(ace.grid_bar) / Harmony.RATE
		var lands_s := _set_incoming_at - clock - float(at - ace.clock) / Harmony.RATE
		room["incoming_bars"] = maxi(1, ceili(lands_s / bar_s)) if lands_s > 0.0 else 0
	return room


func _set_world_fact(kind: String) -> void:
	if kind == "overtime_rung":
		_overtime_ring = mini(3, _overtime_ring + 1)
	elif kind in ["overtime_paid", "overtime_spilled"]:
		_overtime_ring = 0


const VOICE_SYNTH := "synth"
const VOICE_TTS := "tts"
const VOICE_DEFAULT_SUBPATHS := ["artifacts/local/w46-audio/voice", "artifacts/local/w46-audio", "res://assets/audio/voice"]

var _cadence_prev := {}
var _mech_event_seen := 0
var _rail_ids := {}
var _rail_wired_buffs: Object = null
var _visited_sites_seen := {}
var voice_mode := VOICE_SYNTH
var voice_dir := ""
var _voice_clips := {}
var _voice_manifest_loaded := false


func _weapon_cadence() -> Dictionary:
	var combat = ctx.get("spawner") if ctx != null else null
	var driver = combat.get("weapon_driver") if combat != null else null
	if driver == null or not driver.has_method("state_snapshot"):
		return {}
	return driver.state_snapshot()


func play_cadence(kind: String) -> void:
	if _gun_in_rhythm() and MixRows.GUN["own"].values().any(func(own): return kind in own):
		_gun_voice = kind
		return
	var ready: bool = _gun_in_rhythm() and kind in MixRows.GUN["ready"]
	if ready:
		stop("shot_click")
		_gun_ready_at = clock
	play(kind, float(MixRows.GUN["ready_db"]) if ready else 0.0, 1.0, "SFX")


func _tend_cadence() -> void:
	var snap := _weapon_cadence()
	if snap.is_empty():
		_cadence_prev.clear()
		_mech_event_seen = 0
		return
	var trigger := String(snap.get("trigger", ""))
	var weapon := String(snap.get("weapon", ""))
	var mech_kind := String(snap.get("mechanic_kind", "legacy"))
	var is_patch_phase := trigger == "hold_auto" and bool(snap.get("mechanical_mode", false)) and mech_kind == "phase_snap"
	if trigger == "" or (trigger == "hold_auto" and not is_patch_phase):
		_cadence_prev = snap
		_mech_event_seen = int(snap.get("mech_event_seq", 0))
		return
	if _cadence_prev.is_empty() or String(_cadence_prev.get("trigger", "")) != trigger or String(_cadence_prev.get("weapon", "")) != weapon:
		_cadence_prev = snap
		_mech_event_seen = int(snap.get("mech_event_seq", 0))
		return
	var prev_win := String(_cadence_prev.get("window", "idle"))
	var win := String(snap.get("window", "idle"))
	match trigger:
		"press":
			if bool(snap.get("reloading", false)) and win == "open" and prev_win != "open":
				play_cadence("cadence_rivet_notch_open")
			elif win == "hit" and prev_win != "hit":
				play_cadence("cadence_rivet_notch_hit")
			elif bool(snap.get("reloading", false)) and win == "spent" and prev_win != "spent":
				play_cadence("cadence_rivet_spent")
		"tap_charge":
			var was_charging := bool(_cadence_prev.get("charging", false))
			var charging := bool(snap.get("charging", false))
			var was_full := was_charging and float(_cadence_prev.get("charge", 0.0)) >= 0.999
			var is_full := charging and float(snap.get("charge", 0.0)) >= 0.999
			if is_full and not was_full:
				play_cadence("cadence_sable_full")
			elif was_charging and not charging and float(snap.get("recover", 0.0)) > 0.0:
				play_cadence("cadence_sable_bolt")
		"lob_snap":
			if win == "open" and prev_win != "open":
				play_cadence("cadence_kest_window")
			elif win == "hit" and prev_win != "hit":
				play_cadence("cadence_kest_snap")
		"beats":
			if win == "open" and prev_win != "open":
				play_cadence("cadence_tarn_window")
			elif win == "hit" and prev_win != "hit":
				play_cadence("cadence_tarn_rend")
		"stamp":
			if win == "open" and prev_win != "open":
				play_cadence("cadence_tally_beat")
			if int(snap.get("stamp_streak", 0)) > int(_cadence_prev.get("stamp_streak", 0)):
				play_cadence("cadence_tally_paid")
		"lock":
			var was_painted := bool(_cadence_prev.get("painted", false))
			var painted := bool(snap.get("painted", false))
			var prev_stage := String(_cadence_prev.get("lock_stage", "idle"))
			var stage := String(snap.get("lock_stage", "idle"))
			if painted and stage == "rail" and not (was_painted and prev_stage == "rail"):
				play_cadence("cadence_cannon_lock")
			elif win == "hit" and prev_win != "hit":
				play_cadence("cadence_cannon_rail")
			elif was_painted and not painted and prev_stage == "barrage" and float(snap.get("recover", 0.0)) > 0.0:
				play_cadence("cadence_cannon_barrage")
		"hold_auto":
			var prev_rhythm := String(_cadence_prev.get("rhythm_state", "idle"))
			var rhythm := String(snap.get("rhythm_state", "idle"))
			var prev_vent := String(_cadence_prev.get("vent_state", "idle"))
			var vent := String(snap.get("vent_state", "idle"))
			if rhythm == "open" and prev_rhythm != "open":
				play_cadence("cadence_patch_bridge_open")
			elif (rhythm == "hit" and prev_rhythm != "hit") \
					or (int(snap.get("combo_count", 0)) > int(_cadence_prev.get("combo_count", 0)) \
					and String(snap.get("last_shot", "")) in ["phase_snap", "short_circuit"]):
				play_cadence("cadence_patch_splice_hit")
			elif vent == "hit" and prev_vent != "hit":
				play_cadence("cadence_patch_vent")
	var seq := int(snap.get("mech_event_seq", 0))
	if bool(snap.get("mechanical_mode", false)) and seq > _mech_event_seen:
		_mech_event_seen = seq
		var ev_kind := String(snap.get("mech_event_kind", ""))
		var profile := WeaponFeelRegistry.profile_for(weapon)
		if profile != null and profile.vent_misfire_sfx_id != "" and SfxBank.has_recipe(profile.vent_misfire_sfx_id):
			if ev_kind in ["fault", "misfire", "vent_hit", "vent_miss"] \
					and not (is_patch_phase and ev_kind == "vent_hit"):
				var vent_sfx: String = profile.vent_misfire_sfx_id
				var vent_pitch := 1.08 if ev_kind == "vent_hit" else (0.92 if ev_kind in ["fault", "misfire"] else 0.85)
				var _vent := play("weapon_mech", -2.0, vent_pitch, "SFX", vent_sfx, 1)
	_cadence_prev = snap


func _wire_rail() -> void:
	var buffs = ctx.get("buffs") if ctx != null else null
	if buffs == null or buffs == _rail_wired_buffs:
		return
	if _rail_wired_buffs != null and is_instance_valid(_rail_wired_buffs):
		if _rail_wired_buffs.has_signal("buff_changed") and _rail_wired_buffs.buff_changed.is_connected(_on_buff_changed):
			_rail_wired_buffs.buff_changed.disconnect(_on_buff_changed)
		if _rail_wired_buffs.has_signal("buff_expired") and _rail_wired_buffs.buff_expired.is_connected(_on_buff_expired):
			_rail_wired_buffs.buff_expired.disconnect(_on_buff_expired)
	_rail_wired_buffs = buffs
	if buffs.has_signal("buff_changed") and not buffs.buff_changed.is_connected(_on_buff_changed):
		buffs.buff_changed.connect(_on_buff_changed)
	if buffs.has_signal("buff_expired") and not buffs.buff_expired.is_connected(_on_buff_expired):
		buffs.buff_expired.connect(_on_buff_expired)
	_sync_rail_ids()


func _sync_rail_ids() -> void:
	_rail_ids.clear()
	var buffs = ctx.get("buffs") if ctx != null else null
	if buffs == null or not buffs.has_method("active_rows"):
		return
	for row in buffs.active_rows():
		var id := String(row.get("id", ""))
		if id != "":
			_rail_ids[id] = true


func _in_play_for_rail() -> bool:
	var flow = ctx.get("flow") if ctx != null else null
	if flow == null or not flow.has_method("in_play"):
		return true
	return bool(flow.in_play())


func _play_rail(kind: String) -> void:
	if sound_ready:
		var gap := int(MixRows.MIN_GAP_MS.get(kind, 0))
		if gap > 0 and _recent_ms(kind) < gap:
			return
	play(kind, 0.0, 1.0, "UI")


func _on_buff_changed() -> void:
	var buffs = ctx.get("buffs") if ctx != null else null
	if buffs == null or not buffs.has_method("active_rows"):
		_rail_ids.clear()
		return
	var now_ids := {}
	for row in buffs.active_rows():
		var id := String(row.get("id", ""))
		if id != "":
			now_ids[id] = true
	if not _in_play_for_rail():
		_rail_ids = now_ids
		return
	var added := false
	for id in now_ids:
		if not _rail_ids.has(id):
			added = true
			break
	_rail_ids = now_ids
	if added:
		_play_rail("rail_rise")


func _on_buff_expired(id: String) -> void:
	if id == "" or not _rail_ids.has(id):
		return
	_rail_ids.erase(id)
	if _in_play_for_rail():
		_play_rail("rail_sink")


func _site_markers() -> Object:
	var parent = get_parent()
	var markers = parent.get("site_markers") if parent != null else null
	if markers != null and markers.has_method("visited_sites"):
		return markers
	return null


func _play_site_flip(site_key: String) -> void:
	if site_key == "" or _visited_sites_seen.has(site_key):
		return
	_visited_sites_seen[site_key] = true
	var flip_kind := "site_flip"
	play(flip_kind, 0.0, 1.0, "UI")


func _tend_site_flips() -> void:
	var markers := _site_markers()
	if markers == null:
		return
	for row in markers.visited_sites():
		var key := String(row.get("key", ""))
		if key != "":
			_play_site_flip(key)


static func parse_voice_args(args: PackedStringArray) -> Dictionary:
	var mode := VOICE_SYNTH
	for arg in args:
		if arg.begins_with("--voice="):
			var raw := arg.substr("--voice=".length()).strip_edges().to_lower()
			mode = VOICE_TTS if raw == VOICE_TTS else VOICE_SYNTH
	return {"mode": mode, "dir": OS.get_environment("SCRAPKEEP_VOICE_DIR").strip_edges()}


func _configure_voice_from_args() -> void:
	var all_args := PackedStringArray()
	all_args.append_array(OS.get_cmdline_args())
	all_args.append_array(OS.get_cmdline_user_args())
	var parsed := parse_voice_args(all_args)
	set_voice_mode(String(parsed["mode"]), String(parsed["dir"]))


func set_voice_mode(mode: String, dir := "") -> void:
	voice_mode = VOICE_TTS if mode.strip_edges().to_lower() == VOICE_TTS else VOICE_SYNTH
	voice_dir = dir.strip_edges()
	_voice_clips.clear()
	_voice_manifest_loaded = false
	if voice_mode != VOICE_TTS:
		SfxBank.set_voice_sidecar(false, {})
		return
	_load_voice_manifest()
	SfxBank.set_voice_sidecar(true, _voice_clips)


func voice_manifest_loaded() -> bool:
	return _voice_manifest_loaded


func voice_clip_for(speaker: String, text: String) -> String:
	if voice_mode != VOICE_TTS or speaker in SfxBank.SYNTH_ONLY_SPEAKERS:
		return ""
	return SfxBank.voice_clip_path(speaker, text)


func _voice_candidate_dirs() -> Array[String]:
	var out: Array[String] = []
	if voice_dir != "":
		out.append(voice_dir)
		return out
	var res_abs := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var repo_abs := res_abs.path_join("../..").simplify_path()
	for sub in VOICE_DEFAULT_SUBPATHS:
		if sub.begins_with("res://") or sub.begins_with("user://"):
			out.append(sub)
		else:
			out.append(repo_abs.path_join(sub))
	return out


func _load_voice_manifest() -> void:
	for base_dir in _voice_candidate_dirs():
		if base_dir == "":
			continue
		var manifest_path := ""
		var clip_root := base_dir
		if base_dir.ends_with(".json") and FileAccess.file_exists(base_dir):
			manifest_path = base_dir
			clip_root = base_dir.get_base_dir()
		elif FileAccess.file_exists(base_dir.path_join("manifest.json")):
			manifest_path = base_dir.path_join("manifest.json")
			clip_root = base_dir
		elif FileAccess.file_exists(base_dir.path_join("voice").path_join("manifest.json")):
			manifest_path = base_dir.path_join("voice").path_join("manifest.json")
			clip_root = base_dir
		elif FileAccess.file_exists(base_dir.get_base_dir().path_join("manifest.json")):
			manifest_path = base_dir.get_base_dir().path_join("manifest.json")
			clip_root = base_dir.get_base_dir()
		if manifest_path == "":
			continue
		var raw := FileAccess.get_file_as_string(manifest_path)
		if raw.strip_edges() == "":
			continue
		var parsed = JSON.parse_string(raw)
		if parsed is Array:
			_ingest_voice_entries(parsed, clip_root, base_dir)
			_voice_manifest_loaded = true
			return
		if parsed is Dictionary:
			_ingest_voice_manifest(parsed, clip_root, base_dir)
			_voice_manifest_loaded = true
			return


func _ingest_voice_entries(items: Array, clip_root: String, base_dir: String) -> void:
	for entry in items:
		if not entry is Dictionary:
			continue
		if bool(entry.get("audition_only", false)):
			continue
		var speaker := String(entry.get("speaker", entry.get("caller", ""))).strip_edges().to_lower()
		var text := String(entry.get("text", entry.get("line", "")))
		var file := String(entry.get("file", entry.get("path", entry.get("wav", ""))))
		_register_voice_clip(speaker, text, file, clip_root, base_dir)


func _ingest_voice_manifest(data: Dictionary, clip_root: String, base_dir: String) -> void:
	for list_key in ["clips", "entries", "lines"]:
		var items = data.get(list_key)
		if items is Array:
			_ingest_voice_entries(items, clip_root, base_dir)
		elif items is Dictionary:
			for k in items:
				var key_s := String(k)
				var val = items[k]
				if val is String and key_s.begins_with(SfxBank.SAY):
					var parts := SfxBank._said(key_s)
					_register_voice_clip(String(parts[0]).to_lower(), String(parts[1]), val, clip_root, base_dir)
				elif val is Dictionary:
					for line_text in val:
						_register_voice_clip(key_s.to_lower(), String(line_text), String(val[line_text]), clip_root, base_dir)
	var speakers = data.get("speakers")
	if speakers is Dictionary:
		for speaker_key in speakers:
			var sp := String(speaker_key).strip_edges().to_lower()
			var lines = speakers[speaker_key]
			if lines is Dictionary:
				for line_text in lines:
					_register_voice_clip(sp, String(line_text), String(lines[line_text]), clip_root, base_dir)


func _register_voice_clip(speaker: String, text: String, file: String, clip_root: String, base_dir: String) -> void:
	if speaker == "" or file == "" or speaker in SfxBank.SYNTH_ONLY_SPEAKERS:
		return
	var resolved := _resolve_voice_file(file, clip_root, base_dir)
	if resolved == "":
		return
	var key_text := "*" if text == "" or text == "*" else text
	_voice_clips["%s|%s" % [speaker, key_text]] = resolved
	if key_text != "*":
		_voice_clips["%s|%s" % [speaker, key_text.strip_edges().to_lower()]] = resolved


static func _resolve_voice_file(file: String, clip_root: String, base_dir: String) -> String:
	if file.is_absolute_path() or file.begins_with("res://") or file.begins_with("user://"):
		return file if FileAccess.file_exists(file) else ""
	for root_dir in [clip_root, clip_root.get_base_dir(), base_dir, base_dir.get_base_dir(), clip_root.path_join("voice")]:
		var root_s := String(root_dir)
		if root_s == "":
			continue
		var candidate := root_s.path_join(file)
		if FileAccess.file_exists(candidate):
			return candidate
	return ""
