extends Node

const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FallWatch := preload("res://src/core/fall_watch.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Worlds := preload("res://src/core/worlds.gd")
const SECRETS_PATH := "res://src/core/secrets.gd"
const COMPANION_PATH := "res://src/core/companion.gd"
const RUN_STATE_PATH := "res://src/core/run_state.gd"
const GoalStops := preload("res://src/core/goal_stops.gd")
const PassedArches := preload("res://src/core/passed_arches.gd")
const RunStore := preload("res://src/core/run_store.gd")
const RunProgress := preload("res://src/core/run_progress.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const ChoiceWait := preload("res://src/core/choice_wait.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const SHIFT_VARIANTS_PATH := "res://src/core/shift_variants.gd"
const DEATH_CAUSE_PATH := "res://src/core/death_cause.gd"
const TRAIL_PATH := "res://src/core/trail.gd"
const LastDay := preload("res://src/core/last_day.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const DEATH_TIPS_PATH := "res://src/core/death_tips.gd"
const UPGRADE_TREE_PATH := "res://src/core/upgrade_tree.gd"
const START_PICK_CARD_PATH := "res://src/ui/start_pick_card.gd"
const VICTORY_LAP_PATH := "res://src/world/victory_lap.gd"
const SLAG_BOWL_PATH := "res://src/boss/arena.gd"
const EVENT_FAMILIES_PATH := "res://src/world/events/families.gd"
const ParkDefs := preload("res://src/core/park_defs.gd")
const PARK_MAP_PATH := "res://src/world/park/park_map.gd"
const Tuning := preload("res://src/movement/tuning.gd")
const WedgeRescue := preload("res://src/core/wedge_rescue.gd")


enum { TITLE, CLASS_SELECT, STAGE, BEACON, GATES, LAUNCH, SUMMARY, DEAD, BOSS, VICTORY, LAP }

# The spray of a ride hides all of the picture from here.
const SPRAY_SHUT := 0.99
const NAMES := ["title", "class_select", "stage", "beacon", "gates", "launch", "summary", "dead", "boss", "victory", "lap"]
const VICTORY_SECONDS := 2.5
const HELD_TOOL := "active"
const FORGE_SOLD := "forge_sold"
const BOSS_WON_KEY := "boss_won"
const LAUNCH_FLIGHT := 0.6
# How fast a ball still rises at the end of the short flight.
const LAUNCH_ENTRY_UP := 8.4
# A high throw ends with at least this much land ahead: nearer to its end the net brakes a fast ball (catch_net.gd).
const THROW_EDGE_M := 15.0
const THROW_LOOK_S := 0.1
# As long as the picture takes to close.
const RIDE_FLIGHT := 0.24
# So long it takes where the win ends with a word or with the way out: that end cannot be seen coming, so all of this is waited for.
const RIDE_LATE := 0.12
const ENTRY_LIFT := 14.0
const FIRST_DROP_SPEED := 0.8
const RESCUE_DEPTH := 14.0
# A ball under the floor that falls at least this fast, and has less than UNDER_S left to RESCUE_DEPTH, does not come back up.
const UNDER_FALL := 20.0
const UNDER_S := 1.0
const NET_DECK_SLACK := 2.0
const NET_DAMP := 0.5

var ctx
var start_card
var _pick_waits := false
# Frees a ball that solid bodies hold fast.
var wedged = WedgeRescue.new()
const START_CARD_TOP := 160.0
const BRIEFING_CENTRE := 0.6
var beacon
var state := TITLE
var classes: Array[Resource] = []
var beacon_seconds_override := -1.0
var force_warden := false
var sealed := false
var warden: Node3D = null
var gate = null
var boss_active := false
var boss_plating := 120.0
var in_arena := false
var death_cause := ""
var death_tip := ""
var _arrival := {}
var _last_hit_source := ""
# Names the picture of what dealt a blow: (source, body) to an id. Set by whoever draws it.
var foe_of := Callable()
var _victory_left := 0.0
var victory_plan := Callable()
var victory_veil := 0.0
# True while the win is still being told (hit, trophy, crew); the stage does not move on under it.
var victory_waits := Callable()
# Asked once the win has told all it has to tell and before the ride to the next world: true holds the ride back.
var before_ride := Callable()
var choice_wait := ChoiceWait.new()
const WIN_TELL_CAP := 12.0
# How much longer the player keeps the ball after a win, while the boss falls.
var play_out := 0.0
var _victory_hold := 0.0
var _win_roams := false
var _engaged := false
# The Warden is up only because a shift woke it before its time.
var _early := false
var _sighted := false
const SIGHT_SHARE := 3.5
const WARDEN_NEXT_M := 200.0
# A way round is for a Warden behind rock. Whoever has a near one before their eyes for this long rolls straight at it.
const SEEN_S := 0.5
# From farther off the Warden can be in sight across a drop or over a bank that no ball rolls straight through.
const SEEN_NEAR_M := 150.0
# What stands this close to the Warden is part of its place and hides nothing.
const SEEN_SLACK_M := 6.0
const WORLD_LAYER := 1
var _warden_at := Vector3.ZERO
var _held := false
var fall := FallWatch.new()
var _stops := GoalStops.new()
var _stop_at := Vector3.INF
var _lead_at := Vector3.INF
var _leads_alone := false
var _lead_mast := false
var _seen_s := 0.0
const SEALED_CAP := 0.99
const WARDEN_MATCH := 6.0
var _warned := {}

var boss_row_override := {}
const SCENE_BOSS := "res://src/boss/boss.gd"
var _row_modules := {}
var _boss_reads := {}
var _boss_warms := {}
var _home_boss: Node = null
# Pieces left on each machine when last looked at.
var _pieces := {}
var _world := 0
var _exit_ride
# Whether a piece hangs within the ball's reach. The racks say so.
var piece_in_reach := Callable()
# The ride that ended last. Its spray opens in the next place.
var _ended_ride
# Lets a ball with its card out of a park that holds it. Null where the park's row asks for none.
var _exit_net
var _passed := PassedArches.new()
# The Warden is just falling, and the ride out of its park is not laid yet.
var _falls := false
var _weight_wait := 0.0
var _launched := false
var _flight := 0.0
# The high throw out of a park (park_defs.gd, throw_s): what is left of it before the last LAUNCH_FLIGHT, which the picture
# closes over, and the height it began at.
var _throw_left := 0.0
var _threw := false
var _threw_from := 0.0
# How fast the ball goes along the ground into the next park at the least: as fast as it was thrown.
var _threw_flat := 0.0
var _seam_take := false
# The picture that covers the way from a fallen boss into the next world is running.
var _ride_take := false
var _ride_s := RIDE_FLIGHT
var _taken_part := ""
var _last_percent := -1

var store = null:
	set(value):
		store = value
		_progress = RunProgress.new(value.path) if value is RunStore else null
var store_error := ""
# What changed since the entrance goes to its own file, so a run that is closed anywhere is continued as it was.
const KEEP_EVERY_S := 2.0
const KEEP_HP_SHARE := 0.3
const WARDEN_BEATEN := "warden"
const START_AT := "start_at"
const WARDEN_MET := "warden_met"
# The beaten Warden's weight goes onto the ball a moment after its fall, when the player looks at the ball again.
const WARDEN_WEIGHT := "warden_weight"
const WEIGHT_AFTER_S := 1.2
var _progress: RunProgress = null
var _going_on := {}
var _keep_wait := KEEP_EVERY_S
# A Continue is on its way and the run does not have everything back yet. What it would write now is less than what the
# disk holds, so nothing of it is written until `_come_back`: a game that ends in between has lost nothing.
var _coming_back := false
# The run has left a park, and the entrance of the next is not on the disk yet. Until it is, the disk keeps the park it left.
var _entering := false
var _entrance_due := false
var _park_due := false
var last_keep_usec := 0
var continue_ready := false
var saved_run_cause := ""
var saved_run_why := ""
const INVALID_RUN_SENTENCE := "The saved run does not fit this version of the game, so it cannot be continued."
var run_won := false
var victory_lap := true
var lap: Node3D = null
var lap_stats := {}
# The ride is over and this run's crew has not sat down to supper yet.
var supper_due := false
var _entrance := {}
var _owed_entrance := {}
var _legacy_owner := PackedByteArray()
var _save_spend_owed: bool:
	get: return not _owed_entrance.is_empty()
var _pending_replace := ""
var _gameplay_events_wired := false


func setup_title(ctx_ref) -> void:
	ctx = ctx_ref
	classes = ClassDef.all()


func bind_gameplay(ctx_ref, beacon_ref) -> void:
	ctx = ctx_ref
	beacon = beacon_ref
	if classes.is_empty():
		classes = ClassDef.all()
	ctx.run.ride_out_hook = calm
	ctx.run.won_hook = func() -> bool: return state == VICTORY
	ctx.run.fight_scale_hook = func() -> float: return hit_scale()
	ctx.run.fight_body_hook = fight_body
	if start_card == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		start_card = (load(START_PICK_CARD_PATH) as Script).new()
		layer.add_child(start_card)
		start_card.pick_requested.connect(take_start_pick)
		start_card.reroll_requested.connect(reroll_start_pick)
		start_card.tier_requested.connect(_choose_shift)
		start_card.covered = _start_card_covered
	if not _gameplay_events_wired:
		_gameplay_events_wired = true
		ctx.events.player_hit.connect(func(_amount: float, source: String): _last_hit_source = source)
		ctx.events.player_died.connect(_on_player_died)
		ctx.run.death_saved.connect(func(_hp: float): _on_death_saved())
		ctx.events.tree_picked.connect(_on_tree_picked)
		ctx.events.reward_chosen.connect(_on_reward_chosen)
		ctx.events.launched.connect(_on_launched)
		ctx.events.world_fact.connect(_mark_start)
		ctx.events.world_fact.connect(func(fact: String, _at: Vector3): _passed.note(fact))
		ctx.events.enemy_killed.connect(_on_enemy_killed)
		ctx.events.enemy_struck.connect(_on_enemy_struck)
		_shelter_returns()
		ctx.events.boss_defeated.connect(_on_boss_defeated)
		ctx.events.activity_done.connect(func(_id: String, _at: Vector3): persist_companion())


# A ball that is brought back is safe until the player can see and steer again, or strikes first.
func _shelter_returns() -> void:
	if ctx.player.has_signal("brought_back"):
		SignalLifetime.listen(self, ctx.player.brought_back, func(): ctx.run.shelter_return())
	var strikes := func(): ctx.run.leave_shelter()
	SignalLifetime.listen(self, ctx.events.shot_fired, func(_weapon: String, _from: Vector3, _to: Vector3):
		# A volley an upgrade lets off by itself, on a dash for one, is not the player's.
		if not ctx.spawner.last_shot.get("by_itself", false):
			ctx.run.leave_shelter())
	ctx.events.machine_thrown.connect(strikes.unbind(4))
	ctx.events.slot_cast.connect(strikes.unbind(3))
	ctx.events.ultimate_started.connect(strikes.unbind(5))
	SignalLifetime.listen(self, ctx.events.enemy_struck, func(_enemy: Node3D, kind: String, _force: float):
		if kind == "ram":
			ctx.run.leave_shelter())


func setup(ctx_ref, beacon_ref) -> void:
	setup_title(ctx_ref)
	bind_gameplay(ctx_ref, beacon_ref)


func state_name() -> String:
	return NAMES[state]


func trace_snapshot() -> Dictionary:
	return {
		"launched": _launched,
		"flight": _flight,
		"seam_take": _seam_take,
	}


# What dealt the last blow of this run, by damage source id.
func last_hit_source() -> String:
	return _last_hit_source


func engaged() -> bool:
	return _engaged


# Is the Warden awake before its time, with the ball not yet where it would have woken by itself?
func woke_early() -> bool:
	return _early


# A fight whose first stroke does not touch the Warden begins with it all the same.
func begin_fight() -> void:
	if sealed and is_instance_valid(warden):
		_engage()


func in_play() -> bool:
	return state == STAGE or state == BEACON or state == GATES or state == LAUNCH or state == BOSS or state == LAP


func hands_on() -> bool:
	return in_play() or plays_out()


# A win that is played through as a scene of its own: the ball stays the player's, and no card and no chime comes into it.
func plays_out() -> bool:
	return state == VICTORY and (play_out > 0.0 or choice_open())


# A win that offers a choice of gates: the ball stays the player's, and the win's clock, its trophy and
# what comes after wait until a gate is taken or the choice's time is up.
func choice_open() -> bool:
	if state != VICTORY:
		return false
	var boss := _boss_module()
	return boss != null and boss.has_method("choice_open") and boss.choice_open()


func choice_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if choice_open():
		out.assign(_boss_module().choice_points())
	return out


# Where the ball may leave a won hall while the scene of the win still plays, INF when there is no such place.
func won_way_out() -> Vector3:
	if not roams():
		return Vector3.INF
	var boss := _boss_module()
	@warning_ignore("unsafe_method_access")
	return boss.way_on() if boss != null and boss.has_method("way_on") else Vector3.INF


# Such a win on the ground of the fight: the player goes on rolling there, the trophy comes in while they do,
# and they may leave before the scene is over.
func roams() -> bool:
	return plays_out() and _win_roams


# The scene of the win is over, or the player leaves it. Who leaves waits for no card.
func end_play_out(leaves := false) -> void:
	if not plays_out():
		return
	play_out = 0.0
	_victory_left = -INF if leaves else 0.0


# The ball is on its way out of a won place by itself: nothing may keep it there long.
func win_left() -> bool:
	return state == VICTORY and _victory_left == -INF


# The ride to the next world has waited as long as it may, or the ball is on its way there already.
func ride_overdue() -> bool:
	return state == VICTORY and _victory_left < -WIN_TELL_CAP


func calm() -> bool:
	return state == GATES or state == LAUNCH


func can_prepare_stage() -> bool:
	return state == TITLE or state == CLASS_SELECT or calm() or _between_worlds()


# The scenery of a park behind an arena waits for the win: the ride to the boss needs its pictures for itself.
func can_dress_ahead(stage: int) -> bool:
	return can_prepare_stage() and not (calm() and ctx.stages.world_of(stage) != ctx.stages.world_of(ctx.run.stage))


# A world is won and the ride goes on in the next one. Nothing is fought here.
func _between_worlds() -> bool:
	return state == VICTORY and not run_ends_after(ctx.run.stage)


func in_stage() -> bool:
	return state == STAGE or state == BEACON or state == GATES or state == LAUNCH


func _boss_module() -> Node:
	if ctx.stages.BOSS == "":
		return null
	return _module_for(ctx.stages.world_of(ctx.run.stage))


func _module_for(world: int) -> Node:
	var path := String(boss_row(world).get("script", SCENE_BOSS))
	if path == SCENE_BOSS:
		return _scene_boss()
	if not _row_modules.has(path):
		_row_modules[path] = load_module(path)
	return _row_modules[path]


func _scene_boss() -> Node:
	var boss: Node = _home_boss if is_instance_valid(_home_boss) else (ctx.boss if "boss" in ctx else null)
	return boss if boss != null and boss.has_method("enter_arena") else null


# Settle threaded boss loads before teardown; unsettled loader threads abort Godot on quit (exit 134).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_flush_pending()
		keep_now()


func _exit_tree() -> void:
	if _progress != null:
		_progress.flush()
	_flush_pending()
	for path in _boss_reads:
		var script = _boss_reads[path]
		if script == null:
			if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				script = BackgroundLoads.take(path)
			else:
				BackgroundLoads.drop(path)
		if script is Script and script.has_method("settle_arena"):
			script.call("settle_arena")
	if ResourceLoader.has_cached(EVENT_FAMILIES_PATH):
		(load(EVENT_FAMILIES_PATH) as Script).get("Natural").settle_plans()
	if ResourceLoader.has_cached(SLAG_BOWL_PATH):
		(load(SLAG_BOWL_PATH) as Script).call("drop_ahead")


func load_module(path: String) -> Node:
	if not ResourceLoader.exists(path):
		warn_once("boss_script_" + path, "flow: boss script %s does not exist" % path)
		return null
	var script = _boss_reads.get(path)
	if not script is Script:
		# A null read is one of ours still out: taken once, then held here.
		var asked := _boss_reads.has(path) and _boss_reads[path] == null
		script = BackgroundLoads.take(path) if asked else null
		if not script is Script:
			script = load(path)
		if asked:
			_boss_reads[path] = script
	var module: Node = script.new()
	add_child(module)
	module.setup(ctx)
	return module


func _read_boss_ahead() -> void:
	if ctx.stages.BOSS == "" or not ctx.stages.is_world_last(ctx.run.stage):
		return
	var row: Dictionary = boss_row(ctx.stages.world_of(ctx.run.stage))
	var path := String(row.get("script", SCENE_BOSS))
	if not bool(row.get("built", false)) or _row_modules.has(path):
		return
	if path == SCENE_BOSS:
		if _scene_boss() != null:
			(load(SLAG_BOWL_PATH) as Script).call("warm_ahead")
		return
	if not _boss_reads.has(path):
		_boss_reads[path] = null
		if not ResourceLoader.exists(path):
			_boss_reads[path] = false
		else:
			BackgroundLoads.request(path)
		return
	if _boss_reads[path] != null:
		if _boss_reads[path] is Script:
			if not _boss_warms.has(path):
				_boss_warms[path] = _boss_reads[path].has_method("warm_arena")
			if _boss_warms[path] and _boss_reads[path].call("warm_arena"):
				_boss_warms[path] = false
		return
	var status := BackgroundLoads.status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var script = BackgroundLoads.take(path) if status == ResourceLoader.THREAD_LOAD_LOADED else null
	if status == ResourceLoader.THREAD_LOAD_FAILED:
		BackgroundLoads.drop(path)
	_boss_reads[path] = script if script is Script else false
	if script is Script and script.has_method("prepare_arena"):
		script.call("prepare_arena")


func boss_row(world: int) -> Dictionary:
	return boss_row_override.get(world, Worlds.boss_of(world))


func won_final() -> bool:
	return run_won and _final_world_cleared()


func _final_world_cleared() -> bool:
	var world: int = ctx.stages.world_of(ctx.run.stage)
	var boss_table: bool = ctx.stages.BOSS != "" or Worlds.is_final(world)
	return ctx.stages.is_run_last(ctx.run.stage) and bool(boss_row(world).get("built", false)) and boss_table


func run_ends_after(stage: int) -> bool:
	if ctx.stages.is_run_last(stage):
		return true
	var final_world: int = ctx.tuning.final_world() if ctx.tuning != null else 0
	return final_world > 0 and ctx.stages.world_of(stage) == final_world and ctx.stages.is_world_last(stage)


func run_stage_count() -> int:
	var final_world: int = ctx.tuning.final_world() if ctx.tuning != null else 0
	var last: int = ctx.stages.last_of(final_world) if final_world > 0 else 0
	return last if last > 0 else int(ctx.stages.COUNT)


# Whether the fight in hand is the one whose win the ending follows.
func ending_due() -> bool:
	return _ending_due()


func _ending_due() -> bool:
	return _final_world_cleared() and Worlds.is_final(ctx.stages.world_of(ctx.run.stage))

func _world_boss(world: int) -> Node:
	if ctx.stages.BOSS == "":
		return null
	var row: Dictionary = boss_row(world)
	if not bool(row.get("built", false)):
		warn_once("boss_unbuilt_%d" % world, "flow: world %d's boss is not built; skipping to the next world" % world)
		return null
	var module := _module_for(world)
	if module == null and ctx.stages.worlds().size() > 1:
		warn_once("boss_module_%d" % world, "flow: no boss module in the scene for world %d; skipping to the next world" % world)
	return module


func final_stage() -> int:
	return ctx.stages.last_of(ctx.stages.world_of(ctx.run.stage))


func stage() -> int:
	return ctx.run.stage


func stage_def() -> Dictionary:
	var shift_variants := load(SHIFT_VARIANTS_PATH) as Script
	var def: Dictionary = shift_variants.call("stage_def", ctx.stages.of(ctx.run.stage), ctx.run, ctx.run.stage)
	if ctx.stages == ParkDefs and not def.is_empty():
		def = def.duplicate()
		# The fixed default route ignores the clock-generated run ID.
		def["alternate_opening"] = run_key() != 0 and bool(ParkDefs.rotation_seed(ctx.run) & 1)
	return def


func stage_look_id() -> String:
	return String((load(SHIFT_VARIANTS_PATH) as Script).call("look_id", ctx.run, ctx.run.stage))


func _is_bot() -> bool:
	return ctx != null and ctx.root != null and bool(ctx.root.get("bot_driven"))


func show_title() -> void:
	keep_now()
	_leave_run()
	if ctx.player != null:
		ctx.player.set_frozen(true)
	state = TITLE
	fall.forget()
	ctx.events.flow_changed.emit(NAMES[TITLE])


func _leave_run() -> void:
	_clear_exit_ride()
	_pending_replace = ""
	_flush_pending()
	_drop_lap()


func open_class_select() -> void:
	if not in_play():
		if ctx.player != null:
			ctx.player.set_frozen(true)
		_set_state(CLASS_SELECT)


func press_start() -> void:
	if state == TITLE or state == SUMMARY:
		_set_state(CLASS_SELECT)


func choose_class(index: int) -> void:
	if state != CLASS_SELECT or index < 0 or index >= classes.size():
		return
	_begin_run(classes[index])


func launch_from_title(chosen: Resource, keep_kit := false) -> bool:
	if state != TITLE or chosen == null:
		return false
	_begin_run(chosen, keep_kit)
	return true


# The pilots a player can ever see in the choice. `classes` keeps everybody, for a start by id and for the story.
func roster() -> Array:
	return classes.filter(func(def): return def.body_ready)


# Who rolls in the next run. Nobody while the pilot is still to be chosen.
func next_pilot() -> Resource:
	var next: Resource = ctx.run.class_def
	# A run from an older save may end with a pilot nobody can choose now.
	if next != null and not next.body_ready and not _is_bot():
		next = ctx.root.gate_pilot()
	return next


func new_run() -> void:
	var next := next_pilot()
	if next == null:
		_set_state(CLASS_SELECT)
		return
	_begin_run(next, true)


func show_start_card() -> void:
	var take = ctx.root.get("launch_take")
	var host = ctx.root.get_node_or_null("Workshop")
	var interactive: bool = not ctx.root.bot_driven and not (take != null and take.busy())
	var briefing: bool = host != null and host.armed
	var offered: bool = interactive and in_stage() and ctx.run.start_pick_pending() \
			and not (host != null and host.kit_pick_due()) and not start_pick_waits() and not _turn_park() \
			and not (gift_on_hooks() and not shift_open())
	var needs_stop: bool = ctx.run.start_pick.get("deferred", false) or (briefing and start_pick_at_yard())
	_pick_waits = offered and (choice_blocked() or (needs_stop and not start_pick_open() and not _start_pick_may_open()))
	start_card.set_interactive(interactive)
	start_card.set_briefing(briefing)
	if offered and not _pick_waits:
		start_card.show_picks(ctx.run, ctx.profile, gift_on_hooks())
		var view := get_viewport().get_visible_rect().size
		start_card.position = Vector2((view.x - start_card.size.x) * 0.5,
			maxf(START_CARD_TOP, (view.y - start_card.size.y) * BRIEFING_CENTRE) if briefing else START_CARD_TOP)
	else:
		start_card.hide_card()
	if host != null:
		host.sync_start_card_pointer()
		host.sync_briefing()


func _turn_park() -> bool:
	var world = ctx.root.get("world")
	return world != null and world.has_method("turn_park") and world.turn_park()


# The gift hangs in the world, so the card never asks for it there.
func gift_on_hooks() -> bool:
	return ctx.build != null and ctx.build.racks.gift_waits()


# With harder shifts unlocked the card asks which one this run works.
func shift_open() -> bool:
	return RunTier.top_unlocked(ctx.profile) >= RunTier.HARD and ctx.run.run_tier_open()


func start_pick_waits() -> bool:
	return start_pick_at_yard() and gate.yard_ahead()


func wait_for_start_pick() -> void:
	if start_pick_at_yard() and ctx.run.start_pick_pending() and not ctx.root.bot_driven:
		_pick_waits = true


func pick_waiting() -> bool:
	return _pick_waits


func slow() -> bool:
	return ctx.player.planar_velocity().length() <= Tuning.BANK_REST * ctx.player.tuning.tier_cruise()


# A Warden or a boss is up, its fall is still being watched, or a ride or a big fall has the screen: no choice
# opens over it. One that stopped time in the dark of a fall would stay behind it.
func choice_blocked() -> bool:
	var busy = ctx.get("screen_busy")
	return state == BOSS or boss_active or fall.dark > 0.0 or start_card.fight_live(self) or (busy != null and (busy.held_back() or busy.win_held()))


# A choice that had to wait opens by itself once nothing blocks it and the ball is down. No key that
# drives the ball opens one.
func choice_may_open() -> bool:
	var player = ctx.player
	return not choice_blocked() and player.state.grounded and not player.kit.mounted


# A choice still owed on arrival, or put off: after a while of steering, and in a calm moment.
func choice_due() -> bool:
	return _kit_of_the_run() or choice_wait.due() and _choice_calm() and choice_may_open()


# The kit a run starts with is chosen at its very start, before the first park has begun.
func _kit_of_the_run() -> bool:
	var tree = _tree()
	return ctx.run.stage == 1 and tree != null and tree.path().is_empty() and tree.pending() and not choice_blocked()


# A choice has just been made or put off. The next one waits as long as the first did.
func choice_closed() -> void:
	choice_wait.begin(true)


# No fight, no ride, no card on the screen and nothing the park has just opened. A hop does not break it.
func _choice_calm() -> bool:
	var in_ring: bool = state == BEACON and beacon.in_ring(ctx.player.ball_position())
	if not in_stage() or state == LAUNCH or in_ring or riding_exit() or choice_blocked():
		return false
	var busy = ctx.get("screen_busy")
	if busy != null and (busy.busy() or busy.card_up()):
		return false
	var world = ctx.root.get("world")
	return world == null or not world.has_method("park_opens") or not world.park_opens()


func _step_choice_wait(delta: float) -> void:
	var busy = ctx.get("screen_busy")
	var carried: bool = busy != null and busy.held_back()
	choice_wait.step(delta, ctx.player.state.grounded, 0.0 if carried else ctx.player.intent.move.length(), _choice_calm())


# The gift of the first park hangs at its yard. One that was put off is owed like any other choice.
func _start_pick_may_open() -> bool:
	return choice_may_open() if ctx.run.stage == 1 else choice_due()


func start_pick_open() -> bool:
	return start_card != null and start_card.visible


func start_pick_at_yard() -> bool:
	return ctx.run.stage == 1 and gate != null and not gate.lock_row().is_empty() \
			and RunTier.top_unlocked(ctx.profile) < RunTier.HARD


func _start_card_covered() -> bool:
	var game = ctx.root
	var menu = game.get_node_or_null("PauseMenu")
	return start_card.fight_live(self) or (menu != null and menu.is_open()) or (game.has_method("notes_held") and game.notes_held())


func take_start_pick(index: int) -> bool:
	var taken: bool = in_stage() and not _start_card_covered() and ctx.run.take_start_pick(index)
	if taken:
		choice_closed()
	show_start_card()
	return taken


func reroll_start_pick() -> bool:
	var rerolled: bool = in_stage() and not _start_card_covered() and ctx.run.reroll_start_pick()
	show_start_card()
	return rerolled


# Without a gift on the card the shift is its only question, so the answer closes it.
func _choose_shift(value: int) -> void:
	if _start_card_covered() or not choose_run_tier(value) or not gift_on_hooks():
		return
	ctx.run.close_run_tier()
	show_start_card()


func choose_run_tier(value: int, check_unlock := true) -> bool:
	if not (state == STAGE or state == BEACON) or not ctx.run.select_run_tier(value, ctx.profile, check_unlock):
		return false
	if ctx.build != null:
		ctx.build.recompute()
	if store != null and not _entrance.is_empty():
		if value == 0:
			_entrance.erase("run_tier")
			_entrance.erase("event_core_grants")
		else:
			_entrance["run_tier"] = value
			_entrance["event_core_grants"] = int(_entrance.get("event_core_grants", 0))
		_save(_entrance)
	show_start_card()
	return true


func _begin_run(chosen: Resource, keep_kit := false) -> void:
	_untake()
	_coming_back = false
	_entrance_due = false
	_park_due = false
	_pending_replace = ""
	_flush_pending()
	if store == null:
		_owed_entrance = {}
	in_arena = false
	boss_active = false
	_world = 0
	death_cause = ""
	death_tip = ""
	_arrival = {}
	_last_hit_source = ""
	if ctx.run_log != null:
		ctx.run_log.abandon_open_run()
	if ctx.profile != null and ctx.profile.settle_previous_run_tallies() and ctx.profile.can_save and not ctx.profile.save():
		warn_once("profile_tally_save", "flow: earlier run tallies not saved: %s" % ctx.profile.last_error)
	_forget_last_run()
	if ctx.profile != null:
		ctx.profile.set_last_pilot(chosen.id)
	(load(SECRETS_PATH) as Script).call("roll_door", ctx.profile)
	var shift_variants := load(SHIFT_VARIANTS_PATH) as Script
	var variant_debuts: Array = shift_variants.call("consume_debuts", ctx.profile, _is_bot())
	ctx.run.route_seed = int(ctx.tuning.base("route_seed")) if ctx.tuning != null else 0
	var previous := -1 if ctx.run.run_id.is_empty() else posmod(ParkDefs.rotation_seed(ctx.run), 2)
	ctx.run.begin(chosen)
	LastDay.tell(ctx.profile, ctx.run)
	(load(TRAIL_PATH) as Script).call("begin", ctx.profile, ctx.run)
	ctx.lamps.begin()
	if ctx.stages == ParkDefs and not _is_bot():
		ParkDefs.rotate_opening(ctx.run, previous)
	shift_variants.call("attach_run", ctx.run, ctx.profile, variant_debuts, _is_bot())
	_save_profile("profile_door_save")
	_seed_companion()
	_taken_part = ""
	ctx.events.run_started.emit(chosen.id)
	if keep_kit and not _is_bot():
		_take_kept_kit()
	_pending_replace = ctx.run.run_id if store != null else ""
	var heading: Vector3 = ctx.terrain.entry_heading(1)
	enter_stage(1, heading * ctx.tuning.f("cruise") * _park_speed(1, "arrives", FIRST_DROP_SPEED), false)
	show_start_card()


# Nothing of the run before is left standing when another one begins: no victory, no supper owed, no
# boss still fallen, and the first world's boss back where the others stood in for it.
func _forget_last_run(bosses_too := true) -> void:
	run_won = false
	supper_due = false
	lap_stats = {}
	_strike_supper()
	_going_on = {}
	if ctx.get("given") != null:
		ctx.given.begin()
	if not bosses_too:
		return
	if "boss" in ctx and is_instance_valid(_home_boss):
		ctx.boss = _home_boss
	for module in _row_modules.values() + ([ctx.boss] if "boss" in ctx else []):
		if is_instance_valid(module) and module.has_method("forget_run"):
			module.forget_run()


func _stage_fit_error(doc: Dictionary) -> String:
	if ctx == null or ctx.stages == null:
		return ""
	var stage := int(doc["stage"])
	var count: int = ctx.stages.DEFS.size()
	if stage > count:
		return "stage %d is past this table's %d stages" % [stage, count]
	return ""


func saved_run() -> Dictionary:
	continue_ready = false
	saved_run_cause = ""
	saved_run_why = ""
	if store == null:
		return {}
	var doc: Dictionary = store.load()
	if doc.is_empty():
		# A read error may pass. Losing the slot must also end its claim on a spare frame.
		if store.refusal != RunStore.REFUSED_READ and not _store_end_owed():
			_owed_entrance = {}
		if store.refusal == RunStore.REFUSED_CHANGED or (store.refusal == "" and store.last_error != ""):
			saved_run_cause = "unreadable"
		elif store.refusal != RunStore.REFUSED_ENDED:
			saved_run_cause = store.refusal
		saved_run_why = store.last_error
		return {}
	if _save_spend_owed and (doc.get("run_id") != _owed_entrance.get("run_id") \
			or not _owns_run(String(_owed_entrance.get("run_id", "")))):
		_owed_entrance = {}
	var why := String((load(RUN_STATE_PATH) as Script).call("validate_entrance_doc", doc))
	if why == "" and ClassDef.by_id(String(doc["class_id"])) == null:
		why = "unknown pilot %s" % doc["class_id"]
	if why == "":
		why = _stage_fit_error(doc)
	if why != "":
		saved_run_cause = "invalid_run"
		saved_run_why = why
		return {}
	continue_ready = true
	return doc


# The park Continue goes to, 0 while no run waits or it goes on in an arena.
func waiting_stage() -> int:
	var doc := saved_run()
	if doc.is_empty():
		return 0
	var at := int(doc["stage"])
	if not doc.get("cleared", false):
		return at
	return 0 if run_ends_after(at) or (ctx.stages.is_world_last(at) and not doc.has(BOSS_WON_KEY)) else at + 1


# Whose run waits behind Continue, null while none does.
func waiting_pilot() -> Resource:
	var doc := saved_run()
	return null if doc.is_empty() else ClassDef.by_id(String(doc["class_id"]))


func continue_refusal() -> String:
	if continue_ready or store == null:
		return ""
	if saved_run_cause == "invalid_run":
		return INVALID_RUN_SENTENCE
	return store.refusal_sentence()


func resume_run() -> bool:
	if in_play():
		return false
	var doc := saved_run()
	if doc.is_empty():
		return false
	_pending_replace = ""
	var chosen: Resource = ClassDef.by_id(String(doc["class_id"]))
	in_arena = false
	boss_active = false
	# Continuing the run that was just left for the title keeps what it did to its bosses.
	_forget_last_run(String(doc.get("run_id", "")) != ctx.run.run_id)
	_world = 0
	_coming_back = true
	_entrance_due = false
	_park_due = false
	if ctx.run_log != null:
		ctx.run_log.abandon_open_run()
	ctx.run.begin(chosen)
	ctx.lamps.begin(float(doc.get("lamps", ctx.lamps.FULL)))
	_taken_part = ""
	InPieces.tell(ctx.events.run_started, [chosen.id])
	InPieces.then(func(): _resume_from(doc))
	InPieces.then(func(): show_start_card())
	InPieces.then(func(): _come_back())
	return true


# The run has everything back. From here on the disk follows it again, first with what was held back on the way. What the
# park has paid is on the disk before the run that holds it: a game killed between the two would have it paid again.
func _come_back() -> void:
	_coming_back = false
	if _park_due:
		_park_due = false
		keep_now()
	if _entrance_due:
		_entrance_due = false
		_save(_entrance)
	persist_companion()


func _resume_from(doc: Dictionary) -> void:
	ctx.run.from_entrance_doc(doc)
	if _world_module() != null:
		_world_module().owe_picks(doc.get("owed_picks"))
	if doc.has("codex_run") and ctx.get("codex") != null:
		ctx.codex.resume_marks(doc.codex_run)
	if store is RunStore:
		_legacy_owner = store.legacy_snapshot()
	if _save_spend_owed:
		doc["death_save_spent"] = true
		ctx.run.death_save_spent = true
	var found := _keep_found_pieces()
	if ctx.progress != null:
		ctx.progress.reconcile_settled()
	if ctx.build != null and ctx.build.has_method("sync_relics"):
		ctx.build.sync_relics()
	_take_up_tool()
	_take_up_charge(doc)
	_apply_tree_picks()
	var p: Array = doc["entry_velocity"]
	if ctx.run.cleared:
		_entrance = doc
		if _save_spend_owed:
			_owed_entrance = doc.duplicate(true)
		_flush_pending()
		if ctx.run.extra.has(BOSS_WON_KEY):
			_resume_after_boss(Vector3(p[0], p[1], p[2]))
		else:
			_finish_stage(Vector3(p[0], p[1], p[2]))
	else:
		_going_on = _read_progress()
		enter_stage(ctx.run.stage, Vector3(p[0], p[1], p[2]), false)
		if found:
			# This park has paid its piece. A game that was killed right after that had not written so into the park's file.
			InPieces.then(func():
				ctx.given.take(ParkGiven.COMPANION_PIECE)
				keep_soon())


# Quitting and Continue in one, without the title between them. Offered while the run sits in a park that is saved: a
# boss hall, the ride after the win and a run that is over have no way back to an entrance.
func can_go_back() -> bool:
	return _park_open()


# Where Continue starts: before the Warden's ground once its fight has begun, else at the last rack that sold something, and
# at the park's entrance before that.
func back_leads_to() -> String:
	if _starts_before_warden():
		return "warden"
	return "rack" if ctx.given.taken(START_AT) else "entrance"


# False when the save cannot be read back: the run then goes on where it is.
func go_back() -> bool:
	if not can_go_back():
		return false
	keep_now()
	if String(saved_run().get("run_id", "")) != ctx.run.run_id:
		return false
	_leave_run()
	state = TITLE
	return resume_run()


func _read_progress() -> Dictionary:
	if _progress == null:
		return {}
	var held := _progress.read(ctx.run.run_id, ctx.run.stage)
	if held.is_empty():
		if _progress.last_error != "":
			push_warning("flow: continuing from the entrance: %s" % _progress.last_error)
		return {}
	var why := String((load(RUN_STATE_PATH) as Script).call("validate_now_doc", held.get("now")))
	if why == "" and (held.now.run.run_id != ctx.run.run_id or int(held.now.run.stage) != ctx.run.stage):
		why = "the progress belongs to another run"
	if why == "" and not ParkGiven.fits(held.get("given")):
		why = "the park's list is damaged"
	if why != "":
		push_warning("flow: continuing from the entrance: %s" % why)
		return {}
	return held


# Between an entrance and the way out, while the run is alive and whole.
func _park_open() -> bool:
	return _progress != null and not _coming_back and not _entering and state in [STAGE, BEACON, GATES, LAUNCH] and not _launched and not ctx.run.cleared and ctx.run.alive()


func _progress_doc() -> Dictionary:
	var now: Dictionary = ctx.run.to_now_doc(_tree())
	_add_run_marks(now.run)
	return {"schema": RunProgress.SCHEMA, "run_id": ctx.run.run_id, "stage": ctx.run.stage, "now": now, "given": ctx.given.to_doc()}


# Asked for at a pause: nobody waits for the disk.
func keep_soon() -> void:
	if _coming_back:
		_park_due = true
	if _park_open():
		_progress.write(_progress_doc())
		_keep_wait = KEEP_EVERY_S


# Something asked for is not on the disk yet.
func keeping() -> bool:
	return _progress != null and _progress.busy()


# Asked for when the game is closed or left for the title; it returns once the file is on the disk.
func keep_now() -> void:
	if _park_open():
		_progress.write(_progress_doc())
		_progress.flush()
		_keep_wait = KEEP_EVERY_S


func _keep_later(delta: float) -> void:
	if _progress == null:
		return
	_keep_wait -= delta
	if _keep_wait > 0.0 or not _park_open():
		return
	_keep_wait = KEEP_EVERY_S
	var started := Time.get_ticks_usec()
	_progress.write(_progress_doc())
	last_keep_usec = Time.get_ticks_usec() - started


# The park has been built as it was at the entrance; now the run gets back what it had earned in it.
func _take_up(held: Dictionary) -> void:
	if not ctx.run.take_up_now(held.now):
		push_warning("flow: the saved progress does not fit this run")
		return
	if held.now.run.has("codex_run") and ctx.get("codex") != null:
		ctx.codex.resume_marks(held.now.run.codex_run)
	persist_companion()
	if ctx.progress != null:
		ctx.progress.reconcile_settled()
	if ctx.build != null and ctx.build.has_method("sync_relics"):
		ctx.build.sync_relics()
	_take_up_tool()
	_take_up_charge(held.now.run)
	_apply_tree_picks()
	if ctx.build != null:
		ctx.build.recompute(true)
	ctx.run.hp = clampf(maxf(float(held.now.run.hp), ctx.run.max_hp * KEEP_HP_SHARE), 0.0, ctx.run.max_hp)
	if _start_before_warden():
		return
	var start: Variant = ctx.given.left_of(START_AT)
	if start is Dictionary:
		var at := ParkGiven.at_spot(start.get("at"), Vector3.INF)
		var facing := ParkGiven.at_spot(start.get("facing"))
		if at.is_finite() and ctx.terrain.contains(at) and facing.length_squared() > 0.01:
			_place_ball(at, Vector3.ZERO, facing)


func _start_before_warden() -> bool:
	if not _starts_before_warden():
		return false
	var at := _before_warden()
	var goal: Vector3 = _warden_at if warden != null else beacon.global_position
	_place_ball(ctx.terrain.drop_point(at.x, at.y), Vector3.ZERO, Vector3(goal.x - at.x, 0.0, goal.z - at.y))
	ctx.player.rest_until_moved()
	return true


# Once the Warden's fight has begun in this park, Continue starts before its ground, whatever sold something in between.
# What sells something after the win is a later place, close to the way out.
func _starts_before_warden() -> bool:
	var sold: Variant = ctx.given.left_of(START_AT)
	if sold is Dictionary and sold.get("won") == true:
		return false
	return warden_met() and _before_warden().is_finite()


# The Warden's fight has begun once in this park, in this game or before the run was closed.
func warden_met() -> bool:
	return ctx.given.taken(WARDEN_MET)


# INF on a map that names no such place: there the entrance or the last forge stays the place.
func _before_warden() -> Vector2:
	return gate.before_warden() if gate != null and gate.has_method("before_warden") else Vector2.INF


func _entrance_doc(launch_velocity = null) -> Dictionary:
	var tree = _tree()
	var doc: Dictionary = ctx.run.to_entrance_doc(tree) if launch_velocity == null else ctx.run.to_cleared_doc(tree, launch_velocity)
	_add_run_marks(doc)
	# Inside a park the park's own list has them (world.gd PICKS).
	if _world_module() != null:
		doc["owed_picks"] = _world_module().owed_picks()
	return doc


func _world_module() -> Variant:
	var world = ctx.root.get("world") if ctx.root != null else null
	return world if world != null and world.has_method("owe_picks") else null


func _add_run_marks(doc: Dictionary) -> void:
	if ctx.get("codex") != null:
		doc["codex_run"] = ctx.codex.run_marks()
	if ctx.lamps.kept() < ctx.lamps.FULL:
		doc["lamps"] = ctx.lamps.kept()
	if _active_rack() != null:
		doc[HELD_TOOL] = _active_rack().now()
	if _charge() != null:
		doc["ultimate_charge"] = _charge().value


# The rack holds it from here on; the run's own page must not go on saying what was held once.
func _take_up_tool() -> void:
	if _active_rack() != null:
		_active_rack().take_up(ctx.run.extra.get(HELD_TOOL))
	ctx.run.extra.erase(HELD_TOOL)


func _take_up_charge(doc: Dictionary) -> void:
	if _charge() != null:
		_charge().take_up(float(doc.get("ultimate_charge", 0.0)))


# The meter of the pilot's big move, null where nothing has fitted one.
func _charge() -> Variant:
	var abilities = ctx.player.get("abilities") if ctx.player != null else null
	return abilities.meter if abilities != null else null


func _active_rack() -> Variant:
	return ctx.build.active_rack() if ctx.build != null and ctx.build.has_method("active_rack") else null


func _tree() -> Variant:
	return ctx.player.get("tree") if ctx.player != null else null


func _apply_tree_picks() -> void:
	var tree = _tree()
	if tree == null:
		return
	var upgrade_tree := load(UPGRADE_TREE_PATH) as Script
	var world: int = ctx.stages.world_of(ctx.run.stage)
	var final_world_one: bool = ctx.tuning.world_one() and Worlds.uses_world_one_rules(world)
	tree.max_depth = int(upgrade_tree.call("depth_cap", world)) if ctx.tuning.world_one() else int(upgrade_tree.get("DEPTHS"))
	tree.world_one = final_world_one
	var saved: Array[String] = ctx.run.tree_picks.duplicate()
	var allowed: int = ctx.run.tree_allowed
	tree.restore_late_skip(ctx.run.tree_late_skipped)
	tree.allowed = saved.size()
	tree.reach(world)
	tree.restore_turns(ctx.run.craft_turns)
	tree.replaying = true
	for id in saved:
		# Continuing inside a park comes here twice, from the entrance and from the park's own page.
		if id in tree.picks:
			continue
		var picked_ok: bool = tree.pick(id)
		if not picked_ok and ctx.tuning.world_one() and not tree.world_one and tree.picks.size() < int(upgrade_tree.call("depth_cap", 1)):
			tree.world_one = true
			picked_ok = tree.pick(id)
			tree.world_one = final_world_one
		if not picked_ok:
			warn_once("resume_pick", "flow: saved tree pick %s does not fit the tree; later picks dropped" % id)
			break
	tree.world_one = final_world_one
	tree.replaying = false
	if allowed > tree.picks.size():
		tree.allowed = allowed - 1
		tree.open_checkpoint()
	else:
		tree.allowed = maxi(allowed, tree.picks.size())


func _take_kept_kit() -> void:
	var tree = _tree()
	if tree == null or not tree.pending() or not tree.path().is_empty():
		return
	var ids: Array = tree.offered(tree.class_id, 1).map(func(n): return n["id"])
	if ids.is_empty():
		return
	var kept: String = ctx.profile.kept_kit(tree.class_id) if ctx.profile != null else ""
	tree.pick(kept if kept in ids else ids[0])


func _on_tree_picked(class_id: String, node_id: String, depth: int) -> void:
	if depth != 1 or _is_bot() or ctx.profile == null or ctx.profile.kept_kit(class_id) == node_id:
		return
	ctx.profile.keep_kit(class_id, node_id)
	_save_profile("profile_kit_save")


func _on_death_saved() -> void:
	if store == null or _entrance.is_empty():
		return
	_entrance["death_save_spent"] = true
	_save(_entrance)


func _replacing_run(run_id: String) -> bool:
	return not run_id.is_empty() and run_id == _pending_replace


func _owns_run(run_id: String) -> bool:
	return not store is RunStore or store.owns_run(run_id, _legacy_owner)


func _store_end_owed() -> bool:
	return store is RunStore and store.end_owed()


func _flush_pending() -> void:
	if _store_end_owed():
		if not store.flush_end():
			return
		if store_error == "clear_failed":
			store_error = ""
	if not _save_spend_owed or store == null:
		return
	# A spend can update an entrance, never recreate a lost or abandoned one.
	var run_id := String(_owed_entrance.get("run_id", ""))
	if not _owns_run(run_id) and not _replacing_run(run_id):
		_owed_entrance = {}
		return
	_save(_owed_entrance)


func _seed_companion() -> void:
	if ctx.profile != null and ctx.run.companion.is_empty():
		ctx.run.companion = profile_companion()


func profile_companion() -> Dictionary:
	var fixed: Array = (load(COMPANION_PATH) as Script).call("sanitize", ctx.profile.companion())
	if fixed[1] != "":
		warn_once("profile_companion", "flow: %s" % fixed[1])
	return fixed[0]


# A piece the player's own save knows and the run does not was found after the run was last saved. It comes back the
# way the player left the companion there: fitted, if it was. Whether there was one.
func _keep_found_pieces() -> bool:
	if ctx.profile == null:
		return false
	var companion_script := load(COMPANION_PATH) as Script
	var left := profile_companion()
	var known: Array = ctx.run.companion.get("owned", [])
	var found: Array = left.get("owned", []).filter(func(id): return not known.has(id))
	for id in found:
		ctx.run.companion = companion_script.call("with_piece", ctx.run.companion, String(id))
	if found.any(func(id): return left.get("sockets", []).has(id)):
		var fitted: Array = left["sockets"]
		ctx.run.companion["sockets"] = fitted.duplicate()
	return not found.is_empty()


func persist_companion() -> void:
	if _coming_back:
		return
	_keep_found_pieces()
	var whole: Dictionary = ctx.run.companion
	if ctx.profile == null or whole.is_empty() or profile_companion() == whole:
		return
	ctx.profile.set_companion(whole)
	if ctx.profile.can_save and not ctx.profile.save():
		warn_once("profile_companion_save", "flow: companion not saved to the profile: %s" % ctx.profile.last_error)


func _save_profile(warn_id: String) -> void:
	if ctx.profile != null and ctx.profile.can_save and not ctx.profile.save():
		warn_once(warn_id, "flow: profile not saved: %s" % ctx.profile.last_error)


func _save(doc: Dictionary) -> void:
	var doc_id := String(doc.get("run_id", ""))
	var replacing := _replacing_run(doc_id)
	if doc_id.is_empty() and not _owns_run(doc_id):
		store_error = RunStore.REFUSED_ENDED
		_owed_entrance = {}
		return
	if _save_spend_owed:
		if _owed_entrance.get("run_id", "") == doc_id:
			doc["death_save_spent"] = true
		elif replacing:
			# A displaced run must already include its spent life when it becomes the backup.
			_flush_pending()
			if _save_spend_owed:
				return
	persist_companion()
	store_error = store.replace(doc) if replacing and store.has_method("replace") else store.save(doc)
	if store_error == "":
		if replacing:
			_pending_replace = ""
		if store is RunStore and (doc_id.is_empty() or replacing):
			_legacy_owner = store.legacy_snapshot()
	if bool(doc.get("death_save_spent", false)):
		if store_error == "" or store_error == RunStore.REFUSED_ENDED:
			_owed_entrance = {}
		else:
			_owed_entrance = doc.duplicate(true)
	if store_error != "":
		warn_once("run_save_" + store_error, "flow: run not saved (%s): %s" % [store_error, store.last_error])


func exit_speed() -> float:
	return ctx.tuning.f("cruise") * _park_speed(ctx.run.stage, "exit", 1.0)


func riding_exit() -> bool:
	return _exit_ride != null


# The ball leaves this park under shut spray, and the next place is a boss's.
func opens_on_boss() -> bool:
	return riding_exit() and _exit_ride.covered() >= 0.5 and ctx.stages.is_world_last(ctx.run.stage) \
			and _world_boss(ctx.stages.world_of(ctx.run.stage)) != null


func presenting_gates() -> bool:
	return not _falls and (not riding_exit() or _exit_ride.reveal_in <= 0.0)


# The water over the dam has the ball right now.
func ride_carrying() -> bool:
	return riding_exit() and _exit_ride.carrying()


@warning_ignore_start("unsafe_method_access")
# The arches throw the ball up. Returns for how many seconds, 0 where the park has no such throw.
func begin_throw() -> float:
	var seconds := float(stage_def().get("throw_s", 0.0))
	_throw_left = maxf(0.0, seconds - LAUNCH_FLIGHT)
	_threw = _throw_left > 0.0
	_threw_from = ctx.player.ball_position().y
	return seconds


# A slam ends it, even one pressed while the arches still hold the ball: who wants to go on is in the next park at once.
# So does ground. The picture closes in the last LAUNCH_FLIGHT, and by then the ball is neither under the height it
# began at, where a net may hang, nor past the end of the land.
func _throw_over() -> bool:
	if _throw_left <= 0.0 or ctx.player.kit.slamming or ctx.player.slam_waits():
		return true
	var velocity: Vector3 = ctx.player.state.velocity
	var then: Vector3 = ctx.player.ball_position() + velocity * LAUNCH_FLIGHT
	then.y -= 0.5 * ctx.tuning.f("gravity") * LAUNCH_FLIGHT * LAUNCH_FLIGHT
	return velocity.y < 0.0 and (ctx.player.state.grounded or then.y < _threw_from) \
		or _past_the_land(ctx.player.ball_position(), velocity * LAUNCH_FLIGHT)


# For how many seconds more, should nobody end it sooner or turn the ball. The air slows a fast one, so near the end
# of the land it may take a little longer. Nobody knows for the water.
func on_the_way_for() -> float:
	if not _threw or ride_carrying():
		return INF
	var left := 0.0
	while left < _throw_left and not _past_the_land(ctx.player.ball_position(), ctx.player.state.velocity * (left + THROW_LOOK_S + LAUNCH_FLIGHT)):
		left += THROW_LOOK_S
	return minf(left, _throw_left) + LAUNCH_FLIGHT - _flight


# Whether a ball that goes so far from here comes too near the end of the land.
func _past_the_land(from: Vector3, way: Vector3) -> bool:
	return not ctx.terrain.contains(from + way + way.slide(Vector3.UP).normalized() * THROW_EDGE_M)


@warning_ignore_restore("unsafe_method_access")
# Between two parks with no fight to come before the next one: on the water out, or high over the park behind the ball.
func on_the_way() -> bool:
	return ride_carrying() or _threw and state == LAUNCH and _launched


# The ball is on its way to the next park, in a throw the player steers or on the water, and an ultimate would be lost. After a
# prize is taken the player still rolls and fights in this one.
func leaving() -> bool:
	return state == LAUNCH and _launched or ride_carrying()


# Where that water leaves the park. INF when no such ride is set up.
func ride_out() -> Vector3:
	return _exit_ride.way_out() if riding_exit() else Vector3.INF


# Whether the ball is on its way over the edge of a park over open sky, whose net gives it its card.
func leaves_by_the_net() -> bool:
	return state == GATES and _passed.leaving and ctx.terrain.map().sky_below() > -INF


# The ball lay still past the arches: it leaves by this park's own departure.
func _caught_by_net(delta: float) -> bool:
	var goes: bool = _exit_net.step(delta, ctx.player)
	if riding_exit():
		_exit_ride.veil = _exit_net.veil
	if not goes:
		return false
	var velocity: Vector3 = _exit_net.leaves_along(ctx.player, not riding_exit()) * exit_speed()
	ctx.events.launched.emit(velocity)
	if riding_exit():
		_finish_stage(velocity)
	return true


func _clear_exit_ride() -> void:
	_exit_net = null
	if riding_exit():
		_exit_ride.clear()
		_ended_ride = _exit_ride
		_exit_ride = null


# The ride whose spray may lie over the picture.
func _spraying() -> RefCounted:
	return _exit_ride if riding_exit() else _ended_ride


# While held, the spray stays shut although the ride has ended.
func hold_spray(on: bool) -> void:
	var ride := _spraying()
	if ride != null:
		var _done: Variant = ride.call("hold_spray", on)


# How far a ride's spray covers the picture, from 0 to 1.
func spray_drawn() -> float:
	var ride := _spraying()
	return ride.call("spray_drawn") if ride != null else 0.0


func _park_end(index: int, end: String) -> Dictionary:
	if ctx.stages != ParkDefs:
		return {}
	var map = ctx.terrain.map_for(index)
	return map.handover().get(end, {}) if map.has_method("handover") else {}


func _park_speed(index: int, end: String, fallback: float) -> float:
	return float(_park_end(index, end).get("speed_cruise", fallback))


func entry_lift(index: int) -> float:
	if riding_exit() and state == LAUNCH:
		return float(_park_end(index, "arrives").get("drop_m", ENTRY_LIFT))
	return ENTRY_LIFT


func arrival_velocity(index: int, carried: Vector3, crossing := true) -> Vector3:
	var flat := Vector2(carried.x, carried.z).length()
	if index > 1 and crossing:
		flat = maxf(flat, _park_speed(index, "arrives", 0.0) * ctx.tuning.f("cruise"))
	return ctx.terrain.entry_heading(index) * flat + Vector3.UP * carried.y


func enter_stage(index: int, carried: Vector3, retry: bool) -> void:
	var over_crest := riding_exit() and state == LAUNCH
	var height := entry_lift(index)
	_entering = true
	ctx.run.enter_stage(index)
	var world: int = ctx.stages.world_of(index)
	ctx.run.world = world
	if not retry and world != _world:
		_world = world
		ctx.events.world_entered.emit(world)
	_launched = false
	_flight = 0.0
	_last_percent = -1
	var heading: Vector3 = ctx.terrain.entry_heading(index)
	var velocity := arrival_velocity(index, carried, not retry and state in [LAUNCH, VICTORY])
	if over_crest:
		var incoming := Vector3(carried.x, 0.0, carried.z)
		ctx.camera.yaw += incoming.signed_angle_to(heading, Vector3.UP)
	ctx.run.snapshot(Vector3.ZERO, velocity, ctx.camera.yaw)
	var doc: Dictionary = _entrance_doc() if store != null else {}
	seed_stage_stream(index)
	var held := _going_on
	_going_on = {}
	if held.is_empty() or not ctx.given.from_doc(held.given):
		ctx.given.begin()
	_keep_wait = KEEP_EVERY_S
	choice_wait.begin()
	InPieces.tell(ctx.events.stage_entered, [index, retry])
	InPieces.then(func(): _stand_in_stage(index, velocity, heading, height, over_crest, doc, held))


func _stand_in_stage(index: int, velocity: Vector3, heading: Vector3, height: float, over_crest: bool, doc: Dictionary, held: Dictionary) -> void:
	_clear_exit_ride()
	var at: Vector3 = ctx.terrain.spawn_point(index) + Vector3.UP * height
	_place_ball(at, velocity, heading, over_crest)
	_weight_wait = 0.0
	InPieces.then(func(): _place_beacon())
	InPieces.then(func(): _keep_entrance(at, velocity, doc))
	InPieces.then(func(): _set_state(STAGE))
	if not held.is_empty():
		InPieces.then(func(): _take_up(held))
	InPieces.then(func(): _open_beaten())


func _keep_entrance(at: Vector3, velocity: Vector3, doc: Dictionary) -> void:
	_entering = false
	ctx.run.set_snapshot_entry(at, velocity, ctx.camera.yaw)
	if store == null:
		return
	doc["entry_position"] = [at.x, at.y, at.z]
	doc["entry_velocity"] = [velocity.x, velocity.y, velocity.z]
	doc["camera_yaw"] = ctx.camera.yaw
	_entrance = doc
	if _coming_back:
		_entrance_due = true
	else:
		_save(doc)


# Continue starts at the last forge that sold something.
func _mark_start(kind: String, _at: Vector3) -> void:
	if kind == FORGE_SOLD and _park_open():
		ctx.given.take(START_AT, {"at": ParkGiven.spot(ctx.player.shown_position()), "facing": ParkGiven.spot(ctx.heading()),
			"won": ctx.given.taken(WARDEN_BEATEN)})


# The Warden of this park was beaten before the run was closed: the way out is open.
func _open_beaten() -> void:
	if not ctx.given.taken(WARDEN_BEATEN):
		return
	beacon.open()
	_weight_wait = WEIGHT_AFTER_S
	_set_state(GATES)
	ctx.events.beacon_charge_changed.emit(1.0)
	if ctx.build != null and ctx.build.gate_taken():
		_set_state(LAUNCH)


func seed_stage_stream(index: int, place: String = "stage") -> void:
	if ctx.rng != null and ctx.run != null:
		var mixed := RandomNumberGenerator.new()
		mixed.seed = hash([ctx.rng.seed, run_key(), index, place])
		ctx.rng.state = mixed.state


func run_key() -> int:
	if ctx.run == null:
		return 0
	if ctx.run.run_seed_override == null and ctx.run.route_seed <= 0 and ctx.root != null and bool(ctx.root.get("test_mode")):
		return 0
	return ctx.run.run_seed


func retry_stage() -> void:
	if not ctx.run.has_snapshot() or state == TITLE or state == CLASS_SELECT or state == SUMMARY or state == VICTORY or state == LAP:
		return
	_flush_pending()
	if in_arena:
		_retry_arena()
		return
	_untake()
	# The Warden stands again. The weight of its fall waits for the next one.
	_weight_wait = 0.0
	ctx.run.restore()
	(load(SHIFT_VARIANTS_PATH) as Script).call("on_stage_retry", ctx.run)
	_launched = false
	_flight = 0.0
	_last_percent = -1
	seed_stage_stream(ctx.run.stage)
	ctx.given.begin()
	if _progress != null:
		_progress.drop()
	choice_wait.begin()
	ctx.events.stage_entered.emit(ctx.run.stage, true)
	var velocity: Vector3 = ctx.run.snapshot_value("entry_velocity")
	_place_ball(ctx.run.snapshot_value("entry_position"), velocity, velocity)
	ctx.camera.yaw = ctx.run.snapshot_value("camera_yaw")
	_place_beacon()
	_set_state(STAGE)
	# What the retry gave up must not come back from the disk.
	keep_now()
	show_start_card()


func replay_stage(index: int) -> bool:
	if not ctx.run.use_stage_start(index):
		return false
	boss_active = false
	in_arena = false
	retry_stage()
	return true


func enter_boss(carried: Vector3) -> void:
	var boss := _boss_module()
	if "boss" in ctx and ctx.boss != boss:
		if not is_instance_valid(_home_boss):
			_home_boss = ctx.boss
		ctx.boss = boss
	in_arena = true
	ctx.run.snapshot(Vector3.ZERO, Vector3.ZERO, ctx.camera.yaw)
	_set_state(BOSS)
	ctx.events.stage_content_cleared.emit("arena")
	ctx.player.set_frozen(false)
	seed_stage_stream(ctx.run.stage, "arena")
	boss.enter_arena(carried)
	_arrival = _met(_boss_called(), boss_plating_now())
	ctx.run.set_snapshot_entry(ctx.player.ball_position(), ctx.player.state.velocity, ctx.camera.yaw)


func _retry_arena() -> void:
	var boss := _boss_module()
	if boss == null and "boss" in ctx and is_instance_valid(ctx.boss) and ctx.boss.has_method("enter_arena"):
		boss = ctx.boss
	ctx.run.restore()
	ctx.player.set_frozen(false)
	if boss == null:
		warn_once("arena_retry", "flow: no boss module to retry the arena against; moving on")
		in_arena = false
		boss_active = false
		_advance_from(ctx.run.stage)
		return
	_set_state(BOSS)
	ctx.events.stage_content_cleared.emit("arena_retry")
	seed_stage_stream(ctx.run.stage, "arena")
	boss.enter_arena(ctx.run.snapshot_value("entry_velocity"))
	_arrival = _met(_boss_called(), boss_plating_now())


func boss_plating_now() -> float:
	var boss := _boss_module()
	if boss != null and boss.has_method("live_plating"):
		return float(boss.live_plating())
	return boss_plating


# A boss may ask for a door with nothing written on it but what it says itself.
# Asked only in the fight: _boss_module() builds the boss it is asked for.
func door_quiet() -> bool:
	if state != BOSS:
		return false
	var boss := _boss_module()
	return boss != null and boss.has_method("door_quiet") and boss.door_quiet()


func _boss_objective() -> String:
	var boss := _boss_module()
	if boss != null and boss.has_method("objective_text"):
		var text := String(boss.objective_text())
		if text != "":
			return text
	return EventKinds.objective("boss_arena_entered", {"punch": int(punch_now()), "plating": int(boss_plating_now())})


const ARENA_FALL := 40.0


func _rescue_in_arena(ball: Vector3) -> void:
	if not ball.is_finite():
		_rescue_lost_ball()
		return
	var boss := _boss_module()
	var floor_y: float = boss.floor_y() if boss != null and boss.has_method("floor_y") and boss.has_method("rescue_point") else NAN
	var landing: Vector3
	if is_finite(floor_y):
		if ball.y >= floor_y:
			return
		landing = boss.rescue_point()
		if not landing.is_finite():
			landing = ctx.run.snapshot_value("entry_position")
	else:
		var entry: Vector3 = ctx.run.snapshot_value("entry_position")
		if ball.y >= entry.y - ARENA_FALL:
			return
		warn_once("arena_rescue", "flow: boss module has no floor_y()/rescue_point(); rescuing to the arena entry")
		landing = entry
	var v: Vector3 = ctx.player.state.velocity
	v.y = 0.0
	if boss != null and boss.has_method("rescue_velocity"):
		v = boss.rescue_velocity(landing, v)
	ctx.player.bring_back(landing, v)


const BURST_PER_STAGE := 20


func discovery_burst(at: Vector3) -> void:
	ctx.run.add_scrap(BURST_PER_STAGE * ctx.run.stage, at)
	ctx.run.add_cogs(BURST_PER_STAGE * ctx.run.stage)
	ctx.events.cogs_collected.emit(BURST_PER_STAGE * ctx.run.stage, ctx.run.cogs)


func can_replay_final_stage() -> bool:
	return boss_active and ctx.run.has_stage_start(final_stage())


# How hard marked hits land here: the boss's row in a boss fight, else the
# stage's (core/alpha_defs.gd, core/worlds.gd).
func hit_scale() -> float:
	var row: Dictionary = boss_row(ctx.stages.world_of(ctx.run.stage)) if state == BOSS else ctx.stages.of(ctx.run.stage)
	return float(row.get("big_hit", 1.0))


func bar_rule() -> Dictionary:
	var row: Dictionary = boss_row(ctx.stages.world_of(ctx.run.stage)) if state == BOSS else ctx.stages.of(ctx.run.stage)
	return Worlds.FIGHT_BAR.merged(row.get("bar", {}), true)


# The machine the ball is fighting, null while there is none: a blow with no body of its own comes
# from there.
func fight_body() -> Node3D:
	return _body_of(_boss_body() if state == BOSS else warden)


# The part of a fight that stands in the world: a boss is run by a node that has no place itself.
static func _body_of(fight) -> Node3D:
	if not is_instance_valid(fight):
		return null
	for part in ["ship", "warden"]:
		var body = fight.get(part)
		if body is Node3D and is_instance_valid(body):
			return body
	return fight as Node3D


func _boss_body() -> Object:
	return ctx.boss if "boss" in ctx else null


# Every piece knocked off a Warden or boss gives health back. It is read off the
# count the machine shows, so no fight can forget to pay.
func _pay_for_pieces() -> void:
	for body in [_boss_body() if state == BOSS else null, warden]:
		if not is_instance_valid(body):
			continue
		var left := -1
		if body.has_method("pieces_left"):
			left = body.pieces_left()
		elif body.has_method("chunks_left"):
			left = body.chunks_left()
		if left < 0:
			continue
		var id: int = body.get_instance_id()
		for i in int(_pieces.get(id, left)) - left:
			ctx.run.mend_piece(_piece_from(_body_of(body)))
		_pieces[id] = left


static func _piece_from(body: Node3D) -> Vector3:
	if body == null:
		return Vector3.INF
	return body.family_point_at() if body.has_method("family_point_at") else body.global_position


# A boss, or a Warden that has woken.
func big_fight_on() -> bool:
	return state == BOSS or (state in [STAGE, BEACON] and sealed and _engaged and is_instance_valid(warden))


# In a big fight and in the middle of a horde the ball gets no health back by waiting.
func nothing_mends() -> bool:
	var build: Object = ctx.build
	return big_fight_on() or build != null and build.call("horde_active") == true


# In a big fight only machines the player had a hand in count toward an upgrade, when the fight says so.
func grows_by_hand() -> bool:
	var fight = _boss_body() if state == BOSS else warden
	return big_fight_on() and is_instance_valid(fight) and fight.get("grows_by_hand") == true


func _fight_gap() -> Dictionary:
	return _arrival if big_fight_on() else {}


func _met(who: String, plating: float) -> Dictionary:
	return {"who": who, "punch": build_punch(), "plating": plating}


func _boss_called() -> String:
	var called := String(boss_row(ctx.stages.world_of(ctx.run.stage)).get("name", "the boss"))
	return "the " + called.substr(4) if called.begins_with("The ") else called


func build_punch() -> float:
	var punch := punch_now()
	if ctx.spawner != null and ctx.spawner.has_method("punch_of") and ctx.spawner.has_method("panel_punch"):
		punch = maxf(punch, ctx.spawner.punch_of("ram", ctx.player.tuning.tier_cruise()) + ctx.spawner.panel_punch("ram", "ram_or_contact"))
	return punch


func arrival_heading_after(done_stage: int) -> Vector3:
	if ctx.stages.is_world_last(done_stage) and ctx.stages.BOSS != "":
		var row: Dictionary = boss_row(ctx.stages.world_of(done_stage))
		if bool(row.get("built", false)):
			var path := String(row.get("script", SCENE_BOSS))
			var boss = _scene_boss() if path == SCENE_BOSS else _row_modules.get(path)
			if is_instance_valid(boss) and boss.has_method("arrival_heading"):
				return boss.arrival_heading()
			return Vector3.ZERO
	if ctx.stages.is_run_last(done_stage):
		return Vector3.ZERO
	return ctx.terrain.entry_heading(done_stage + 1)


func _place_ball(at: Vector3, velocity: Vector3, heading: Vector3, keep_aim := false) -> void:
	fall.forget()
	ctx.player.set_frozen(false)
	ctx.player.reset_to(at, velocity)
	if keep_aim:
		ctx.camera.snap(Vector3.ZERO, ctx.camera.pitch)
	else:
		ctx.camera.snap(heading)


# Where the goal lamp stands instead of on the Warden: what the park shows first, else the next stop on the way.
# INF when the Warden itself is the goal.
func goal_stop() -> Vector3:
	if not sealed or _engaged:
		return Vector3.INF
	return _lead_at if _lead_at.is_finite() else _stop_at


func goal_stop_mast() -> bool:
	return _lead_mast if _lead_at.is_finite() else _stops.wants_mast()


# The lamp shows this place before the Warden. INF gives it back. `alone`: a job of two parts keeps its own marks to
# itself meanwhile. `mast`: a lamp on a mast stands beside it.
func lead_to(at: Vector3, alone := false, mast := false) -> void:
	_lead_at = at
	_leads_alone = alone
	_lead_mast = mast


func leads_alone() -> bool:
	return _leads_alone


func _show_stop() -> void:
	var at := _stops.at()
	_stop_at = Vector3(at.x, ctx.terrain.height(at.x, at.y), at.y) if at.is_finite() else Vector3.INF


func _place_beacon() -> void:
	_clear_exit_ride()
	var def := stage_def()
	var seconds: float = beacon_seconds_override if beacon_seconds_override >= 0.0 else def["beacon_seconds"]
	var radius: float = def["beacon_radius"]
	var start_high := INF
	var stops: Array = []
	if ctx.stages == ParkDefs:
		var map = ctx.terrain.map()
		var park_map := load(PARK_MAP_PATH) as Script
		if park_map != null and is_instance_of(map, park_map) and map.ok:
			radius = map.reach_m
			start_high = map.start_high_m
			stops = map.goal_stops
	beacon.place(ctx.terrain.beacon_point(ctx.run.stage), seconds, radius, ctx.terrain if ctx.stages == ParkDefs else null,
		bool(def.get("readiness_ring", true)))
	beacon.start_high_m = start_high
	if is_instance_valid(warden):
		warden.queue_free()
	_engaged = false
	_early = false
	_held = false
	_arrival = {}
	_sighted = false
	sealed = ((not ctx.calm) or force_warden) and not ctx.given.taken(WARDEN_BEATEN)
	warden = _spawn_warden() if sealed else null
	_warden_at = warden.global_position if warden != null else Vector3.ZERO
	var beaten: Variant = ctx.given.left_of(WARDEN_BEATEN)
	beacon.visible = not (warden != null and bool(warden.get_meta("hides_beacon", false))) \
		and not (beaten is Dictionary and beaten.get("beacon_hidden") == true)
	if warden == null:
		sealed = false
		# Beaten here before: no fight is left for the line to announce.
		if not beacon.visible:
			beacon.retire_ring()
	_stops = GoalStops.new(stops)
	_seen_s = 0.0
	_show_stop()


# A park can keep its Warden out of the stage until enough of its jobs are done (world/warden_release.gd). A held
# Warden is no part of the fight, and rolling into its yard starts nothing.
func hold_warden() -> void:
	if _engaged or not sealed or not is_instance_valid(warden):
		return
	_held = true
	ctx.spawner.set_aside(warden)


func wake_warden() -> void:
	if not _held:
		return
	_held = false
	if is_instance_valid(warden):
		ctx.spawner.bring_back(warden)


func warden_held() -> bool:
	return _held


func _spawn_warden() -> Node3D:
	if not ctx.can_spawn() or String(stage_def().get("warden_family", "-")).is_empty():
		return null
	var spawned = ctx.spawner.spawn_enemy("warden", ctx.terrain.beacon_point(ctx.run.stage))
	return spawned if spawned is Node3D else null


func warden_integrity() -> float:
	if not is_instance_valid(warden):
		return 1.0
	if not ctx.spawner.has_method("integrity_of"):
		warn_once("integrity_of", "flow: spawner has no integrity_of(); the Warden charge reads 0")
		return 1.0
	return ctx.spawner.integrity_of(warden)


func punch_now() -> float:
	if ctx.spawner == null or not ctx.spawner.has_method("punch_now"):
		warn_once("punch_now", "flow: spawner has no punch_now(); punch reads 0")
		return 0.0
	return ctx.spawner.punch_now()


func warden_plating() -> float:
	if is_instance_valid(warden) and ctx.spawner.has_method("plating_of"):
		return ctx.spawner.plating_of(warden)
	if is_instance_valid(warden):
		warn_once("plating_of", "flow: spawner has no plating_of(); showing the stage's warden_plating")
	return stage_def()["warden_plating"]


func warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(message)


func physics_step(delta: float) -> void:
	ctx.lamps.step(delta)
	fall.step(delta, Engine.time_scale)
	choice_wait.watch(delta, ctx.player.state.velocity, ctx.player.intent.brake_held)
	if state == VICTORY:
		if not run_ends_after(ctx.run.stage):
			_prewarm_next_stage_events()
		# The ball still rolls while the win is told and while its gates wait, so it can still go over the edge.
		# The ending has no floor to go back to.
		if not is_instance_valid(lap) and (roams() or not ctx.player.in_set_piece()):
			_rescue_in_arena(ctx.player.ball_position())
		if choice_open():
			return
		_victory_left -= delta
		play_out = maxf(0.0, play_out - delta)
		if _ride_take:
			_flight += delta
		elif _victory_left <= _ride_lead() and not roams() and (_victory_left < -WIN_TELL_CAP or not win_still_telling()):
			if run_ends_after(ctx.run.stage) or not before_ride.is_valid() or not before_ride.call():
				_flight = 0.0
				_ride_take = _play_ride_take()
				if not _ride_take:
					_advance_from(ctx.run.stage)
		return
	if state == LAP:
		if not is_instance_valid(lap) or lap.step(delta):
			_close_lap()
		return
	if not in_play():
		return
	_keep_later(delta)
	if _weight_wait > 0.0:
		_weight_wait -= delta
		if _weight_wait <= 0.0:
			_take_warden_weight()
	_step_choice_wait(delta)
	if _pick_waits and _start_pick_may_open():
		show_start_card()
		return
	ctx.run.advance(delta, ctx.player.speed_tier() >= SpeedTier.CRUISE, nothing_mends())
	_pay_for_pieces()
	if state == BEACON or state == GATES or state == LAUNCH:
		_read_boss_ahead()
	if state == GATES or state == LAUNCH:
		_prewarm_next_stage_events()
	if state == LAUNCH and not _launched and _exit_net != null and _caught_by_net(delta):
		return
	if riding_exit() and state in [GATES, LAUNCH]:
		if _exit_ride.step(delta, ctx.player, ctx.build.gates.offers, state == LAUNCH, piece_in_reach.is_valid() and piece_in_reach.call()):
			var crest: Vector3 = _exit_ride.leaving(ctx.player.state.velocity, ctx.player)
			ctx.events.launched.emit(crest)
			_finish_stage(crest)
			return
		if _exit_ride.gives >= 0:
			ctx.build.gates.take(_exit_ride.gives)
	wedged.step(delta, ctx)
	var ball: Vector3 = ctx.player.ball_position()
	if state == GATES and not riding_exit() and ctx.build != null:
		var gives: int = _passed.step(delta, ball, ctx.player.state.velocity, ctx.player.state.grounded, ctx.player.kit.gliding or ctx.player.kit.hooked, ctx.build.gates.offers, ctx.terrain.map().sky_below())
		if gives >= 0:
			ctx.build.gates.take(gives)
	if state == STAGE and _stop_at.is_finite():
		_seen_s = _seen_s + delta if _warden_before_the_eyes() else 0.0
		if _seen_s >= SEEN_S:
			_stops.finish()
		if _stops.pass_by(Vector2(ball.x, ball.z)) or _seen_s >= SEEN_S:
			_show_stop()
	match state:
		STAGE, BEACON:
			if sealed and not is_instance_valid(warden):
				_warden_vanished()
				return
			if _held:
				_rescue_if_fallen(ball)
				return
			# A ball far overhead, or one the Warden does not wake for, has not arrived: the ring stays as it was, and only a
			# later one inside starts it.
			var wakes: bool = not sealed or (ball_is_low() and (not warden.has_method("in_sight_of") or warden.in_sight_of(ball)))
			var done: bool = beacon.advance(delta, ball, sealed, wakes)
			if sealed:
				var charge: float = 1.0 - warden_integrity()
				beacon.show_progress(beacon.duration * minf(SEALED_CAP, charge))
				var to_warden := Vector2(ball.x - _warden_at.x, ball.z - _warden_at.z).length()
				var yard_waiting: bool = gate != null and gate.yard_ahead() and not bool(warden.get_meta("starts_on_sight", false))
				var on_runup := not yard_waiting and to_warden <= float(warden.get_meta("engage_radius", -1.0))
				if wakes and (on_runup or beacon.phase != beacon.IDLE):
					_engage()
				# A Warden that was met before the game was closed does not call from afar: the ball comes back within that reach.
				elif wakes and not warden_met() and _wakes_early(ball, to_warden):
					_engage(true)
				else:
					_read_sighting(ball)
			if state == STAGE and beacon.phase != beacon.IDLE:
				_set_state(BEACON)
			var percent := int(beacon.fraction() * 100.0)
			if percent != _last_percent and not done:
				_last_percent = percent
				ctx.events.beacon_charge_changed.emit(beacon.fraction())
			if done:
				_set_state(GATES)
				ctx.events.beacon_charge_changed.emit(1.0)
		LAUNCH:
			if _launched and _throw_left > 0.0:
				_throw_left -= delta
				if _throw_over():
					_throw_left = 0.0
					_seam_take = _play_seam_take()
			elif _launched:
				_flight += delta
				if _flight >= LAUNCH_FLIGHT and not _seam_take:
					_finish_stage()
		BOSS:
			_rescue_in_arena(ball)
			return
	_rescue_if_fallen(ball)


# A ball thrown high comes down hard; it enters the next place as one from the short flight does. The air takes speed from
# it on the way up and a landing may take all of it, so it has back what it was thrown with.
func _way_in(velocity: Vector3) -> Vector3:
	if not _threw:
		return velocity
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < _threw_flat:
		@warning_ignore("unsafe_method_access")
		flat = (flat.normalized() if flat.length() > 0.5 else ctx.heading()) * _threw_flat
	return flat + Vector3.UP * LAUNCH_ENTRY_UP


func _finish_stage(velocity = null) -> void:
	if _weight_wait > 0.0:
		_take_warden_weight()
	var carried: Vector3 = _way_in(ctx.player.state.velocity) if velocity == null else velocity
	var cleared: int = ctx.run.stage
	if not ctx.run.landed:
		ctx.events.stage_cleared.emit(cleared)
	var threw := _threw
	var world: int = ctx.stages.world_of(cleared)
	if ctx.stages.is_world_last(cleared) and _world_boss(world) != null:
		if world != _world:
			_world = world
			ctx.events.world_entered.emit(world)
		ctx.run.landed = true
		_save_cleared(carried)
		enter_boss(carried)
	else:
		_advance_from(cleared, carried)
	if threw:
		@warning_ignore("unsafe_method_access")
		ctx.player.slam_key_used()


func _advance_from(cleared: int, velocity = null) -> void:
	if run_ends_after(cleared):
		_end_run_won()
		return
	_settle_brindle_cobalt_pick()
	var enter := enter_stage.bind(cleared + 1, ctx.player.state.velocity if velocity == null else velocity, false)
	if not _crosses_under_spray(enter):
		enter.call()


# Whether the game enters the next park behind the shut spray of the ride.
func _crosses_under_spray(enter: Callable) -> bool:
	if not riding_exit() or float(_spraying().call("covered")) < SPRAY_SHUT:
		return false
	var host: Node = ctx.root
	# From the first piece on nothing is written until the next park is entered.
	keep_soon()
	return host.has_method("cross_under_spray") and bool(host.call("cross_under_spray", enter))


func _settle_brindle_cobalt_pick() -> void:
	if ctx == null or ctx.run == null or not ctx.run.extra.has("brindle_cobalt_pending"):
		return
	var pending := String(ctx.run.extra["brindle_cobalt_pending"])
	ctx.run.extra.erase("brindle_cobalt_pending")
	if pending == "" or String(ctx.run.extra.get("brindle_cobalt_picked", "")) != "":
		return
	if ctx.build != null and ctx.build.has_method("scrapless") and ctx.build.scrapless():
		return
	ctx.run.extra["brindle_cobalt_picked"] = pending
	ctx.run.add_part(pending, "boss_cobalt")


func _prewarm_next_stage_events() -> void:
	if ctx == null or ctx.terrain == null or ctx.run == null or ctx.stages == null:
		return
	var next_stage: int = ctx.run.stage + 1
	if next_stage <= int(ctx.stages.COUNT):
		(load(EVENT_FAMILIES_PATH) as Script).call("prepare", ctx.terrain, next_stage)


func _resume_after_boss(velocity: Vector3) -> void:
	ctx.run.extra.erase(BOSS_WON_KEY)
	_note_seen_in_win()
	_advance_from(ctx.run.stage, velocity)


func save_boss_won() -> void:
	_save_boss_won()


func _save_boss_won() -> void:
	if store == null or ctx.run.over or state != VICTORY:
		return
	var v: Vector3 = ctx.player.state.velocity
	var doc: Dictionary = _entrance_doc(v)
	doc[BOSS_WON_KEY] = true
	_entrance = doc
	_save(doc)


func _on_boss_defeated() -> void:
	if state != BOSS:
		return
	boss_active = false
	in_arena = false
	_victory_left = VICTORY_SECONDS
	_victory_hold = 0.0
	victory_veil = 0.0
	play_out = 0.0
	_win_roams = false
	if victory_plan.is_valid():
		var plan: Dictionary = victory_plan.call()
		_victory_hold = maxf(0.0, float(plan.get("hold", 0.0)))
		_victory_left += _victory_hold
		victory_veil = maxf(0.0, float(plan.get("veil", 0.0)))
		play_out = victory_veil if bool(plan.get("play_out", false)) else 0.0
		_win_roams = float(plan.get("roams", 0.0)) > 0.0
		play_out = maxf(play_out, float(plan.get("roams", 0.0)))
	var boss := String(Worlds.row(ctx.stages.world_of(ctx.run.stage)).get("boss", ""))
	if bool((load(SECRETS_PATH) as Script).call("note_rout", ctx.profile, boss, ctx.run.run_time)):
		_save_profile("profile_door_save")
	# His blows have taken much of what the Warden before him gave.
	_lift_weight()
	_note_seen_in_win()
	_save_boss_won.call_deferred()
	_set_state(VICTORY)


# What the profile has seen for good once this boss is beaten: the "seen" of its row.
func _note_seen_in_win() -> void:
	var seen := String(boss_row(ctx.stages.world_of(ctx.run.stage)).get("seen", ""))
	var profile: Object = ctx.profile
	if seen != "" and profile != null and profile.call("mark_seen", seen):
		_save_profile("profile_seen_save")


func win_still_telling() -> bool:
	return choice_open() or victory_waits.is_valid() and bool(victory_waits.call())


func cut_victory(seconds: float) -> void:
	if state != VICTORY:
		return
	var back := clampf(seconds, 0.0, _victory_hold)
	_victory_hold -= back
	_victory_left = maxf(0.0, _victory_left - back)
	victory_veil = 0.0


func _end_run_won() -> void:
	if victory_lap and _ending_due() and _begin_ending():
		return
	_end_run(true)
	if won_final() and _ending_due():
		_roll_ending()


func _roll_ending() -> void:
	var screens = _screens()
	if screens != null and screens.has_method("start_ending_sequence"):
		screens.start_ending_sequence()


func _screens() -> Variant:
	return ctx.root.get("screens") if ctx.root != null else null


func _begin_ending() -> bool:
	var boss := _boss_module()
	if boss != null and boss.has_method("exit_arena"):
		boss.exit_arena()
	boss_active = false
	in_arena = false
	ctx.events.stage_content_cleared.emit("lap")
	# A save made after the Mind fell resumes here from the title, not out of a victory beat.
	# Entering VICTORY drops any lap, so it comes before the lap is made.
	_set_state(VICTORY)
	var lap_script := load(VICTORY_LAP_PATH) as Script
	if lap_script == null:
		warn_once("victory_lap", "flow: victory lap script did not load; the run ends without the victory lap")
		return false
	lap = lap_script.new()
	ctx.root.add_child(lap)
	if not lap.build(ctx):
		warn_once("victory_lap", "flow: the crater did not place; the run ends without the victory lap")
		_drop_lap()
		return false
	lap_stats = {}
	_victory_left = INF
	# Marked before the save ends, so no quit falls between the two.
	_owe_supper()
	_record_end(true)
	ctx.events.run_ended.emit(true)
	var screens = _screens()
	if screens != null and screens.has_method("start_ending_prelude"):
		screens.start_ending_prelude()
	else:
		start_lap()
	return true


func start_lap() -> void:
	if state != VICTORY or not is_instance_valid(lap):
		return
	var hud = ctx.root.get("hud") if ctx.root != null else null
	if hud != null and hud.has_method("clear_toasts"):
		hud.clear_toasts()
	lap.begin(ctx.player.state.velocity)
	_set_state(LAP)


func _close_lap() -> void:
	if is_instance_valid(lap):
		lap_stats = lap.stats()
		_keep_ride_for_supper()
	ctx.player.set_frozen(true)
	_flush_pending()
	supper_due = true
	_set_state(SUMMARY)


# From the run's numbers to supper with the crew, and from there to the title.
func go_to_supper() -> void:
	if state != SUMMARY or not supper_due:
		return
	supper_due = false
	_strike_supper()
	var screens = _screens()
	if screens != null and screens.has_method("start_supper"):
		_drop_lap()
		screens.start_supper()
	else:
		show_title()


# The supper is owed from the win until it is shown, so it outlives a quit: what it shows of the run goes
# into the profile, and a title with nothing to continue serves it from there.
func supper_waits() -> bool:
	return state == TITLE and not continue_ready and ctx.profile != null and not ctx.profile.supper_owed().is_empty()


func serve_owed_supper() -> void:
	if not supper_waits():
		return
	var screens = _screens()
	if screens == null or not screens.has_method("start_supper"):
		return
	var owed: Dictionary = ctx.profile.supper_owed()
	_strike_supper()
	screens.start_supper(owed)


func _owe_supper() -> void:
	var screens = _screens()
	var owed: Dictionary = screens.supper_company() if screens != null and screens.has_method("supper_company") else {}
	owed["lap"] = {}
	_write_supper(owed)


func _keep_ride_for_supper() -> void:
	var owed: Dictionary = ctx.profile.supper_owed() if ctx.profile != null else {}
	if not owed.is_empty():
		owed["lap"] = lap_stats
		_write_supper(owed)


func _strike_supper() -> void:
	if ctx.profile != null and not ctx.profile.supper_owed().is_empty():
		_write_supper({})


func _write_supper(owed: Dictionary) -> void:
	if ctx.profile != null:
		ctx.profile.set_supper_owed(owed)
		_save_profile("profile_supper_save")


func _drop_lap() -> void:
	if is_instance_valid(lap):
		lap.get_parent().remove_child(lap)
		lap.queue_free()
	lap = null


func end_run_summary(won: bool) -> void:
	_end_run(won)


func _end_run(won: bool) -> void:
	_untake()
	_record_end(won)
	_set_state(SUMMARY)
	ctx.events.run_ended.emit(won)


func _record_end(won: bool) -> void:
	ctx.run.over = true
	if _progress != null:
		_progress.drop()
	supper_due = false
	run_won = won
	if store != null and LastDay.close(ctx.profile, ctx.run.run_id):
		_save_profile("profile_day_save")
	if won and RunTier.note_win(ctx.profile, ctx.run.run_tier):
		_save_profile("profile_ladder_save")
	ctx.player.set_frozen(true)
	_entrance = {}
	_pending_replace = ""
	persist_companion()
	if store != null and store.refusal in ["", RunStore.REFUSED_READ, RunStore.REFUSED_ENDED]:
		if _owns_run(ctx.run.run_id):
			var cleared: bool = store.end_run() if store is RunStore else store.clear()
			if cleared:
				_owed_entrance = {}
				store_error = ""
			else:
				push_warning("flow: run save not cleared: %s" % store.last_error)
				if not _store_end_owed():
					_flush_pending()
				store_error = "clear_failed"
		else:
			_flush_pending()
	else:
		_owed_entrance = {}


func _on_reward_chosen(part_id: String) -> void:
	var granted := part_id if ctx.build == null or not ctx.build.scrapless() else ""
	if _seam_take and ctx.root != null and ctx.root.has_method("stamp_launch_take"):
		ctx.root.stamp_launch_take(granted)
	else:
		_taken_part = granted
	if state == GATES:
		_set_state(LAUNCH)


func _on_launched(velocity: Vector3) -> void:
	if riding_exit():
		_taken_part = ""
		return
	if state == GATES or state == LAUNCH:
		_set_state(LAUNCH)
		_launched = true
		_flight = 0.0
		_threw_flat = Vector2(velocity.x, velocity.z).length()
		_prewarm_next_stage_events()
		_save_cleared(_way_in(velocity))
		if not _threw:
			_seam_take = _play_seam_take()


func save_cleared(velocity: Vector3) -> void:
	_save_cleared(velocity)


func _save_cleared(velocity: Vector3) -> void:
	if store == null or ctx.run.over:
		return
	_entrance = _entrance_doc(velocity)
	_save(_entrance)


func _play_seam_take() -> bool:
	var root = ctx.root
	var taken := _taken_part
	_taken_part = ""
	var stages: Object = ctx.stages
	if root == null or not root.has_method("play_launch_take") or (ctx.stages.is_run_last(ctx.run.stage) and _world_boss(stages.call("world_of", ctx.run.stage)) == null):
		return false
	return root.play_launch_take(_cut_under_cover, _flight_over, _next_drawn, LAUNCH_FLIGHT, taken)


# The win is over and its words are said: the same picture as between two parks covers the change of world.
func _play_ride_take() -> bool:
	if _ride_lead() <= 0.0:
		return false
	_ride_s = clampf(_victory_left, RIDE_LATE, RIDE_FLIGHT)
	return ctx.root.play_launch_take(_ride_under_cover, _ride_covered, _next_drawn, _ride_s)


# The picture closes over the last moment of the win, so the next park comes no later than without it.
func _ride_lead() -> float:
	var root = ctx.root
	if root == null or not root.has_method("can_play_launch_take") or run_ends_after(ctx.run.stage):
		return 0.0
	return RIDE_FLIGHT if root.can_play_launch_take() else 0.0


func _ride_covered() -> bool:
	return _flight >= _ride_s or state != VICTORY


# Whoever left the run in the meantime stays where they are.
func _ride_under_cover() -> void:
	var goes := _ride_take and state == VICTORY
	_ride_take = false
	if goes:
		_advance_from(ctx.run.stage)


func _untake() -> void:
	if _seam_take and ctx.root != null and ctx.root.has_method("stamp_launch_take"):
		ctx.root.stamp_launch_take("")


func _flight_over() -> bool:
	return _flight >= LAUNCH_FLIGHT or not (state == LAUNCH and _launched)


func _cut_under_cover() -> void:
	_seam_take = false
	if state == LAUNCH and _launched:
		_finish_stage()


func _next_drawn() -> bool:
	return not in_play() or (ctx.terrain.is_ready(ctx.run.stage) and (ctx.root == null or not ctx.root.has_method("far_land_stands") or ctx.root.far_land_stands()))


func _on_enemy_killed(kind: String, at: Vector3, _scrap_value: int) -> void:
	# The last piece goes with the Warden, so it is paid for before it is gone.
	if kind == "warden":
		_pay_for_pieces()
	if kind != "warden" or not sealed or not (state == STAGE or state == BEACON):
		return
	if not _is_this_warden(at):
		return
	if ctx.build == null or not ctx.build.scrapless():
		var bonus_panel := String((load(SHIFT_VARIANTS_PATH) as Script).call("claim_overtime_panel", ctx.run))
		if bonus_panel != "":
			ctx.run.add_panel(bonus_panel, _warden_at)
	_unseal()


func _is_this_warden(at: Vector3) -> bool:
	if is_instance_valid(warden) and ctx.spawner.has_method("integrity_of"):
		return ctx.spawner.integrity_of(warden) <= 0.0
	return at.distance_to(_warden_at) <= WARDEN_MATCH


func _warden_vanished() -> void:
	warn_once("warden_vanished", "flow: the Warden left without a recorded kill; unsealing stage %d" % ctx.run.stage)
	ctx.run.note_anomaly("warden_vanished")
	_unseal()


func unseal() -> void:
	_unseal()


func _unseal() -> void:
	sealed = false
	warden = null
	beacon.open()
	_falls = true
	ctx.events.beacon_unsealed.emit(ctx.run.stage)
	_falls = false
	_weight_wait = WEIGHT_AFTER_S
	_set_state(GATES)
	ctx.events.beacon_charge_changed.emit(1.0)


# Once a park, also for a run that was closed before the weight was on the ball.
func _take_warden_weight() -> void:
	_weight_wait = 0.0
	if ctx.given.taken(WARDEN_WEIGHT) or not _lift_weight():
		return
	ctx.given.take(WARDEN_WEIGHT)


# At least what the next park's own plan asks for. False where nothing is to be had: runs without scrap, stages without a fight.
func _lift_weight() -> bool:
	if ctx.build != null and ctx.build.scrapless() or ctx.spawner == null or not ctx.spawner.has_method("weight_after_warden"):
		return false
	ctx.run.lift_weight(ctx.spawner.weight_after_warden(ctx.run.stage))
	return true


func _on_enemy_struck(enemy: Node3D, _kind: String, _force: float) -> void:
	if sealed and enemy == warden:
		_engage()


func _read_sighting(ball: Vector3) -> void:
	if _sighted or _engaged:
		return
	var flat := Vector2(ball.x - _warden_at.x, ball.z - _warden_at.z)
	if flat.length() <= _sight_reach(ball) and _warden_in_view():
		_sighted = true
		ctx.events.warden_sighted.emit(ctx.run.stage)


# On the ground of an unbeaten Warden the next fight is his, also while he is held back or not in view yet. Where he is
# announced from very far, the last stretch before him counts.
func on_warden_ground(ball: Vector3) -> bool:
	return sealed and state in [STAGE, BEACON] and is_instance_valid(warden) \
		and Vector2(ball.x - _warden_at.x, ball.z - _warden_at.z).length() <= minf(_sight_reach(ball), WARDEN_NEXT_M)


# May the Warden be announced? A kind that must be seen for it says so itself.
func _warden_in_view() -> bool:
	return not is_instance_valid(warden) or not warden.has_method("in_plain_view") or warden.in_plain_view()


# Is a way round needed no more? The Warden is announced, near, in the picture, and nothing is in between.
func _warden_before_the_eyes() -> bool:
	var cam: Camera3D = ctx.camera.get("cam") if ctx.camera != null else null
	if not _sighted or not is_instance_valid(warden) or cam == null or not cam.is_inside_tree():
		return false
	var ball: Vector3 = ctx.player.ball_position()
	if Vector2(ball.x - _warden_at.x, ball.z - _warden_at.z).length() > SEEN_NEAR_M:
		return false
	var at: Vector3 = warden.family_point_at() if warden.has_method("family_point_at") else warden.global_position
	if not cam.is_position_in_frustum(at):
		return false
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, at, WORLD_LAYER))
	return hit.is_empty() or hit["position"].distance_to(at) <= SEEN_SLACK_M


# Has a shift of this run woken the Warden before its time? It may wake at the ring alone, on its run-up, or call the
# ball from a distance of its own.
func _wakes_early(ball: Vector3, to_warden: float) -> bool:
	var own := maxf(float(warden.get_meta("engage_radius", -1.0)), float(warden.get_meta("calls_from", -1.0)))
	var to_ring := Vector2(ball.x - beacon.global_position.x, ball.z - beacon.global_position.z).length()
	return bool((load(SHIFT_VARIANTS_PATH) as Script).call("wakes_warden", ctx.run, beacon.radius, to_ring, gate != null and gate.crew_first(ball), own, to_warden))


# How much farther off than `usual` a Warden wakes in this run, so that it is announced that much earlier too.
func _gained(usual: float) -> float:
	return float((load(SHIFT_VARIANTS_PATH) as Script).call("wake_reach", ctx.run, usual)) - usual


func _sight_reach(ball: Vector3) -> float:
	if not is_instance_valid(warden):
		return beacon.radius * SIGHT_SHARE
	if not warden.has_meta("sight_radius"):
		return beacon.radius * SIGHT_SHARE + _gained(float(warden.get_meta("calls_from", 0.0)))
	var lead: float = _closing_speed(ball) * float(warden.get_meta("sight_seconds"))
	var usual := float(warden.get_meta("engage_radius"))
	return _gained(usual) + clampf(usual + lead, float(warden.get_meta("sight_radius")), float(warden.get_meta("sight_limit")))


# How fast the ball comes nearer to the Warden over the ground.
func _closing_speed(ball: Vector3) -> float:
	var to := (_warden_at - ball) * Vector3(1.0, 0.0, 1.0)
	return ctx.player.planar_velocity().dot(to.normalized())


# Seconds until the ball, rolling on as it does, reaches the distance where the Warden's fight begins.
# None are left inside it. Endless for a ball farther off that is not coming nearer, and for a Warden
# without such a distance.
func warden_fight_in() -> float:
	if _engaged or not is_instance_valid(warden) or not warden.has_meta("engage_radius"):
		return INF
	var ball: Vector3 = ctx.player.ball_position()
	var reach := float(warden.get_meta("engage_radius"))
	var left := Vector2(ball.x - _warden_at.x, ball.z - _warden_at.z).length() - (reach + _gained(reach))
	if left <= 0.0:
		return 0.0
	var speed := _closing_speed(ball)
	return left / speed if speed > 0.0 else INF


# False for a ball that only passes far overhead. That is no arrival, so no Warden's fight starts with it.
func ball_is_low() -> bool:
	var ball: Vector3 = ctx.player.ball_position()
	return ctx.player.state.grounded or beacon.low_enough(ball, ctx.terrain.height(ball.x, ball.z))


# A fight can open without a blow on the Warden: its own machinery was struck against it.
func open_warden_fight() -> void:
	if sealed and not _held and state in [STAGE, BEACON] and is_instance_valid(warden):
		_engage()


func _engage(early := false) -> void:
	if _engaged:
		_early = _early and early
		return
	_engaged = true
	_early = early
	beacon.retire_ring()
	_arrival = _met("the Warden", warden_plating()) if is_instance_valid(warden) else {}
	_sighted = true
	if ctx.run.run_tier_open():
		ctx.run.close_run_tier()
	ctx.events.warden_engaged.emit(ctx.run.stage)
	if ctx.run.start_pick_pending():
		ctx.run.defer_start_pick()
		show_start_card()
	# Written at once: a game that is killed in the fight comes back before it as well.
	if _before_warden().is_finite():
		ctx.given.take(WARDEN_MET)
		keep_soon()


# The blow that just landed, or an empty one.
func _landed_blow() -> Dictionary:
	var last = ctx.spawner.get("last_player_hit") if ctx.spawner != null else null
	if not (last is Dictionary) or int(last.get("frame", -1)) != Engine.get_physics_frames() or String(last.get("source", "")) != _last_hit_source:
		return {}
	return last


func _landed_attack() -> String:
	return String(_landed_blow().get("attack", ""))


# Asked while the thing that did it still stands.
func _landed_foe() -> String:
	if not foe_of.is_valid():
		return ""
	var body = _landed_blow().get("by")
	if not is_instance_valid(body):
		body = warden if is_instance_valid(warden) else null
	return String(foe_of.call(_last_hit_source, body))


func _on_player_died() -> void:
	if not in_play() or state == LAP:
		return
	var death_cause_script := load(DEATH_CAUSE_PATH) as Script
	var death_tips_script := load(DEATH_TIPS_PATH) as Script
	death_cause = String(death_cause_script.call("line", _last_hit_source, _landed_attack(), String(death_cause_script.call("phase_note", _boss_module())) if state == BOSS else ""))
	var tip_row := String(warden.tip_row()) if big_fight_on() and is_instance_valid(warden) and warden.has_method("tip_row") else ""
	death_tip = String(death_tips_script.call("line", _last_hit_source, _landed_attack(), _fight_gap(), tip_row))
	ctx.player.set_frozen(true)
	if store != null:
		if LastDay.note_death(ctx.profile, ctx.run.run_id, _last_hit_source, _landed_attack(), "" if in_arena else String(stage_def().get("map", "")), ctx.player.shown_position(), _landed_foe()):
			_save_profile("profile_day_save")
		_end_run(false)
		return
	_set_state(DEAD)


func _rescue_if_fallen(ball: Vector3) -> void:
	if not ball.is_finite():
		_rescue_lost_ball()
		return
	var v: Vector3 = ctx.player.state.velocity
	var map = ctx.terrain.map()
	if map.has_method("net_deck_height"):
		var deck: float = map.net_deck_height()
		if ball.y < deck - NET_DECK_SLACK:
			ctx.player.bring_back(Vector3(ball.x, deck + Tuning.RADIUS, ball.z), Vector3(v.x, 0.0, v.z) * NET_DAMP)
			if ctx.lines != null:
				ctx.lines.fell(ball, true)
			return
	# A ball on its flight out of the park belongs to the next one.
	if not _flight_over():
		return
	var above: float = ball.y - ctx.terrain.floor_height(ball.x, ball.z) + RESCUE_DEPTH
	var world = ctx.root.get("world")
	var lost_here: float = world.lost_share() if world != null and world.has_method("lost_share") else 0.0
	if lost_here < 1.0 and not ctx.terrain.strayed() and ctx.terrain.contains(ball) and above > 0.0:
		if state != LAUNCH:
			fall.gone(maxf(maxf(ctx.terrain.astray(ball), lost_here), 1.0 - above / (-v.y * UNDER_S) if above < RESCUE_DEPTH and v.y < -UNDER_FALL else 0.0))
		return
	fall.gone(1.0)
	if not fall.lost():
		return
	var back: Dictionary = ctx.terrain.way_back(ball, v, world.harms_at if world != null and world.has_method("harms_at") else Callable())
	ctx.player.bring_back(back["at"], back["velocity"])
	if world != null and world.has_method("ball_set_back"):
		world.ball_set_back()
	# The view stays as it was. The lens starts afresh there, or its first picture is from inside the rock beside the place.
	ctx.camera.snap(Vector3.ZERO, ctx.camera.pitch)
	fall.went_back()
	if ctx.lines != null:
		ctx.lines.fell(ball, false)


func _rescue_lost_ball() -> void:
	var at = ctx.run.snapshot_value("entry_position") if ctx.run != null else null
	if not (at is Vector3) or not (at as Vector3).is_finite():
		at = ctx.terrain.spawn_point(ctx.run.stage) if ctx.terrain != null and ctx.run != null else Vector3.ZERO
	warn_once("ball_not_finite", "flow: the ball's position is not finite; returned to the stage entry")
	ctx.player.bring_back(at, Vector3.ZERO)
	if state != BOSS:
		fall.went_back()


func objective_text() -> String:
	# Nothing is asked for while the yard lies still between the last blow and the river.
	if riding_exit() and _exit_ride.still > 0.0:
		return ""
	var ball: Vector3 = ctx.player.ball_position()
	var to_beacon: float = Vector2(ball.x - beacon.global_position.x, ball.z - beacon.global_position.z).length()
	var percent := int(beacon.fraction() * 100.0)
	var fight := {
		"distance": int(to_beacon),
		"percent": percent,
		"punch": int(punch_now()),
		"plating": int(warden_plating()),
		"hint": warden.get_meta("warden_hint", stage_def()["warden_hint"]) if is_instance_valid(warden) else stage_def()["warden_hint"],
	}
	match state:
		STAGE, BEACON:
			if sealed:
				var held: String = gate.objective() if gate != null else ""
				if held != "":
					return held
				var chase := EventKinds.objective("stage_entered" if state == STAGE else "beacon_charge_changed", fight)
				var job := String(gate.job_words()) if gate != null else ""
				return chase if job.is_empty() else chase + "  " + job
			var text := EventKinds.objective("beacon_unsealed", fight)
			if not beacon.in_ring(ball):
				text += "  The ring is %d m away." % int(maxf(0.0, to_beacon - beacon.radius))
			return text
		GATES:
			return EventKinds.objective("reward_offered")
		LAUNCH:
			if riding_exit():
				return _exit_ride.objective
			return EventKinds.objective("launched" if _launched else "reward_chosen")
		BOSS:
			return _boss_objective()
	return ""


func _set_state(next: int) -> void:
	if next not in [STAGE, BEACON, GATES, LAUNCH]:
		fall.forget()
	if start_card != null and next not in [STAGE, BEACON, GATES, LAUNCH]:
		_pick_waits = false
		start_card.hide_card()
	if state == next:
		return
	# The crater stays behind the won run's numbers, the picture of the place just left.
	if next == SUMMARY and is_instance_valid(lap):
		lap.stand_behind()
	elif next != LAP:
		_drop_lap()
	if next not in [GATES, LAUNCH]:
		_clear_exit_ride()
		_throw_left = 0.0
		_threw = false
	if next == GATES:
		_passed = PassedArches.new()
		# The beacon a Warden hid stays hidden after its fall.
		ctx.given.take(WARDEN_BEATEN, {"beacon_hidden": not beacon.visible})
	if next == GATES and ctx.stages == ParkDefs:
		var map = ctx.terrain.map()
		if map.has_method("exit_ride"):
			_exit_net = map.exit_net()
			_exit_ride = map.exit_ride(ctx.terrain.park_rows(ctx.run.stage), ctx.tuning.f("cruise"), arrival_heading_after(ctx.run.stage), Callable(ctx.terrain, "height"))
	state = next
	ctx.events.flow_changed.emit(NAMES[next])
