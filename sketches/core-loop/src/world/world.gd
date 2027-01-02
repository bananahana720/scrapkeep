extends Node

signal rogue_changed
## The park that was built first behind the title stands.
signal lead_stood(stage: int)

const InPieces := preload("res://src/core/in_pieces.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const DeathLeavings := preload("res://src/world/death_leavings.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const CampWork := preload("res://src/combat/camp_work.gd")
# Nearer than this the ball would see them set their things up.
const WORK_FROM_M := 48.0
# A pack that lives there waits for the ball, and so does the first one of a
# park. Any other was sent after the ball and stops for this long at most.
const WORK_MOST_S := 6.0
const LateSight := preload("res://src/world/late_sight.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Terrain := preload("res://src/world/terrain.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const Flood := preload("res://src/world/flood.gd")
const CrowdPace := preload("res://src/core/crowd_pace.gd")
const Director := preload("res://src/world/director.gd")
const Horde := preload("res://src/world/horde.gd")
const HordeCrowd := preload("res://src/world/horde_crowd.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const HordeLeaders := preload("res://src/world/horde_leaders.gd")
const LightCrowdRows := preload("res://src/world/light_crowd_rows.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ArrivalPlaces := preload("res://src/world/arrival_places.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const CinderHeat := preload("res://src/world/cinder_heat.gd")
const FloorRule := preload("res://src/combat/floor_rule.gd")
const EventView := preload("res://src/world/event_view.gd")
const Launch := preload("res://src/world/launch.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const CodexWorld := preload("res://src/world/codex_world.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const WorldFacts := preload("res://src/world/world_facts.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const GREAT_ROWS_PATH := "res://src/world/great_rows.gd"
const BALL_PRIZE_PATH := "res://src/world/ball_prize.gd"
const GREAT_ROUND_PATH := "res://src/world/great_round.gd"
const GREAT_SIDINGS_PATH := "res://src/world/great_sidings.gd"
const ARCH_PRIZE_PATH := "res://src/world/arch_prize.gd"
const TRACK_BELLS_PATH := "res://src/world/track_bells.gd"
const BOTTLE_PRIZES_PATH := "res://src/world/bottle_prizes.gd"
const HEAT_WORKS_PATH := "res://src/world/heat_works.gd"
const CREWS_PATH := "res://src/world/crews.gd"
const PlayerBall := preload("res://src/movement/player_ball.gd")
const KeepOut := preload("res://src/world/keep_out.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const TerrainEventView := preload("res://src/world/terrain_event_view.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Interact := preload("res://src/world/interact.gd")
const Activities := preload("res://src/world/activities.gd")
const LostLand := preload("res://src/world/lost_land.gd")
const SurveyPosts := preload("res://src/world/survey_posts.gd")
const GoalMast := preload("res://src/world/goal_mast.gd")
const BowlApproach := preload("res://src/world/bowl_approach.gd")
const BeatWatch := preload("res://src/world/beat_watch.gd")
const ParkLead := preload("res://src/world/park_lead.gd")
const BlastRows := preload("res://src/world/blast_rows.gd")
const TickWatch := preload("res://src/world/tick_watch.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const RescueSites := preload("res://src/world/rescue_site.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const Breach := preload("res://src/world/breach.gd")
const EventFamilies := preload("res://src/world/events/families.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const CrownWorks := preload("res://src/world/crown_works.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const DominoRun := preload("res://src/world/domino_run.gd")
const ThrowLine := preload("res://src/world/throw_line.gd")
const FenderRows := preload("res://src/world/fender_rows.gd")
const FenderRun := preload("res://src/world/fender_run.gd")
const SceneSet := preload("res://src/world/scene_set.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const PitBlast := preload("res://src/world/pit_blast.gd")
const PitHoistRig := preload("res://src/combat/pit_hoist_rig.gd")
const ShaftDraft := preload("res://src/world/shaft_draft.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const SmashGroups := preload("res://src/world/smash_groups.gd")
const StoneLine := preload("res://src/world/stone_line.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const SurgeTank := preload("res://src/world/surge_tank.gd")
const KitDressing := preload("res://src/world/kit_dressing.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const HomeRide := preload("res://src/world/home_ride.gd")
const WardenRelease := preload("res://src/world/warden_release.gd")
const ParkTable := preload("res://src/world/park_table.gd")
const PigRun := preload("res://src/world/pig_run.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const AnswerPost := preload("res://src/world/answer_post.gd")
const LeftPost := preload("res://src/world/left_post.gd")
const HungLine := preload("res://src/world/hung_line.gd")
const WorkCrew := preload("res://src/world/work_crew.gd")
const CanalRake := preload("res://src/world/canal_rake.gd")
const NeutralWorks := preload("res://src/world/neutral_works.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const WARDEN_FIGHT := "warden"


const PRESSURE_STEP := 0.05
# What the part that lives on speed takes from a ball that stands.
const STALL_HP_PER_S := 6.0
const MINIBOSS_KIND := "miniboss"
const MINIBOSS_FALLBACK := "chaser"
const ROGUE_CLEARANCE := 4.8
# Its widest body, and a little more.
const ROGUE_BESIDE_M := 5.0
const VAULT_KIND := "vault"
const TAILWIND := 0.7
const SKY_SWEEP_S := 0.4
const SKY_LOST_M := 6.0
const EVENT_NEAR_M := 120.0
const FOE_NEAR_M := 60.0
const PUSHING := 0.02
# A ball that is pushed and still slower than this gets nowhere.
const STUCK_MPS := 2.0
const SAIL_WIND := 0.5
const NEUTRAL_WORKS_FACTS := ["shift_over", "launcher_charging", "reactor_vented"]

# How far a place has to be from a marked blow to be safe from it.
const HARM_CLEAR_M := 2.0
const HARM_UP_M := 6.0

var ctx
var terrain
var flood
var director
## The one horde of the game: its call, its signals.
var horde := Horde.new()
## Its light half.
var light_horde: HordeCrowd
var horde_leaders := HordeLeaders.new()
var events
var _lost_land: LostLand
# Where the events stand that are announced or on, by their id.
var _event_places := {}
var event_families := {}
var _park_warden_staggered := false
var _park_warden_chunks := BossPosture.CHUNKS
var _warden_total := BossPosture.CHUNKS
var _warden_phase := 0
var view
var launch
var pipe_works: Node3D
var last_miniboss_at := Vector3.INF
var rogue_plan := {}
# The plan the rogue that is out now came from.
var _rogue_met := {}
var rogue: Node3D:
	set(body):
		if rogue == body:
			return
		rogue = body
		if body != null:
			body.died.connect(_on_rogue_died.bind(body), CONNECT_ONE_SHOT)
		rogue_changed.emit()
var vault: Node3D
var codex_world := CodexWorld.new()
var discoveries: Array = []

var contraptions := {}
var great_ball: Node3D
var track_bells: Node3D
var great_sidings: Node3D
var heat_works: Node3D
const PARK_PARTS := 5
const ROWS_A_PIECE := 24
var crews: Node3D
var _building := {}
var _lead := 0
var _entry_skip_frame := -1
var terrain_view
var ride
var smash_groups: SmashGroups
var stone_line: StoneLine
var catch_net
var _sky_sweep := 0.0
var interact
var locks
var activities
var survey_posts: Node3D
var goal_mast: Node3D
var bowl_approach: Node3D
var beat_watch: BeatWatch
var park_lead: ParkLead
var tick_watch: TickWatch
var rescue
var wish
var layer := ""
var swap_log: Array[Dictionary] = []
var breach
var neutral_works: Node3D
var domino_runs: Array[DominoRun] = []
var throw_lines: Array[ThrowLine] = []
var fender_run: FenderRun
var _set_pieces: Array[Node3D] = []
var blasts: PitBlast
## The air in the stage's open shafts.
var draft: ShaftDraft
var _blasted := {}
var falls: PitProps
var _fallen := {}
var _neutral_works_cache := {}
var _park_works: Array[Node3D] = []
var baited_kills := 0
var baited_kill_log: Array[Dictionary] = []
var on_baited_kill := Callable()

var _stage_seed := 0
var _chute_clock := 0.0
var _skylight_clock := 0.0
var _glide_clock := 0.0
var _air_clock := 0.0
const PICKS := "tree_picks"
const HAULERS := "haulers"
const PIECES := "pieces"
const CLOCKS := "clocks"
const ROGUE := "rogue"
const ROGUE_LOST := "rogue_lost"
var _picks_opened := {}
var _picks_waiting: Array[int] = []
var _turn_checked := 0
var _turn_taken_in := 0
var _door_choice_waits := false
var _class_picks_owed := 0
var _pressure := -1.0
const BUILD_REFRESH := 1.0
# Physics steps from one landing to the next.
const LAND_EVERY := 2
var _build_clock := BUILD_REFRESH
var _vault_pending := false
var _was_grounded := true
var _on_barge := false
var cinder_heat := CinderHeat.new()
var _on_cinder := false
var _director_scan_tick := 0
var _director_alive_cached := -1
# What stands already of the groups that are landing.
var _landed := {}
var _live_here := {}
var crown_works: CrownWorks
var _loose_chunk := false
var _home_alive := {}
var _home_enemy_map := {}
var _home_alive_scans := 0
var _map_reader: Thread


static func _read_maps(table) -> RefCounted:
	# Terrain reads plain map data and joins its park-file workers. Keep
	# that join off the menu thread. Only build() touches the scene tree.
	return Terrain.new(table)


var _race_ready := false
var _posts_up := {}
var _first_pack := true


func setup(ctx_ref, staged := false) -> void:
	CampWork.warm()
	ctx = ctx_ref
	name = "World"
	if staged:
		_map_reader = Thread.new()
	if _map_reader != null and _map_reader.start(_read_maps.bind(ctx.stages)) == OK:
		while _map_reader.is_alive():
			await get_tree().process_frame
		terrain = _map_reader.wait_to_finish()
	else:
		terrain = Terrain.new(ctx.stages)
	_map_reader = null
	terrain.publish = ctx.events.world_fact.emit
	await terrain.build(ctx.root, ctx.root.get("ground_behind_menu") == true, staged)
	if staged:
		await get_tree().process_frame
	ctx.terrain = terrain
	_wire_terrain()
	flood = Flood.new()
	flood.name = "Flood"
	ctx.root.add_child(flood)
	flood.setup()
	terrain.flood = flood
	if staged:
		await get_tree().process_frame
	view = EventView.new()
	view.name = "StageEvents"
	ctx.root.add_child(view)
	view.setup(terrain, ctx.player)
	launch = Launch.new()
	launch.name = "Launch"
	ctx.root.add_child(launch)
	launch.setup()
	_setup_gorge()
	if staged:
		await get_tree().process_frame
	interact = Interact.new()
	ctx.root.add_child(interact)
	interact.setup(ctx)
	ctx.player.interact_claim = interact.claims
	director = Director.new(ctx.rng.randi())
	_author_director()
	Threat.follow_row(ctx.tuning)
	if Terrain.worker_builds() and ctx.root.get("ground_behind_menu") == true:
		Threat.Painter.warm_during_menu(ctx.root)
	else:
		Threat.Painter.warm_up(ctx.root)
	# The tick starts before the machines that work to it are built.
	tick_watch = TickWatch.new()
	ctx.root.add_child(tick_watch)
	tick_watch.setup(ctx)
	ctx.events.stage_entered.connect(_on_stage_entered)
	LeftPost.listen(ctx)
	AnswerPost.listen(ctx)
	ctx.events.stage_content_cleared.connect(_on_stage_content_cleared)
	ctx.events.reward_chosen.connect(_on_reward_chosen)
	ctx.events.enemy_killed.connect(_on_enemy_killed)
	var bus: GameEvents = ctx.events
	var _heard := bus.player_blow.connect(_on_player_blow)
	ctx.events.enemy_struck.connect(_on_enemy_struck)
	ctx.events.line_state_changed.connect(_on_line_state_changed)
	ctx.events.slammed.connect(_on_slammed)
	ctx.events.jumped.connect(_on_jumped)
	ctx.events.element_resolved.connect(_on_element_resolved)
	ctx.events.run_started.connect(func(_class_id: String):
		_picks_opened.clear()
		_picks_waiting.clear()
		_turn_checked = 0
		_turn_taken_in = 0
		_class_picks_owed = 0)
	ctx.given.keep(HAULERS, func() -> Variant: return neutral_works.loot_paid() if is_instance_valid(neutral_works) else null)
	ctx.given.keep(PIECES, func() -> Variant: return ctx.destructibles.paid() if is_instance_valid(ctx.get("destructibles")) else null)
	ctx.given.keep(CLOCKS, func() -> Variant: return {"director": director.stage_time, "events": events.stage_time} if events != null else null)
	ctx.given.keep(ROGUE_LOST, _rogue_lost)
	ctx.events.hung_machine_ended.connect(_attackers_changed.unbind(3))
	ctx.given.keep(PICKS, owed_picks)
	ctx.events.tree_picked.connect(func(_class_id: String, _node_id: String, depth: int):
		if depth < 0 and ctx.flow.in_stage():
			_turn_taken_in = ctx.run.stage)
	ctx.events.heft_class_changed.connect(_on_class_rise)
	ctx.events.stage_cleared.connect(_open_pick)
	ctx.events.warden_engaged.connect(_on_park_warden_engaged)
	ctx.events.posture_changed.connect(_on_park_warden_posture)
	ctx.events.beacon_unsealed.connect(_on_park_warden_broken)
	for entry in CodexWorld.ENTRIES:
		ctx.codex.declare(entry)
	activities = Activities.new()
	ctx.root.add_child(activities)
	activities.setup(ctx)
	survey_posts = SurveyPosts.new()
	ctx.root.add_child(survey_posts)
	survey_posts.setup(ctx)
	goal_mast = GoalMast.new()
	ctx.root.add_child(goal_mast)
	bowl_approach = BowlApproach.new()
	ctx.root.add_child(bowl_approach)
	bowl_approach.setup(ctx)
	beat_watch = BeatWatch.new()
	ctx.root.add_child(beat_watch)
	beat_watch.setup(ctx)
	if ctx.root.has_method("seen_before"):
		beat_watch.seen_before = ctx.root.seen_before
		beat_watch.saw = ctx.root.keep_seen
	tick_watch.beats = beat_watch
	ctx.events.stage_entered.connect(_build_trail)
	activities.sluice_opened.connect(func(row_id: String):
		if events != null:
			events.notify_activity(row_id))
	activities.sluice_closed.connect(func(row_id: String):
		if events != null:
			_publish(events.finish_activity(row_id)))
	rescue = RescueSites.new()
	ctx.root.add_child(rescue)
	rescue.setup(ctx, interact)
	wish = WishThing.new()
	ctx.root.add_child(wish)
	wish.setup(ctx)
	locks = StageLocks.new()
	ctx.root.add_child(locks)
	locks.setup(ctx)
	activities.job_pays = locks.job_pays
	park_lead = ParkLead.new()
	ctx.root.add_child(park_lead)
	park_lead.setup(ctx)


func _setup_gorge() -> void:
	_add_contraptions()
	terrain_view = TerrainEventView.new()
	terrain_view.name = "TerrainEvents"
	ctx.root.add_child(terrain_view)
	terrain_view.setup(Callable(terrain, "height"))


func _wire_terrain() -> void:
	terrain.stage_freed.connect(_on_stage_freed)
	terrain.stage_built.connect(_on_stage_built)
	ctx.events.warden_engaged.connect(_prepare_after)
	ctx.events.flow_changed.connect(func(state: String):
		if state != "launch":
			var stages: Object = ctx.stages
			_door_choice_waits = state == "gates" and stages.call("is_world_last", ctx.run.stage)
		if state == "gates" or state == "victory":
			_prepare_after(ctx.run.stage))


func _prepare_after(stage: int) -> void:
	if stage >= 1 and stage < terrain.maps.size():
		terrain.prepare(stage + 1)
		# An arena has stopped every park. This one goes on with its building, out of sight.
		var ground: Node = terrain.park_ground(stage + 1)
		if ground != null:
			ground.get_parent().process_mode = Node.PROCESS_MODE_INHERIT


# Behind the title stands more than one park. The one that `stage` names is built first and the others wait for it;
# 0 lets them all go on. One that is not begun yet is begun here.
func lead_behind_title(stage: int) -> bool:
	_lead = 0
	if Terrain.worker_builds() and stage >= 1 and stage <= terrain.maps.size():
		var begun := range(1, terrain.maps.size() + 1).filter(func(n: int) -> bool: return terrain.park_ground(n) != null)
		# The ground is drawn for two parks at most.
		if not begun.has(stage) and begun.size() < 2:
			terrain.prepare(stage)
			if terrain.park_ground(stage) != null:
				begun.append(stage)
		if begun.has(stage):
			_lead = stage
			if is_instance_valid(activities):
				activities.prepare_park(stage)
	var comes := _lead > 0
	_keep_the_lead()
	return comes


func _keep_the_lead() -> void:
	var stood := _lead if _lead > 0 and park_stands(_lead) else 0
	if stood > 0:
		_lead = 0
	elif _lead > 0 and terrain.is_ready(_lead):
		# The machines are begun when the park is told of. Where that was missed, nobody else would begin them.
		_begin_machines(_lead)
	for n in range(1, terrain.maps.size() + 1):
		var ground: Node = terrain.park_ground(n)
		if ground != null:
			ground.get_parent().process_mode = PROCESS_MODE_INHERIT if _lead == 0 or _lead == n else PROCESS_MODE_DISABLED
	if stood > 0:
		lead_stood.emit(stood)


## Everything that is built ahead of an entry stands: whoever enters this park now waits for none of it.
func park_stands(stage: int) -> bool:
	return parts_standing(stage) == PARK_PARTS


## How many of the PARK_PARTS of a park are done.
func parts_standing(stage: int) -> int:
	if stage < 1 or terrain.park_ground(stage) == null or not terrain.is_ready(stage):
		return 0
	var root: Node3D = terrain.geometry_root(stage)
	var scatter := root.get_node_or_null("GroundScatter")
	var map = terrain.map_for(stage)
	var done := [terrain.rows_ready(stage), scatter == null or scatter.is_ready(),
		contraptions.has(stage) or not "contraptions" in map or map.contraptions.is_empty(),
		root.get_children().all(func(part: Node) -> bool:
			var build := part.get_node_or_null("ParkBuild")
			return build == null or build.is_queued_for_deletion())]
	return 1 + done.count(true)


# Changes as a park that is built ahead gets on: with every part, every step of the ground and every machine.
func how_far(stage: int) -> Array:
	var ground: Node = terrain.park_ground(stage) if stage > 0 else null
	var machines = _building.get(stage)
	return [parts_standing(stage), ground.phase if ground != null else -1, machines.unbuilt_count() if is_instance_valid(machines) else -1]


func _on_stage_freed(stage: int) -> void:
	contraptions.erase(stage)
	_building.erase(stage)


func _on_stage_built(stage: int) -> void:
	if terrain.built_threaded(stage):
		_begin_machines(stage)


func _begin_machines(stage: int) -> void:
	if contraptions.has(stage) or _building.has(stage):
		return
	var root: Node3D = terrain.geometry_root(stage)
	var rows: Node = terrain.park_rows(stage)
	if rows != null and not root.visible and not ctx.calm and ctx.flow != null:
		rows.can_place = ctx.flow.can_prepare_stage
	if root.visible:
		if ctx.flow == null or not ctx.flow.can_prepare_stage():
			return
	EventFamilies.prepare(terrain, stage)
	var m = terrain.maps[stage - 1]
	if not "contraptions" in m or m.contraptions.is_empty():
		return
	var c := Contraptions.new()
	root.add_child(c)
	var sp: Vector3 = terrain.spawn_point(stage) if terrain.has_method("spawn_point") else Vector3.ZERO
	c.begin(m, terrain.ground_callable(stage), ctx.tuning.f("cruise"), ctx.tuning.f("gravity"), Vector2(sp.x, sp.z))
	_building[stage] = c


func _process(_delta: float) -> void:
	if _lead > 0:
		_keep_the_lead()
	if ctx == null or _building.is_empty():
		return
	var can_prep: bool = ctx.calm or ctx.flow == null or ctx.flow.can_prepare_stage()
	var active_stage: int = ctx.run.stage if ctx.run != null else -1
	var skip_active: bool = _entry_skip_frame == Engine.get_process_frames()
	if not skip_active:
		_entry_skip_frame = -1
	for stage in _building.keys():
		var is_active: bool = int(stage) == active_stage and contraptions.has(stage)
		if is_active:
			if skip_active:
				continue
		elif not can_prep or BuildBudget.priority_active() or not BuildBudget.has_room():
			continue
		if is_instance_valid(_building[stage]) and not _building[stage].can_process():
			continue
		if not is_active and terrain != null:
			var stage_rows: Node = terrain.park_rows(int(stage))
			if stage_rows != null and stage_rows.has_method("is_loaded") and not stage_rows.is_loaded():
				continue
		var c = _building[stage]
		if not is_instance_valid(c):
			_building.erase(stage)
		elif c.unbuilt():
			if not c.next_ready():
				return
			var b0 := Time.get_ticks_usec()
			c.build_next()
			BuildBudget.record(Time.get_ticks_usec() - b0)
		else:
			var f0 := Time.get_ticks_usec()
			_building.erase(stage)
			c.finish()
			contraptions[stage] = c
			BuildBudget.record(Time.get_ticks_usec() - f0)
		return


func _build_trail(stage: int, _retry: bool) -> void:
	var planned := {}
	if BowlApproach.on(ctx):
		planned = BowlApproach.plan_for(terrain.map_for(stage), terrain.height, terrain.park_rows(stage))
	survey_posts.build(stage, BowlApproach.taken(planned) if not planned.is_empty() else [])
	bowl_approach.build(stage, planned)


func preparing_machines(stage: int) -> bool:
	return _building.has(stage) and can_process()


func _add_contraptions(_active_stage := -1) -> void:
	var g: float = ctx.tuning.f("gravity")
	var cruise: float = ctx.tuning.f("cruise")
	for i in terrain.maps.size():
		var stage_num: int = i + 1
		var m = terrain.maps[i]
		if _building.has(stage_num):
			contraptions[stage_num] = _building[stage_num]
			_building.erase(stage_num)
			contraptions[stage_num].finish()
		if contraptions.has(stage_num) or not terrain.is_built(stage_num):
			continue
		if not "contraptions" in m or m.contraptions.is_empty():
			continue
		var c := Contraptions.new()
		terrain.geometry_root(stage_num).add_child(c)
		c.setup(m, terrain.ground_callable(stage_num), cruise, g)
		contraptions[stage_num] = c


func _lay_heat(stage: int, m) -> void:
	if is_instance_valid(crews):
		crews.queue_free()
	crews = null
	if is_instance_valid(heat_works):
		heat_works.queue_free()
	heat_works = null
	var rows: Array = m.park.get("heat_rows", _great_rows(m).get("heat", [])) if "park" in m else []
	if rows.is_empty() or ctx.player == null:
		return
	var heat_script: GDScript = load(HEAT_WORKS_PATH)
	var hw: Node3D = heat_script.new()
	heat_works = hw
	var chance: Object = hw.get("chance")
	chance.set("seed", hash("firing:%d:%d" % [ctx.run.run_seed, stage]))
	terrain.geometry_root(stage).add_child(heat_works)
	var ground := Callable(terrain, "height")
	hw.set("land", ground)
	hw.call("setup", ctx.player, rows.map(func(row: Dictionary) -> Dictionary: return heat_script.call("on_ground", row, ground)))
	var thrown: Signal = Signal(hw, "thrown")
	var _thrown_conn: int = thrown.connect(func(_at: Vector3, _heat: float, velocity: Vector3) -> void:
		ctx.player.end_smash()
		ctx.player.set_velocity_now(velocity, "steam"))
	ctx.deep_beat.struck.connect(Callable(hw, "beat_struck"))
	var loosened: Signal = Signal(hw, "loosened")
	var _loosened_conn: int = loosened.connect(ctx.deep_beat.let_go)
	ctx.events.heat_laid.emit(heat_works)
	_hang_prizes(m)
	var crews_script: GDScript = load(CREWS_PATH)
	var crew_defs: GDScript = crews_script.get("CrewDefs")
	var places: Array = crew_defs.call("no_packs", String(ctx.flow.stage_def().get("map", "")))
	if not places.is_empty():
		var keeper := KeepOut.new()
		keeper.setup(places, ctx.player, Callable(hw, "door"))
		heat_works.add_child(keeper)
	_set_crews_to_work(stage)


func _set_crews_to_work(stage: int) -> void:
	var flow: Object = ctx.flow
	var stage_def: Dictionary = flow.call("stage_def")
	var map := String(stage_def.get("map", ""))
	var crews_script: GDScript = load(CREWS_PATH)
	var crew_defs: GDScript = crews_script.get("CrewDefs")
	var places: Array = crew_defs.call("at_work", map)
	var rounds: Array = crew_defs.call("rounds", map)
	if places.is_empty() and rounds.is_empty():
		return
	var cr: Node3D = crews_script.new()
	crews = cr
	terrain.geometry_root(stage).add_child(crews)
	cr.call("setup", ctx.player, heat_works, places, Callable(terrain, "height"), ctx.run.run_seed)
	cr.call("roll", ctx.player, rounds, Callable(terrain, "height"), ctx.run.run_seed)
	var thrown: Signal = Signal(cr, "thrown")
	var _cr_thrown: int = thrown.connect(func(push: Vector3, hurts: float) -> void:
		var player: PlayerBall = ctx.player
		player.add_velocity(push)
		ctx.run.damage(hurts, "great_ball"))
	var bus: Object = ctx.events
	bus.call("lay_crews", crews)


func _hang_prizes(m) -> void:
	var row: Dictionary = _great_rows(m).get("prizes", {})
	if row.is_empty():
		return
	var prizes_script: GDScript = load(BOTTLE_PRIZES_PATH)
	var prizes: Node = prizes_script.new()
	heat_works.add_child(prizes)
	prizes.call("hang", ctx.player, heat_works, row, _had_find, _pay_find.bind(row.rarities))
	ctx.events.prizes_hung.emit(prizes)


func _had_find(id: String) -> bool:
	return ctx.given.taken("find/" + id)


func _pay_find(id: String, at: Vector3, rarities: Array) -> void:
	activities.pay_find(id, at, rarities)


static func _is_beyond_park(m: Variant) -> bool:
	if m == null or not ("park" in m) or not (m.park is Dictionary):
		return false
	var park: Dictionary = m.park
	if park.has("heat_rows"):
		return true
	var map_name := String(park.get("map", ""))
	return ParkDefs.BEYOND.any(func(row: Dictionary) -> bool: return String(row.map) == map_name)


static func _great_rows(m: Variant) -> Dictionary:
	if not _is_beyond_park(m):
		return {}
	var script: GDScript = load(GREAT_ROWS_PATH)
	var out: Dictionary = script.call("of", String(m.park.get("map", "")))
	return out


func _roll_great_ball(stage: int, m) -> void:
	if is_instance_valid(great_ball):
		great_ball.queue_free()
	great_ball = null
	var row: Dictionary = _great_rows(m).get("ball", {})
	if row.is_empty() or ctx.player == null:
		return
	var round_script: GDScript = load(GREAT_ROUND_PATH)
	var gb: Node3D = round_script.new()
	great_ball = gb
	var land: Object = terrain
	var ground_root: Node3D = land.call("geometry_root", stage)
	ground_root.add_child(great_ball)
	gb.call("roll", ctx.player, ctx.run, m.park, row)
	var pushed: Signal = Signal(gb, "pushed")
	var _pushed_conn: int = pushed.connect(func(push: Vector3) -> void:
		ctx.player.end_smash()
		var player: Object = ctx.player
		player.call("add_velocity", push))
	var gb_body: Object = gb.call("body")
	var let_go: Signal = Signal(gb_body, "let_go")
	var _let_go_conn: int = let_go.connect(func(velocity: Vector3) -> void:
		ctx.player.end_smash()
		ctx.player.set_velocity_now(velocity, "great_ball"))
	ctx.events.great_ball_rolls.emit(great_ball)
	var prize_script: GDScript = load(BALL_PRIZE_PATH)
	var prize: Node = prize_script.new()
	great_ball.add_child(prize)
	prize.call("ride", ctx.player, great_ball, row.prize, _had_find, _pay_find.bind(row.prize.rarities))
	ctx.events.prizes_hung.emit(prize)
	_lay_sidings(row.get("sidings", []))


func _lay_sidings(rows: Array) -> void:
	if rows.is_empty():
		return
	var given: ParkGiven = ctx.given
	var sidings_script: GDScript = load(GREAT_SIDINGS_PATH)
	great_sidings = sidings_script.new()
	great_ball.add_child(great_sidings)
	great_sidings.call("lay", great_ball, rows, Callable(terrain, "height"), given.taken, given.take)
	var sidings_list: Array = great_sidings.get("sidings")
	for i in sidings_list.size():
		var siding: Object = sidings_list[i]
		if bool(siding.get("open")):
			_draw_air(i)
	var opened: Signal = Signal(great_sidings, "opened")
	var _opened: int = opened.connect(_draw_air)
	var bus: Object = ctx.events
	bus.call("lay_sidings", great_sidings)
	var prizes_script: GDScript = load(ARCH_PRIZE_PATH)
	var prizes: Node3D = prizes_script.new()
	great_sidings.add_child(prizes)
	prizes.call("hang", ctx.player, great_sidings, _had_find, _pay_find)
	ctx.events.prizes_hung.emit(prizes)


# An open siding draws air, with what heat does in this park.
func _draw_air(which: int) -> void:
	var draughts: Array = great_sidings.call("draughts", which)
	for row: Variant in draughts:
		var _built: Variant = heat_works.call("add", row)


func _hang_bells(stage: int, rows: Array) -> void:
	if is_instance_valid(track_bells):
		track_bells.queue_free()
	track_bells = null
	if rows.is_empty() or ctx.player == null:
		return
	var bells_script: GDScript = load(TRACK_BELLS_PATH)
	track_bells = bells_script.new()
	var land: Object = terrain
	var ground_root: Node3D = land.call("geometry_root", stage)
	ground_root.add_child(track_bells)
	track_bells.call("hang", ctx.player, rows, Callable(terrain, "height"))
	var bus: Object = ctx.events
	bus.call("hang_bells", track_bells)
	if not is_instance_valid(great_sidings):
		return
	var rung: Signal = Signal(track_bells, "rung")
	var _rung: int = rung.connect(func(which: int, hard: float, _way: Vector3) -> void:
		var bells_list: Array = track_bells.get("bells")
		var bell: Dictionary = bells_list[which]
		great_sidings.call("ring", String(bell.get("sets", "")), hard))
	var fell_back: Signal = Signal(great_sidings, "fell_back")
	var _dark: int = fell_back.connect(func(_which: int) -> void: track_bells.call("light", ""))
	var set_to: Signal = Signal(great_sidings, "set_to")
	var _lit: int = set_to.connect(func(which: int, _seconds: float) -> void:
		var sidings_list: Array = great_sidings.get("sidings")
		var siding: Object = sidings_list[which]
		track_bells.call("light", siding.get("id")))


func strike_field() -> Variant:
	var natural = event_families.get("natural")
	return natural.field if natural != null else null


func strike_target() -> Vector3:
	var field = strike_field()
	if field != null and field.relay != null:
		return field.relay.guide(ctx.player.shown_position())
	var machines = contraptions.get(ctx.flow.stage())
	if machines == null or ride != null or launch.flying():
		return Vector3.INF
	return machines.strike_target(ctx.player.shown_position())


func _element_field() -> Variant:
	return ctx.build.field if ctx != null and ctx.get("build") != null else null


# Whether the park carries whatever lies here along with it: in a tube, a channel or water.
func carries_at(at: Vector3) -> bool:
	if not ctx.flow.in_stage():
		return false
	var machines = contraptions.get(ctx.flow.stage())
	if is_instance_valid(machines) and machines.in_tube(at) or is_instance_valid(pipe_works) and pipe_works.channel_under(at) != "":
		return true
	var lies: Dictionary = terrain.material_at(at)
	return String(lies.get("material", "")) == "water" and float(lies["surface_y"]) > at.y - Tuning.RADIUS


# The same, and any wind that blows over it.
func pushes_at(at: Vector3) -> bool:
	return carries_at(at) or ctx.flow.in_stage() and events.push(at, Vector3.ZERO) != Vector3.ZERO


# Whether a ball that is set down here comes to harm: a marked blow covers the place or ends close to it.
func harms_at(at: Vector3) -> bool:
	var beside := [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK].map(func(way: Vector3) -> Vector3: return at + way * HARM_CLEAR_M)
	for mark in get_tree().get_nodes_in_group(Threat.GROUP):
		if mark.is_queued_for_deletion() or mark.has_method("is_done") and mark.is_done():
			continue
		if mark.has_method("gap_to"):
			if mark.gap_to(at) <= HARM_CLEAR_M and absf(mark.center.y - at.y) <= HARM_UP_M:
				return true
		elif mark.has_method("contains") and beside.any(func(spot: Vector3) -> bool: return mark.contains(spot)):
			return true
	for warns in get_tree().get_nodes_in_group("world_telegraphs"):
		if warns.has_method("telegraphs") and warns.telegraphs(at).any(func(row: Dictionary) -> bool: return bool(row["covers"])):
			return true
	return false


func _on_stage_entered(stage: int, retry: bool) -> void:
	_lead = 0
	_race_ready = retry
	_posts_up.clear()
	_first_pack = true
	_loose_chunk = false
	cinder_heat.reset()
	cinder_heat.bind_field(_element_field())
	owe_picks(ctx.given.kept(PICKS))
	Threat.follow_row(ctx.tuning)
	Threat.Painter.warm_up(ctx.root)
	if events != null:
		_publish(events.end_all())
	EventFamilies.release(events, event_families, self if Terrain.worker_builds() and is_inside_tree() else null)
	_park_warden_staggered = false
	_warden_total = BossPosture.CHUNKS
	_park_warden_chunks = _warden_total
	_warden_phase = 0
	launch.stop()
	ride = null
	_show_ride()
	# The rest in the order in which it needs each other, one thing a picture where a cover hides it.
	InPieces.then(terrain.use.bind(stage))
	InPieces.then(terrain.dress_ahead)
	InPieces.then(_know_lost_land)
	InPieces.then(func(): _add_contraptions(stage))
	# Only then does the ball stand where the run goes on, and nothing may be put over it.
	InPieces.last(_settle_landmark)
	InPieces.then(func(): _host_destructibles(terrain.map()))
	InPieces.then(func(): _host_pipe_works(terrain.map()))
	InPieces.then(func(): _host_park_works(terrain.map()))
	InPieces.then(func(): _host_set_pieces(stage, terrain.map()))
	InPieces.then(func(): _start_machines(stage))
	InPieces.then(func(): _start_director(stage, retry))
	InPieces.then(func(): _host_the_rest(stage, retry))
	InPieces.then(func():
		if ctx.run != null and ctx.run.has_method("override_on") and ctx.run.override_on("cruise_launch_air_reset") and ctx.player != null:
			var fwd: Vector3 = terrain.entry_heading(stage)
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
			ctx.player.set_velocity_now(fwd * ctx.tuning.f("cruise"))
		_cut_gov_air_refilled = false)


func _start_machines(stage: int) -> void:
	var m = terrain.map()
	if "park" in m and m.park.get("event_rows", []).any(func(row): return row.effect.has("jars")):
		_ensure_destructibles(m)
	if "swaps" in m:
		for id in m.swaps:
			m.apply_swap(id, false)
	breach = Breach.new(m.breach_plates) if "breach_plates" in m else null
	if contraptions.has(stage):
		contraptions[stage].reset()
	_lay_heat(stage, m)
	_roll_great_ball(stage, m)
	_hang_bells(stage, _great_rows(m).get("bells", []))
	catch_net = CatchNet.made_for(m, ctx.tuning.f("gravity"), Callable(terrain, "heights"), ctx.tuning.f("cruise"))
	_open_the_sky()
	layer = ""


func _start_director(stage: int, retry: bool) -> void:
	var drawn: int = ctx.rng.randi()
	if not retry or _stage_seed == 0:
		_stage_seed = drawn
	var flow: Object = ctx.flow
	var def: Dictionary = RunTier.stage_row(flow.call("stage_def"), ctx.run.selected_run_tier())
	var map = terrain.map()
	baited_kills = 0
	baited_kill_log.clear()
	HazardHits.set_baited_kill_handler(_on_baited_hazard_kill)
	_host_neutral_works(stage, map)
	_enter_crowd(stage)
	InPieces.then(func(): _start_events(def, stage))


func _start_events(def: Dictionary, stage: int) -> void:
	var map = terrain.map()
	events = EventDirector.new(_stage_seed, def, map, ctx.tuning.f("cruise"), Callable(terrain, "height"))
	if events.squall != null and _element_field() != null:
		events.squall.bind_field(_element_field())
	event_families = EventFamilies.build(self, events)
	director = Director.new(_stage_seed ^ 0x5eed)
	var map_id := String(map.park.get("map", "")) if "park" in map else ""
	rogue_plan = RogueDirector.plan(_stage_seed ^ 0x706e, ctx.stages.world_of(stage), RogueDirector.read_sites(map_id), ctx.stages.local(stage))
	rogue = null
	if ctx.given.taken(ROGUE):
		rogue_plan = {}
	var lost: Variant = ctx.given.kept(ROGUE_LOST)
	if lost is Dictionary and lost.get("kept") is Dictionary and lost.get("site") == rogue_plan.get("site"):
		rogue_plan["kept"] = lost.kept
	if not rogue_plan.is_empty():
		var spawner: Object = ctx.spawner
		spawner.call("read_ahead", String(rogue_plan.kind))
	_author_director(def)
	_home_alive.clear()
	_home_enemy_map.clear()
	_home_alive_scans = 0
	director.use_row(def, ctx.tuning.option(Director.Tuning.BREATH_KEY) if ctx.tuning != null else "", Callable(ctx.run, "selected_run_tier"))
	director.threat = def["threat"]
	director.play_rect = map.play_rect
	director.terrain = terrain
	InPieces.then(func(): _host_camp_bodies())


func _host_the_rest(stage: int, retry: bool) -> void:
	var map = terrain.map()
	if not retry:
		_fallen.clear()
		_blasted.clear()
	InPieces.then(func(): _host_falls(map, stage))
	InPieces.then(func(): _host_blasts(map))
	InPieces.then(func(): _raise_views(stage, retry))


func _raise_views(stage: int, retry: bool) -> void:
	var map = terrain.map()
	# The pressure of a park grows with the time spent in it, and leaving does not take it back.
	var clocks: Variant = ctx.given.kept(CLOCKS)
	if clocks is Dictionary:
		director.stage_time = maxf(0.0, float(clocks.get("director", 0.0)))
	draft = ShaftDraft.new(map.park.get("park_rows", []) if "park" in map else [], Callable(terrain, "height"),
		func() -> bool: return get_tree().has_group(PitHoistRig.COVERS))
	flood.cycle = events.flood
	var basin: Dictionary = map.basin
	if not basin.is_empty():
		var centre: Vector2 = basin["centre"]
		var r: float = basin["radius"]
		flood.configure(basin, terrain.height(centre.x, centre.y), terrain.drop_point(centre.x + r * 0.72, centre.y - r * 0.72, 0.0))
	else:
		flood.configure(basin, 0.0, Vector3.ZERO)
	flood.render()
	InPieces.then(func(): view.rebuild(events))
	InPieces.then(func(): terrain_view.rebuild(events))
	InPieces.then(func(): _mark_places(stage, retry))


func _mark_places(stage: int, retry: bool) -> void:
	last_miniboss_at = Vector3.INF
	_pressure = -1.0
	vault = null
	_vault_pending = ctx.stages.has_vault()
	codex_world = CodexWorld.new()
	view.set_vault(terrain.vault_point(stage), false)
	_mark_landing(stage, retry)


# Where the Warden was beaten before the run was closed, his landmark stands as the end of the fight left it.
func _settle_landmark() -> void:
	var rows: Node = terrain.park_rows(ctx.run.stage)
	if rows == null or not ctx.given.taken(ctx.flow.WARDEN_BEATEN):
		return
	if not rows.is_ready():
		if not rows.built.is_connected(_settle_landmark):
			rows.built.connect(_settle_landmark, CONNECT_ONE_SHOT)
		return
	for rig in rows.landmark.get_children() if is_instance_valid(rows.landmark) else []:
		if rig.has_method("bring_to"):
			rig.bring_to(rig.LANDED, terrain, ctx.player)
	var field = strike_field()
	if field != null:
		field.stand_won(rows)


# Arena entry tears down the stage before the boss can read the meters.
func warden_chunk_loose() -> bool:
	return crown_works.warden_chunk_loose() if crown_works != null else _loose_chunk


func _on_stage_content_cleared(reason: String) -> void:
	if is_inside_tree():
		OffShift.clear(get_tree())
		CampWork.clear(get_tree())
	if reason == "arena":
		_loose_chunk = warden_chunk_loose()
	horde.forget(view)
	_end_crowd()
	cinder_heat.unbind_field()
	if events != null and events.squall != null:
		events.squall.unbind_field()
	_release_park_works()
	_release_set_pieces()
	_release_blasts()
	draft = null
	_release_falls()
	_release_destructibles()
	_release_pipe_works()
	_release_neutral_works()
	_home_alive.clear()
	_home_enemy_map.clear()
	_home_alive_scans = 0
	HazardHits.clear_baited_kill_handler()
	if events != null:
		_publish(events.end_all())
	EventFamilies.release(events, event_families, self if Terrain.worker_builds() and is_inside_tree() else null)
	events = null
	_event_places.clear()
	_lost_land = null
	rogue_plan = {}
	rogue = null
	flood.cycle = null
	flood.configure({}, 0.0, Vector3.ZERO)
	launch.stop()
	ride = null
	_show_ride()
	terrain_view.clear()
	director.arrivals.clear()
	view.clear()
	vault = null
	_vault_pending = false
	# A run continued at a boss comes here straight from the title, with the first park still loaded. It would keep one of
	# the two ground pictures, and the park after the boss would have none.
	if reason == "arena" and terrain.stage != ctx.run.stage:
		terrain.use(ctx.run.stage)
	terrain.park_all()
	if _pressure > 0.0:
		ctx.events.pressure_changed.emit(0.0)
	_pressure = -1.0


func _host_destructibles(map) -> void:
	_release_destructibles()
	var standing := {}
	var park_rows := _destructible_rows(map)
	var made: Array = []
	# Some at a time: a park has hundreds, and each may bring a model of its own.
	for from in range(0, park_rows.size(), ROWS_A_PIECE):
		InPieces.then(func(): _dress_rows(park_rows.slice(from, from + ROWS_A_PIECE), standing, made))
	InPieces.then(func(): _stand_destructibles(map, park_rows, standing, made))


func _dress_rows(park_rows: Array, standing: Dictionary, made: Array) -> void:
	for item in SmashKits.rows(park_rows, Callable(terrain, "height"), ParkTerrain.draw_regions, standing):
		if not (item is Dictionary):
			made.append(item)
			continue
		var r: Dictionary = (item as Dictionary).duplicate(true)
		if terrain != null:
			r = Destructibles.on_ground(r, Callable(terrain, "height"))
		# A shot opens the light things of a park's own layout, not the pieces that a fight or an event builds.
		r["shot_breaks"] = true
		if r.has("glb") and ParkTerrain.draw_regions:
			var vis := PieceSurfaces.build_visual(r)
			if vis != null:
				r["visual"] = vis
		if r.has("triggers_event"):
			var ev_id := String(r["triggers_event"])
			r["on_break"] = func(_id: String, _at: Vector3) -> void:
				if events != null:
					events.trigger_event(ev_id)
		made.append(r)


func _stand_destructibles(map, park_rows: Array, standing: Dictionary, rows: Array) -> void:
	if rows.is_empty() and SmashGroups.rows_of(map).is_empty():
		return
	var pieces := Destructibles.new()
	pieces.name = "Destructibles"
	var look: Dictionary = preload("res://src/world/guide_marks.gd").WORLD_LOOKS.get(ctx.stages.world_of(ctx.run.stage), {})
	pieces.plain_iron_tint = look.get("plain_iron", null)
	var plain := rows.filter(func(row): return not CrownWorks.owns(row))
	pieces.build({"destructible_rows": plain}, {"ctx": ctx, "root": ctx.root, "owned_ids": _contraption_ids(map),
		"no_visuals": not ParkTerrain.draw_regions, "defer_skip": Terrain.worker_builds(),
		"height": Callable(terrain, "height") if terrain != null else Callable()})
	InPieces.then(func(): _join_destructibles(map, park_rows, standing, rows, pieces))


func _join_destructibles(map, park_rows: Array, standing: Dictionary, rows: Array, pieces: Node) -> void:
	crown_works = CrownWorks.install(rows, pieces, self, ParkTerrain.draw_regions)
	# A replay must add these visuals before the first pickup, even on a busy frame.
	if not Terrain.worker_builds() and ctx.dev:
		pieces.finish_build()
	ctx.destructibles = pieces
	ctx.player.bind_destructibles(pieces, Callable(ctx.run, "heft_class"))
	if not ctx.events.enemy_spawned.is_connected(_on_enemy_dressed):
		ctx.events.enemy_spawned.connect(_on_enemy_dressed)
	for post in SmashKits.walkers(park_rows, Callable(terrain, "height"), ParkTerrain.draw_regions,
			Callable(ctx.player, "ball_position"), _wake_false_lamp):
		pieces.add_child(post)
	var noise := SmashKits.noise(park_rows, standing, Callable(terrain, "height"), _park_sfx)
	if noise != null:
		pieces.add_child(noise)
	smash_groups = SmashGroups.install(map, pieces, self, ParkTerrain.draw_regions)
	stone_line = StoneLine.install(String(map.park.get("map", "")) if "park" in map else "", pieces, ctx.events, ParkTerrain.draw_regions)
	pieces.paid_before(ctx.given.kept(PIECES))


func _wake_false_lamp(kind: String, at: Vector3) -> Node3D:
	if ctx.spawner == null or ctx.calm:
		return null
	var stage := int(ctx.run.stage)
	var world_num: int = director.world if director != null else int(ctx.stages.world_of(stage))
	if not PackMuster.lives(kind, world_num, stage):
		return null
	var ranks := PackMuster.form([kind], world_num, stage)
	if ranks.is_empty():
		return null
	var rank: Dictionary = ranks[0].duplicate()
	rank["lead"] = false
	rank["size"] = 1.0
	rank["nth"] = 0
	return PackMuster.send(ctx.spawner, rank, at + Vector3.UP)


func _on_enemy_dressed(enemy: Node3D, _kind: String) -> void:
	SmashKits.strip(enemy)


func _park_sfx(id: String, at: Vector3, db: float, pitch: float) -> void:
	var presentation = ctx.root.get("presentation")
	if presentation != null:
		presentation.audio.play_at(id, at, db, pitch, "SFX", id)


func _ensure_destructibles(map) -> Variant:
	var existing: Variant = ctx.get("destructibles")
	if is_instance_valid(existing):
		return existing
	var pieces := Destructibles.new()
	pieces.name = "Destructibles"
	pieces.build({"destructible_rows": []}, {"ctx": ctx, "root": ctx.root, "owned_ids": _contraption_ids(map),
		"no_visuals": not ParkTerrain.draw_regions, "defer_skip": Terrain.worker_builds()})
	ctx.destructibles = pieces
	ctx.player.bind_destructibles(pieces, Callable(ctx.run, "heft_class"))
	return pieces


func _know_lost_land() -> void:
	_event_places.clear()
	_lost_land = LostLand.new(Activities.shared_graph("res://assets/park/%s/graph.bin" % terrain.map().park["map"])) if "park" in terrain.map() else null


# Machines a park's own rows place: timber walls, rakes, what hangs from cables and who stands at work.
func _host_park_works(map) -> void:
	_release_park_works()
	if not "park" in map:
		return
	for kind in [Stoplogs, CanalRake, PigRun, HungLine, WorkCrew, SurgeTank, KitDressing, StayPlace, WardenRelease, PartGuard, ParkTable]:
		for row in kind.rows_in(map.park):
			_ensure_destructibles(map)
			InPieces.then(func(): host_work(kind, row))
	InPieces.then(func() -> void: _post_left_part(map))
	var ride_row := HomeRide.row_of(String(map.park.get("map", "")))
	if not ride_row.is_empty():
		InPieces.then(func(): host_work(HomeRide, ride_row))


# Who wears the part that the last run left in this park, and who is ready for the way this run fights.
func _post_left_part(map: ParkMap) -> void:
	var posts: Array[Vector2] = []
	var row := LeftPost.row_in(ctx, map)
	if not row.is_empty():
		host_work(PartGuard, row)
		LeftPost.watch(ctx, _park_works[-1])
		posts.append(Vector2(row["at"][0], row["at"][1]))
	var ready_row := AnswerPost.row_in(ctx, map, posts)
	if not ready_row.is_empty():
		host_work(PartGuard, ready_row)


# One of them. It leaves with the park.
func host_work(kind: Script, row: Dictionary) -> void:
	var work: Node3D = kind.new()
	add_child(work)
	work.setup(ctx, row, ParkTerrain.draw_regions)
	_park_works.append(work)


# The ride home of the park being played, or null where a park has none.
func home_ride() -> HomeRide:
	for work in _park_works:
		if work is HomeRide and is_instance_valid(work) and not work.is_queued_for_deletion():
			return work
	return null


# How far the chain of this park's table has come, from 0 to 1. 0 in a park that has none.
func line_share() -> float:
	for work in _park_works:
		if work is ParkTable and is_instance_valid(work) and not work.is_queued_for_deletion():
			var table: ParkTable = work
			return table.line_share()
	return 0.0


# Whether the player sees a place of this kind already open in this park, whoever built it.
func stands_open(kind: String) -> bool:
	var places: Activities = activities
	var boxes: Interact = interact
	return places.any_done(kind) or boxes.any_open(kind)


# A stay row can own an event: its first step starts it, and a later one pushes the start back while it still can.
func reach_event_step(id: String, step: int) -> bool:
	return events.trigger_event(id) if step == 1 else events.hold_back(id)


func _release_park_works() -> void:
	for work in _park_works:
		if is_instance_valid(work):
			remove_child(work)
			work.queue_free()
	_park_works.clear()


func _host_camp_bodies() -> void:
	if director == null or director.homes.is_empty():
		return
	var doors := {}
	var smoke_map := {}
	for home in director.homes:
		var post: Dictionary = director.home_post(home)
		var at2: Vector2 = post["at"]
		var yaw_deg: float = float(post["yaw_deg"])
		var ground_y: float = terrain.height(at2.x, at2.y) if terrain != null else 0.0
		var ground3 := Vector3(at2.x, ground_y, at2.y)
		var door3 := EnemyCampBodies.door_world(String(home.enemy), ground3, yaw_deg)
		var fwd3 := EnemyCampBodies.door_forward(String(home.enemy), yaw_deg)
		var smoke3 := EnemyCampBodies.smoke_world(String(home.enemy), ground3, yaw_deg)
		doors[String(home.id)] = {"at": Vector2(door3.x, door3.z), "dir": Vector2(fwd3.x, fwd3.z)}
		smoke_map[String(home.id)] = smoke3
		if director.home_live(String(home.id)):
			host_home_body(String(home.id))
	director.set_home_doors(doors)
	director.set_home_smoke(smoke_map)


func host_home_body(home_id: String) -> bool:
	if director == null or ctx == null or not director.home_live(home_id):
		return false
	var home: Dictionary = director.home_row(home_id)
	if home.is_empty():
		return false
	var map = terrain.map()
	var pieces = _ensure_destructibles(map)
	var piece_id := "camp_" + home_id
	if pieces.has_piece(piece_id):
		return true
	var enemy_kind := String(home.enemy)
	var at2: Vector2 = home["at"]
	var yaw_deg: float = float(home["yaw_deg"])
	var ground_y: float = terrain.height(at2.x, at2.y) if terrain != null else 0.0
	var break_rule: Dictionary = home.get("break", {})
	var break_by := String(break_rule.get("by", ""))
	var row := EnemyCampBodies.make_piece_row(
		piece_id, enemy_kind, Vector3(at2.x, ground_y, at2.y), yaw_deg,
		float(break_rule.get("hp", 60.0)), break_by, int(break_rule.get("scrap", 12)),
		ParkTerrain.draw_regions,
		{
			"on_break": func(_id: String, at: Vector3) -> void: _on_camp_broken(home_id, at),
		})
	row.only_by = break_rule.get("only_by", "")
	if crown_works != null:
		# Keep the flash on the mechanism so its ropes remain visible.
		row.spark_scale = 0.25
		for part in row.fly_parts:
			part.fwd = 0.18
			part.side *= 7.0
			part.lift *= 2.1
	return bool(pieces.add_piece(row))


func _on_camp_broken(home_id: String, at: Vector3) -> void:
	var stops_kind := false
	var enemy_kind := ""
	if director != null:
		var home: Dictionary = director.home_row(home_id)
		stops_kind = bool(home.get("stops_kind", false))
		enemy_kind = String(home.get("enemy", ""))
		director.break_home(home_id)
	if crown_works != null:
		crown_works.camp_broken(home_id)
		if stops_kind:
			locks.stand_down(enemy_kind)
	if smash_groups != null:
		smash_groups.nest_broken(home_id)
	var pieces = ctx.get("destructibles") if ctx != null else null
	if is_inside_tree():
		for enemy in get_tree().get_nodes_in_group("enemy"):
			if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
				continue
			var is_from_home := String(enemy.get_meta("home_id", "")) == home_id
			var is_stopped_kind := stops_kind and enemy_kind != "" and String(enemy.get("kind")) == enemy_kind
			if not is_from_home and not is_stopped_kind:
				continue
			var away: Vector3 = enemy.global_position - at
			away.y = 0.0
			var dir := away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD
			if enemy.has_method("knockdown"):
				enemy.knockdown(3.0, dir + Vector3.UP * 0.35, 16.0)
			elif enemy.has_method("knock"):
				enemy.knock(dir + Vector3.UP * 0.35, 16.0)
			if crown_works == null and is_instance_valid(pieces) and pieces.has_method("spawn_sparks"):
				pieces.spawn_sparks(enemy.global_position + Vector3.UP * 0.9, 8, Vector3.UP, 12.0)
	if ctx != null and ctx.events != null and is_instance_valid(ctx.events):
		ctx.events.world_fact.emit("camp_broken", at)


# A nest whose supply is gone stands still. It can still be smashed for its scrap.
func stop_nest(home_id: String) -> void:
	if director != null:
		director.break_home(home_id)
	if is_instance_valid(ctx.destructibles):
		ctx.destructibles.stop_piece_spin("camp_" + home_id)


func spill_slick(strip: Array, push: float, cap: float) -> void:
	var machines = contraptions.get(ctx.flow.stage())
	if machines != null:
		machines.add_slick(strip, push, cap)


func shut_launcher(id: String, shut: bool) -> void:
	var machines = contraptions.get(ctx.flow.stage())
	if machines != null:
		machines.shut_launcher(id, shut)


func home_alive_count(home_id: String) -> int:
	return int(_home_alive.get(home_id, 0))


func home_alive_scans() -> int:
	return _home_alive_scans


func reset_home_alive_scans() -> void:
	_home_alive_scans = 0


func step_director_for_tests(dt: float) -> void:
	_step_director(dt)


func track_home_enemy(enemy: Node3D, home_id: String) -> void:
	if enemy == null or not is_instance_valid(enemy) or home_id == "":
		return
	_untrack_home_enemy(enemy)
	var eid := enemy.get_instance_id()
	_home_enemy_map[eid] = home_id
	_home_alive[home_id] = int(_home_alive.get(home_id, 0)) + 1
	enemy.set_meta("home_id", home_id)
	if enemy.has_signal("died"):
		enemy.died.connect(func(_a: Vector3, _s: int) -> void: _untrack_home_enemy_id(eid), CONNECT_ONE_SHOT)


func _untrack_home_enemy(enemy: Node3D) -> void:
	if enemy == null:
		return
	_untrack_home_enemy_id(enemy.get_instance_id())


# Takes a machine out of play without a kill. Its home may send another.
func dismiss(enemy: Node3D) -> void:
	_untrack_home_enemy(enemy)
	enemy.remove_from_group("enemy")
	enemy.remove_from_group("enemy_shot")
	enemy.queue_free()


# How far above its feet a machine is looked for: most of it stands below this, so what hides this point hides the machine.
const SEEN_AT_M := 2.0


# A pack may leave when the player has not had it in the picture for this long.
const UNSEEN_S := 5.0
# While a horde waits for room those it left behind go sooner: so far off, and out of the picture for so long.
const LEFT_M := 60.0
const LEFT_S := 2.0
# So far off one is a few pixels high: then it goes though it is in the picture.
const LOST_M := 110.0
# How often every far pack is looked for, each in its turn.
const SEEN_LOOK_S := 0.25
# When a far pack was last in the picture, by its number.
var _pack_seen := {}


# Notes which far packs are in the picture. Only a few are asked in one step.
func _look_for_packs() -> void:
	var crowd: Director = director
	var horde_waits: bool = crowd.horde_wants_room()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var turns := maxi(1, roundi(SEEN_LOOK_S * Engine.physics_ticks_per_second))
	var turn := _director_scan_tick % turns
	var at: Vector3 = ctx.player.shown_position()
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var pack := int(enemy.get_meta("pack_seq", -1))
		if pack < 0 or pack % turns != turn or not enemy is Node3D or _pack_seen.get(pack, -INF) == director.stage_time:
			continue
		var spot: Vector3 = enemy.global_position
		if Vector2(spot.x - at.x, spot.z - at.z).length() <= (LEFT_M if horde_waits else Director.ROOM_M) or _in_the_picture(camera, spot + Vector3.UP * SEEN_AT_M):
			_pack_seen[pack] = director.stage_time


# Sends away the pack farthest from the ball of those that are whole beyond ROOM_M and have been out of the picture for
# UNSEEN_S, and says how many machines that was. Guards, elites, wounded machines and those somebody called for stay.
# An elite only goes beyond Director.LEAVE_M (director_held), or ten of them left behind would stop every horde.
# While a horde waits for room, an elite stays alone without its pack, and wounded or seen ones beyond LOST_M go too.
func _make_room() -> int:
	var crowd: Director = director
	var horde_waits: bool = crowd.horde_wants_room()
	var at: Vector3 = ctx.player.shown_position()
	var ball := Vector2(at.x, at.z)
	var errands: Object = activities
	var camera := get_viewport().get_camera_3d()
	var packs := {}
	var gaps := {}
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy is Node3D or enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var pack := int(enemy.get_meta("pack_seq", -1))
		if pack < 0:
			continue
		if horde_waits and enemy.has_meta("elite_pack"):
			continue
		var gap := Vector2(enemy.global_position.x, enemy.global_position.z).distance_to(ball)
		var stays: bool = gap <= (LEFT_M if horde_waits else Director.ROOM_M) or enemy.has_meta("elite_pack") or enemy.has_meta("yard_crew") or enemy.has_meta("called_by") \
			or director.stage_time - float(_pack_seen.get(pack, -INF)) < (LEFT_S if horde_waits else UNSEEN_S) or _wounded(enemy) or activities.keeps(enemy) \
			or camera != null and _in_the_picture(camera, enemy.global_position + Vector3.UP * SEEN_AT_M)
		if horde_waits and gap > LOST_M and not (enemy.has_meta("elite_pack") or enemy.has_meta("yard_crew") or enemy.has_meta("called_by") or errands.call(&"keeps", enemy)):
			stays = false
		gaps[pack] = -INF if stays else minf(gap, gaps.get(pack, INF))
		packs.get_or_add(pack, []).append(enemy)
	var farthest := -1
	for pack: int in gaps:
		if gaps[pack] > (0.0 if farthest < 0 else gaps[farthest]):
			farthest = pack
	if farthest < 0:
		return 0
	for enemy in packs[farthest]:
		dismiss(enemy)
	return packs[farthest].size()


static func _wounded(enemy: Node3D) -> bool:
	return "hp" in enemy and "max_hp" in enemy and enemy.hp < enemy.max_hp


# Whether the camera sees this place: inside its view, and no ground or wall between.
static func _in_the_picture(camera: Camera3D, at: Vector3) -> bool:
	return camera.is_position_in_frustum(at) and LateSight.in_the_open(camera, at)


func _untrack_home_enemy_id(eid: int) -> void:
	if not _home_enemy_map.has(eid):
		return
	var hid := String(_home_enemy_map[eid])
	_home_enemy_map.erase(eid)
	var left := maxi(0, int(_home_alive.get(hid, 0)) - 1)
	if left > 0:
		_home_alive[hid] = left
	else:
		_home_alive.erase(hid)


## Builds the stage's pipes again, whole.
func rebuild_pipe_works() -> void:
	_host_pipe_works(terrain.map())


## Takes the stage's breakables away, and before them the machines that hold on to them.
func clear_destructibles() -> void:
	_release_park_works()
	_release_destructibles()


## Stands the stage's breakables up again, whole and built.
func rebuild_destructibles() -> void:
	var m = terrain.map()
	_host_destructibles(m)
	# These hold on to the breakables they were set up with.
	_host_park_works(m)
	_host_set_pieces(ctx.flow.stage(), m)
	if ctx.destructibles != null:
		ctx.destructibles.finish_build()


func _host_pipe_works(map) -> void:
	_release_pipe_works()
	var rows: Array = map.park.get("pipe_rows", []) if "park" in map else []
	if rows.is_empty():
		return
	pipe_works = PipeWorks.new()
	pipe_works.name = "PipeWorks"
	ctx.root.add_child(pipe_works)
	pipe_works.build(rows, ctx.player, ctx.run, Callable(terrain, "height"))
	if ctx.given.taken(ctx.flow.WARDEN_BEATEN):
		pipe_works.sink(PipeWorks.WITH_WARDEN, false)


func _release_pipe_works() -> void:
	if pipe_works != null and is_instance_valid(pipe_works):
		pipe_works.queue_free()
	pipe_works = null


func _release_destructibles(immediate := false) -> void:
	crown_works = null
	if ctx == null or ctx.get("destructibles") == null:
		return
	var pieces: Node = ctx.get("destructibles")
	ctx.destructibles = null
	smash_groups = null
	stone_line = null
	ctx.player.bind_destructibles(null)
	if is_instance_valid(pieces):
		if not immediate and Terrain.worker_builds():
			pieces.prepare_reap()
			StageReaper.take(self, pieces.get_children(), 1200)
			pieces.queue_free()
		else:
			pieces.teardown()
			pieces.queue_free()


# The troughs and slab runs a park lays out. A stage entered again builds them new, so a retry finds them standing.
func _host_set_pieces(stage: int, map) -> void:
	_release_set_pieces()
	if not "park" in map:
		return
	var park: Dictionary = map.park
	# The terrain hands out a point at a clearance; the set pieces ask for a height.
	var stand: Callable = terrain.ground_callable(stage)
	var ground := func(x: float, z: float) -> float: return (stand.call(x, z, 0.0) as Vector3).y
	var presentation = ctx.root.get("presentation")
	var dress := Callable()
	if ParkTerrain.draw_regions and presentation != null:
		dress = presentation.w1_material
	# A row at a time: each brings a model of its own.
	for row in park.get("chute_rows", []):
		InPieces.then(func():
			var chute := FlumeChute.new()
			ctx.root.add_child(chute)
			chute.setup(row, ground, _ensure_destructibles(map), dress)
			_set_pieces.append(chute))
	for row in park.get("domino_rows", []):
		InPieces.then(func():
			var run := DominoRun.new()
			ctx.root.add_child(run)
			run.setup(ctx, row, ground, presentation.w1_riding if dress.is_valid() else dress)
			if dress.is_valid():
				presentation.dress_world_rock(run)
			domino_runs.append(run)
			_set_pieces.append(run))
	for row in ThrowLine.rows_of(String(park.get("map", ""))):
		InPieces.then(func():
			var line := ThrowLine.new()
			ctx.root.add_child(line)
			line.setup(ctx, row, ground, ctx.tuning.f("gravity"))
			throw_lines.append(line)
			_set_pieces.append(line))
	var fenders := FenderRows.of(String(park.get("map", "")))
	if not fenders.is_empty():
		InPieces.then(func():
			fender_run = FenderRun.new()
			ctx.root.add_child(fender_run)
			fender_run.setup(ctx, fenders, ground, dress)
			_set_pieces.append(fender_run))
	# Only to look at, so a run without a picture leaves them out.
	if ParkTerrain.draw_regions:
		for row in SceneSet.rows_of(String(park.get("map", ""))):
			InPieces.then(func():
				var place := SceneSet.new()
				ctx.root.add_child(place)
				place.setup(row, {"player": ctx.player, "ground": ground, "gravity": ctx.tuning.f("gravity"),
					"dust": _ensure_destructibles(map).raise_dust, "sfx": _park_sfx})
				_set_pieces.append(place))


func _release_set_pieces() -> void:
	for piece in _set_pieces:
		if is_instance_valid(piece):
			piece.get_parent().remove_child(piece)
			piece.queue_free()
	_set_pieces.clear()
	domino_runs.clear()
	throw_lines.clear()
	fender_run = null


# The faces a player can blast. One that is down stays down until the stage is left for good.
func _host_blasts(map) -> void:
	_release_blasts()
	var rows: Array = BlastRows.of(String(map.park.get("map", ""))) if "park" in map else []
	if rows.is_empty():
		return
	blasts = PitBlast.new()
	blasts.name = "Blasts"
	ctx.root.add_child(blasts)
	blasts.build(rows, {
		"height": Callable(terrain, "height"),
		"lid": Callable(terrain, "set_lid"),
		"terrain": terrain,
		"player": ctx.player,
		"events": ctx.events,
		"seed": _stage_seed,
		"draw": ParkTerrain.draw_regions,
		"hurt": func(amount: float, source: String) -> void:
			if not ctx.calm:
				ctx.run.damage(amount, source),
	}, _blasted)
	var presentation = ctx.root.get("presentation")
	if ParkTerrain.draw_regions and presentation != null:
		presentation.dress_world_rock(blasts)


func _release_blasts() -> void:
	if blasts == null:
		return
	if is_instance_valid(blasts):
		blasts.teardown()
		blasts.queue_free()
	blasts = null


# The stage's falling loads. What a ball has knocked out stays out until the stage is left for good.
func _host_falls(map, stage: int) -> void:
	_release_falls()
	var rows: Array = map.park.get("fall_rows", []) if "park" in map else []
	if rows.is_empty():
		return
	falls = PitProps.new()
	falls.name = "Falls"
	ctx.root.add_child(falls)
	var presentation = ctx.root.get("presentation")
	falls.build(rows, {
		"height": Callable(terrain, "height"),
		"ground": terrain.ground_callable(stage),
		"pieces": _ensure_destructibles(map),
		"player": ctx.player,
		"gravity": ctx.tuning.f("gravity"),
		"combat": ctx.spawner,
		"draw": ParkTerrain.draw_regions,
		"sky_open": func(parent: Node3D, index: int, foot: Vector3, hole_h: float) -> void:
			if presentation != null:
				presentation.open_sky(parent, index, foot, hole_h),
		"sky_close": func() -> void:
			if is_instance_valid(presentation):
				presentation.close_sky(),
		"home_at": _home_at,
		"flatten": flatten_home,
		"sfx": _park_sfx,
		"shake": func(at: Vector3) -> void:
			if presentation != null:
				presentation.juice.on_piece_shattered(5, at),
	}, _fallen)


func _release_falls() -> void:
	if falls == null:
		return
	if is_instance_valid(falls):
		falls.teardown()
		falls.queue_free()
	falls = null


func _home_at(home_id: String) -> Variant:
	var home: Dictionary = director.home_row(home_id) if director != null else {}
	return home.get("at")


## A nest something fell on: broken the same way a ball breaks it, or silently when it already was.
func flatten_home(home_id: String, silent: bool) -> void:
	var pieces = ctx.get("destructibles")
	var piece_id := "camp_" + home_id
	if is_instance_valid(pieces) and pieces.state_of(piece_id) == "intact":
		if silent:
			pieces.settle_broken(piece_id)
		else:
			pieces.hit_piece(piece_id, "slam", pieces.max_hp_of(piece_id) * 4.0, pieces.bounds_of(piece_id).get_center(), Vector3.DOWN, 20.0, true, "fall")
			return
	if director != null:
		director.break_home(home_id)


func _host_neutral_works(stage: int, map) -> void:
	_release_neutral_works()
	var works := NeutralWorks.new()
	works.name = "NeutralWorks"
	var root: Node = ctx.root
	root.add_child(works)
	var built := works.build(_stage_seed, stage, map, {
		"terrain": terrain,
		"height": Callable(terrain, "height"),
		"cruise": ctx.tuning.f("cruise"),
		"calm": ctx.calm,
		"no_visuals": not ParkTerrain.draw_regions,
		"mesh_cache": _neutral_works_cache,
		"defer": Terrain.worker_builds(),
		"on_warn": _on_neutral_warn,
		"on_discharge": _on_neutral_discharge,
		"on_harvest": _on_neutral_harvest,
		"on_player_hit": _on_neutral_player_hit,
	})
	if built <= 0:
		works.teardown()
		works.queue_free()
		return
	neutral_works = works
	works.paid_before(ctx.given.kept(HAULERS))


func _release_neutral_works(immediate := false) -> void:
	if neutral_works == null:
		return
	var works: Node = neutral_works
	neutral_works = null
	if is_instance_valid(works):
		if not immediate and Terrain.worker_builds():
			works.prepare_reap()
			StageReaper.take(self, works.get_children(), 1200)
			works.queue_free()
		else:
			works.teardown()
			works.queue_free()


func _exit_tree() -> void:
	_release_falls()
	if _map_reader != null and _map_reader.is_started():
		_map_reader.wait_to_finish()
	_release_blasts()
	_release_destructibles(true)
	_release_neutral_works(true)
	StageReaper.flush(self)
	_neutral_works_cache.clear()
	EventFamilies.Natural.release_plans()
	HazardHits.clear_baited_kill_handler()
	if ctx != null and ctx.events != null and is_instance_valid(ctx.events):
		if ctx.events.enemy_struck.is_connected(_on_enemy_struck):
			ctx.events.enemy_struck.disconnect(_on_enemy_struck)
		if ctx.events.line_state_changed.is_connected(_on_line_state_changed):
			ctx.events.line_state_changed.disconnect(_on_line_state_changed)


func set_baited_kill_handler(handler: Callable) -> void:
	on_baited_kill = handler


func _on_baited_hazard_kill(info: Dictionary) -> void:
	baited_kills += 1
	baited_kill_log.append(info)
	if on_baited_kill.is_valid():
		on_baited_kill.call(info)
	if ctx != null and ctx.events != null and is_instance_valid(ctx.events) and ctx.events.has_signal("environment_baited_kill"):
		ctx.events.environment_baited_kill.emit(info.get("at", Vector3.ZERO), String(info.get("source", "")))


func _on_enemy_struck(enemy: Node3D, kind: String, _force: float) -> void:
	cinder_heat.struck()
	if is_instance_valid(enemy) and not enemy.has_method("on_reaction_hit") and enemy.has_method("note_player_bait"):
		enemy.note_player_bait(kind)


func _on_line_state_changed(state: String, target_node: Node3D, at: Vector3, _cause: String) -> void:
	if is_instance_valid(target_node) and target_node.has_method("note_player_bait") \
			and state in ["latched_body", "smash_committed", "fling", "tether_fling"]:
		target_node.note_player_bait(state)
	if is_instance_valid(neutral_works) and state in ["fling", "tether_fling", "smash_committed"]:
		neutral_works.note_harpoon_fling(at, state)


func _on_neutral_warn(info: Dictionary) -> void:
	if ctx != null and ctx.events != null and is_instance_valid(ctx.events):
		ctx.events.world_fact.emit("launcher_charging", info.get("at", Vector3.ZERO))


func _on_neutral_discharge(info: Dictionary) -> void:
	if ctx != null and ctx.events != null and is_instance_valid(ctx.events):
		ctx.events.world_fact.emit("reactor_vented", info.get("at", Vector3.ZERO))


func _on_neutral_harvest(pay: Dictionary) -> void:
	if ctx == null or ctx.run == null:
		return
	var at: Vector3 = pay.get("at", Vector3.ZERO)
	var cogs := int(pay.get("cogs", 0))
	var scrap := int(pay.get("scrap", 0))
	if cogs > 0:
		ctx.run.add_cogs(cogs)
	if scrap > 0:
		ctx.run.add_scrap(scrap, at)
	if ctx.events != null and is_instance_valid(ctx.events):
		ctx.events.world_fact.emit("shift_over", at)


func _on_neutral_player_hit(amount: float, push: Vector3, source: String) -> void:
	if ctx == null or ctx.calm:
		return
	if ctx.run != null and amount > 0.0:
		ctx.run.damage(amount, source)
	if ctx.player != null and ctx.player.has_method("shove"):
		ctx.player.shove(push)


func guards() -> Array:
	return _park_works.filter(func(work): return work is PartGuard)


func warden_release() -> WardenRelease:
	for work in _park_works:
		if work is WardenRelease:
			return work
	return null


# True while this park's Warden still sleeps because jobs are open (warden_release.gd). A park without jobs: false.
func warden_asleep() -> bool:
	return ctx.flow.warden_held() and warden_release() != null and not warden_release().is_awake()


func valve_open(id: String) -> bool:
	return contraptions.has(ctx.run.stage) and contraptions[ctx.run.stage].valve_open(id)


static func _destructible_rows(map) -> Array:
	if "park" in map and (map.park as Dictionary).has("destructible_rows"):
		return map.park["destructible_rows"]
	if "destructible_rows" in map:
		return map.destructible_rows
	return []


static func _contraption_ids(map) -> Array:
	var ids: Array = []
	if "contraptions" in map:
		for spec in map.contraptions:
			ids.append(String(spec.get("id", "")))
	return ids


func _mark_landing(stage: int, retry: bool) -> void:
	launch.gravity = ctx.tuning.f("gravity")
	var next: Vector3 = ctx.flow.arrival_heading_after(stage) if ctx.flow != null and ctx.flow.has_method("arrival_heading_after") else Vector3.ZERO
	launch.aim(next, ctx.camera)
	if (not retry and stage == 1) or ctx.run.snapshot_value("stage") != stage:
		return
	var entry: Vector3 = ctx.run.snapshot_value("entry_position") if retry else terrain.spawn_point(stage) + Vector3.UP * ctx.flow.entry_lift(stage)
	launch.mark_landing(entry, ctx.run.snapshot_value("entry_velocity"), Callable(terrain, "height"), ctx.tuning)


func mark_arrival(entry: Vector3, velocity: Vector3, height: Callable) -> void:
	launch.gravity = ctx.tuning.f("gravity")
	launch.mark_landing(entry, velocity, height, ctx.tuning)


# Every pilot has a sail over open sky, and only while a park with one is being played.
func _open_the_sky() -> void:
	if ctx == null or ctx.player == null:
		return
	var m = terrain.map() if terrain != null and ctx.flow.in_stage() else null
	ctx.player.kit.open_sky = m != null and m.has_method("air") and bool(m.air().get("sail", false))


func _physics_process(delta: float) -> void:
	_open_the_sky()
	if ctx == null or events == null or not ctx.flow.in_stage():
		return
	var player = ctx.player
	offer_turn()
	_offer_at_door()
	_deliver_waiting_picks()
	_deliver_class_picks()
	if _vault_pending:
		_vault_pending = false
		_spawn_vault()
	if vault != null and not is_instance_valid(vault):
		vault = null
		view.set_vault(Vector3.ZERO, false)
	if launch.flying():
		var rail = launch.rail(delta)
		if rail != null:
			player.ride_on()
			player.set_velocity_now(rail)
	elif ride != null:
		_hold_ride(delta)
	var ball: Vector3 = player.ball_position()
	var velocity: Vector3 = player.state.velocity
	var dest: Variant = ctx.get("destructibles")
	if is_instance_valid(dest):
		dest.on_ball(player.shown_position(), velocity, ctx.run.heft_class(), delta)
		if dest.take_floor_gave():
			player.spend_slam()
		if is_instance_valid(pipe_works):
			for lid: String in pipe_works.lids():
				if dest.state_of(lid) == "shattered":
					pipe_works.open_lid(lid)
	if crown_works != null:
		crown_works.step(delta)
	for at: Vector3 in terrain.roll_through_plants(ctx.flow.stage(), player.shown_position(), player.Tuning.RADIUS, velocity):
		if ctx.root.get("presentation") != null:
			ctx.root.presentation.audio.play_at("shrub_snap", at, -10.0, 1.4, "SFX", "smash_crack")
	if falls != null:
		falls.step(delta)
	var riding: bool = ride != null or launch.flying()
	if blasts != null:
		blasts.step(delta)
	if draft != null and not riding:
		_step_draft(delta, player.shown_position(), player.body().linear_velocity)
	var carry = ctx.get("carry")
	if carry != null:
		carry.ride("world", riding)
		carry.ride("tube", contraptions.has(ctx.flow.stage()) and contraptions[ctx.flow.stage()].in_tube(ball), false)
	if is_instance_valid(neutral_works):
		neutral_works.set_calm(ctx.calm)
		neutral_works.step(delta, ball, velocity, ctx.tuning.f("cruise"))
	events.set_clock_tier(director.effective_tier())
	_publish(events.advance(delta, ball, velocity, {
		"grounded": player.state.grounded, "ball_radius_m": player.Tuning.RADIUS,
		"field": _element_field(),
	}.merged(ctx.root.presentation.audio.park_transport(events.stage_time + delta)
		if ctx.root.get("presentation") != null else {}).merged(_awake_warden())))
	if contraptions.has(ctx.flow.stage()) and contraptions[ctx.flow.stage()].live:
		var steering: bool = player.intent.move.length() > 0.1 or player.intent.jump_pressed
		_on_cinder = false
		if player.state.grounded:
			contraptions[ctx.flow.stage()].rest_air()
		var stage_c: Contraptions = contraptions[ctx.flow.stage()]
		var frame: WorldFacts.ContraptionFrame = stage_c.step_typed(delta, ball, velocity, player.kit, ride != null or launch.flying(), steering, player.held_heading())
		_contraption_fact(frame)
		_step_cinder(delta, ball)
	_show_ride()
	if smash_groups != null:
		smash_groups.step(delta)
	if stone_line != null:
		stone_line.step(delta, player.shown_position(), velocity)
	_watch_ground(delta, ball)
	_step_net(delta, player.shown_position(), velocity)
	if not riding:
		_watch_rogue(ball)
	if rogue != null:
		var place: Dictionary = _rogue_met.get("place", {})
		var turns: bool = rogue.go_home() if _warden_is_next(place, ball) or RogueDirector.lets_go(place, ball) and not rogue.call("at_grips") \
			else RogueDirector.wakes(_rogue_met, ball) and rogue.fight_on()
		if turns:
			rogue_changed.emit()
	_watch_layer(delta, ball)
	if flood.visible:
		flood.render()
	if not ctx.calm:
		player.add_external_accel(flood.external_accel(ball, velocity) + events.push(ball, velocity))
	_step_director(delta)
	_step_cut_governor(delta, ball, velocity)


func _step_draft(delta: float, ball: Vector3, velocity: Vector3) -> void:
	var push := draft.step(delta, ball, velocity, ctx.tuning.f("gravity"))
	if push != Vector3.ZERO:
		ctx.player.add_external_accel(push)
	if draft.threw:
		ctx.events.world_fact.emit("thermal_ride", ball)
	var machines = contraptions.get(ctx.flow.stage())
	if machines != null:
		for at in draft.puffs:
			machines.steam_cloud(at, ShaftDraft.PUFF_SIZE)


func _step_net(delta: float, ball: Vector3, velocity: Vector3) -> void:
	if catch_net == null:
		return
	_sky_sweep -= delta
	if _sky_sweep <= 0.0:
		_sky_sweep = SKY_SWEEP_S
		_lose_the_fallen(terrain.map().sky_below() - SKY_LOST_M)
	if ctx.player.frozen():
		return
	if ride != null or launch.flying():
		catch_net.reset()
		return
	var push: Vector3 = catch_net.step(delta, ball, velocity, ctx.heading(), ctx.player.kit.gliding or ctx.player.kit.hooked, ctx.flow != null and ctx.flow.big_fight_on())
	if push != Vector3.ZERO:
		ctx.player.add_external_accel(push)
	for fact in catch_net.facts:
		ctx.events.world_fact.emit(fact, ball)
		if fact == CatchNet.THROW and not ctx.player.kit.gliding:
			ctx.player.refresh_air()
		elif fact == CatchNet.CATCH:
			if contraptions.has(ctx.flow.stage()):
				contraptions[ctx.flow.stage()].rest_air()
			# The net has just explained itself, so its page is filled in without a card.
			for page in codex_world.note("net", {"at": ball}):
				ctx.codex.mark_known(page["id"])


# Whether the net under the park has nothing to do with the ball right now.
func net_waits() -> bool:
	return catch_net != null and catch_net.state in [CatchNet.IDLE, CatchNet.FALLING]


# A machine that went through the net does not come back, however it got there.
func _lose_the_fallen(below: float) -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy.global_position.y < below and enemy.has_method("ring_out") and enemy.ring_outs_here():
			enemy.ring_out()


var _cut_gov_air_refilled := false


func _step_cut_governor(delta: float, _ball: Vector3, velocity: Vector3) -> void:
	if ctx == null or ctx.run == null or not ctx.run.has_method("override_on"):
		return
	if ctx.player == null or ctx.player.frozen():
		return
	var cruise: float = ctx.tuning.f("cruise")
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	if ctx.player.state.grounded:
		_cut_gov_air_refilled = false
	elif ctx.run.override_on("cruise_launch_air_reset") and not _cut_gov_air_refilled and flat_speed >= cruise:
		if ctx.player.state.air_actions < 1:
			ctx.player.state.air_actions = 1
			_cut_gov_air_refilled = true
	if ctx.run.override_on("stall_drains_hull") and ctx.player.state.grounded and flat_speed < cruise * 0.25:
		if ctx.flow == null or not ctx.flow.start_pick_open():
			ctx.run.damage(STALL_HP_PER_S * delta, "cut_governor")


func _on_park_warden_engaged(_stage: int) -> void:
	var enemy = ctx.flow.warden
	if is_instance_valid(enemy) and enemy.has_method("chunk_count"):
		_warden_total = enemy.chunk_count()
		_park_warden_chunks = _warden_total
	_warden_phase_to(1)
	if events != null:
		events.notify_warden_phase("engaged")


func _on_park_warden_posture(enemy: Node3D, _posture: float, staggered: bool) -> void:
	if enemy != ctx.flow.warden:
		return
	if events != null and staggered and not _park_warden_staggered:
		events.notify_warden_phase("stagger")
	_park_warden_staggered = staggered
	var phase_left: int = enemy.phase_chunks_left() if enemy.has_method("phase_chunks_left") else enemy.chunks_left()
	var left: int = mini(_park_warden_chunks, phase_left)
	for lost in range(_warden_total - _park_warden_chunks + 1, _warden_total - left + 1):
		if lost < _warden_total and events != null:
			events.notify_warden_phase("chunk_%d" % lost)
	_park_warden_chunks = left
	if left < _warden_total:
		_warden_phase_to(_warden_total - maxi(left, 1) + 1)


func _warden_phase_to(phase: int) -> void:
	while _warden_phase < mini(phase, _warden_total):
		_warden_phase += 1
		assert(_warden_phase <= _warden_total)
		ctx.events.fight_phase_changed.emit(WARDEN_FIGHT, _warden_phase, _warden_total)


func _awake_warden() -> Dictionary:
	return {"warden_at": ctx.flow.warden.global_position} if WhyCallout.warden_fight_live(ctx.flow) else {}


func _on_park_warden_broken(_stage: int) -> void:
	if is_instance_valid(pipe_works):
		pipe_works.sink(PipeWorks.WITH_WARDEN, true)
	if events != null:
		events.notify_warden_phase("broken")


func _publish(raw_facts: Array) -> void:
	for raw: Variant in raw_facts:
		if raw is Dictionary:
			var raw_dict: Dictionary = raw
			var fact := WorldFacts.event_from_dict(raw_dict)
			if fact != null:
				_publish_fact(fact)


func _publish_fact(fact: WorldFacts.WorldEventFact) -> void:
	var bus: Variant = ctx.events
	if fact is WorldFacts.EventAnnounced:
		var ann := fact as WorldFacts.EventAnnounced
		var place := _announced_at(ann)
		if place.is_finite():
			_event_places[ann.id] = place
		bus.event_announced.emit(ann.id, ann.seconds, place)
	elif fact is WorldFacts.EventStarted:
		bus.event_started.emit((fact as WorldFacts.EventStarted).id)
	elif fact is WorldFacts.EventEnded:
		var ended := fact as WorldFacts.EventEnded
		_event_places.erase(ended.id)
		bus.event_ended.emit(ended.id, ended.outcome)
	elif fact is WorldFacts.EventMilestone:
		var ms := fact as WorldFacts.EventMilestone
		ctx.run.record_milestone(ms.id)
		ctx.run.add_event_core(terrain.drop_point(ms.at.x, ms.at.y, 1.0))
	elif fact is WorldFacts.EventScrap:
		var scrap := fact as WorldFacts.EventScrap
		ctx.run.add_scrap(scrap.amount, scrap.at)
		ctx.run.add_cogs(scrap.amount)
	elif fact is WorldFacts.EventProgress:
		var prog := fact as WorldFacts.EventProgress
		bus.event_progress.emit(prog.id, prog.fraction)
	elif fact is WorldFacts.EventMiniboss:
		_spawn_miniboss((fact as WorldFacts.EventMiniboss).at)
	elif fact is WorldFacts.EventGate:
		var gate := fact as WorldFacts.EventGate
		_discover(codex_world.note("gate", {"id": gate.id, "at": terrain.drop_point(gate.at.x, gate.at.y, 1.0),
			"tier": ctx.player.speed_tier()}))
	elif fact is WorldFacts.EventTerrainSwap:
		_swap((fact as WorldFacts.EventTerrainSwap).id)
	elif fact is WorldFacts.EventWorldFact:
		var wf := fact as WorldFacts.EventWorldFact
		bus.world_fact.emit(wf.fact, wf.at)
		if is_instance_valid(neutral_works) and wf.phase == "land" and not (wf.fact in NEUTRAL_WORKS_FACTS):
			neutral_works.note_world_hazard(wf.at, 12.0, wf.fact if wf.fact != "" else "world_hazard")


func _announced_at(ann: WorldFacts.EventAnnounced) -> Vector3:
	if not ann.has_at or ann.is_weather:
		return Vector3.INF
	if ann.raw_at is Vector2:
		var pt: Vector2 = ann.raw_at
		return terrain.drop_point(pt.x, pt.y, 0.0)
	var pos: Vector3 = ann.raw_at
	return pos


static func miniboss_kind_for_world(world_num: int) -> String:
	return ParkDefs.MINIBOSSES[clampi(world_num, 1, 3)]


func spawn_miniboss_at(at: Vector2) -> void:
	_spawn_miniboss(at)


func _spawn_miniboss(at: Vector2) -> void:
	var rect: Rect2 = terrain.map().play_rect
	var x := clampf(at.x, rect.position.x, rect.end.x)
	var z := clampf(at.y, rect.position.y, rect.end.y)
	var world_num: int = director.world if director != null else int(ctx.stages.world_of(ctx.run.stage))
	var mb_kind := miniboss_kind_for_world(world_num)
	var drop := ROGUE_CLEARANCE if mb_kind != MINIBOSS_KIND else 2.4
	last_miniboss_at = terrain.drop_point(x, z, drop)
	if ctx.calm or not ctx.can_spawn():
		return
	var enemy = ctx.spawner.spawn_enemy(mb_kind, last_miniboss_at)
	if enemy == null and mb_kind != MINIBOSS_KIND:
		enemy = ctx.spawner.spawn_enemy(MINIBOSS_KIND, terrain.drop_point(x, z, 2.4))
	if enemy == null:
		ctx.spawner.spawn_enemy(MINIBOSS_FALLBACK, terrain.drop_point(x, z, 2.4))


func _watch_rogue(ball: Vector3) -> void:
	if not RogueDirector.wakes(rogue_plan, ball) or _warden_is_next(rogue_plan.get("place", {}), ball):
		return
	var plan: Dictionary = rogue_plan
	rogue_plan = {}
	_rogue_met = plan
	if ctx.calm or not ctx.can_spawn():
		return
	var rect: Rect2 = terrain.map().play_rect
	var stand := RogueDirector.stand(plan, ball)
	var beside: Vector3 = activities.beside_rides(Vector3(stand.x, 0.0, stand.y), ROGUE_BESIDE_M)
	var x := clampf(beside.x, rect.position.x, rect.end.x)
	var z := clampf(beside.z, rect.position.y, rect.end.y)
	rogue = ctx.spawner.spawn_enemy(String(plan.kind), terrain.drop_point(x, z, ROGUE_CLEARANCE))
	if rogue != null and rogue.has_method("fit_site"):
		rogue.meet(int(plan.get("meeting", 1)))
		rogue.take_place(plan.get("place", {}))
		rogue.keep_beside(activities.beside_rides)
		rogue.fit_site(float(plan.radius_m))  # gone-name-ok
		rogue.take_up(plan.get("kept", {}))
		rogue.left.connect(_on_rogue_left.bind(rogue), CONNECT_ONE_SHOT)
		rogue.arrived.connect(rogue_changed.emit, CONNECT_ONE_SHOT)
		if rogue.has_signal("beaten_off"):
			rogue.beaten_off.connect(_on_rogue_beaten_off, CONNECT_ONE_SHOT)
		rogue.clanked.connect(func(at: Vector3): _park_sfx("clank", at, -4.0, 1.25))
		RunFacts.note(ctx.run, String(rogue.row.fact) + "_met")


# In a big fight, or with a Warden waking next, no other machine fights the ball. A place may set its own line.
func _warden_is_next(place: Dictionary, ball: Vector3) -> bool:
	if ctx.flow == null:
		return false
	return ctx.flow.big_fight_on() or (RogueDirector.ends(place, ball) if place.has("ends_past_z") else ctx.flow.on_warden_ground(ball))


# What the roaming rogue has lost so far, for a run that is continued later; null while this park is not built.
func _rogue_lost() -> Variant:
	if events == null:
		return null
	if is_instance_valid(rogue) and not rogue.is_dead():
		return {"site": _rogue_met.get("site", ""), "kept": rogue.keeps()}
	return {"site": rogue_plan.site, "kept": rogue_plan.kept} if rogue_plan.has("kept") else {}


# It flees, and what fell off it lies there to be rolled over.
func _on_rogue_beaten_off(at: Vector3, scrap: int) -> void:
	ctx.given.take(ROGUE)
	var rng := RandomNumberGenerator.new()
	rng.seed = _stage_seed ^ 0x0ff
	if is_instance_valid(ctx.build):
		ctx.build.scrap.drop(terrain.loot_point(at, ctx.player.ball_position()), scrap, rng, true)
	ctx.events.world_fact.emit("rogue_beaten_off", at)


func _on_rogue_left(_at: Vector3, wound: String, body: Node3D) -> void:
	if wound != "":
		RunFacts.note(ctx.run, String(body.row.fact) + "_mark", wound)
	if rogue == body:
		if body.sent_home:
			rogue_plan = _rogue_met.merged({"kept": body.keeps()}, true)
		rogue = null


func _on_rogue_died(_at: Vector3, _scrap: int, body: Node3D) -> void:
	if rogue == body:
		rogue = null
		ctx.given.take(ROGUE)


# Whether the player steers, aims or looks about, or a boss, a ride or an event near by has them here, so that nobody sets
# the ball back.
# A fight in the field is not in it: _foes_at knows when that has come to nothing.
func _held_at(ball: Vector3) -> bool:
	var hands = ctx.player.intent
	if hands.busy_hands() or hands.move.length_squared() >= PUSHING and ctx.player.state.velocity.length() >= STUCK_MPS:
		return true
	if ctx.camera != null and ctx.camera.looking():
		return true
	var busy = ctx.get("screen_busy")
	if busy != null and (busy.named_fight() and not busy.field_fight() or busy.riding()):
		return true
	return _event_places.values().any(func(at: Vector3) -> bool: return at.distance_to(ball) < EVENT_NEAR_M)


# The nearest machine that lives within FOE_NEAR_M of the ball, and whether one strikes. A fight counts as one at the edge.
func _foes_at(ball: Vector3) -> Dictionary:
	var busy = ctx.get("screen_busy")
	var seen := {"off": FOE_NEAR_M if busy != null and busy.fighting() else INF, "strikes": false}
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy is Node3D or enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var off: float = enemy.global_position.distance_to(ball)
		if off >= FOE_NEAR_M:
			continue
		seen.off = minf(seen.off, off)
		seen.strikes = seen.strikes or enemy.is_in_group(AttackBudget.ATTACKING) or enemy.has_method("winding_up") and enemy.winding_up()
	return seen


# How lost a ball is on land in the park that no way leads back from, 1 when it is to be set back.
func lost_share() -> float:
	return _lost_land.share() if _lost_land != null else 0.0


func ball_set_back() -> void:
	if _lost_land != null:
		_lost_land.came_back()


func _watch_ground(delta: float, ball: Vector3) -> void:
	codex_world.advance(delta)
	var grounded: bool = ctx.player.state.grounded
	terrain.rolled(delta, ball, ctx.player.state.velocity, ctx.player.state.on_floor())
	if _lost_land != null:
		_lost_land.roll(delta, ball, ctx.player.state.velocity, ctx.player.state.on_floor(), _held_at, _foes_at)
	if _was_grounded and not grounded:
		_discover(codex_world.note("airborne", {"at": ball, "off_kicker": terrain.map().near_kicker_lip(Vector2(ball.x, ball.z))}))
	elif grounded and flood.in_basin(ball) and flood.surface_y() > terrain.height(ball.x, ball.z):
		_discover(codex_world.note("grounded", {"at": ball, "over_water": true}))
	var map = terrain.map()
	if grounded and map.has_method("net_deck_height"):
		var on := "barge" if _on_barge else ("deck" if map.material_at(ball.x, ball.z) == "net" else "island")
		_discover(codex_world.note("footing", {"at": ball, "on": on}))
	_on_barge = false
	_was_grounded = grounded


func _step_cinder(delta: float, ball: Vector3) -> void:
	var heat := cinder_heat.step_at(delta, _on_cinder and not ctx.calm, ctx.run.hp, ball, _element_field())
	contraptions[ctx.flow.stage()].set_cinder_glow(float(heat["glow"]))
	if String(heat["fact"]) != "":
		ctx.events.world_fact.emit(String(heat["fact"]), ball)
		if heat["fact"] == CinderHeat.COOL_FACT:
			contraptions[ctx.flow.stage()].steam(ball)
	if float(heat["damage"]) > 0.0:
		var run: Object = ctx.run
		run.call("damage", float(heat["damage"]), CinderHeat.SOURCE)


func _on_player_blow(blow: Dictionary) -> void:
	var crowd: Director = director
	if crowd != null and crowd.rhythm != null:
		var full: float = ctx.run.max_hp
		var hull: float = blow.get("hull", 0.0)
		crowd.rhythm.hurt(hull / maxf(1.0, full))


func _on_enemy_killed(_kind: String, at: Vector3, _scrap: int) -> void:
	horde.count_fallen(1)
	if ctx.flow.in_stage() and codex_world.needs_kill_check():
		_discover(codex_world.note("kill", {"at": at, "in_water": flood.submersion(at) > 0.0}))


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if is_instance_valid(neutral_works):
		neutral_works.note_slam(at)
	if contraptions.has(ctx.flow.stage()):
		contraptions[ctx.flow.stage()].note_slam(at)
	if ctx.flow.in_stage():
		_discover(codex_world.note("slam", {"at": at}))
	if breach != null and ctx.flow.in_stage():
		var opened: Array[String] = breach.slam(at)
		for id in opened:
			_swap(id)
			_mark("breach_plate", at)
			ctx.events.world_fact.emit(Breach.FACT, at)
		if not opened.is_empty():
			_breach_strike(opened, at, strength)


func _breach_strike(opened: Array[String], at: Vector3, strength: float) -> void:
	const Augments := preload("res://src/movement/augments.gd")
	var enemies := get_tree().get_nodes_in_group("enemy").filter(func(e):
		return is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) and e.global_position.y < at.y - 2.0)
	var force := Augments.SLAM_KNOCK * strength
	for i in breach.under(opened, enemies.map(func(e): return e.global_position)):
		var enemy: Node3D = enemies[i]
		var flat := Vector3(enemy.global_position.x - at.x, 0.0, enemy.global_position.z - at.z)
		ctx.spawner.deal_proc_hit(enemy, "slam", force, flat, force, "", "drop_or_slam", "slam")


func _on_jumped(_air: bool) -> void:
	if not ctx.flow.in_stage() or events == null or events.squall == null:
		return
	var squall = events.squall
	var v: Vector3 = ctx.player.state.velocity
	var flat := Vector2(v.x, v.z)
	var tailwind: bool = squall.intensity() >= SAIL_WIND and flat.length() >= ctx.tuning.f("cruise") \
		and flat.normalized().dot(squall.wind) >= TAILWIND
	_discover(codex_world.note("jump", {"at": ctx.player.ball_position(), "tailwind": tailwind}))


func _on_element_resolved(_element: String, material: String, behaviour: String, at: Vector3) -> void:
	if ctx.flow.in_stage():
		_discover(codex_world.note("element", {"material": material, "behaviour": behaviour, "at": at}))


func _discover(fired: Array) -> void:
	for entry in fired:
		discoveries.append(entry)
		ctx.codex.mark_discovered(entry["id"], entry["at"])


func _spawn_vault() -> void:
	if not ctx.stages.has_vault() or ctx.calm or not ctx.can_spawn():
		return
	var at: Vector3 = terrain.vault_point(ctx.flow.stage()) + Vector3.UP * 2.4
	var node = ctx.spawner.spawn_enemy(VAULT_KIND, at)
	if node is Node3D:
		vault = node
		view.set_vault(at, true, ctx.spawner.plating_of(node) if ctx.spawner.has_method("plating_of") else -1.0)


func _author_director(def := {}) -> void:
	director.author(def, ctx.stages)
	_attackers_changed()
	_director_scan_tick = 0
	_director_alive_cached = -1
	director.land_every = LAND_EVERY
	_landed.clear()
	_live_here.clear()
	_pack_seen.clear()


func director_alive() -> int:
	return maxi(0, get_tree().get_nodes_in_group("enemy").size() - activities.standing())


func _hold_crowd() -> void:
	var warden = ctx.flow.warden
	var spec = warden.get("spec") if is_instance_valid(warden) else null
	if spec is Dictionary:
		var off: Vector3 = warden.global_position - ctx.player.shown_position()
		director.near_warden(spec, Vector2(off.x, off.z).length())


# How long one count of the free machines holds.
const ATTACKERS_S := 0.1
var _attackers := 0
var _attackers_until := -1


# The machines free to fight near the ball: none that somebody holds, none that guards a site.
func attackers() -> int:
	var now := Engine.get_physics_frames()
	if now >= _attackers_until:
		_attackers = _count_attackers()
		_attackers_until = now + maxi(1, floori(ATTACKERS_S * Engine.physics_ticks_per_second + 0.001))
	return _attackers


# After this the next question counts anew, so that two machines let go together never both take the last place.
func _attackers_changed() -> void:
	_attackers_until = -1


func _count_attackers() -> int:
	var at: Vector3 = ctx.player.shown_position()
	return get_tree().get_nodes_in_group("enemy").filter(func(enemy: Node) -> bool:
		return enemy is Node3D and enemy.get("hangs") != true and not (enemy.has_method("is_dead") and enemy.is_dead()) \
			and Director.holds(str(enemy.get("kind")), Vector2(enemy.global_position.x, enemy.global_position.z), Vector2(at.x, at.z)) \
			and not activities.keeps(enemy)).size()


# Crews at their posts, guards and rogues do not come to the ball. They take a place in the crowd only once it is with them,
# or the six places of the first minute are full of machines the player never meets.
func director_held(dismiss_left := false) -> int:
	var at: Vector3 = ctx.player.shown_position()
	var ball := Vector2(at.x, at.z)
	var held := 0
	var large := 0
	var total := 0
	var living := 0
	var far_off := 0
	director.yard_packs.clear()
	director.close_packs.clear()
	var limited: bool = director.limits_at(ball)
	director.strike_near = false
	var crowd: Director = director
	crowd.pack_near = false
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy is Node3D:
			continue
		var spot := Vector2(enemy.global_position.x, enemy.global_position.z)
		var dead: bool = enemy.has_method("is_dead") and enemy.is_dead()
		if dismiss_left and enemy.has_meta("pack_seq") and not enemy.has_meta("yard_crew") \
				and Director.leaves(spot, ball) and not dead:
			dismiss(enemy)
			continue
		# Those at a post far from the ball belong to the park and take no place from the others.
		living += int(not dead and (enemy.has_meta("pack_seq") or spot.distance_to(ball) <= Director.HOLD_M))
		far_off += int(not dead and enemy.has_meta("pack_seq") and spot.distance_to(ball) > LEFT_M)
		if activities.keeps(enemy):
			continue
		total += 1
		var kind = enemy.get("kind")
		var named := String(kind) if kind != null else ""
		if limited:
			_tell_yard(enemy, named, spot, ball)
		elif director.rhythm != null and not director.strike_near and spot.distance_to(ball) <= Director.STRIKE_M:
			director.strike_near = _strikes(enemy)
		if director.rhythm != null and enemy.has_meta("pack_seq") and not dead:
			crowd.tell_pack(spot, ball)
		if Director.holds(named, spot, ball) and (enemy.has_meta("pack_seq") or spot.distance_to(ball) <= Director.STRIKE_M):
			held += 1
			if director.is_large(named):
				large += 1
	director.large_near = large
	crowd.alive_in_all = living
	crowd.far_off = far_off
	return Director.held_count(held, total, director.total_cap())


func _tell_yard(enemy: Node3D, kind: String, spot: Vector2, ball: Vector2) -> void:
	if enemy.has_method("is_dead") and enemy.is_dead():
		return
	var seq := int(enemy.get_meta("pack_seq", -1))
	if seq >= 0 and not director.yard_packs.has(seq) and director.counts_at(kind, spot, ball):
		director.yard_packs.append(seq)
	if spot.distance_to(ball) > Director.STRIKE_M:
		return
	if seq >= 0 and not director.close_packs.has(seq):
		director.close_packs.append(seq)
	if _strikes(enemy):
		director.strike_near = true


# A dive or a shell at a rolling ball takes no turn, but it winds up like the rest.
func _strikes(enemy: Node3D) -> bool:
	return enemy.is_in_group(AttackBudget.ATTACKING) or (enemy.has_method("winding_up") and enemy.winding_up())


# The perches of the dispatchers that live and of those on their way.
func _held_perches() -> Array:
	var out := []
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if "perch_top" in enemy and not enemy.is_dead():
			out.append(enemy.perch_top)
	for arrival in director.arrivals:
		if arrival.has("perch"):
			var foot: Vector2 = arrival.get("exit", arrival.at)
			out.append(arrival.perch if Vector3(arrival.perch).is_finite() else Vector3(foot.x, 0.0, foot.y))
	return out


# A double shift adds a second hull beside each post except the perched
# dispatcher. Feed the same sites to the warning and the actual spawn.
static func arrival_sites(wave: Array, double_shift: bool) -> Array:
	if wave.is_empty():
		return wave
	var sites := []
	for member: Dictionary in wave:
		var site := member
		if member.has("exit"):
			site = member.duplicate()
			site.at = member.exit
		sites.append(site)
		var rank: Dictionary = site.get("rank", {})
		var twinned: bool = double_shift and Director.KIND_NAMES[site.kind] != "dispatcher"
		if twinned and not rank.is_empty():
			twinned = not bool(rank["lead"]) and int(rank["nth"]) < PackMuster.MAX_PACK - int(rank["of"])
		if twinned:
			if not site.has("exit"):
				site = site.duplicate()
				sites[-1] = site
			site.half = true
			var twin := site.duplicate()
			twin.at += Vector2(-site.forward.y, site.forward.x) * 1.6 if site.has("forward") else Vector2(-2.6 if rank.get("twin_left", false) else 2.6, 0.0)
			sites.append(twin)
	return sites


func leader_fell(leader: Node3D, kind: String, away: Vector3, threat: float) -> Node3D:
	return DeathLeavings.leave(leader, kind, away, threat, ctx.spawner, terrain)


func _camp_rows(table: Dictionary, none: Variant) -> Variant:
	var map = terrain.map()
	return table.get(String(map.title), none) if "title" in map else none


# Set up while the ball is still far off, and only once for each stage.
func _step_camp_race(ball: Vector3) -> void:
	if _race_ready or ctx.calm or ctx.spawner == null:
		return
	var row: Dictionary = _camp_rows(CampWork.Acts.RACES, {})
	if row.is_empty() or Vector2(ball.x, ball.z).distance_to(row.from) > float(row.sets_up_m):
		return
	_race_ready = true
	if Vector2(ball.x, ball.z).distance_to(row.from) < float(row.starts_m):
		return
	var pack := []
	for i in row.kinds.size():
		var enemy: Node3D = ctx.spawner.spawn_enemy(row.kinds[i], terrain.drop_point(row.from.x + 4.0 * i - 2.0, row.from.y, 1.5))
		if enemy != null:
			pack.append(enemy)
	if not pack.is_empty():
		CampWork.line_up(row, pack, ctx.root, ctx.player, terrain, ctx.events)


func _step_camp_posts(ball: Vector3) -> void:
	if ctx.calm or ctx.spawner == null:
		return
	for row in _camp_rows(CampWork.Acts.POSTS, []):
		var away := Vector2(ball.x, ball.z).distance_to(row.at)
		if _posts_up.has(row.id) or away > float(row.sets_up_m):
			continue
		_posts_up[row.id] = true
		if away < WORK_FROM_M:
			continue
		var pack := []
		for i in row.kinds.size():
			var enemy: Node3D = ctx.spawner.spawn_enemy(row.kinds[i], terrain.drop_point(row.at.x + 4.0 * i - 2.0, row.at.y, 1.5))
			if enemy != null:
				pack.append(enemy)
		CampWork.gather(pack, ctx.root, ctx.player, terrain, ctx.events, Vector3(row.way.x, 0.0, row.way.y), INF, Vector2.INF, row)


func _ball_now() -> Vector3:
	var ball: Node = ctx.player
	var at: Vector3 = ball.call(&"shown_position")
	return at


# A horde is told by the siren, by the alarm mast that goes up where its first machine lands, and by a mark at the picture's
# edge if that place is out of sight.
func tell_horde() -> void:
	var ball := _ball_now()
	var ground: Object = terrain
	horde.step(director, Vector2(ball.x, ball.z), Callable(ground, &"drop_point"), ctx.events, view, ctx.calm)


# The horde's light machines, once for the whole game: they come when its siren ends and run when its rest begins.
func _raise_crowd() -> void:
	light_horde = HordeCrowd.new()
	add_child(light_horde)
	var ground: Object = terrain
	light_horde.pay = func(at: Vector3, cogs: int) -> void:
		var build: Object = ctx.build
		var scrap: Object = ctx.build.scrap
		if not build.call(&"scrapless"):
			scrap.call(&"drop_cogs", ground.call(&"loot_point", at, _ball_now()), cogs)
	var spawner: Object = ctx.spawner
	light_horde.nip = Callable(spawner, &"crowd_nips") if spawner != null and spawner.has_method(&"crowd_nips") else Callable()
	light_horde.fell = func(at: Vector3, count: int) -> void:
		horde.mow(count, at)
		_park_sfx("clank", at, -10.0 + minf(8.0, count), 1.25)
	light_horde.came_in = horde.count_sent
	light_horde.way_in = _crowd_way_in
	var _called := horde.horde_called.connect(func(_at: Vector3, _asked: bool) -> void:
		var crowd: Director = director
		var gates: Array[Vector3] = []
		for gate: Vector2 in crowd.horde_gates():
			gates.append(ground.call(&"drop_point", gate.x, gate.y, 0.0))
		light_horde.told(gates))
	var _begun := horde.horde_begun.connect(light_horde.begin)
	var _ended := horde.horde_ended.connect(func(_asked: bool, _mown: int, _left: bool) -> void: light_horde.leave())


# A fresh place in the way of the ball, INF for none.
func _crowd_way_in() -> Vector3:
	var crowd: Director = director
	var ground: Object = terrain
	var told: Object = ctx
	var ball := _ball_now()
	var speed: Vector3 = ctx.player.state.velocity
	var ahead: Vector3 = told.call(&"heading")
	var spot: Vector2 = crowd.spawn_spot(Vector2(ball.x, ball.z), Vector2(speed.x, speed.z), Vector2(ahead.x, ahead.z))
	return ground.call(&"drop_point", spot.x, spot.y, 0.0) if spot.is_finite() else Vector3.INF


# A park starts: its own kind of light machine, and every blow and shot of the player's is told to them.
func _enter_crowd(stage: int) -> void:
	if light_horde == null:
		_raise_crowd()
	var ground: Object = terrain
	var here: Object = ground.call(&"map")
	light_horde.enter(LightCrowdRows.row(stage), ground, light_horde.get_world_3d().direct_space_state,
		ctx.player.Tuning.RADIUS, _stage_seed + stage, float(here.call(&"sky_below")) if here.has_method(&"sky_below") else -INF)
	ctx.crowd_struck = light_horde.struck
	ctx.crowd_shot = light_horde.shot


func _end_crowd() -> void:
	ctx.crowd_struck = Callable()
	ctx.crowd_shot = Callable()
	if light_horde != null:
		light_horde.forget()


func _step_crowd(delta: float, ball: Vector3) -> void:
	if light_horde == null:
		return
	var crowd: Director = director
	light_horde.mind(crowd.charging, crowd.rhythm_held())
	if crowd.horde_spent():
		light_horde.no_more()
	light_horde.step(delta, ball, ctx.player.state.velocity)
	crowd.light_near = light_horde.is_on()
	var told: Object = ctx
	if crowd.rhythm_held():
		_leaders_stop()
	var gate_flight: Object = launch
	var carried: bool = ride != null or gate_flight.call(&"flying")
	horde_leaders.step(delta, horde.is_on() and crowd.horde_strikes() and not carried, ball, ctx.player.state.velocity, told.call(&"heading"),
		LandingBook.row().warn, _leaders(), _leader_throws, _leader_winds)


# What its leaders threw bursts in the air as a gate opens or a Warden begins.
func _leaders_stop() -> void:
	for shot in get_tree().get_nodes_in_group("leader_shot"):
		shot.call(&"call_off")


func _leader_winds(leader: Node3D, seconds: float) -> void:
	var root: Object = ctx.root
	var shown: Object = root.get("presentation")
	if shown != null:
		shown.call(&"leader_winds", leader, seconds)


func _leaders() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var one := enemy as EnemyBase
		if one != null and one.leads_pack and not one.is_dead():
			out.append(one)
	return out


func _leader_throws(leader: Node3D, landing: Vector3, flight: float) -> void:
	var spawner: Object = ctx.spawner
	if spawner != null and spawner.has_method(&"leader_throws"):
		spawner.call(&"leader_throws", leader, landing, flight, light_horde.look)


## Where a told horde lands, where the lamp of its sign is, and how much of the sign is over. Empty when none is on its way.
func coming_horde() -> Dictionary:
	var row := horde.coming()
	if not row.is_empty():
		row["lamp"] = row["at"] + Vector3.UP * EventView.HordeMast.HIGH_M
	return row


func _step_director(delta: float) -> void:
	if crown_works != null and crown_works.quiet():
		if light_horde != null:
			light_horde.mind(false, true)
			_leaders_stop()
			light_horde.step(delta, _ball_now(), ctx.player.state.velocity)
		return
	var stands: String = ctx.flow.state_name()
	director.charging = stands == "beacon"
	var pack_mind: Director = director
	pack_mind.away = stands in ["gates", "launch"]
	var park_flow: Object = ctx.flow
	pack_mind.fighting = park_flow.call(&"big_fight_on")
	director.spike = director.charging or events.spike()
	director.heft_class = ctx.run.heft_class()
	_build_clock += delta
	if _build_clock >= BUILD_REFRESH and ctx.spawner != null and ctx.spawner.has_method("build_read"):
		_build_clock = 0.0
		director.build = ctx.spawner.build_read()
	_director_scan_tick += 1
	_hold_crowd()
	if _director_alive_cached <= CrowdPace.FROM or (_director_scan_tick % (6 if _director_alive_cached > CrowdPace.HORDE_FROM else 3)) == 0 or not director.arrivals.is_empty():
		_director_alive_cached = director_held(true)
	_look_for_packs()
	if director.needs_room(_director_alive_cached) or _director_scan_tick % 12 == 0 and pack_mind.horde_wants_room():
		var gone := _make_room()
		_director_alive_cached -= gone
		pack_mind.alive_in_all -= gone
		pack_mind.far_off -= gone
	var alive := _director_alive_cached
	var ball: Vector3 = ctx.player.ball_position()
	_step_camp_race(ball)
	_step_camp_posts(ball)
	_step_crowd(delta, ball)
	var v: Vector3 = ctx.player.state.velocity
	var forward: Vector3 = ctx.heading()
	director.all_packs_elite = ctx.run != null and ctx.run.has_method("override_on") and ctx.run.override_on("all_packs_elite")
	var pack_director: Director = director
	if is_instance_valid(crews):
		var crews_script: GDScript = crews.get_script()
		var big_fight: bool = park_flow.call("state_name") in crews_script.get("BIG_FIGHTS")
		crews.set("big_fight", big_fight)
		pack_director.mind_the_crews(delta, crews.call("whereabouts"), Vector2(ball.x, ball.z), big_fight)
	else:
		pack_director.mind_the_crews(delta, [], Vector2(ball.x, ball.z), false)
	var due: Array = director.advance(delta, alive, Vector2(ball.x, ball.z), Vector2(v.x, v.z), Vector2(forward.x, forward.z), _home_alive)
	tell_horde()
	for tier in director.take_threat_rises():
		ctx.events.threat_rose.emit(tier)
	if not ctx.calm and not director.arrivals.is_empty():
		var out_s: Dictionary = director.warn_home_crews()
		for id: String in out_s:
			ctx.destructibles.open_piece_door("camp_" + id, float(out_s[id]) + Director.EXIT_INTERVAL + 0.8)
	var warnings: Array = director.arrivals
	if ctx.calm and not warnings.is_empty():
		warnings = warnings.filter(func(a: Dictionary): return a.get("requested", false))
	for arrival in director.arrivals:
		if Director.KIND_NAMES[arrival["kind"]] == "dispatcher":
			terrain.prepare_perches()
			if not arrival.has("perch"):
				var way_in: Vector2 = arrival.get("exit", arrival.at)
				var held := _held_perches()
				var perch := ArrivalPlaces.perch(terrain, Vector3(way_in.x, 0.0, way_in.y), ctx.flow.stage(), held)
				if not perch.is_finite():
					arrival["exit" if arrival.has("exit") else "at"] = ArrivalPlaces.mast(way_in, held)
				arrival.perch = perch
	var double_shift: bool = ctx.run != null and ctx.run.has_method("override_on") and ctx.run.override_on("half_guard_double_count")
	view.show_arrivals(arrival_sites(warnings, double_shift))
	for spawn: Dictionary in arrival_sites(due, double_shift):
		_land(spawn, ball)
	@warning_ignore("unsafe_method_access")
	var landing: bool = director.still_landing()
	if not landing and not _landed.is_empty():
		_gather_landed(ball)
	var pressure: float = minf(1.0, director.pressure(alive) + events.pressure_bonus())
	if absf(pressure - _pressure) >= PRESSURE_STEP:
		_pressure = pressure
		ctx.events.pressure_changed.emit(pressure)


func _land(spawn: Dictionary, ball: Vector3) -> void:
	if ctx.spawner == null or (ctx.calm and not spawn.get("requested", false)):
		return
	var at: Vector2 = spawn["at"]
	var kind_name: String = Director.KIND_NAMES[spawn["kind"]]
	var affix := String(spawn.get("affix", ""))
	var perch := Vector3.INF
	if kind_name == "dispatcher":
		perch = spawn["perch"] if spawn.has("perch") else ArrivalPlaces.perch(terrain, Vector3(at.x, 0.0, at.y), ctx.flow.stage(), _held_perches())
	var point: Vector3 = terrain.drop_point(at.x, at.y, 1.0 if spawn.has("forward") else 2.4)
	if Vector2(point.x - ball.x, point.z - ball.z).length() < Director.MIN_GAP:
		return
	var hp_mult := 0.5 if spawn.get("half", false) else 1.0
	var enemy: Node3D
	if spawn.has("rank") and ctx.spawner.has_method("muster"):
		enemy = ctx.spawner.muster(spawn["rank"], point, affix, perch, hp_mult, director.world if affix != "" else 0)
	elif affix != "":
		enemy = ctx.spawner.spawn_enemy(kind_name, point, affix, perch, hp_mult, director.world)
	else:
		enemy = ctx.spawner.spawn_enemy(kind_name, point, affix, perch, hp_mult)
	if enemy != null:
		enemy.set_meta("pack_seq", int(spawn.get("pack", -1)))
		if not spawn.has("forward") and point.distance_to(ball) > WORK_FROM_M:
			_landed.get_or_add(int(spawn.get("pack", -1)), []).append(enemy)
		if spawn.has("tag"):
			enemy.set_meta("called_by", spawn["tag"])
			director.note_landed(spawn["tag"])
		if spawn.has("home"):
			var hid := String(spawn["home"])
			track_home_enemy(enemy, hid)
			_live_here[int(spawn.get("pack", -1))] = true
			if spawn.has("forward"):
				var forward2: Vector2 = spawn.forward
				var spot := ArrivalPlaces.beyond(enemy, point, Vector3(forward2.x, 0.0, forward2.y), get_tree().get_nodes_in_group("enemy"))
				enemy.rally_to(spot, ArrivalPlaces.walk_seconds(point, spot))
	if spawn.get("elite", false) and enemy != null:
		enemy.set_meta("elite_pack", true)


# What landed goes to work as one group, so this waits for the last of them.
func _gather_landed(ball: Vector3) -> void:
	for pack_id in _landed:
		var stood: Array = _landed[pack_id]
		var pack := stood.filter(is_instance_valid)
		if pack.is_empty():
			continue
		var middle := Vector2.ZERO
		for enemy in pack:
			middle += Vector2(enemy.global_position.x, enemy.global_position.z) / pack.size()
		var place: Vector2 = CampWork.beside_the_lane(_camp_rows(CampWork.Acts.LANES, []), middle, Vector2(ball.x, ball.z))
		# Side on to the way the ball comes, so that the whole scene can be read.
		var to := Vector3(ball.x - place.x, 0.0, ball.z - place.y).normalized()
		var waits: bool = _first_pack or _live_here.has(pack_id)
		_first_pack = false
		CampWork.gather(pack, ctx.root, ctx.player, terrain, ctx.events, -to, INF if waits else WORK_MOST_S, place)
	_landed.clear()
	_live_here.clear()


func _on_reward_chosen(_part_id: String) -> void:
	if ctx.flow.riding_exit():
		return
	var player = ctx.player
	launch.gravity = ctx.tuning.f("gravity")
	var velocity := Launch.launch_velocity(player.state.velocity, ctx.flow.exit_speed(), ctx.heading())
	var start := Launch.rail_start(player.state.velocity)
	if Vector2(start.x, start.z).length() < 0.5:
		start = velocity
	player.set_velocity_now(start)
	launch.fire(player.ball_position(), velocity, start)
	ctx.events.launched.emit(velocity)


# Whether a ride has the ball just now: a cable, a launcher's arc, or the water out of the park.
func carries_ball() -> bool:
	return is_instance_valid(ride) or is_instance_valid(launch) and launch.flying() \
		or is_instance_valid(ctx.flow) and ctx.flow.ride_carrying()


func _hold_ride(delta: float) -> void:
	ctx.player.ride_on()
	if ctx.player.intent.jump_pressed:
		ride.let_go()
		shun_cables()
	ride.steer(delta, ctx.player.intent.move, ctx.player.held_heading())
	if ride.jammed(ctx.player.shown_position()):
		ride = null
		return
	var v = ride.step(delta)
	if v != null:
		ctx.player.set_velocity_now(v)
		return
	ctx.player.set_velocity_now(ride.release_velocity())
	ride = null


# Contraptions.still_lifts for the stage being played.
func still_lifts(near: Vector3, reach: float, still: bool) -> void:
	var stage: int = ctx.flow.stage()
	if contraptions.has(stage):
		contraptions[stage].still_lifts(near, reach, still)


# Contraptions.aim_lift for the stage being played.
func aim_lift(id: String, to: Vector3, heading: Vector3) -> Vector3:
	var stage: int = ctx.flow.stage()
	return contraptions[stage].aim_lift(id, to, heading) if contraptions.has(stage) else Vector3.INF


# Whether a cable of the park pulls the ball, not a launcher's arc or the water.
func on_cable() -> bool:
	return is_instance_valid(ride) and ride.mode == RideRail.LINE


# Whether a geyser or another launcher of the park has thrown the ball and it still flies.
func is_thrown() -> bool:
	return is_instance_valid(ride) and ride.mode == RideRail.ARC


# Who jumps off a cable, or rides along one in another way, is not caught again by its ring or by the next wheel's.
func shun_cables(id := "") -> void:
	var stage: int = ctx.flow.stage()
	if contraptions.has(stage):
		contraptions[stage].shun_cable(id)


# A pilot's own ride along a cable has reached its end.
func rode_cable(cable_ride) -> void:
	var stage: int = ctx.flow.stage()
	if contraptions.has(stage):
		contraptions[stage].rode_cable(cable_ride)


# The same for each ring the ball is in now, but not for a cable that starts at `but_from`.
func shun_rings(ball: Vector3, but_from: Vector3) -> void:
	var stage: int = ctx.flow.stage()
	if contraptions.has(stage):
		contraptions[stage].shun_rings(ball, but_from)


# A ball that was put elsewhere is no longer on the line or in the lift that carried it.
func let_ride_go() -> void:
	ride = null


func _show_ride() -> void:
	var presentation = ctx.root.get("presentation") if ctx.root != null else null
	if presentation != null and presentation.get("line_view") != null:
		presentation.line_view.set_ride(ride)


func _contraption_fact(frame: WorldFacts.ContraptionFrame) -> void:
	var forces := frame.forces
	var total := forces.total_accel(ctx.calm)
	if total != Vector3.ZERO:
		ctx.player.add_external_accel(total)
	if forces.steered:
		ctx.player.steered_by_ground()
	if forces.off_water:
		ctx.player.match_roll()
	if forces.has_thermal:
		_discover(codex_world.note("thermal", {"at": ctx.player.ball_position()}))
	if forces.has_carry:
		_on_barge = true
	for eff: WorldFacts.ContraptionEffect in frame.effects:
		if eff is WorldFacts.RideEffect:
			ride = (eff as WorldFacts.RideEffect).ride
			var player: Object = ctx.player
			player.call("end_smash")
			ctx.player.set_velocity_now(ride.velocity_at(0.0))
		elif eff is WorldFacts.WorldFactEffect:
			var wf := eff as WorldFacts.WorldFactEffect
			if wf.loud >= 0.0 and ctx.root.get("presentation") != null:
				ctx.root.presentation.audio.rising_air(wf.loud)
			ctx.events.world_fact.emit(wf.fact, wf.at)
		elif eff is WorldFacts.CodexEffect:
			var ce := eff as WorldFacts.CodexEffect
			_mark(ce.id, ce.at)
		elif eff is WorldFacts.FindEffect:
			var fe := eff as WorldFacts.FindEffect
			activities.pay_find(fe.id, fe.at, fe.rarities)
		elif eff is WorldFacts.LensRoomEffect:
			if ctx.camera != null:
				ctx.camera.set_room((eff as WorldFacts.LensRoomEffect).room)


func _swap(id: String) -> void:
	var m = terrain.map()
	var began := Time.get_ticks_usec()
	m.apply_swap(id, true)
	terrain.overlays.erase(id + "_before")
	if not terrain.overlays.has(id + "_after"):
		terrain.overlays.append(id + "_after")
	swap_log.append({"id": id, "usec": Time.get_ticks_usec() - began, "stage_time": events.stage_time})


func _mark(id: String, at: Vector3) -> void:
	discoveries.append({"id": id, "at": at})
	ctx.codex.mark_discovered(id, at)


func _watch_layer(delta: float, ball: Vector3) -> void:
	var m = terrain.map()
	if not m.has_method("layer_at"):
		return
	_chute_clock = maxf(0.0, _chute_clock - delta)
	_skylight_clock = maxf(0.0, _skylight_clock - delta)
	_glide_clock = maxf(0.0, _glide_clock - delta)
	if "marble_path" in m and m._polyline_channel(ball.x, ball.z, m.marble_path, m.MARBLE_HALF, m.MARBLE_WALL)[1] > 0.5:
		_chute_clock = 3.0
	if absf(ball.x - m.SKYLIGHT_X) < m.SKYLIGHT_DEPTH and ball.z > m.SKYLIGHT_Z.x and ball.z < m.SKYLIGHT_Z.y:
		_skylight_clock = 3.0
	if ctx.player.kit.gliding:
		_glide_clock = 4.0
	var grounded: bool = ctx.player.state.grounded
	if ride != null or launch.flying():
		_air_clock = 0.0
		_glide_clock = 0.0
		return
	_air_clock = 0.0 if grounded else _air_clock + delta
	if not grounded:
		if _air_clock > 1.0:
			_glide_clock = maxf(_glide_clock, 2.0)
		return
	var now: String = m.layer_at(ball)
	if now == layer:
		return
	var was := layer
	layer = now
	if was == "":
		return
	var fact: Signal = ctx.events.world_fact
	fact.emit("layer_" + now, ball)
	var via := ""
	if _chute_clock > 0.0:
		via = "chute"
	elif _skylight_clock > 0.0:
		via = "skylight"
	elif _glide_clock > 0.0:
		via = "glide_drop"
	if via != "":
		Signal(ctx.events, "world_fact").emit("ride_" + via, ball)


func _open_pick(stage: int) -> void:
	var tree = ctx.player.tree if "tree" in ctx.player else null
	if tree == null:
		return
	tree.max_depth = UpgradeTree.depth_cap(ctx.stages.world_of(ctx.run.stage)) if ctx.tuning.world_one() else UpgradeTree.DEPTHS
	tree.world_one = ctx.tuning.world_one() and ctx.stages.world_of(ctx.run.stage) == 1
	if _picks_opened.has(stage) or (ctx.run.pick_opened and stage == ctx.run.stage):
		return
	if ctx.tuning.world_one():
		if not _first_of_world(stage):
			return
	elif stage >= tree.max_depth:
		return
	_picks_opened[stage] = true
	if ctx.tuning.world_one() and not _pick_calm():
		_picks_waiting.append(stage)
		return
	tree.open_checkpoint()
	ctx.run.pick_opened = ctx.run.pick_opened or stage == ctx.run.stage


# Picks that are earned and not dealt yet, for whoever saves the run.
func owed_picks() -> Dictionary:
	return {"owed": _class_picks_owed, "waiting": _picks_waiting.duplicate(), "opened": _picks_opened.keys(), "turned": _turn_taken_in == ctx.run.stage}


# Picks that were earned but had not been dealt when the run was closed.
func owe_picks(left: Variant) -> void:
	if not left is Dictionary:
		return
	var saved: Dictionary = left
	_class_picks_owed = maxi(0, int(left.get("owed", 0)))
	_picks_waiting.clear()
	if left.get("turned", false):
		_turn_taken_in = ctx.run.stage
	for stage in saved.get("opened", []):
		_picks_opened[int(stage)] = true
	var waiting: Array = saved.get("waiting", [])
	for stage in waiting:
		if not int(stage) in _picks_waiting:
			_picks_waiting.append(int(stage))


func _first_of_world(stage: int) -> bool:
	return stage <= 1 or ctx.stages.world_of(stage - 1) != ctx.stages.world_of(stage)


# The turn of the craft: one choice when the pilot first rolls in the world behind a fallen boss.
func offer_turn() -> void:
	if _turn_checked == ctx.run.stage or not _pick_calm() or WhyCallout.warden_fight_live(ctx.flow):
		return
	_turn_checked = ctx.run.stage
	var tree = ctx.player.tree if "tree" in ctx.player else null
	if tree == null:
		return
	tree.open_turns(ctx.stages.world_of(ctx.run.stage))
	if not turn_park():
		_on_class_rise(ctx.run.heft_class(), 0.0)


# The same choice where the world was won, before the ride to the next one. True while a turn is still open.
func offer_turn_ahead() -> bool:
	var tree = ctx.player.tree if "tree" in ctx.player else null
	if tree == null:
		return false
	tree.open_turns(ctx.stages.world_of(ctx.run.stage + 1))
	return tree.turn_pending()


# The park has just called something up, or has the ball in it: a throw, a ride, a warning, an event around the ball.
func park_opens() -> bool:
	return ride != null or launch.flying() or events != null and (events.warning() or events.holds(ctx.player.ball_position()))


# The way out of a world's last park leads into its boss. The choice waits until the ball is down, so it never holds a jump.
func _offer_at_door() -> void:
	if _door_choice_waits and _pick_calm() and not WhyCallout.warden_fight_live(ctx.flow):
		_door_choice_waits = false
		var _offered := offer_last_turn()


# The last turn is chosen at the door of the last fight. Whoever owns that door calls this.
func offer_last_turn() -> bool:
	var tree = ctx.player.tree if "tree" in ctx.player else null
	return tree != null and tree.open_turns(ctx.stages.world_of(ctx.run.stage), true)


# In the park a turn opens, it is the only choice. Every other card waits one park.
func turn_park() -> bool:
	var world: int = ctx.stages.world_of(ctx.run.stage)
	var id: String = ctx.run.class_id()
	return turn_spent() or _first_of_world(ctx.run.stage) and CraftTurns.due(id, world) > CraftTurns.due(id, world - 1)


# A turn taken in this park was its one choice. In the run's last park the rest still comes, or it would be lost.
func turn_spent() -> bool:
	return _turn_taken_in == ctx.run.stage and not ctx.flow.run_ends_after(ctx.run.stage)


func _on_class_rise(heft_class: int, _heft: float) -> void:
	if not ctx.stages.PICK_ON_CLASS_UP or heft_class <= ctx.run.class_rewarded or turn_park():
		return
	_class_picks_owed += heft_class - ctx.run.class_rewarded
	ctx.run.class_rewarded = heft_class
	_deliver_class_picks()


func _deliver_class_picks() -> void:
	if _class_picks_owed <= 0 or not _pick_calm() or WhyCallout.warden_fight_live(ctx.flow):
		return
	var tree = ctx.player.tree if "tree" in ctx.player else null
	if tree == null:
		return
	tree.max_depth = UpgradeTree.depth_cap(ctx.stages.world_of(ctx.run.stage)) if ctx.tuning.world_one() else UpgradeTree.DEPTHS
	tree.world_one = ctx.tuning.world_one() and ctx.stages.world_of(ctx.run.stage) == 1
	var owed := _class_picks_owed
	_class_picks_owed = 0
	for _i in owed:
		tree.open_checkpoint()


func _pick_calm() -> bool:
	return ctx.player.state.grounded


func _deliver_waiting_picks() -> void:
	if _picks_waiting.is_empty() or not _pick_calm() or WhyCallout.warden_fight_live(ctx.flow):
		return
	var tree = ctx.player.tree
	for stage in _picks_waiting:
		tree.open_checkpoint()
		ctx.run.pick_opened = ctx.run.pick_opened or stage == ctx.run.stage
	_picks_waiting.clear()
