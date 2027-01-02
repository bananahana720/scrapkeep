extends RefCounted

const InPieces := preload("res://src/core/in_pieces.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const FrameArrivals := preload("res://src/dev/frame_arrivals.gd")
const GroundTouch := preload("res://src/movement/ground_touch.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const CameraTuning := preload("res://src/movement/camera_tuning.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const Burrower := preload("res://src/combat/burrower.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const CampWishes := preload("res://src/core/camp_wishes.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const Game := preload("res://src/game.gd")
const CoreFlashGuard := preload("res://src/core/flash_guard.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const CharacterSurface := preload("res://src/presentation/character_surface.gd")
const Density := preload("res://src/presentation/density.gd")
const PickQuiet := preload("res://src/ui/pick_quiet.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Makers := preload("res://src/ui/makers.gd")
const Parts := preload("res://src/build/parts.gd")
const WarningBound := preload("res://src/combat/warning_bound.gd")
const Footing := preload("res://src/combat/footing.gd")
const WeatheredBeam := preload("res://src/movement/weathered_beam.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const MineWater := preload("res://src/presentation/mine_water.gd")
const ArenaWakingDress := preload("res://src/presentation/arena_waking_dress.gd")
const DigFx := preload("res://src/presentation/dig_fx.gd")
const ArenaBowlDress := preload("res://src/presentation/arena_bowl_dress.gd")
const MindSurfaces := preload("res://src/presentation/mind_surfaces.gd")
const CaissonFight := preload("res://src/combat/caisson_fight.gd")
const CaissonDeck := preload("res://src/combat/caisson_deck.gd")
const CaissonPool := preload("res://src/combat/caisson_pool.gd")
const CraterLand := preload("res://src/presentation/crater_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const MindHand := preload("res://src/combat/mind_hand.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const RivalView := preload("res://src/combat/rival_view.gd")
const SetPieceModels := preload("res://src/world/set_piece_models.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const MechaMotion := preload("res://src/presentation/mecha_motion.gd")
const WorldFxGrain := preload("res://src/presentation/world_fx/world_fx_grain.gd")
const WorldFxSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")
const WorldFxAnchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const ClassPreview := preload("res://src/ui/class_preview.gd")
const ThreadGuard := preload("res://src/core/thread_guard.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const LitterKits := preload("res://src/presentation/litter_kits.gd")
const ParkScenes := preload("res://src/presentation/park_scenes.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const BallStep := preload("res://src/movement/ball_step.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
const IslandBallast := preload("res://src/combat/island_ballast.gd")
const IslandRope := preload("res://src/combat/island_rope.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")
const WardenWreck := preload("res://src/presentation/warden_wreck.gd")
const PitHoistLook := preload("res://src/combat/pit_hoist_look.gd")
const IconShapes := preload("res://src/core/icon_shapes.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const SettingsPages := preload("res://src/ui/settings_pages.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Synergies := preload("res://src/build/synergies.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EliteAttachmentMaterials := preload("res://src/combat/elite_attachment_materials.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const MachinePaint := preload("res://src/presentation/machine_paint.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const PartShapes := preload("res://src/build/part_shapes.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Palette := preload("res://src/core/palette.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const WaveCross := preload("res://src/world/wave_cross.gd")
const DeathLeavings := preload("res://src/world/death_leavings.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")
const GroundBlot := preload("res://src/combat/ground_blot.gd")
const CampWork := preload("res://src/combat/camp_work.gd")
const SteamPuff := preload("res://src/world/steam_puff.gd")
const WorldFxWord := preload("res://src/presentation/world_fx/world_fx_word.gd")
const Synth := preload("res://src/presentation/synth.gd")
const Footings := preload("res://src/world/park/footings.gd")
const RescueSite := preload("res://src/world/rescue_site.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const PhaseMusic := preload("res://src/presentation/phase_music.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SkillSounds := preload("res://src/presentation/skill_sounds.gd")
const VoiceBank := preload("res://src/presentation/voice_bank.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const HighdraftScenery := preload("res://src/presentation/highdraft_scenery.gd")
const ArenaMindDress := preload("res://src/presentation/arena_mind_dress.gd")
const ArenaWakingMachine := preload("res://src/presentation/arena_waking_machine.gd")
const WeatherAudio := preload("res://src/presentation/weather_audio.gd")
const QuietGun := preload("res://src/presentation/quiet_gun.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const RivetedIron := preload("res://src/presentation/riveted_iron.gd")
const GlassWare := preload("res://src/presentation/glass_ware.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const StageMap := preload("res://src/world/stage_map.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Screens := preload("res://src/ui/screens.gd")
const Arena := preload("res://src/boss/arena.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const GreatBoss := preload("res://src/presentation/great_boss.gd")
const ModelVariants := preload("res://src/presentation/model_variants.gd")
const ModelVariantPaths := preload("res://src/core/model_variant_paths.gd")
const Foreman := preload("res://src/combat/foreman.gd")
const ReactorRelic := preload("res://src/combat/reactor_relic.gd")
const Audio := preload("res://src/presentation/audio.gd")
const AceSequencer := preload("res://src/presentation/ace_sequencer.gd")
const OwnJobs := preload("res://src/core/own_jobs.gd")
const DriverCache := preload("res://src/core/driver_cache.gd")
const WardenMusic := preload("res://src/presentation/warden_music.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const PreviewStage := preload("res://src/ui/preview_stage.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const StopWarning := preload("res://src/presentation/stop_warning.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const EventFamilies := preload("res://src/world/events/families.gd")
const Consumables := preload("res://src/build/consumables.gd")
const RosterDig := preload("res://src/combat/roster_dig.gd")
const Bindings := preload("res://src/core/bindings.gd")
const PocketLibrary := preload("res://src/world/pockets/pocket_library.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const Broken := preload("res://src/world/broken.gd")
const CampKit := preload("res://src/world/camp_kit.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const MusicCredit := preload("res://src/presentation/music_credit.gd")
const Accretion := preload("res://src/build/accretion.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const PairShapes := preload("res://src/build/pair_shapes.gd")
const RamWave := preload("res://src/build/ram_wave.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const EffectStrokes := preload("res://src/combat/effect_strokes.gd")
const ElementField := preload("res://src/build/element_field.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const TallyKit := preload("res://src/combat/tally_kit.gd")
const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const Swatter := preload("res://src/combat/swatter.gd")
const W50_ASSET_HOOKS_PATH := "res://src/presentation/w50_asset_hooks.gd"
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const CampCraftMeshes := preload("res://src/presentation/craft/camp_craft_meshes.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const World23ChunkCraft := preload("res://src/presentation/world23_chunk_craft.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ContactHold := preload("res://src/core/contact_hold.gd")
const Thunder := preload("res://src/core/thunder.gd")
const TornTools := preload("res://src/build/torn_tools.gd")
const ControlsDiagram := preload("res://src/ui/controls_diagram.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const WeakPart := preload("res://src/boss/weak_part.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")
const GlassLance := preload("res://src/combat/actives/glass_lance.gd")
const LiftPulse := preload("res://src/combat/actives/lift_pulse.gd")
const QuakeKnock := preload("res://src/combat/actives/quake_knock.gd")
const ScrapRockets := preload("res://src/combat/actives/scrap_rockets.gd")
const SiloBattery := preload("res://src/combat/actives/silo_battery.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const AllyHuskLook := preload("res://src/presentation/ally_husk_look.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const SteelRope := preload("res://src/world/steel_rope.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const LensWatch := preload("res://src/world/lens_watch.gd")
const Beacon := preload("res://src/core/beacon.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const SmashShow := preload("res://src/world/smash_show.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const DigSurfaces := preload("res://src/presentation/dig_surfaces.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const HungScarf := preload("res://src/world/hung_scarf.gd")
const SiteBeats := preload("res://src/world/events/site_beats.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const Dispatcher := preload("res://src/combat/dispatcher.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ShellRelief := preload("res://src/presentation/shell_relief.gd")
const KillMark := preload("res://src/presentation/kill_mark.gd")
const HitLight := preload("res://src/presentation/hit_light.gd")
const NoMarks := preload("res://src/presentation/no_marks.gd")
const StruckCream := preload("res://src/combat/struck_cream.gd")
const WorldFxKit := preload("res://src/presentation/world_fx/world_fx_kit.gd")
const WorldFxSpecs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const PocketFog := preload("res://src/world/events/pocket_fog.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const Flood := preload("res://src/world/flood.gd")
const FrontRubble := preload("res://src/world/front_rubble.gd")
const Warden := preload("res://src/combat/warden.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const SHIM_EXTENDS := 'extends "res://tools/test_batch_shim.gd"'
const RESET_KEYS := [
	KEY_ESCAPE, KEY_TAB, KEY_BACKTAB, KEY_BACKSPACE, KEY_ENTER, KEY_KP_ENTER,
	KEY_INSERT, KEY_DELETE, KEY_PAUSE, KEY_PRINT, KEY_HOME, KEY_END,
	KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN,
	KEY_SHIFT, KEY_CTRL, KEY_META, KEY_ALT, KEY_CAPSLOCK,
	KEY_SPACE, KEY_COMMA, KEY_MINUS, KEY_PERIOD, KEY_SLASH, KEY_SEMICOLON, KEY_EQUAL,
	KEY_BRACKETLEFT, KEY_BACKSLASH, KEY_BRACKETRIGHT, KEY_QUOTELEFT, KEY_APOSTROPHE,
	KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
	KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
]

var tree: SceneTree
var paths: Array
var index := -1
var started := 0
var worst := 0
var current := ""
var quit_call := RegEx.create_from_string("(?<![\\w.])quit\\(")
var frame_func := RegEx.create_from_string("(?m)(^func |\\bsuper\\.)_(physics_)?process\\(")
var extends_line := RegEx.create_from_string("(?m)^extends\\s+SceneTree\\r?$")
var extends_test := RegEx.create_from_string("(?m)^extends\\s+\"res://(tests/[^\"]+\\.gd)\"")


var physics_ticks := Engine.physics_ticks_per_second
var max_steps := Engine.max_physics_steps_per_frame
var max_fps := Engine.max_fps
var root_size := Vector2i.ZERO
var content_scale_size := Vector2i.ZERO
var content_scale_aspect := Window.CONTENT_SCALE_ASPECT_KEEP
var mouse_mode := Input.MOUSE_MODE_VISIBLE
var smoothing: bool
var jitter_fix: float
var buses: AudioBusLayout


func _init(owner: SceneTree, list: Array) -> void:
	tree = owner
	paths = list
	root_size = tree.root.size
	content_scale_size = tree.root.content_scale_size
	content_scale_aspect = tree.root.content_scale_aspect
	mouse_mode = Input.mouse_mode
	smoothing = tree.physics_interpolation
	jitter_fix = Engine.physics_jitter_fix
	buses = AudioServer.generate_bus_layout()


func finish(code: int) -> void:
	_close.call_deferred(code)


# Godot's SceneTree::process() emits process_frame and flushes deferred calls before sending
# NOTIFICATION_PROCESS to child nodes and before process_tweens() removes killed tweens. A
func _close(code: int) -> void:
	_reset()
	print("BATCH END %s exit=%d ms=%d" % [current, code, Time.get_ticks_msec() - started])
	worst = maxi(worst, code)
	_hang_up()
	tree.set_script(null)
	_schedule_next(next)


# What the test itself listens with on the tree would outlive its script.
func _hang_up() -> void:
	for row in tree.get_signal_list():
		for link in tree.get_signal_connection_list(row["name"]):
			var heard: Callable = link["callable"]
			if heard.get_object() == tree:
				tree.disconnect(row["name"], heard)


func _schedule_next(callback: Callable) -> void:
	tree.root.add_child(_NextGate.new(tree, callback))


# A game lets go of the sound buses and the keys only when the test's script is gone, so they go back after that.
func reset_engine() -> void:
	AudioServer.set_bus_layout(buses)
	InputMap.load_from_project_settings()


func next() -> void:
	reset_engine()
	index += 1
	if index >= paths.size():
		tree.set_script(null)
		print("BATCH DONE %d tests" % paths.size())
		tree.quit(worst)
		return
	current = paths[index]
	var rel := current.trim_prefix("res://")
	print("BATCH START %s" % current)
	started = Time.get_ticks_msec()
	if not FileAccess.file_exists("res://" + rel):
		print("ERROR: missing batch test: %s" % current)
		finish(70)
		return
	var script: GDScript = load(fit(rel))
	if script == null or not script.can_instantiate():
		finish(70)
		return
	tree.set_script(script)
	if tree.has_method("_initialize"):
		tree.call("_initialize")


# Where the text of a test stands as it runs in a shared start. What it extends is fitted too. Each turn has files of its
# own, so nothing that one test kept in a static variable is there for the next, and a test that asks for its own name
# gets it.
func fit(rel: String) -> String:
	var text := extends_line.sub(FileAccess.get_file_as_string("res://" + rel), SHIM_EXTENDS, false)
	text = frame_func.sub(quit_call.sub(text, "_batch_quit(", true), "$1_batch_$2process(", true)
	var parent := extends_test.search(text)
	if parent != null:
		text = text.replace(parent.get_string(), 'extends "%s"' % fit(parent.get_string(1)))
	var copy := "user://shared_start/%d/%s" % [index, rel]
	@warning_ignore("return_value_discarded")
	DirAccess.make_dir_recursive_absolute(copy.get_base_dir())
	var file := FileAccess.open(copy, FileAccess.WRITE)
	@warning_ignore("return_value_discarded")
	file.store_string(text)
	file.close()
	return copy


func _reset() -> void:
	for tw in tree.get_processed_tweens():
		tw.kill()
	for child in tree.root.get_children():
		child.free()
	for tw in tree.get_processed_tweens():
		tw.kill()
	tree.paused = false
	if tree.root.size != root_size:
		tree.root.size = root_size
	if tree.root.content_scale_size != content_scale_size:
		tree.root.content_scale_size = content_scale_size
	if tree.root.content_scale_aspect != content_scale_aspect:
		tree.root.content_scale_aspect = content_scale_aspect
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = physics_ticks
	Engine.max_physics_steps_per_frame = max_steps
	Engine.max_fps = max_fps
	Engine.physics_jitter_fix = jitter_fix
	if tree.physics_interpolation != smoothing:
		tree.physics_interpolation = smoothing
	GroundTouch.reset_for_tests()
	MachinePaint.reset_for_tests()
	CraftBall.reset_for_tests()
	CameraTuning.reset_for_tests()
	FeelTuning.reset_for_tests()
	FrameArrivals.reset_for_tests()
	InPieces.reset_for_tests()
	TroughTimber.reset_for_tests()
	DriverCache.reset_for_tests()
	FarLand.reset_for_tests()
	ParkDefs.reset()
	ChallengeDials.reset()
	BuffLedger.reset_for_tests()
	HordeCover.reset_for_tests()
	Burrower.reset_for_tests()
	CampWishes.reset_for_tests()
	WeaponFeelRegistry.reset_for_tests()
	Game.set_motion_statics(false)
	CoreFlashGuard.reset_for_tests()
	FlashGuard.on = false
	Bolts.reduce_flashes = false
	GraphicsPreset.reset_for_tests()
	CharacterSurface.reset_for_tests()
	Density.reset_for_tests()
	PickQuiet.reset_for_tests()
	UiFonts.reset_for_tests()
	UiDraw.reset_for_tests()
	InstrumentKit.reset_for_tests()
	ToolFace.reset_for_tests()
	ShellRelief.reset_for_tests()
	Makers.reset_for_tests()
	Parts.reset_for_tests()
	WarningBound.reset_for_tests()
	Footing.test_climbs_anything = false
	GroundLight.reset_for_tests()
	StopWarning.reset_for_tests()
	DigScenery.reset_for_tests()
	MineWater.reset_for_tests()
	CaissonPool.reset_for_tests()
	ArenaWakingDress.reset_for_tests()
	ArenaWakingMachine.reset_for_tests()
	DigFx.reset_for_tests()
	ArenaBowlDress.reset_for_tests()
	CaissonFight.reset_for_tests()
	CaissonDeck.reset_for_tests()
	CraterLand.reset_for_tests()
	EndingPlaces.reset_for_tests()
	Requisition.reset_for_tests()
	MindDress.reset_for_tests()
	WeatheredBeam.reset_for_tests()
	MindSurfaces.reset_for_tests()
	MindHand.reset_for_tests()
	SpillwayScenery.reset_for_tests()
	PackPressure.reset_for_tests()
	RivalView.reset_for_tests()
	SetPieceModels.reset_for_tests()
	Cosmetics.reset_for_tests()
	MechaMotion.reset_for_tests()
	WeatherAudio.reset_for_tests()
	WorldFxGrain.reset_for_tests()
	WorldFxSound.reset_for_tests()
	WorldFxAnchor.reset_for_tests()
	ClassPreview.reset_for_tests()
	ThreadGuard.reset_for_tests()
	PlayerFx.reset_for_tests()
	OwnFx.reset_for_tests()
	GreatBoss.reset_for_tests()
	ModelVariants.reset_for_tests()
	ModelVariantPaths.reset_for_tests()
	Foreman.reset_for_tests()
	ReactorRelic.reset_for_tests()
	ParkProps.reset_for_tests()
	Threat.reset_for_tests()
	Projectile.reset_for_tests()
	Palette.reset_for_tests()
	IconShapes.reset_for_tests()
	ShiftVariants.reset_for_tests()
	SteamPuff.reset_for_tests()
	Broken.reset_for_tests()
	ModelKit.reset_for_tests()
	CampKit.reset_for_tests()
	WishThing.reset_for_tests()
	Synergies.reset_for_tests()
	SimClock.reset_for_tests()
	BallStep.reset_for_tests()
	PaintKeep.reset_for_tests()
	BodyPixels.reset_for_tests()
	WardenIron.reset_for_tests()
	IslandBallast.reset_for_tests()
	IslandRope.reset_for_tests()
	WardenWreck.reset_for_tests()
	PitHoistLook.reset_for_tests()
	RadioTakes.reset_for_tests()
	MusicCredit.reset_for_tests()
	WardenMusic.reset_for_tests()
	Accretion.reset_for_tests()
	PairSeat._reset()
	PairShapes._reset()
	RamWave._reset()
	PanelShell.reset_for_tests()
	ElementField.reset_for_tests()
	EffectStrokes.reset_for_tests()
	SectorCarver.reset_for_tests()
	EnemyModelKit.reset_for_tests()
	TallyKit.reset_for_tests()
	KilnStuff.reset_for_tests()
	StakeDevices.reset_for_tests()
	HazardHits.reset_for_tests()
	WorldSurface.reset()
	RivetedIron.reset()
	GlassWare.reset()
	ParkTerrain.reset_for_tests()
	GroundSquares.reset_for_tests()
	StageMap.reset_for_tests()
	Terrain.reset_for_tests()
	Screens.reset_for_tests()
	ArenaMindDress.reset_for_tests()
	HighdraftScenery.reset_for_tests()
	SteelRope.reset_for_tests()
	HoopFade.reset_for_tests()
	LensWatch.reset_for_tests()
	Arena.reset_for_tests()
	UpgradeTree.reset_for_tests()
	Harmony.reset_for_tests()
	ScrapField.reset_for_tests()
	Audio.reset_for_tests()
	AceSequencer.reset_for_tests()
	OwnJobs.reset_for_tests()
	InkOutline.reset_for_tests()
	PreviewStage.reset_for_tests()
	AttackBudget.reset_ally(tree)
	Rogue._reset()
	BackgroundLoads._reset()
	LayeredTextures._reset()
	MusicBeat._reset()
	AttackBudget._reset()
	LandingBook._reset()
	WaitingPlaces._reset()
	SideStep.reset_for_tests()
	EventFamilies.Natural.release_plans()
	Consumables.reset_for_tests()
	RosterDig.reset_drain()
	Bindings.reset_for_tests()
	PocketLibrary.reset_for_tests()
	WorldLook.reset_for_tests()
	Rubble.reset_for_tests()
	if ResourceLoader.exists(W50_ASSET_HOOKS_PATH):
		var hooks := load(W50_ASSET_HOOKS_PATH)
		if hooks != null:
			if hooks.has_method("reset_for_tests"):
				hooks.reset_for_tests()
			elif hooks.has_method("_reset"):
				hooks._reset()
	CraftPropMeshes.reset_for_tests()
	EnemyBossCraft.reset_for_tests()
	BossModel.reset_for_tests()
	CampCraftMeshes.reset_for_tests()
	ParkRecipes._reset()
	World23ChunkCraft._reset()
	DeathLeavings._reset()
	IsleRig._reset()
	GroundBlot._reset()
	CampWork._reset()
	Enemy.reset_for_tests()
	ImpactLook.reset_for_tests()
	WaveCross.reset_for_tests()
	MotionPrefs.reset_for_tests()
	ContactHold.reset_for_tests()
	Thunder.reset_for_tests()
	TornTools.reset_for_tests()
	UiTokens.reduced_motion = false
	ControlsDiagram.CONTROLS = ControlsDiagram.controls()
	_clear_dir("user://test-%d" % OS.get_process_id())
	Glyphs.reset_for_tests()
	Keycap.witness = Callable()
	SettingsPages.last_page = 0
	StageLocks.active = true
	EnemyMotion.headless_idle = false
	EnemyClips.reset_for_tests()
	MachineBody.reset_for_tests()
	WornPaint.reset_for_tests()
	PartShapes.reset_for_tests()
	LoosePaint.reset_for_tests()
	WeakPart.reset_for_tests()
	CuttingTorch.reset_for_tests()
	GlassLance.reset_for_tests()
	LiftPulse.reset_for_tests()
	QuakeKnock.reset_for_tests()
	ScrapRockets.reset_for_tests()
	SiloBattery.reset_for_tests()
	Sticky.reset_for_tests()
	AllyHuskLook.reset_for_tests()
	Contraptions.reset_for_tests()
	Beacon.reset_for_tests()
	EnemyCampBodies.reset_for_tests()
	Stoplogs.reset_for_tests()
	SmashShow.reset_for_tests()
	PieceSurfaces.reset_for_tests()
	DigSurfaces.reset_for_tests()
	CampSurfaces.reset_for_tests()
	HungScarf.reset_for_tests()
	SiteBeats.reset_for_tests()
	TroughCourse.reset_for_tests()
	SecretFronts.reset_for_tests()
	Dispatcher.reset_for_tests()
	Chaser.reset_for_tests()
	BakeWarm.reset_for_tests()
	HeroAssets.reset_for_tests()
	KillMark.reset_for_tests()
	HitLight.reset_for_tests()
	NoMarks.reset_for_tests()
	StruckCream.reset_for_tests()
	WorldFxKit.reset_for_tests()
	WorldFxSpecs.reset_for_tests()
	AmbientKinds.reset_for_tests()
	Enemy.rim_color = Palette.ARC
	WorldFx.current = null
	WorldFxWord.quiet(false)
	Synth.score_transpose = 0
	Synth.reset_score_ctx()
	Synth.made_on_game_thread = 0
	SkillSounds.reset_for_tests()
	SfxBank.reset_for_tests()
	VoiceBank.reset_for_tests()
	Footings.plant_ignore_lines = false
	RescueSite.model_path = RescueSite.MODEL
	RescueSite.scarf_path = RescueSite.SCARF
	MusicRows.stem_dir = ""
	MusicRows.stand_in_dir = ""
	PhaseMusic.reset_for_tests()
	HighdraftFx.shader_dir = HighdraftFx.SHADER_DIR
	HighdraftFx.reset_for_tests()
	PocketFog.reset_for_tests()
	CaveIns.reset_for_tests()
	Flood.reset_for_tests()
	FrontRubble.reset_for_tests()
	Warden.reset_for_tests()
	FlourishPlayer.reduced_motion = false
	QuietGun.housing_path = QuietGun.HOUSING
	Swatter.parts_override = []
	LitterKits.reset_cache()
	ParkScenes.reset_cache()
	EliteAttachmentMaterials.reset_for_tests()
	_reset_input()


func _reset_input() -> void:
	var keys := {}
	for code in RESET_KEYS:
		keys[code] = true
	for code in range(KEY_0, KEY_9 + 1):
		keys[code] = true
	for code in range(KEY_A, KEY_Z + 1):
		keys[code] = true
	for action in InputMap.get_actions():
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				if ev.keycode != KEY_NONE:
					keys[ev.keycode] = true
				if ev.physical_keycode != KEY_NONE:
					keys[ev.physical_keycode] = true
	for code in keys:
		if Input.is_key_pressed(code) or Input.is_physical_key_pressed(code) or Input.is_key_label_pressed(code):
			var key := InputEventKey.new()
			key.keycode = code
			key.physical_keycode = code
			key.key_label = code
			key.pressed = false
			Input.parse_input_event(key)
	for btn in range(MOUSE_BUTTON_LEFT, MOUSE_BUTTON_XBUTTON2 + 1):
		if Input.is_mouse_button_pressed(btn):
			var click := InputEventMouseButton.new()
			click.button_index = btn
			click.pressed = false
			Input.parse_input_event(click)
	var devices := {0: true}
	for device in Input.get_connected_joypads():
		devices[device] = true
	for device in devices:
		for btn in range(JOY_BUTTON_SDL_MAX):
			if Input.is_joy_button_pressed(device, btn):
				var pad := InputEventJoypadButton.new()
				pad.device = device
				pad.button_index = btn
				pad.pressed = false
				Input.parse_input_event(pad)
		for axis in range(JOY_AXIS_MAX):
			if absf(Input.get_joy_axis(device, axis)) > 0.001:
				var motion := InputEventJoypadMotion.new()
				motion.device = device
				motion.axis = axis
				motion.axis_value = 0.0
				Input.parse_input_event(motion)
	for action in InputMap.get_actions():
		Input.action_release(action)
	Input.mouse_mode = mouse_mode
	Input.flush_buffered_events()


static func _clear_dir(path: String) -> void:
	assert(path.begins_with("user://test-") and not path.contains(".."), "refusing to clear outside user://test-*")
	if not path.begins_with("user://test-") or path.contains(".."):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	for folder in dir.get_directories():
		_clear_dir(path.path_join(folder))
		dir.remove(folder)


class _NextGate extends Node:
	var _tree: SceneTree
	var _done: Callable

	func _init(owner: SceneTree, callback: Callable) -> void:
		_tree = owner
		_done = callback

	func _process(_delta: float) -> void:
		if not _tree.get_processed_tweens().is_empty():
			return
		set_process(false)
		get_parent().remove_child(self)
		queue_free()
		_tree.physics_frame.connect(_fire.bind(_tree, _done), CONNECT_ONE_SHOT)

	static func _fire(owner: SceneTree, callback: Callable) -> void:
		callback.call()
		if owner.has_method("_physics_process"):
			owner.call("_physics_process", Engine.time_scale / maxf(1.0, float(Engine.physics_ticks_per_second)))
