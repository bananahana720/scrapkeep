extends Node

const Audio := preload("res://src/presentation/audio.gd")
const GreatShow := preload("res://src/presentation/great_show.gd")
const PrizeView := preload("res://src/presentation/prize_view.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const Juice := preload("res://src/presentation/juice.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const DullHit := preload("res://src/presentation/dull_hit.gd")
const CodexBanner := preload("res://src/presentation/codex_banner.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const GrappleRig := preload("res://src/presentation/grapple_rig.gd")
const StatusMarks := preload("res://src/presentation/status_marks.gd")
const ArmourMarks := preload("res://src/presentation/armour_marks.gd")
const WarningLamps := preload("res://src/presentation/warning_lamps.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const LensIndoors := preload("res://src/presentation/lens_indoors.gd")
const LunchTin := preload("res://src/presentation/lunch_tin.gd")
const CompanionBody := preload("res://src/presentation/companion_body.gd")
const BallBreak := preload("res://src/presentation/ball_break.gd")
const TitleStage := preload("res://src/presentation/title_stage.gd")
const RewardCeremony := preload("res://src/presentation/reward_ceremony.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const SpillwayStory := preload("res://src/presentation/spillway_story.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FlourishCues := preload("res://src/presentation/flourish_cues.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const PipeLook := preload("res://src/presentation/pipe_look.gd")
const WindowLamps := preload("res://src/presentation/window_lamps.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const AmbientLife := preload("res://src/presentation/ambient_life.gd")
const Neighbours := preload("res://src/presentation/neighbours.gd")
const BrindleAtWork := preload("res://src/presentation/brindle_at_work.gd")
const WorkMachines := preload("res://src/presentation/work_machines.gd")
const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const StoneMarks := preload("res://src/presentation/stone_marks.gd")
const HeavyKnock := preload("res://src/presentation/heavy_knock.gd")
const TraceSight := preload("res://src/presentation/trace_sight.gd")
const TraceThings := preload("res://src/presentation/trace_things.gd")
const SiteMarkers := preload("res://src/presentation/site_markers.gd")
const ConduitCable := preload("res://src/presentation/conduit_cable.gd")
const Parts := preload("res://src/build/parts.gd")
const Hunts := preload("res://src/build/hunts.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Daylight := preload("res://src/presentation/daylight.gd")
const PanelFx := preload("res://src/presentation/panel_fx.gd")
const TubeSound := preload("res://src/presentation/tube_sound.gd")
const FallView := preload("res://src/presentation/fall_view.gd")
const W50AssetHooks := preload("res://src/presentation/w50_asset_hooks.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const WorldFxAnchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const PitHoistLook := preload("res://src/combat/pit_hoist_look.gd")
const DestructibleVisuals := preload("res://src/presentation/destructible_visuals.gd")
const SiteBeats := preload("res://src/world/events/site_beats.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const TroughFlood := preload("res://src/presentation/trough_flood.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const DestructibleKit := preload("res://src/presentation/destructible_kit.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const BeatShake := preload("res://src/presentation/beat_shake.gd")
const LensPostFX := preload("res://src/presentation/lens_post_fx.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Worlds := preload("res://src/core/worlds.gd")


var _cliff_cut := Vector4.ZERO
var _cliff_bank := Vector3.ZERO
var _cliff_ground: Texture2D
var _ground_pass := 0.0
var _rib_pass := 0.0
var _indoors := LensIndoors.new()
var _last_eye := Vector3.INF
var ctx
var audio
var juice
var vfx
var machine_fx
var player_fx
var line_view
var dull_hit
var grapple_rig
var ball_break: BallBreak
var status_marks
var armour_marks
var warning_lamps
var banner
var hero_assets
var ceremony
var panel_fx
var flourish
var spillway_story
var flourish_cues
var lens_post: LensPostFX
var set_dressing: Node3D
var park_props: Node3D
var ambient_life: Node3D
var neighbours: Node3D
var stone_marks: StoneMarks
var heavy_knock: HeavyKnock
var brindle_at_work: Node3D
var work_machines: Node3D
var site_markers: Node3D
var conduit_cable: Node3D
var w50_assets: Node3D
var title_stage: Node
var _building_title := false
var ui_hidden := false
var auto_banner := true
var _dismiss_wired := {}
var _impulse_wired := {}
var _lens_wired := {}
var _windup_states := {}
var _phase_windups := {}
# Every wind-up that is shown: its sign, what attack_warning() returned for its sound, and whether that ends with the blow.
var _windups_shown := {}
const BANNER_SCREENS := ["title", "class_select", "summary", "dead", "victory"]
const SET_KEY := "set:"
const PILOT_IMPULSE_EVENTS := ["player_hit", "shot_fired", "boss_defeated"]
# Loaded when the hole is opened: it brings the far land, and none of that belongs at the title.
const CRATER_SCENERY := "res://src/presentation/crater_scenery.gd"


func dress_hole(crater: Node3D) -> void:
	var environment: Environment = ctx.terrain.environment if ctx.terrain != null else null
	if environment != null:
		load(CRATER_SCENERY).dress(crater, environment, ctx.player)


# The very old hole's evening light, held while the ride's node is up.
func light_hole(ride: Node, on: bool) -> void:
	var environment: Environment = ctx.terrain.environment if ctx.terrain != null else null
	if environment == null:
		return
	if on:
		GraphicsPreset.enter_world(ride, environment, WorldLook.HOLE, "hole")
		load(CRATER_SCENERY).take_surface(ride)
		if is_instance_valid(lens_post):
			lens_post.apply_world_look(WorldLook.HOLE)
	else:
		GraphicsPreset.clear_lighting(environment, "hole")


func setup(ctx_ref, staged := false) -> void:
	ctx = ctx_ref
	name = "Presentation"
	process_priority = 90
	lens_post = LensPostFX.new()
	add_child(lens_post)
	lens_post.set_preset(GraphicsPreset.current)
	lens_post.apply_world_look(WorldLook.ROWS[1])
	audio = Audio.new()
	add_child(audio)
	audio.setup(ctx)
	var tube_sound := TubeSound.new()
	add_child(tube_sound)
	tube_sound.setup(ctx.player, audio)
	var fall_view := FallView.new()
	add_child(fall_view)
	fall_view.setup(ctx.flow.fall, ctx.player, audio, ctx.root)
	ctx.events.stage_entered.connect(fall_view.prepare.unbind(2))
	juice = Juice.new()
	add_child(juice)
	juice.setup(ctx)
	if staged:
		await get_tree().process_frame
	vfx = Vfx.new()
	add_child(vfx)
	await vfx.setup(ctx, staged)
	if staged:
		await get_tree().process_frame
	EnemyCampBodies.set_surface_applier(CampSurfaces.apply_to_node)
	EnemyCampBodies.set_damage_applier(CampSurfaces.darken_node)
	PieceSurfaces.set_material_for(_piece_material)
	Stoplogs.set_foam_maker(WorldFxAnchor.make.bind("spill_flood"))
	PieceSurfaces.set_visual_builder(DestructibleVisuals.build)
	TroughCourse.set_flood_view(Callable(TroughFlood, "new"))
	TroughCourse.set_timber_view(Callable(TroughTimber, "new"))
	EnemyCampBodies.set_rock_applier(CampSurfaces.dress_rock)
	PitHoistLook.set_park_rock(WorldSurface.rock)
	SiteBeats.set_rock_mesh_fn(DestructibleKit.shard_mesh)
	CampSurfaces.prewarm(1)
	if staged:
		await get_tree().process_frame
	if ctx.events != null and ctx.events.has_signal("stage_entered"):
		ctx.events.stage_entered.connect(func(stage: int, _retry: bool) -> void:
			var w := int(ctx.stages.world_of(stage)) if ctx.stages != null and ctx.stages.has_method("world_of") else 1
			CampSurfaces.prewarm(w)
			_sync_lens_stage_look(stage, w)
			# Whatever park this is, it stands now, with the plates or without them.
			drop_raised.call_deferred())
	if ctx.events != null and ctx.events.has_signal("boss_arena_entered") and not ctx.events.is_connected("boss_arena_entered", _on_lens_arena_entered):
		ctx.events.connect("boss_arena_entered", _on_lens_arena_entered)
	if ctx.events != null and ctx.events.has_signal("stage_entered"):
		var heat_view := HeatView.new()
		add_child(heat_view)
		ctx.events.heat_laid.connect(func(works: Node3D) -> void: heat_view.show_works(ctx.player, works))
		ctx.events.great_ball_rolls.connect(func(ball: Node3D) -> void:
			var show := GreatShow.new()
			ball.add_child(show)
			show.setup(ctx.player, ctx.camera, audio)
			show.follow(ball)
			ball.flattened.connect(show.flattened))
		ctx.events.prizes_hung.connect(func(prizes: Node3D) -> void:
			var show := PrizeView.new()
			prizes.add_child(show)
			show.show_prizes(prizes, audio))
	machine_fx = MachineFx.new()
	add_child(machine_fx)
	machine_fx.setup(ctx)
	machine_fx.kill_mark = vfx.kill_mark
	if staged:
		await get_tree().process_frame
	player_fx = PlayerFx.new()
	add_child(player_fx)
	await player_fx.setup(ctx, vfx, staged)
	if staged:
		await get_tree().process_frame
	audio.hit_on_beat.connect(player_fx.on_beat_hit)
	line_view = LineView.new()
	add_child(line_view)
	if ctx.camera != null and ctx.camera.cam != null:
		line_view.setup(ctx.player, ctx.camera.cam, ctx.events, ctx.spawner.relic_swaps.active_vfx_snapshot().chords)
	juice.audio = audio
	juice.vfx = vfx
	dull_hit = DullHit.new()
	add_child(dull_hit)
	dull_hit.setup(ctx, juice)
	if staged:
		await get_tree().process_frame
	status_marks = StatusMarks.new()
	add_child(status_marks)
	status_marks.setup(ctx, vfx)
	armour_marks = ArmourMarks.new()
	add_child(armour_marks)
	armour_marks.setup(ctx)
	warning_lamps = WarningLamps.new()
	add_child(warning_lamps)
	warning_lamps.setup(ctx)
	if staged:
		await get_tree().process_frame
	hero_assets = HeroAssets.new()
	add_child(hero_assets)
	hero_assets.setup(ctx)
	if ctx.lunch != null:
		LunchTin.new().setup(ctx.lunch, ctx.player.pod_mount())
	if staged:
		await get_tree().process_frame
	grapple_rig = GrappleRig.new()
	add_child(grapple_rig)
	grapple_rig.setup(ctx, hero_assets, line_view)
	var companion_body := CompanionBody.new()
	add_child(companion_body)
	companion_body.setup(ctx)
	ball_break = BallBreak.new()
	add_child(ball_break)
	ball_break.setup(ctx)
	if staged:
		await get_tree().process_frame
	# A quick player may have left the deck before its models even loaded.
	if ctx.flow.state_name() == "class_select" and (staged or ctx.root.play_pending()):
		if ctx.root.first_start():
			var warm := ctx.root.get_node_or_null("BakeWarm") as Node
			if warm != null:
				warm.prepare_first_park()
	else:
		await prepare_title(staged)
	var layer := CanvasLayer.new()
	layer.name = "CodexBannerLayer"
	layer.layer = 40
	add_child(layer)
	banner = CodexBanner.new()
	layer.add_child(banner)
	banner.came_up.connect(_on_banner_up)
	banner.clue_of = func(id: String) -> String: return String(_codex_entry(id).get("clue", ""))
	var codex = ctx.get("codex")
	if ctx.tuning != null and ctx.tuning.option(Tuning.DISCOVERY_KEY) == "cards" and codex != null:
		banner.cards = true
		banner.storage_dir = codex.storage_dir
	ceremony = RewardCeremony.new()
	add_child(ceremony)
	ceremony.setup(ctx, audio, juice, vfx)
	add_to_group(ScreenCards.GROUP)
	ceremony.carded.connect(func(part_id: String): banner.mark_seen(RewardCeremony.FIND_CARD + part_id))
	panel_fx = PanelFx.new()
	add_child(panel_fx)
	panel_fx.setup(ctx, audio, vfx)
	flourish = FlourishPlayer.new()
	add_child(flourish)
	flourish.setup(ctx)
	ceremony.rout_stamp_visible = func() -> bool: return flourish.holding_rout() or "stamp" in flourish.live_kinds()
	spillway_story = SpillwayStory.new()
	add_child(spillway_story)
	spillway_story.setup(ctx, flourish)
	flourish_cues = FlourishCues.new()
	flourish_cues.crash_spray = vfx.impact_spray.bind(1.12)
	flourish_cues.reward_pending = ceremony.pending
	add_child(flourish_cues)
	flourish_cues.setup(ctx, flourish)
	site_markers = SiteMarkers.new()
	add_child(site_markers)
	site_markers.setup(ctx)
	GroundTraces.hook(ctx.terrain)
	var trace_sight := TraceSight.new()
	add_child(trace_sight)
	trace_sight.setup(ctx)
	var trace_things := TraceThings.new()
	add_child(trace_things)
	trace_things.setup(ctx)
	trace_things.prop_kicked.connect(juice.on_prop_kicked)
	conduit_cable = ConduitCable.new()
	add_child(conduit_cable)
	conduit_cable.setup(ctx, site_markers)
	w50_assets = W50AssetHooks.new()
	add_child(w50_assets)
	w50_assets.setup(ctx)
	var beat_shake := BeatShake.new()
	add_child(beat_shake)
	beat_shake.setup(ctx, audio, vfx, func(): return park_props if is_instance_valid(park_props) else null)
	wire_optional()
	GraphicsPreset.register_dressing_host(self)
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		_read_windups(enemy)
	add_child(WindowLamps.new())
	for works in get_tree().get_nodes_in_group(PipeWorks.GROUP):
		PipeLook.dress(works, works.plan()[0], works.plan()[1])


# A room with a light of its own stands in the park.
func has_lit_room() -> bool:
	return not get_tree().get_nodes_in_group(PipeLook.ROOM_GROUP).is_empty()


# A card for this part is up or in line, so nothing else needs to name it.
func has_find_card(part_id: String) -> bool:
	return ceremony != null and ceremony.has_card(part_id) or banner.has_queued(RewardCeremony.FIND_CARD + part_id)


# The find's card or the trophy, and the codex card beside the play.
func card_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if ceremony != null and not ceremony.view.card.is_empty():
		var screen: Vector2 = ceremony.view.get_viewport_rect().size
		# The trophy takes the whole screen.
		out.append(Rect2(Vector2.ZERO, screen) if ceremony.active() else Rect2(ceremony.view.card_rest(screen), ceremony.view.CARD))
	if banner != null and banner.showing():
		out.append(banner.get_global_rect())
	return out


# A name card for this fight is up or in line: the Warden's reveal, or the boss's arrival.
func introducing(warden: bool) -> bool:
	if flourish == null:
		return false
	var suffix := "_reveal" if warden else "_arrival"
	var ids: Array = flourish.queued()
	ids.append(flourish.id)
	return ids.any(func(id): return String(id).ends_with(suffix))


func reading() -> bool:
	return flourish != null and flourish.reading()


func close_up() -> bool:
	return flourish != null and flourish.close_up()


func names_boss() -> bool:
	return flourish_cues != null and flourish_cues.names_boss()


func _process(_delta: float) -> void:
	var previous := _cliff_cut
	_cliff_cut = Vector4.ZERO
	if ctx != null and ctx.camera != null and ctx.flow != null and (ctx.flow.in_play() or ctx.flow.roams()):
		var stage: bool = ctx.flow.in_stage()
		ctx.camera.frame_pod(ctx.terrain.floor_height if stage else Callable(), _cut_rock, _last_eye)
		ctx.camera.stay_in_channel()
		_last_eye = ctx.camera.cam.global_position - ctx.player.shown_position() if stage and ctx.camera.cam.current else Vector3.INF
	else:
		_last_eye = Vector3.INF
	if _last_eye.is_finite():
		_indoors.update(ctx.camera.get_world_3d().direct_space_state, ctx.camera.cam.global_position, ctx.player.shown_position(), _delta)
	else:
		_indoors.show_all()
	var passes: float = ctx.camera.passes_ground() if ctx != null and ctx.camera != null and _last_eye.is_finite() else 0.0
	if passes != _ground_pass:
		_ground_pass = passes
		RenderingServer.global_shader_parameter_set(&"chase_pass", passes)
	var rib: float = ctx.camera.passes_rib() if ctx != null and ctx.camera != null and _last_eye.is_finite() else 0.0
	if rib != _rib_pass:
		_rib_pass = rib
		RenderingServer.global_shader_parameter_set(&"rib_pass", rib)
	if previous != _cliff_cut:
		RenderingServer.global_shader_parameter_set(&"cliff_cut", _cliff_cut)
	var bank := _bank_ahead() if _cliff_cut.w > 0.0 else Vector3.ZERO
	if bank != _cliff_bank:
		_cliff_bank = bank
		RenderingServer.global_shader_parameter_set(&"cliff_bank", bank)
	if is_instance_valid(lens_post):
		var speed_frac := 0.0
		if ctx != null and ctx.flow != null and (ctx.flow.in_play() or ctx.flow.roams()) and ctx.player != null and ctx.player.state != null and ctx.tuning != null:
			speed_frac = SpeedTier.fraction(ctx.player.state.velocity.length(), ctx.tuning.f("cruise"))
		lens_post.set_speed_fraction(speed_frac)


# What the shaders last got as cliff_cut. A running game cannot read a global shader value back.
func cliff_cut() -> Vector4:
	return _cliff_cut


func _cut_rock(eye: Vector3, ball: Vector3, depth: float) -> void:
	# Near-plane corners can be behind the face while the lens centre
	# is still clear. Fade in across the probe radius on blocked arcs.
	if depth > -0.3:
		_cliff_cut = Vector4(eye.x, maxf(eye.y - ball.y + Tuning.RADIUS, 0.5), eye.z, smoothstep(-0.3, -0.05, depth))


# The lens's height, the height just over the ground there (deep in a wall any lower one), and how far what lies behind its
# bank is stone.
func _bank_ahead() -> Vector3:
	var stone: float = ctx.camera.stone_behind()
	var park = ctx.terrain.park_ground(ctx.terrain.stage) if stone > 0.0 else null
	if park == null:
		return Vector3.ZERO
	if park.heights_picture != _cliff_ground:
		_cliff_ground = park.heights_picture
		RenderingServer.global_shader_parameter_set(&"cliff_heights", _cliff_ground)
	var eye: Vector3 = ctx.camera.cam.global_position
	var ground: float = ctx.terrain.floor_height(eye.x, eye.z)
	return Vector3(eye.y, eye.y - 1.0 if ctx.camera.stands_in_wall() else maxf(eye.y, ground + ctx.camera.CAM_FLOOR_CLEARANCE), stone)


func _exit_tree() -> void:
	_indoors.show_all()
	if _ground_pass > 0.0:
		RenderingServer.global_shader_parameter_set(&"chase_pass", 0.0)
	if _rib_pass > 0.0:
		RenderingServer.global_shader_parameter_set(&"rib_pass", 0.0)
	if _cliff_cut.w > 0.0:
		RenderingServer.global_shader_parameter_set(&"cliff_cut", Vector4.ZERO)
	if _cliff_bank.z > 0.0:
		RenderingServer.global_shader_parameter_set(&"cliff_bank", Vector3.ZERO)
	if _cliff_ground != null:
		RenderingServer.global_shader_parameter_set(&"cliff_heights", null)
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	drop_raised()


func _on_node_added(node: Node) -> void:
	if node.has_signal("attack_phase"):
		_read_windups.call_deferred(node)
	if node.get_script() == PipeWorks:
		node.built.connect(func(rows: Array, ground: Callable) -> void: PipeLook.dress(node, rows, ground, _take_raised(rows)))


# The plates of the first park, made while something else is on the screen. Whoever builds that park takes them.
var raised_pipe_works: PipeLook.Raised


func raise_pipe_works(rows: Array, ground: Callable) -> void:
	if rows.is_empty() or not ground.is_valid() or raised_pipe_works != null and raised_pipe_works.rows == rows:
		return
	drop_raised()
	raised_pipe_works = PipeLook.raise(rows, ground, true)


func _take_raised(rows: Array) -> PipeLook.Raised:
	var taken := raised_pipe_works
	if taken == null or taken.rows != rows:
		return null
	raised_pipe_works = null
	return taken


func drop_raised() -> void:
	if raised_pipe_works != null:
		raised_pipe_works.drop()
		raised_pipe_works = null


var _boils_wired := false
var _boil_marker := {}
var _boil_marker_at := Vector3.ZERO


func _read_windups(enemy) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	if not enemy.has_signal("attack_phase") or not enemy.has_method("attack_facts"):
		return
	var listener := _on_windup_phase.bind(enemy)
	if not enemy.is_connected("attack_phase", listener):
		enemy.connect("attack_phase", listener)
		_on_windup_phase(enemy.attack_facts(), enemy)
	if enemy.has_signal("pressure_cue") and not enemy.is_connected("pressure_cue", _on_pressure_cue):
		enemy.connect("pressure_cue", _on_pressure_cue)


func _on_pressure_cue(cue: String, at: Vector3, seconds_until: float) -> Dictionary:
	var marker: Dictionary = vfx.glyph("enemy_spawned", at + Vector3.UP * 2.5, 1.0, 1.0, seconds_until, Vector3.ZERO,
		"chevron", EventKinds.role_color("hazard"), "P1")
	audio.play("threat_projectile", 0.0, 1.0, "SFX", cue)
	return marker


func _on_boil_rumbled(at: Vector3, seconds_until: float) -> void:
	_boil_marker = _on_pressure_cue("boil_rumble", at, seconds_until)
	_boil_marker_at = at + Vector3.UP * 2.5


func _on_boil_quelled(_at: Vector3) -> void:
	vfx.end_glyph(_boil_marker, _boil_marker_at)
	_boil_marker = {}
	audio.stop("boil_rumble")


func _on_windup_phase(facts: Dictionary, enemy: Node) -> void:
	if facts.is_empty():
		return
	var key := "%d:%s" % [enemy.get_instance_id(), String(facts.get("row", ""))]
	if facts.get("phase", "") != "windup":
		_phase_windups.erase(key)
		_end_windup(key, facts.phase == "cancelled")
		return
	var inst := int(facts.get("instance", 0))
	if inst > 0 and int(_phase_windups.get(key, -1)) == inst:
		return
	_phase_windups[key] = inst if inst > 0 else true
	if _windup_states.has(key):
		return
	_show_windup(enemy, facts)


func _show_windup(enemy: Node, facts: Dictionary) -> void:
	var cue := WindupRows.row(String(enemy.get("kind")), enemy, String(facts.row))
	if cue.is_empty() or cue.phase == "none":
		return
	var remaining: float = WindupRows.remaining_seconds(cue, float(facts.get("progress", 0.0)))
	if remaining <= 0.0:
		return
	var shown := {"at": facts.at, "warning": {}, "cut": cue.ends_with_windup,
		"sign": vfx.glyph("enemy_spawned", facts.at, 1.0, 1.0, remaining, Vector3.ZERO,
			cue.shape, EventKinds.role_color(cue.color_role), "P1")}
	var key := "%d:%s" % [enemy.get_instance_id(), String(facts.row)]
	_windups_shown[key] = shown
	if cue.sound != EventKinds.NONE and not (enemy.has_method("mark_warns") and enemy.mark_warns()):
		var heard_at: Vector3 = enemy.global_position if cue.heard_from_body else facts.at
		shown.warning = audio.attack_warning(cue.sound, heard_at, remaining, enemy.telegraph() if enemy.has_method("telegraph") else null,
			1.0, 0.0, cue.ends_with_windup)


# A wind-up that was `called_off` takes its sign and its sound away with it.
func _end_windup(key: String, called_off: bool) -> void:
	var shown: Dictionary = _windups_shown.get(key, {})
	_windups_shown.erase(key)
	if shown.is_empty():
		return
	if called_off:
		vfx.end_glyph(shown.sign, shown.at)
	if not shown.warning.is_empty() and (called_off or shown.cut):
		audio.end_attack_warning(shown.warning, called_off)


# How many machines are shown winding up.
func windups_shown() -> int:
	return _windups_shown.size()


func _physics_process(_delta: float) -> void:
	if ctx == null or not ctx.flow.in_play():
		_windup_states.clear()
		_phase_windups.clear()
		for key in _windups_shown.keys():
			_end_windup(key, false)
		return
	if not _boils_wired and ctx.spawner != null and ctx.spawner.get("boils") != null:
		_boils_wired = true
		ctx.spawner.boils.rumbled.connect(_on_boil_rumbled)
		ctx.spawner.boils.quelled.connect(_on_boil_quelled)
	var active := {}
	for enemy in get_tree().get_nodes_in_group("windup_subject"):
		if enemy.get("kind") not in ["warden", "swarm_remnant"] or not enemy.has_method("is_dead") or enemy.is_dead():
			continue
		for facts in WindupRows.state_facts(enemy):
			var key := "%d:%s" % [enemy.get_instance_id(), facts.row]
			active[key] = true
			if not _windup_states.has(key) and not _phase_windups.has(key):
				_show_windup(enemy, facts)
	for key in _windup_states:
		if not active.has(key) and not _phase_windups.has(key):
			_end_windup(key, true)
	_windup_states = active


func prepare_title(staged: bool) -> void:
	if _building_title or title_stage != null:
		return
	_building_title = true
	var deck := TitleStage.new()
	add_child(deck)
	await deck.setup(ctx, staged)
	title_stage = deck
	_building_title = false


func wire_optional() -> void:
	audio.wire_optional()
	juice.wire_optional()
	vfx.wire_optional()
	var events = ctx.events
	if not events.is_connected("enemy_spawned", _on_enemy_windups):
		events.connect("enemy_spawned", _on_enemy_windups)
	if events.has_signal("synergy_discovered") and not events.is_connected("synergy_discovered", _on_synergy):
		events.connect("synergy_discovered", _on_synergy)
	SignalWire.listen_part_shown(events, _on_part)
	var build = ctx.get("build")
	if build != null and build.has_signal("set_completed") and not build.set_completed.is_connected(_on_set_completed):
		build.set_completed.connect(_on_set_completed)
	for signal_name in ["stage_content_cleared", "player_died", "run_ended"]:
		if events.has_signal(signal_name) and not _dismiss_wired.has(signal_name):
			_dismiss_wired[signal_name] = true
			var argc := SignalWire.arg_count(events, signal_name)
			events.connect(signal_name, _dismiss_banner.unbind(argc) if argc > 0 else _dismiss_banner)
	if not events.is_connected("flow_changed", _on_flow_changed):
		events.connect("flow_changed", _on_flow_changed)
	for signal_name in PILOT_IMPULSE_EVENTS:
		if events.has_signal(signal_name) and not _impulse_wired.has(signal_name):
			_impulse_wired[signal_name] = true
			var argc := SignalWire.arg_count(events, signal_name)
			var impulse: Callable = hero_assets.pilot_impulse.bind(signal_name)
			events.connect(signal_name, impulse.unbind(argc) if argc > 0 else impulse)
	_wire_lens_events(events)


func _wire_lens_events(events) -> void:
	var hooks := {
		"player_blow": _on_lens_player_blow,
		"slammed": _on_lens_slammed,
		"enemy_struck": _on_lens_enemy_struck,
		"boss_weak_point_hit": _on_lens_weak_point,
		"boss_defeated": _on_lens_boss_defeated,
		"sticky_detonated": _on_lens_detonated,
	}
	for signal_name in hooks:
		if events.has_signal(signal_name) and not _lens_wired.has(signal_name):
			_lens_wired[signal_name] = true
			events.connect(signal_name, hooks[signal_name])


func _on_enemy_windups(enemy: Node3D, _kind: String) -> void:
	_read_windups(enemy)


func _dismiss_banner() -> void:
	banner.dismiss(true)


func _on_flow_changed(state: String) -> void:
	banner.dismiss(state in BANNER_SCREENS)
	if ctx.flow != null and ctx.flow.calm():
		banner.drop_deeds()
	if not state in BANNER_SCREENS:
		banner.show_next()
	if is_instance_valid(lens_post):
		if state == "title":
			lens_post.apply_world_look(WorldLook.CAMP_TITLE)
			lens_post.set_speed_fraction(0.0)
		elif ctx.flow != null and ctx.flow.calm():
			lens_post.set_speed_fraction(0.0)


func _on_synergy(id: String, category: String, first_time: bool) -> void:
	# A hunted pair has shown itself on the ball; no card interrupts that.
	if Hunts.has(id):
		return
	if not auto_banner or (not first_time and not banner.cards):
		return
	var root_node = ctx.get("root") if ctx != null else null
	if Engine.is_in_physics_frame() and root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false)):
		_show_synergy_banner.call_deferred(id, category, first_time)
		return
	_show_synergy_banner(id, category, first_time)


func _show_synergy_banner(id: String, category: String, first_time: bool) -> void:
	if not is_inside_tree() or banner == null or not is_instance_valid(banner):
		return
	if not auto_banner or (not first_time and not banner.cards):
		return
	var entry := _codex_entry(id)
	var title: String = entry.get("name", id.capitalize())
	banner.show_discovery(title, category, String(entry.get("text", "")), "New synergy" if first_time else "Synergy", id, "synergy_discovered")


func _on_part(part_id: String, source: String) -> void:
	if Hunts.pair_of(part_id) != "":
		return
	if not auto_banner or not banner.cards or source in EventKinds.CHOSEN_SOURCES \
			or ceremony != null and (ceremony.has_card(part_id) or ceremony.full()):
		return
	var words := part_card(part_id)
	banner.show_discovery(words["title"], "part", words["detail"], "Found", RewardCeremony.FIND_CARD + part_id, "part_gained")


static func part_card(part_id: String) -> Dictionary:
	var row := Parts.row(part_id)
	return {"title": String(row.get("name", Parts.display_name(part_id))),
		"detail": String(row.get("text", Parts.token(part_id).get("verb", "")))}


func _on_set_completed(set_id: String, title: String, text: String, color: Color) -> void:
	if not auto_banner:
		return
	var root_node = ctx.get("root") if ctx != null else null
	if Engine.is_in_physics_frame() and root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false)):
		_show_set_banner.call_deferred(set_id, title, text, color)
		return
	_show_set_banner(set_id, title, text, color)


func _show_set_banner(set_id: String, title: String, text: String, color: Color) -> void:
	if not is_inside_tree() or banner == null or not is_instance_valid(banner) or not auto_banner:
		return
	banner.show_discovery(title, "build", text, "Set complete", SET_KEY + set_id, "synergy_discovered", color, true)


func _on_banner_up(key: String) -> void:
	var build = ctx.get("build")
	if key.begins_with(SET_KEY) and build != null:
		audio.set_complete(build.set_element(key.trim_prefix(SET_KEY)))


func _codex_entry(id: String) -> Dictionary:
	var codex = ctx.get("codex")
	if codex == null:
		return {}
	if codex.has_method("entry_info"):
		return codex.entry_info(id)
	if codex.has_method("entries"):
		for entry in codex.entries():
			if entry.get("id", "") == id:
				return entry
	if codex.has_method("name_of"):
		return {"name": codex.name_of(id)}
	return {}


## Daylight through a hole just knocked in a cave roof: a shaft under `parent` and lamp `index`,
## which this node owns so that no stage ever frees a light.
func open_sky(parent: Node3D, index: int, foot: Vector3, hole_h: float) -> void:
	Daylight.shaft(parent, foot, hole_h)
	Daylight.lamp(self, index, foot, hole_h)


func close_sky() -> void:
	Daylight.dark(self)


# The World 1 surfaces, for world code that dresses its own pieces.
func w1_material(kind: String) -> Material:
	return SpillwayScenery.w1_pbr_material(kind)


# The same finish with its maps fixed to the piece, for what world code swings, drops or throws. Null for a name
# World 1 has no set for: the model's own finish stays.
func w1_riding(kind: String) -> Material:
	return SpillwayScenery.w1_riding_material(kind)


func _piece_material(surface: String) -> Material:
	var stone := WorldSurface.rock(surface)
	return stone if stone != null else SpillwayScenery.w1_riding_material(surface)


# Gives every `world_rock` slot under `root` the one shared stone, for world code that draws its own rock.
func dress_world_rock(root: Node) -> void:
	WorldSurface.dress(root)


# While the world stands still behind a picture, sparks and splinters burn out instead of hanging in it.
func play_out(on: bool) -> void:
	for layer: Node in [vfx, player_fx, ctx.spawner.get("effects") if ctx.spawner != null else null]:
		if layer != null:
			layer.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT


func hide_ui() -> void:
	ui_hidden = true
	var scope: Node = ctx.root if ctx != null and ctx.root != null else self
	for node in scope.find_children("*", "CanvasLayer", true, false):
		node.visible = false
		node.process_mode = Node.PROCESS_MODE_DISABLED
	for node in scope.find_children("*", "Control", true, false):
		node.visible = false
		node.process_mode = Node.PROCESS_MODE_DISABLED
	for node in scope.find_children("*", "Label3D", true, false):
		node.visible = false
	# A word shows its own label again when the next hit lands.
	player_fx.hide_words()
	machine_fx.hide_words()


func _sync_dressing() -> void:
	if is_instance_valid(set_dressing):
		set_dressing.free()
	set_dressing = null
	if is_instance_valid(park_props):
		park_props.free()
	park_props = ParkProps.new()
	add_child(park_props)
	park_props.setup(ctx)
	park_props.prop_kicked.connect(juice.on_prop_kicked)
	park_props.prop_heaved.connect(juice.on_prop_heaved)
	if not is_instance_valid(work_machines):
		work_machines = WorkMachines.new()
		add_child(work_machines)
		work_machines.setup(ctx)
	if not is_instance_valid(neighbours):
		neighbours = Neighbours.new()
		add_child(neighbours)
		neighbours.setup(ctx)
	if not is_instance_valid(stone_marks):
		stone_marks = StoneMarks.new()
		add_child(stone_marks)
		stone_marks.setup(ctx, vfx, audio)
	if not is_instance_valid(heavy_knock):
		heavy_knock = HeavyKnock.new()
		add_child(heavy_knock)
		heavy_knock.setup(ctx, audio)
	if not is_instance_valid(brindle_at_work):
		brindle_at_work = BrindleAtWork.new()
		add_child(brindle_at_work)
		brindle_at_work.setup(ctx)
	if is_instance_valid(ambient_life):
		ambient_life.free()
	ambient_life = null
	var spec: Dictionary = GraphicsPreset.PRESETS[GraphicsPreset.current]
	if spec.get("set_dressing", false):
		ambient_life = AmbientLife.new()
		add_child(ambient_life)
		ambient_life.setup(ctx)
	if spec.get("set_dressing", false) or spec.get("air_motes", false) or spec.get("air_streaks", false):
		set_dressing = SetDressing.new()
		add_child(set_dressing)
		set_dressing.setup(ctx)
	if is_instance_valid(lens_post):
		lens_post.set_preset(GraphicsPreset.current)


func _sync_lens_stage_look(stage: int, world_id: int) -> void:
	if not is_instance_valid(lens_post):
		return
	var map_name := String(ctx.stages.of(stage).get("map", "")) if ctx != null and ctx.stages != null else ""
	var loaded = ctx.terrain.map_for(stage) if ctx != null and ctx.terrain != null and ctx.terrain.has_method("map_for") else null
	var park: Dictionary = loaded.park if loaded != null and "park" in loaded else {}
	var look_id: String = ctx.flow.stage_look_id() if ctx != null and ctx.get("flow") != null and ctx.flow.has_method("stage_look_id") else ""
	var look := WorldLook.stage_look(stage, world_id, map_name, park, look_id)
	lens_post.apply_world_look(look)


func _on_lens_arena_entered() -> void:
	if not is_instance_valid(lens_post):
		return
	var boss_id := "brindle"
	if ctx != null and ctx.run != null and ctx.stages != null and ctx.stages.has_method("world_of"):
		var world_id := int(ctx.stages.world_of(int(ctx.run.stage)))
		var wrow: Dictionary = Worlds.row(world_id)
		if wrow.has("boss"):
			boss_id = String(wrow["boss"])
	var look := WorldLook.arena_look(boss_id)
	if not look.is_empty():
		lens_post.apply_world_look(look)


func _on_lens_player_blow(blow: Dictionary) -> void:
	if not is_instance_valid(lens_post):
		return
	if bool(blow.get("marked", false)):
		lens_post.pulse_impact(0.45)
	elif float(blow.get("amount", 0.0)) >= 15.0:
		lens_post.pulse_impact(0.25)


func _on_lens_slammed(_at: Vector3, strength: float, _flatness: float) -> void:
	if is_instance_valid(lens_post) and strength >= 0.45:
		lens_post.pulse_impact(clampf(strength * 0.40, 0.15, 0.50))


func _on_lens_enemy_struck(_enemy: Node3D, kind: String, force: float) -> void:
	if is_instance_valid(lens_post) and kind in ["ram", "stomp", "slam"] and force >= 18.0:
		lens_post.pulse_impact(clampf((force - 14.0) / 36.0, 0.15, 0.45))


func _on_lens_weak_point(_point_id: String) -> void:
	if is_instance_valid(lens_post):
		lens_post.pulse_impact(0.50)


func _on_lens_boss_defeated() -> void:
	if is_instance_valid(lens_post):
		lens_post.pulse_impact(0.60)


func _on_lens_detonated(_at: Vector3, crit: bool) -> void:
	if is_instance_valid(lens_post) and crit:
		lens_post.pulse_impact(0.35)
