extends Control

# Marks read the picture after every camera correction of the frame, or they trail their target.
const AFTER_LENS := 120
const CrowdPace := preload("res://src/core/crowd_pace.gd")
const StrikeRing := preload("res://src/ui/strike_ring.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const Objectives := preload("res://src/core/objectives.gd")
const Activities := preload("res://src/world/activities.gd")
const Palette := preload("res://src/core/palette.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Interactables := preload("res://src/world/interactables.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")


const SIDE_INSET := 0.035
const BAND_CLEARANCE := 16.0
const ICON_BACK := 1.9
const MIN_SIZE := 13.0
const MAX_SIZE := 30.0
const ARROW_SLIDE_MAX := 160.0
const ARROW_HOLD := 12.0
# Spray over the picture hides every mark from the first of these shares on, until less than the second is left.
const SPRAY_HIDES := 0.5
const SPRAY_SHOWS := 0.3
const EDGE_HIDE_INSET := 28.0
const NEAR := 25.0
const FAR := 180.0
const POCKET_RANGE := 240.0
const POCKET_EYE_M := 2.0
const POCKET_STEP_M := 4.0
const POCKET_DOOR_LIFT := 1.5
const POCKET_RANGE_SLACK := 0.01
const MARK_RADIUS_M := 1.6
const MARK_MIN := 24.0
const MARK_MAX := 56.0
const MARK_STROKE := 4.0
const MARK_PULSE := 0.08
const MARK_HZ := 1.2
const SIGHT_SLACK_M := 2.5
const HIDDEN_ALPHA := 0.35
# A post or a ridge the ball rolls past does not count: a mark dims once its place has been covered this long, and is
# full again once it has been clear this long.
const DIM_AFTER_S := 0.3
const FULL_AFTER_S := 0.15
# A place of the same kind farther off than this from one frame to the next is another place.
const SAME_PLACE_M := 4.0
const AVOID_GROW := 16.0
const TAG_FONT := UiTokens.BODY
const TAG_PAD := Vector2(8.0, 4.0)
const TAG_GAP := 6.0
const TAG_SLIDE := 0.45
const TAG_CLEAR := 2.0
# One goal, one lamp: a real one on its mast at the place. While that one is out of sight, one on a
# cable from the top of the picture, over the way to it, or at the edge with an arrow.
const InstrumentKit := preload("res://src/ui/instruments/instrument_kit.gd")
const GLOW := preload("res://assets/ui/signs/glow.svg")
const LAMP_SIZE := Vector2(56.0, 64.0)
# The lamp as it is drawn, with its handle, and how far its glass sits below its middle.
const HUNG_SIZE := Vector2(51.76, 80.0)
const GLASS_BELOW_PX := 9.5
# Far off it is the only thing that says where, so there it is a third larger.
const LAMP_FAR := 1.35
const LAMP_GROWS := Vector2(40.0, 120.0)
const CABLE_S := 0.3
const CABLE := 64.0
# The lamp at the edge keeps its goal this long, and leaves it only for one clearly nearer. A place
# the ball has just rolled past counts as further away than it is.
const LEAD_S := 2.0
const LEAD_GAIN := 0.7
const LEAD_STEP_M := 12.0
const PASSED_MPS := 8.0
const PASSED_COST := 3.0
# This near the Warden the way is clear and nothing else is offered, until the ball is well away again.
const WARDEN_NEAR := Vector2(200.0, 240.0)
# A side place this far behind the ball is not offered; it is again once clearly nearer or in front.
const BEHIND_FAR := Vector2(260.0, 300.0)
const BEHIND := 0.1
const LAMP_NEAR := 30.0
const LAMP_FADE := 18.0
const LAMP_POINT := 46.0
# With the goal behind the player the lamp hangs under the ball and what is bolted to it, this far off, and not on it.
# How fast it comes up again, so that it does not shake with the ball, and how near the edge it goes.
const BALL_RIM := 1.32
const UNDER_AIR := 6.0
const UNDER_BACK_PX_S := 90.0
const UNDER_EDGE := 8.0
# Danger has the first right to that room. The lamp leaves it at the first of these paces and comes back at the second.
const UNDER_AWAY_PX_S := 900.0
const UNDER_AGAIN_PX_S := 500.0
# The picture of the goal line's arch, dark on the lamp's glass while the lamp is a gate's.
const GLYPH_PX := 17.0
# Clear of the arch and what stands on top of it, and the middle of its opening.
const ARCH_TOP_M := 9.0
const ARCH_MIDDLE_M := 3.5
# In the picture this long, all in all, an arch has been seen.
const ARCH_SEEN_S := 0.5
# The air between a gate's lamp and the names on the arches, and how fast it makes way for them.
const NAME_AIR := 8.0
const ASIDE_PX_S := 900.0
# Farther aside than this it would hang by the next gate.
const ASIDE_MOST_PX := 130.0
# A ball this near a gate in the picture has its gate: no arrow calls it to the one beside it.
const AT_GATE_M := Vector2(30.0, 36.0)
# Between the gauge or the tools and the point of a mark that goes round them. More than half a lamp,
# which hangs lower than its point when the way is nearly level.
const CORNER_AIR := 46.0
# The air a mark's own body keeps from the gauge and the tools.
const CORNER_ROOM := 12.0
# A goal that passes behind the ball changes its side at once. The lamp goes there along the edge: half
# way round in a quarter of a second.
const GLIDE_RAD_S := PI / 0.25
const GLIDE_LANDS := 0.35
const CREW_GAIN_M := 4.0
# In a fight the lamp is out: the way to go is the machine. While that is out of the picture, its
# own head stands at the edge. While a fight names a place, that place has the one sign there instead: a wave
# where the fight sends the player to its water, else the lamp.
const WAVE := "wave"
# A blow that is coming outside of the picture: a red ring that fills like its mark on the floor.
const BLOW := "blow"
const BLOW_STEPS := 0.05
const HORDE := "horde"
const WAVE_SIGN := preload("res://assets/ui/signs/ways/wave.svg")
# The place where a fight's bolt lies has the same bolt at the edge that marks it in the picture.
const BOLT := "bolt"
# Water that starts to run out of the picture calls once: its sign swells and is itself again.
const CALL_S := 0.35
const CALL_SWELLS := 0.5
# A mark at the edge goes this far round it at most to be off a red spike, looked for in these steps.
const ROUND_MOST := 1.2
const ROUND_STEP := 0.04
const HEAD_DISC := 29.0
const HEAD_PX := 42.0
const NUMBER_FONT := UiTokens.HEADING
const HEAD_POINT := 14.0
# While the machine stands open its head has a ring and two arrowheads, as the "hit this now" mark on it does.
const OPEN_POINT := 26.0
const OPEN_ARROWS := 11.0
const HEAD_LIFT_M := 2.0
# How far from the middle of the part to strike the head's point stays, in metres, and in pixels at least.
const BESIDE_M := 5.5
const BESIDE_PX := 40.0
# Air it asks for on a new side, and does not need on the side it is on.
const BESIDE_ROOM := 24.0
# Metres above the lens for each metre behind it over the ground: from here on a thing out of the picture
# hangs over the player and its mark stands at the top, and below here it is behind them.
const OVER_FROM := 3.0
const OVER_UNTIL := 2.0
# The place a fight sends the player to is marked this high over the ground.
const WHERE_LIFT_M := 3.0
const GOALS := ["warden_engaged", "beacon_charge_changed", "pack_arrived", "reward_offered", "boss_arena_entered", "event_announced"]
const MARK_SAME_M := 3.0
const MARK_ARROWS_PX := 40.0
const MOUNT_ROWS := ["knock_caisson", "hear_tube", "ride_tube", "ride_sheet", "line_fight", "slam_skip", "clear_skip", "ram_warden", "knock_prop", "cut_rope"]

var game
var objective_id := ""
var objective_icon := ""
var engaged := false
# The boss or Warden being fought, null outside a fight.
var foe: Node3D
# The open boss carries the "hit this now" mark itself.
var foe_open := false
# Whether the machine stands open now, in the picture or not.
var foe_stands_open := false
# Whether a machine the ball hides gets its head beside the ball, and the head at the edge keeps off the ball.
var foe_signs := false
# While a picture explains the machine, its head stands beside it even in plain sight.
var point_out := false
var yard_locked := false
var gate_points: Array[Vector3] = []
# How long a prize arch has been in the picture since the goal line began to ask for one.
var _arch_seen_s := 0.0
var _in_spray := false
var keep_clear: Array[Rect2] = []
# The words of the finds at the gates: no mark lies on them.
var find_words := Callable()
# What the red spikes round the ball cover (stop_ring.gd): a mark at the edge goes round them.
var danger_rooms := Callable()
var _off_words := false
var sign_rects: Array[Rect2] = []
# The gauge and the tools, which stand in the bottom left corner.
var corner_rects: Array[Rect2] = []
var discovered := {}
var _doors_cache: Array[Dictionary] = []
var _doors_map_id := 0
var _doors_count := -1
const POCKET_STILL_M := 0.2
const _NO_OVERLAYS: Array = []
const _EMPTY_TARGETS: Array[Dictionary] = []
var _pockets_ball := Vector3.INF
var _pockets_cam_xform := Transform3D()
var _pockets_projection := Projection()
var _pockets_size := Vector2.ZERO
var _pockets_map_id := 0
var _pockets_doors_count := -1
var _pockets_found := -1
var _pockets_overlays: Array = []
var _targets_ball := Vector3.INF
var _targets_map_id := 0
var _targets_doors_count := -1
var _targets_found := Vector2i.ZERO
var _targets_opened := Vector2i.ZERO
var _targets_stage := -1
var _targets_overlays: Array = []
var _targets_cache: Array[Dictionary] = []
var _shown: Array[Dictionary] = []
var _slide := {}
# How far round the edge each mark there stands aside for danger, in radians.
var _turned := {}
var _lamp_way := Vector2.ZERO
var _crew_led: Node3D
var _incoming := {}
var _here_close := false
var _edge_latched := {}
var _breath_bucket := -1
var _hung := 1.0
# The gate that has the lamp. It keeps it until the choice is over, so that the lamp never hops along the row.
var _gate_at := Vector3.INF
# How far its lamp hangs aside of its place over the arch now, INF while there is none, and on which side it last made way.
var _aside := Vector2.INF
var _aside_way := 1.0
var _under := 0.0
# While it makes way for danger, and until it is down again, it goes no farther under the ball than this.
var _under_most := INF
var _under_made_way := false
var _at_gate := false
var _foe_away := false
var _clock_s := 0.0
# For each mark in the picture {key, at, seen, since}: whether it is drawn as in sight, and when that last was so.
var _sights: Array[Dictionary] = []
var _blow_away := false
var _horde_away := false
# Whether the lamp of its sign is in sight, and since when the way there has been so.
var _horde_sight := {}
var _water_runs := false
var _called_at := -INF
var _foe_covered := false
var _hangs_over := false
var _beside_side := Vector2.ZERO
var _by_warden := false
var _left_behind := {}
var _lead_at := Vector3.INF
var _lead_kind := ""
var _lead_since := 0.0


func setup(game_ref) -> void:
	game = game_ref
	process_priority = AFTER_LENS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1
	game.events.reward_offered.connect(func(offers: Array):
		gate_points.clear()
		for offer in offers:
			gate_points.append(offer["at"]))
	game.events.flow_changed.connect(func(state: String):
		_arch_seen_s = 0.0
		if state != "gates":
			gate_points.clear())
	game.events.run_started.connect(func(_class_id: String):
		discovered.clear()
		_incoming.clear()
		_edge_latched.clear()
		_lamp_way = Vector2.ZERO
		_reset_pocket_caches())
	game.events.event_announced.connect(note_incoming)
	game.events.stage_entered.connect(func(_stage: int, _retry: bool):
		_incoming.clear()
		_edge_latched.clear()
		_lamp_way = Vector2.ZERO
		_reset_pocket_caches())
	game.events.stage_content_cleared.connect(func(_reason: String):
		_incoming.clear()
		_edge_latched.clear()
		_lamp_way = Vector2.ZERO)
	game.events.event_started.connect(func(id: String): _incoming.erase(id))
	game.events.event_ended.connect(func(id: String, _outcome: String): _incoming.erase(id))


func note_incoming(event_id: String, seconds: float, at: Vector3) -> void:
	# A horde is a danger and no place to go: it has the red mark at the edge, and its own mast in the picture.
	if event_id == HORDE:
		return
	if seconds > 0.0 and at.is_finite():
		_incoming[event_id] = {"at": at, "offer_left": seconds} if event_id in EventDirector.PARTICIPATORY else {"at": at}
	else:
		_incoming.erase(event_id)


func step_incoming(delta: float) -> void:
	if _incoming.is_empty():
		return
	for id in _incoming.keys():
		var entry: Dictionary = _incoming[id]
		if not entry.has("offer_left"):
			continue
		entry["offer_left"] -= delta
		if entry["offer_left"] <= 0.0:
			_incoming.erase(id)


func held_ids() -> Array:
	return _incoming.keys().filter(func(id): return not _incoming[id].has("offer_left"))


func _world() -> Variant:
	return game.get("world") if game != null else null


func incoming_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _incoming:
		var target := {"at": _incoming[id]["at"], "kind": "event_announced", "icon": "obj_event", "mark": true}
		var world = _world()
		var tone: Variant = world.events.harmless_tone(id) if world != null and world.events != null else null
		if tone != null:
			target["color"] = tone
		out.append(target)
	return out


func targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var flow = game.flow
	match flow.state_name():
		"stage", "beacon":
			if yard_locked:
				var member = _yard_crew()
				if member != null:
					out.append({"at": member.global_position, "kind": "pack_arrived", "icon": Objectives.glyph("break_yard_crew")})
				return out
			var here = where_now()
			if here != null:
				if here.is_finite():
					out.append({"at": here + Vector3.UP * WHERE_LIFT_M, "kind": "warden_engaged", "icon": _row_icon() if objective_id != "" else "obj_warden", "mark": true, "go": true})
				return out
			var marks := _mount_marks()
			if engaged:
				return marks
			var next := _goal_stop()
			if next.is_finite():
				marks.clear()
			out.append_array(marks)
			if next.is_finite():
				out.append({"at": next, "kind": "warden_engaged", "icon": _glyph("obj_warden")})
			elif is_instance_valid(flow.warden) and marks.any(func(mark): return mark["at"].is_equal_approx(flow.warden.global_position)):
				pass
			elif objective_id == Objectives.IN_TUBE:
				pass
			elif game.world != null and game.world.warden_asleep():
				var job: Vector3 = game.world.warden_release().open_job_at(game.player.shown_position())
				if job.is_finite():
					out.append({"at": job, "kind": "route_opened", "icon": Objectives.glyph("find_activity"), "mark": true})
			elif flow.sealed and not marks.is_empty() and objective_id in Objectives.MACHINE_ROWS:
				pass
			elif flow.sealed and is_instance_valid(flow.warden):
				# A fight that sends the ball from place to place: the arrow goes where the goal line does, or nowhere.
				var to = flow.warden.where_now() if flow.warden.has_method("where_now") else null
				if to == null:
					out.append({"at": flow.warden.global_position, "kind": "warden_engaged", "icon": _glyph("obj_warden")})
				elif to.is_finite():
					out.append({"at": to, "kind": "warden_engaged", "icon": _row_icon()})
			elif game.beacon != null:
				out.append({"at": game.beacon.global_position, "kind": "beacon_charge_changed", "state": game.beacon.state_id(), "icon": _glyph("obj_beacon")})
			if near_warden():
				return out
			for target in incoming_targets():
				if worth_turning(target.at, _latch_key(target)):
					out.append(target)
			if not engaged and not _thanking():
				var gate = flow.get("gate")
				var stop: Dictionary = gate.job_target() if gate != null and gate.has_method("job_target") else {}
				if not stop.is_empty() and not worth_turning(stop.at, "job"):
					stop = {}
				if not stop.is_empty():
					out.append({"at": stop.at, "kind": stop.kind, "color": EventKinds.activity_color(stop.kind),
						"icon": Objectives.glyph("find_activity"), "mark": true, "job_step": stop.step, "tag": Objectives.job_tag(stop)})
					# While a side job runs the lamp is the goal's: the ball is at the job already.
					if game.world.activities.event_in_progress():
						out.back()["no_lead"] = true
				else:
					for site in unfinished_sites():
						out.append({"at": Activities.goal_of(site), "kind": site.id, "activity": String(site.rule.get("cue", {}).get("view", site.id)), "icon": Objectives.glyph("find_activity")})
				out.append_array(cage_targets())
				out.append_array(_pocket_targets_now())
		"gates":
			var gate := _lamp_gate()
			if gate.is_finite():
				out.append({"at": gate, "kind": "reward_offered", "icon": "obj_gate", "over": gate + Vector3.UP * ARCH_TOP_M})
		"victory":
			if flow.has_method("choice_points"):
				for at in flow.choice_points():
					out.append({"at": at, "kind": "reward_offered", "icon": _glyph("obj_gate")})
				@warning_ignore("unsafe_method_access")
				var way_on: Vector3 = flow.won_way_out()
				if way_on.is_finite():
					out.append({"at": way_on, "kind": "reward_offered", "icon": _glyph("obj_gate")})
		"launch":
			var out_at: Vector3 = flow.ride_out()
			if out_at.is_finite():
				out.append({"at": out_at, "kind": "reward_offered", "icon": _glyph("obj_gate")})
		"boss":
			var boss = game.ctx.boss
			if is_instance_valid(boss) and boss.has_method("plate_targets") and Objectives.ROWS.has(objective_id) \
					and (not boss.has_method("active") or boss.active()):
				for target in boss.plate_targets():
					out.append({"at": target["at"], "kind": "boss_arena_entered", "icon": _row_icon(), "mark": true,
						"tag": Objectives.tag(target["what"]) if target.get("show_tag", true) else ""})
			if is_instance_valid(boss) and boss.has_method("help_at"):
				# The edge shows it even where it lies in the picture: something there covers its own arrow.
				var help: Vector3 = boss.help_at()
				if help.is_finite():
					out.append({"at": help, "kind": "boss_arena_entered", "icon": _row_icon(), "mark": true, "go": true, "edge": true})
	return out


# The gate the lamp goes to, INF for none: the nearest one when the goal line begins to ask for a gate, even
# if the gates are still to rise.
func _lamp_gate() -> Vector3:
	var places := gate_points
	if game.flow.state_name() != "gates" or game.flow.leaves_by_the_net():
		places = []
	elif places.is_empty():
		places = _gates_to_come()
	var ball: Vector3 = game.player.shown_position()
	var best := Vector3.INF
	for at in places:
		if at.is_equal_approx(_gate_at):
			return _gate_at
		if not best.is_finite() or at.distance_squared_to(ball) < best.distance_squared_to(ball):
			best = at
	_gate_at = best
	return best


func _gates_to_come() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if game.build != null and game.build.gates != null and game.build.gates.is_open():
		for offer in game.build.gates.offers:
			out.append(offer["at"])
	return out


# Whether the ball is so near the Warden that nothing else may call.
func near_warden() -> bool:
	var warden = game.flow.warden
	if not is_instance_valid(warden) or game.player == null:
		_by_warden = false
		return false
	var far: float = game.player.shown_position().distance_to(warden.global_position)
	_by_warden = engaged or far < (WARDEN_NEAR.y if _by_warden else WARDEN_NEAR.x)
	return _by_warden


# Whether a place lies so near the Warden that a ball standing on it hears of nothing else.
func lies_by_warden(at: Vector3) -> bool:
	var warden = game.flow.warden
	return is_instance_valid(warden) and at.distance_to(warden.global_position) < WARDEN_NEAR.x


# False for a side place far behind the ball. `key` keeps the answer steady at the border.
func worth_turning(at: Vector3, key: String) -> bool:
	if not at.is_finite() or game.player == null:
		return true
	var way: Vector3 = (at - game.player.shown_position()).slide(Vector3.UP)
	var ahead: Vector3 = game.player.planar_velocity() if game.player.has_method("planar_velocity") else Vector3.ZERO
	if ahead.length() < PASSED_MPS:
		ahead = -_projection_camera().global_basis.z.slide(Vector3.UP)
	var held := _left_behind.has(key)
	var side := way.normalized().dot(ahead.normalized())
	if way.length() > (BEHIND_FAR.x if held else BEHIND_FAR.y) and side < (BEHIND if held else -BEHIND):
		_left_behind[key] = true
		return false
	_left_behind.erase(key)
	return true


# The next place to roll to where rock stands between the ball and the Warden. INF: the Warden itself.
func _goal_stop() -> Vector3:
	return game.flow.goal_stop() if game.flow.has_method("goal_stop") else Vector3.INF


# The one place a fight sends the player to, on the ground. INF: nowhere right now. Null: this fight
# names none, and its own marks stand.
func where_now() -> Variant:
	var warden = game.flow.warden
	return warden.where_now() if engaged and _stands(warden) and warden.has_method("where_now") else null


# A Warden with health left. A beaten one gives the player nothing to hit and nowhere to go.
static func _stands(warden) -> bool:
	if not is_instance_valid(warden):
		return false
	var left = warden.get("hp")
	return left == null or float(left) > 0.0


func _mount_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var warden = game.flow.warden
	if objective_id not in MOUNT_ROWS or not _stands(warden):
		return out
	var driver = warden.get("mount_driver")
	if driver == null or not driver.has_method("plate_targets"):
		return out
	for target in driver.plate_targets(warden):
		out.append({"at": target["at"], "kind": "warden_engaged", "icon": _row_icon(), "mark": true,
			"tag": Objectives.tag(target["what"])})
		# A way to take, not a thing to hit.
		if target.get("go", false):
			out.back()["go"] = true
	return out


func unfinished_sites() -> Array:
	if game == null or game.world == null or game.world.activities == null:
		return []
	var sites: Array = game.world.activities.on_offer()
	var release = game.world.warden_release()
	if release == null:
		return sites
	var jobs: Array = release.activity_ids()
	return sites.filter(func(site): return not jobs.has(String(site.id)))


# While a freed one says thank you, no side place calls. What comes at the ball still does.
func _thanking() -> bool:
	var rescue = game.world.get("rescue") if game.world != null else null
	return rescue != null and rescue.thanking()


func cage_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rescue = game.world.get("rescue") if game != null and game.world != null else null
	if rescue == null:
		return out
	var ally := Interactables.row("ally")
	for cage in rescue.waiting():
		out.append({"at": cage["at"], "kind": "rescue_completed", "color": ally["color"], "icon": ally["icon"]})
	return out


static func pocket_doors(map) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if map == null or not "contraptions" in map:
		return out
	for spec in map.contraptions:
		var where = null
		match spec["kind"]:
			"valve":
				where = spec["door"]["at"]
			"cracked_wall":
				where = spec["at"]
		if where == null:
			continue
		var at := Vector2(where.x, where.y if where is Vector2 else where.z)
		out.append({"id": spec["id"], "key": "%s@%d,%d" % [spec["id"], roundi(at.x), roundi(at.y)], "at": at, "kind": spec["kind"]})
	return out


static func pocket_targets(doors: Array, found: Dictionary, ball: Vector3, ground: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for door in doors:
		if door.get("done", false) or not found.has(door["key"]):
			continue
		var at: Vector2 = door["at"]
		var door_pos := Vector3(at.x, ground.call(at.x, at.y) + POCKET_DOOR_LIFT, at.y)
		if ball.distance_to(door_pos) > POCKET_RANGE + POCKET_RANGE_SLACK:
			continue
		if not sight_clear(ground, ball + Vector3.UP * POCKET_EYE_M, door_pos):
			continue
		out.append({"at": door_pos, "kind": "pocket_door", "pocket": door["id"], "color": EventKinds.role_color("amber"),
			"icon": Objectives.glyph("find_activity")})
	return out


static func sight_clear(ground: Callable, from: Vector3, to: Vector3) -> bool:
	var span := from.distance_to(to)
	var steps := int(span / POCKET_STEP_M)
	for i in range(1, steps):
		var p := from.lerp(to, float(i) * POCKET_STEP_M / span)
		if ground.call(p.x, p.z) > p.y:
			return false
	return true


func _doors_of(map) -> Array[Dictionary]:
	var id: int = map.get_instance_id() if map != null else 0
	var count: int = map.contraptions.size() if map != null and "contraptions" in map else -1
	if id != _doors_map_id or count != _doors_count:
		_doors_map_id = id
		_doors_count = count
		_doors_cache = pocket_doors(map)
	return _doors_cache


func _reset_pocket_caches() -> void:
	_pockets_ball = Vector3.INF
	_targets_ball = Vector3.INF
	_targets_cache.clear()


static func _overlays_of(terrain) -> Array:
	return terrain.overlays if terrain != null and "overlays" in terrain else _NO_OVERLAYS


static func _opened_sig(contraptions) -> Vector2i:
	if contraptions == null:
		return Vector2i.ZERO
	var count := 0
	var bits := 0
	for v in contraptions.valves:
		if v["open"]:
			count += 1
			bits ^= hash(v["spec"]["id"])
	for w in contraptions.walls:
		if w["broken"]:
			count += 1
			bits ^= hash(w["spec"]["id"])
	return Vector2i(count, bits)


func _discovered_sig() -> Vector2i:
	var bits := 0
	for key in discovered:
		bits ^= hash(key)
	return Vector2i(discovered.size(), bits)


func _pocket_targets_now() -> Array[Dictionary]:
	if discovered.is_empty() or game == null or game.world == null or game.player == null:
		return _EMPTY_TARGETS
	var terrain = game.world.terrain
	var all_doors := _doors_of(terrain.map())
	if all_doors.is_empty():
		return _EMPTY_TARGETS
	var contraptions = game.world.contraptions.get(terrain.stage)
	var opened_sig := _opened_sig(contraptions)
	var found_sig := _discovered_sig()
	var ball: Vector3 = game.player.shown_position()
	var overlays := _overlays_of(terrain)
	if ball.distance_to(_targets_ball) < POCKET_STILL_M and _doors_map_id == _targets_map_id \
			and _doors_count == _targets_doors_count and found_sig == _targets_found \
			and opened_sig == _targets_opened and terrain.stage == _targets_stage \
			and overlays == _targets_overlays:
		return _targets_cache
	_targets_ball = ball
	_targets_map_id = _doors_map_id
	_targets_doors_count = _doors_count
	_targets_found = found_sig
	_targets_opened = opened_sig
	_targets_stage = terrain.stage
	_targets_overlays = overlays.duplicate()
	var opened := _opened_ids(contraptions)
	var doors: Array[Dictionary] = []
	for door in all_doors:
		if not opened.has(door["id"]):
			doors.append(door)
	_targets_cache = pocket_targets(doors, discovered, ball, Callable(terrain, "height"))
	return _targets_cache


func _projection_camera() -> Camera3D:
	var current := get_viewport().get_camera_3d() if is_inside_tree() else null
	return current if current != null else game.camera.cam


func note_pockets(size: Vector2) -> void:
	if game == null or game.world == null or game.player == null or not game.flow.in_play():
		return
	var terrain = game.world.terrain
	var doors := _doors_of(terrain.map())
	if doors.is_empty() or _all_found(doors):
		return
	var cam := _projection_camera()
	var ball: Vector3 = game.player.shown_position()
	var overlays := _overlays_of(terrain)
	if ball.distance_to(_pockets_ball) < POCKET_STILL_M and cam.global_transform == _pockets_cam_xform \
			and cam.get_camera_projection() == _pockets_projection and size == _pockets_size \
			and _doors_map_id == _pockets_map_id and _doors_count == _pockets_doors_count \
			and discovered.size() == _pockets_found and overlays == _pockets_overlays:
		return
	_pockets_ball = ball
	_pockets_cam_xform = cam.global_transform
	_pockets_projection = cam.get_camera_projection()
	_pockets_size = size
	_pockets_map_id = _doors_map_id
	_pockets_doors_count = _doors_count
	_pockets_overlays = overlays.duplicate()
	var ground := Callable(terrain, "height")
	for door in doors:
		if discovered.has(door["key"]):
			continue
		var seen := pocket_targets([door], {door["key"]: true}, ball, ground)
		if seen.is_empty():
			continue
		var at: Vector3 = seen[0]["at"]
		if not cam.is_position_behind(at) and Rect2(Vector2.ZERO, size).has_point(cam.unproject_position(at)):
			discovered[door["key"]] = true
	_pockets_found = discovered.size()


func _all_found(doors: Array[Dictionary]) -> bool:
	if discovered.size() < doors.size():
		return false
	for door in doors:
		if not discovered.has(door["key"]):
			return false
	return true


static func _opened_ids(contraptions) -> Dictionary:
	var out := {}
	if contraptions == null:
		return out
	for v in contraptions.valves:
		if v["open"]:
			out[v["spec"]["id"]] = true
	for w in contraptions.walls:
		if w["broken"]:
			out[w["spec"]["id"]] = true
	return out


func _row_icon() -> String:
	return objective_icon if objective_icon != "" else Objectives.glyph(objective_id)


func _glyph(fallback: String) -> String:
	return Objectives.glyph(objective_id) if objective_id not in ["", "find_activity"] else fallback


# The crew's nearest machine. The lamp leaves one only for another that is clearly nearer.
func _yard_crew() -> Node3D:
	var gate = game.flow.get("gate")
	if gate == null or not gate.has_method("yard_crew") or game.player == null:
		return null
	var ball: Vector3 = game.player.shown_position()
	var nearest: Node3D = gate.yard_crew(ball)
	if nearest == null or not is_instance_valid(_crew_led) or _crew_led not in gate.crew_alive() \
			or _crew_led.global_position.distance_to(ball) > nearest.global_position.distance_to(ball) + CREW_GAIN_M:
		_crew_led = nearest
	return _crew_led


static func view_rect(size: Vector2) -> Rect2:
	var top := ScreenRegions.rect("top", size).end.y + BAND_CLEARANCE
	var bottom := ScreenRegions.rect("bottom", size).position.y - BAND_CLEARANCE
	var inset := size.x * SIDE_INSET
	return Rect2(inset, top, size.x - 2.0 * inset, bottom - top)


# A job changes from a numbered arrow to a complete bracket and label.
# Hysteresis starts at the last place the whole cue fits, inside the HUD.
static func job_view(size: Vector2, tag: String) -> Rect2:
	var reach := MARK_MAX * (1.0 + MARK_PULSE) + MARK_STROKE
	var width := maxf(reach, UiDraw.width(tag, TAG_FONT) * 0.5 + TAG_PAD.x)
	return view_rect(size).grow_individual(-width, -reach, -width, -reach)


func _spray_hides() -> bool:
	var spray: float = game.flow.spray_drawn() if game.flow.has_method("spray_drawn") else 0.0
	_in_spray = spray >= (SPRAY_SHOWS if _in_spray else SPRAY_HIDES)
	return _in_spray


func markers(size: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if game == null or not (game.flow.in_play() or won_goal()) or _spray_hides():
		return out
	var cam := _projection_camera()
	var screen := Rect2(Vector2.ZERO, size)
	var inner_screen := screen.grow(-EDGE_HIDE_INSET) if size.x > EDGE_HIDE_INSET * 3.0 and size.y > EDGE_HIDE_INSET * 3.0 else screen
	var away: Array[Dictionary] = []
	var groups: Array[Dictionary] = []
	var next_latched := {}
	var next_sights: Array[Dictionary] = []
	var ball_at: Vector3 = game.player.shown_position()
	var lit := {}
	var all := targets()
	if fighting():
		all = _one_aim(all, cam, screen, ball_at)
	for target in all:
		var at: Vector3 = target["at"]
		if not (target["kind"] in GOALS or target.has("job_step")):
			continue
		var projected := cam.unproject_position(at) if not cam.is_position_behind(at) else Vector2.INF
		var is_mark := bool(target.get("mark", false))
		var key := _latch_key(target)
		var job := target.has("job_step")
		var bounds := job_view(size, target.tag) if job else screen
		var inner := bounds.grow(-EDGE_HIDE_INSET) if job else inner_screen
		var offscreen := projected == Vector2.INF or not bounds.has_point(projected)
		var latch := not is_mark or job or target.has("go")
		var hold_edge := latch and _edge_latched.has(key) and not inner.has_point(projected)
		if offscreen or hold_edge or target.has("edge"):
			if latch:
				next_latched[key] = true
			away.append(target)
		elif is_mark:
			var half := clampf(cam.unproject_position(at + cam.global_transform.basis.x * MARK_RADIUS_M).distance_to(projected), MARK_MIN, MARK_MAX)
			var seen := job
			if not job:
				next_sights.append(_steady_sight(key, at, in_sight(cam, at)))
				seen = next_sights.back().seen
			var color := marker_color(target)
			var strike := fighting() and not target.has("go")
			if strike:
				_here_close = BossSpot.too_near(at.distance_to(ball_at), _here_close)
				half = clampf(half, BossSpot.RADIUS.x, BossSpot.RADIUS.y)
				projected = _off_ball(projected, half + BossSpot.RIM, cam, ball_at)
			_group(groups, {"box": Rect2(projected - Vector2(half, half), Vector2(half, half) * 2.0), "here": strike, "ring": strike and not _here_close,
				"color": color if seen else Color(color, color.a * HIDDEN_ALPHA),
				"tag": String(target.get("tag", "")) if seen and job else "", "seen": seen, "targets": [target]})
		elif lit.is_empty() or at.distance_squared_to(ball_at) < lit.m:
			lit = {"lamp": projected, "m": at.distance_squared_to(ball_at)}
			if target.has("over"):
				lit.icon = target.icon
				lit.at = at
				lit.over = cam.unproject_position(target.over) if not cam.is_position_behind(target.over) else Vector2(projected.x, 0.0)
	_edge_latched = next_latched
	_sights = next_sights
	var room := view_rect(size)
	var centre := size * 0.5
	groups.sort_custom(func(a, b):
		if a["seen"] != b["seen"]:
			return a["seen"]
		return a["box"].get_center().distance_to(centre) < b["box"].get_center().distance_to(centre))
	var covered := avoid_rects()
	var words: Array[Rect2] = []
	if find_words.is_valid():
		words = find_words.call()
	var off_words := false
	var taken: Array[Rect2] = covered.duplicate()
	taken.append_array(words)
	for group in groups:
		var box := _slid(group["box"], room)
		if group.get("here", false) and BossSpot.over_words(BossSpot.room_of(box.get_center(), box.size.x * 0.5), words, _off_words):
			off_words = true
			continue
		if covered.any(func(panel: Rect2): return panel.intersects(mark_rect(box, ""))):
			if group.targets[0].has("job_step"):
				away.append_array(group.targets)
			continue
		var tag: String = group["tag"]
		var under := false
		var shift := 0.0
		if tag != "":
			var place := tag_place(box, tag, room, taken, keep_clear)
			under = place.get("under", false)
			shift = place.get("shift", 0.0)
			tag = tag if not place.is_empty() else ""
		if tag == "" and (group.targets[0].has("job_step") or not _free(mark_rect(box, ""), room, taken)):
			if group["seen"]:
				away.append_array(group["targets"])
			continue
		taken.append(mark_rect(box, tag, under, shift))
		out.append({"box": box, "color": group["color"], "tag": tag, "under": under, "shift": shift, "here": group.get("here", false), "ring": group.get("ring", false),
			"job": group["targets"][0].has("job_step"), "of": group["targets"].map(func(target): return target["at"])})
	_off_words = off_words
	var view := view_rect(size)
	taken.append_array(sign_rects)
	var danger: Array[Rect2] = []
	if danger_rooms.is_valid():
		danger = danger_rooms.call()
	taken.append_array(danger)
	# Making way for a sign must not push a mark onto the gauge or the tools.
	for piece in corner_rects:
		taken.append(piece.grow(CORNER_ROOM))
	away = away.filter(func(target): return not target.has("no_lead"))
	if fighting():
		# `all` holds what the fight wants now: no place while it names none, or while the machine lies open.
		var sent := all.any(func(target): return target.has("go"))
		away = away.filter(func(target): return target.has("go") and next_latched.has(_latch_key(target)))
		var water = foe.where_open() if sent and is_instance_valid(foe) and foe.has_method("where_open") else null
		_sign_water(away, water)
		if sent and is_instance_valid(foe) and foe.get("fetch_bolt"):
			for place in away:
				place["head"] = BOLT
				place["swell"] = 1.0
		if sent:
			_foe_away = false
		else:
			var head := _foe_mark(cam, screen, inner_screen)
			if not head.is_empty():
				away.append(head)
				if foe_signs:
					taken.append(ScreenRegions.ball_box(cam, ball_at))
		_foe_covered = foe_signs and not sent and is_instance_valid(foe) and away.is_empty() and not foe_open and _behind_ball(cam, ball_at)
		if _foe_covered or away.is_empty() and point_out and is_instance_valid(foe) and (not sent or (water != null and in_picture(foe, size, false))):
			_stand_head_beside(out, cam, view, taken, ball_at)
		var blow := _blow_mark(cam, screen, inner_screen)
		if not blow.is_empty():
			away.append(blow)
	elif not lit.is_empty():
		var far := sqrt(lit.m)
		# A gate's lamp burns close by too: the lantern on the arch is above the picture there.
		var strength := _hung * (1.0 if lit.has("over") else clampf((far - LAMP_NEAR) / LAMP_FADE, 0.0, 1.0))
		if strength > 0.0:
			# In whole pixels: a lamp that hangs still is not drawn again.
			var scaled := lamp_scale(far)
			var hook := Vector2(clampf(lit.lamp.x, view.position.x, view.end.x), view.position.y + LAMP_SIZE.y * scaled * 0.5)
			if lit.has("over"):
				# A gate's lamp hangs on the gate itself, right over its arch.
				hook = Vector2(clampf(lit.over.x, view.position.x, view.end.x), clampf(lit.over.y - HUNG_SIZE.y * scaled * 0.5, hook.y, view.end.y))
			out.append({"lamp": hook.round(), "strength": snappedf(strength, 0.02), "scale": scaled})
			if lit.has("over"):
				out.back()["glyph"] = lit.icon
				out.back()["lamp"] = _beside_names(hook, scaled, view).round()
				out.back()["hook"] = hook
				out.back()["of"] = [lit.at]
		away.clear()
	elif not away.is_empty():
		away = [_one_lead(away, ball_at)]
		_at_gate = away[0].has("over") and _gate_ahead(cam, screen, ball_at)
		if _at_gate:
			away.clear()
	if not fighting():
		# A machine met on the way has its head at the edge too, and the goal keeps its lamp.
		var met := _foe_mark(cam, screen, inner_screen)
		if not met.is_empty():
			away.append(met)
		elif point_out and is_instance_valid(foe):
			_stand_head_beside(out, cam, view, taken, ball_at)
	var horde := _horde_mark(cam, screen, inner_screen)
	if not horde.is_empty():
		away.append(horde)
	var slid_now := {}
	var turned_now := {}
	var ball: Vector3 = game.player.shown_position()
	for target in away:
		var at: Vector3 = target["at"]
		var dir: Vector2
		if cam.is_position_behind(at) or _metres_behind(cam, at) > 0.0:
			dir = _way_behind(cam, at)
			if dir.length() < 0.001:
				dir = Vector2.DOWN
		else:
			dir = cam.unproject_position(at) - centre
		dir = dir.normalized()
		var near := clampf((ball.distance_to(at) - NEAR) / (FAR - NEAR), 0.0, 1.0)
		var span := lerpf(MAX_SIZE, MIN_SIZE, near)
		if target.has("job_step"):
			span = maxf(span, MARK_MIN)
		var key := _latch_key(target)
		var turn := round_danger(view, centre, dir, span, corner_rects, danger, _turned.get(key, 0.0), target.has("head"))
		if turn != 0.0:
			turned_now[key] = turn
		var stands := dir.rotated(turn)
		var tip := edge_point(view, centre, stands, corner_rects)
		var round_corner := tip != _on_edge(view, centre, stands)
		var point := _point_of(target.get("open", false))
		var offset := 0.0 if round_corner else arrow_slide(view, tip, dir, span, taken, held_slide(view, _slide.get(key, Vector2.INF), tip), target.has("head"), point)
		tip += _edge_tangent(view, tip) * offset
		if offset != 0.0:
			slid_now[key] = tip
		taken.append(edge_footprint(tip, dir, span, target.has("head"), point))
		out.append({"at": tip, "dir": dir, "size": span,
			"color": marker_color(target), "icon": target["icon"], "scale": lamp_scale(ball.distance_to(at))})
		if target.has("over"):
			out.back()["glyph"] = target.icon
			out.back()["of"] = [at]
		if target.has("job_step"):
			out.back()["job_step"] = target.job_step
		if target.has("head"):
			out.back()["head"] = target.head
			out.back()["swell"] = target.swell
			out.back()["open"] = target.get("open", false)
			out.back()["share"] = target.get("share", 0.0)
	_slide = slid_now
	_turned = turned_now
	return out


# A Warden's or a boss's fight. A rogue met on the way is none: the goal stays where it is.
func fighting() -> bool:
	return engaged or (is_instance_valid(foe) and not _is_rogue(foe))


static func _is_rogue(body: Node) -> bool:
	var row = body.get("row")
	return row is Dictionary and row.has("crew")


func _stand_head_beside(out: Array[Dictionary], cam: Camera3D, view: Rect2, taken: Array[Rect2], ball: Vector3) -> void:
	var beside := _head_beside(cam, view, taken, ball)
	if not beside.is_empty():
		out.append(beside)


# The one thing a fight wants struck or hooked now, as long as it is in the picture, or the place it sends to.
func _one_aim(all: Array[Dictionary], cam: Camera3D, screen: Rect2, ball: Vector3) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for target in all:
		if foe_open:
			continue
		if target.has("go") or (not cam.is_position_behind(target.at) and screen.has_point(cam.unproject_position(target.at))):
			seen.append(target)
	if seen.size() > 1:
		seen = [_one_lead(seen, ball)]
	return seen


static func _radius_px(cam: Camera3D, at: Vector3, metres: float) -> float:
	return cam.unproject_position(at).distance_to(cam.unproject_position(at + cam.global_basis.x * metres))


func _off_ball(at: Vector2, reach: float, cam: Camera3D, ball: Vector3) -> Vector2:
	if cam.is_position_behind(ball):
		return at
	var middle := cam.unproject_position(ball)
	var room := _radius_px(cam, ball, Tuning.RADIUS) + reach
	return at if at.distance_to(middle) >= room else BossSpot.clear_of(at, middle, room)


# Which head a machine carries. A rogue goes by the number painted on it.
static func head_of(body: Node) -> String:
	return String(body.row.crew) if _is_rogue(body) else FoeShapes.head_of(body)


# Where a boss that moves about says it is, INF while it wants no mark. Null: this one says nothing.
func _told_place() -> Variant:
	var boss = game.ctx.boss if game.flow.state_name() == "boss" else null
	return boss.whereabouts() if is_instance_valid(boss) and boss.has_method("whereabouts") else null


# Where a machine shows itself.
func _face_of(body: Node3D) -> Vector3:
	var told = _told_place()
	return told if told != null else body.global_position + Vector3.UP * HEAD_LIFT_M


# What the machine's head points at: where the machine says it is, else the part that has to be struck.
func _head_aim() -> Vector3:
	return foe.family_point_at() if _told_place() == null and foe.has_method("family_point_at") else _face_of(foe)


# The machine's head, once the machine has left the picture and until it is well back in it. While the head is to
# stand beside it that one takes over at the border, so that the one at the edge never lies on what comes in there.
func _foe_mark(cam: Camera3D, screen: Rect2, inner: Rect2) -> Dictionary:
	# A beaten machine leaves the park before it is let go.
	var at := _head_aim() if is_instance_valid(foe) and foe.is_inside_tree() else Vector3.INF
	if not at.is_finite():
		_foe_away = false
		return {}
	var back := screen if point_out else inner
	var out := screen.grow(EDGE_HIDE_INSET) if point_out else screen
	_foe_away = cam.is_position_behind(at) or not (back if _foe_away else out).has_point(cam.unproject_position(at))
	return {"at": at, "kind": "warden_engaged", "icon": "", "head": head_of(foe),
		"open": foe_stands_open, "swell": 1.0} if _foe_away else {}


# Gives the place in `away` the wave for its sign when the fight sends the player to water. `water` is whether that
# runs now, or null in a fight without water.
func _sign_water(away: Array[Dictionary], water) -> void:
	var now := SimClock.display_msec() * 0.001
	var runs: bool = water != null and water
	if runs and not _water_runs and not away.is_empty():
		_called_at = now
	_water_runs = runs
	if water != null:
		for place in away:
			place["head"] = WAVE
			place["swell"] = _swell(now - _called_at)


# Whether the ball hides the part to strike. It has to be well behind the ball for that, and then quite clear of it.
func _behind_ball(cam: Camera3D, ball: Vector3) -> bool:
	var at := _head_aim()
	if not at.is_finite() or cam.is_position_behind(at) or cam.is_position_behind(ball) \
			or cam.global_position.distance_to(at) < cam.global_position.distance_to(ball):
		return false
	var part := _radius_px(cam, at, BossSpot.RADIUS_M)
	return cam.unproject_position(at).distance_to(cam.unproject_position(ball)) < _radius_px(cam, ball, Tuning.RADIUS) + (part if _foe_covered else -part * 0.5)


static func _point_of(open: bool) -> float:
	return OPEN_POINT if open else HEAD_POINT


# The blow a boss or a Warden has marked on the floor, while that mark is out of the picture. It comes at the
# border and goes only well inside it, like the machine's own head.
func _blow_mark(cam: Camera3D, screen: Rect2, inner: Rect2) -> Dictionary:
	var boss = game.ctx.boss if game.flow.state_name() == "boss" else game.flow.warden
	var coming: Dictionary = boss.coming_blow() if is_instance_valid(boss) and boss.has_method("coming_blow") else {}
	if coming.is_empty():
		_blow_away = false
		return {}
	var at: Vector3 = coming.at
	var seen := not cam.is_position_behind(at) and (inner if _blow_away else screen).has_point(cam.unproject_position(at))
	_blow_away = not seen
	return {} if seen else {"at": at, "kind": "warden_engaged", "icon": "", "head": BLOW, "swell": 1.0, "share": snappedf(coming.share, BLOW_STEPS)}


# A horde that comes in out of the picture has the same red mark as a boss's blow, also beside a Warden: the ring is full
# when it lands.
func _horde_mark(cam: Camera3D, screen: Rect2, inner: Rect2) -> Dictionary:
	var world: Object = _world() if _world() is Object else null
	var coming: Dictionary = world.call(&"coming_horde") if world != null and world.has_method("coming_horde") else {}
	if coming.is_empty():
		_horde_away = false
		_horde_sight = {}
		return {}
	var at: Vector3 = coming.at
	var seen := not cam.is_position_behind(at) and (inner if _horde_away else screen).has_point(cam.unproject_position(at))
	# A sign behind a wall or a rock is not seen either. What a post covers for a moment does not count.
	var clear := in_sight(cam, coming.get("lamp", at))
	if _horde_sight.is_empty() or _horde_sight.seen == clear:
		_horde_sight = {"seen": clear, "since": _clock_s}
	elif _clock_s - _horde_sight.since >= (FULL_AFTER_S if clear else DIM_AFTER_S):
		_horde_sight = {"seen": clear, "since": _clock_s}
	seen = seen and _horde_sight.seen
	_horde_away = not seen
	return {} if seen else {"at": at, "kind": "event_announced", "icon": "", "head": BLOW, "swell": 1.0, "share": snappedf(coming.share, BLOW_STEPS)}


static func _swell(since: float) -> float:
	if UiTokens.reduced_motion or since < 0.0 or since > CALL_S:
		return 1.0
	return snappedf(1.0 + CALL_SWELLS * sin(PI * since / CALL_S), 0.02)


# The machine's head next to it in the picture, pointing at the part that has to be struck and never on it: on the
# first side with room, then on that side for as long as it has any. Nowhere any room: no head.
func _head_beside(cam: Camera3D, view: Rect2, taken: Array[Rect2], ball: Vector3) -> Dictionary:
	var at := _head_aim()
	var held: Vector2 = _beside_side
	_beside_side = Vector2.ZERO
	if not at.is_finite() or cam.is_position_behind(at):
		return {}
	var middle := cam.unproject_position(at)
	var off := maxf(middle.distance_to(cam.unproject_position(at + cam.global_basis.x * BESIDE_M)), BESIDE_PX)
	if _foe_covered:
		# The whole of it outside the ball, on any side.
		off = maxf(off, middle.distance_to(cam.unproject_position(ball)) + _radius_px(cam, ball, Tuning.RADIUS) + BESIDE_ROOM)
	var point := _point_of(foe_stands_open)
	var room := view.grow(-HEAD_DISC)
	var clear: Array[Rect2] = taken.duplicate()
	clear.append_array(keep_clear)
	var sides: Array[Vector2] = [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP]
	if held != Vector2.ZERO:
		sides.erase(held)
		sides.push_front(held)
	for side in sides:
		# Slid into the picture, so that a machine at its upper edge has the head below the words there.
		var disc := (middle + side * (off + point + HEAD_DISC)).clamp(room.position, room.end).round()
		var gap := 0.0 if side == held else BESIDE_ROOM
		if disc.distance_to(middle) < off + HEAD_DISC or _off_ball(disc, HEAD_DISC + gap, cam, ball) != disc \
				or clear.any(func(other: Rect2): return other.grow(gap).intersects(Rect2(disc, Vector2.ZERO).grow(HEAD_DISC))):
			continue
		_beside_side = side
		var dir := disc.direction_to(middle)
		return {"at": disc + dir * (HEAD_DISC + point), "dir": dir, "size": MAX_SIZE, "color": Palette.LEDGER_CREAM, "icon": "", "scale": 1.0, "head": head_of(foe), "open": foe_stands_open}
	return {}


# How far behind the lens a place is over the ground, whatever way the lens is tilted.
static func _metres_behind(cam: Camera3D, at: Vector3) -> float:
	return maxf(0.0, (at - cam.global_position).dot(cam.global_basis.z.slide(Vector3.UP).normalized()))


# The way to a place the lens has passed. Hanging right over the player it stays up; else it is behind,
# and there it is always down, however high it stands.
func _way_behind(cam: Camera3D, at: Vector3) -> Vector2:
	var seen := cam.global_transform.affine_inverse() * at
	var up := at.y - cam.global_position.y
	var behind := _metres_behind(cam, at)
	_hangs_over = up > behind * (OVER_UNTIL if _hangs_over else OVER_FROM)
	return Vector2(seen.x, -up if _hangs_over else maxf(-seen.y, 0.0) + behind)


# Whether the machine can be seen now. A big one stands behind nothing for long.
func in_picture(body: Node3D, size: Vector2, behind_rock: bool) -> bool:
	var cam := _projection_camera()
	var at := _face_of(body)
	return at.is_finite() and not cam.is_position_behind(at) and Rect2(Vector2.ZERO, size).has_point(cam.unproject_position(at)) \
		and (not behind_rock or in_sight(cam, at))


# The goal line asks for a prize arch, and the player has not had one in the picture yet: they are still to rise, lie behind
# the ball or behind a rock. Until then another opening in the picture could be taken for the one meant.
func arch_unseen() -> bool:
	if _arch_seen_s < ARCH_SEEN_S and not _arches_after_boss().is_empty():
		return true
	return game.flow.state_name() == "gates" and game.build != null and game.build.gates.is_open() \
		and not game.flow.leaves_by_the_net() and _arch_seen_s < ARCH_SEEN_S


# The arches that a boss's fall opens in its own hall.
func _arches_after_boss() -> Array[Vector3]:
	var none: Array[Vector3] = []
	@warning_ignore("unsafe_method_access")
	return game.flow.choice_points() if game.flow.has_method("choice_points") else none


# A won fight that still has somewhere to go: arches to choose from, or a way out.
func won_goal() -> bool:
	@warning_ignore("unsafe_method_access")
	return game.flow.has_method("choice_open") and (game.flow.choice_open() or game.flow.won_way_out().is_finite())


func _step_arch_seen(delta: float) -> void:
	var arches := gate_points if not gate_points.is_empty() else _arches_after_boss()
	if arches.is_empty() or get_tree().paused or not arch_unseen():
		return
	var cam := _projection_camera()
	for at in arches:
		var arch := at + Vector3.UP * ARCH_MIDDLE_M
		if not cam.is_position_behind(arch) and get_viewport_rect().has_point(cam.unproject_position(arch)) and in_sight(cam, arch):
			_arch_seen_s += delta
			return


# Is the ball about to go through one of the gates, whichever it is?
func _gate_ahead(cam: Camera3D, screen: Rect2, ball: Vector3) -> bool:
	var reach := AT_GATE_M.y if _at_gate else AT_GATE_M.x
	for at in gate_points:
		var arch := at + Vector3.UP * ARCH_MIDDLE_M
		if at.distance_to(ball) <= reach and not cam.is_position_behind(arch) and screen.has_point(cam.unproject_position(arch)):
			return true
	return false


# Where a gate's lamp hangs so that it covers no name on an arch: over the name, else beside it, else right under it.
func _beside_names(hook: Vector2, scaled: float, view: Rect2) -> Vector2:
	var half := HUNG_SIZE * scaled * 0.5
	var names: Array[Rect2] = []
	if game.build != null and game.build.gates != null:
		for sign_rect: Rect2 in game.build.gates.keep_clear_rects():
			names.append(sign_rect.grow(NAME_AIR))
	var at := hook
	var hit := _covered(at, half, names)
	# Up past every name on the way, as long as the free part of the picture lasts.
	while hit.has_area() and hit.position.y - half.y >= view.position.y:
		at.y = hit.position.y - half.y
		hit = _covered(at, half, names)
	if not hit.has_area():
		return at
	for way: float in [_aside_way, -_aside_way]:
		at = hook
		hit = _covered(at, half, names)
		while hit.has_area():
			at.x = hit.end.x + half.x if way > 0.0 else hit.position.x - half.x
			hit = _covered(at, half, names)
		if at.x >= view.position.x and at.x <= view.end.x and absf(at.x - hook.x) <= ASIDE_MOST_PX:
			_aside_way = way
			return at
	at = hook
	hit = _covered(at, half, names)
	while hit.has_area():
		at.y = hit.end.y + half.y
		hit = _covered(at, half, names)
	return at


static func _covered(at: Vector2, half: Vector2, names: Array[Rect2]) -> Rect2:
	# A hair smaller, so that a lamp moved right up to a name is clear of it.
	var box := Rect2(at - half, half * 2.0).grow(-0.5)
	for sign_rect in names:
		if box.intersects(sign_rect):
			return sign_rect
	return Rect2()


# Two lamps would be two answers. What is only announced never takes the lamp from the goal.
func _one_lead(away: Array[Dictionary], ball: Vector3) -> Dictionary:
	var goals := away.filter(func(target): return target.kind != "event_announced")
	var from: Array = goals if not goals.is_empty() else away
	var rolling: Vector3 = game.player.planar_velocity() if game.player.has_method("planar_velocity") else Vector3.ZERO
	var cost := func(target: Dictionary) -> float:
		var way: Vector3 = target.at - ball
		var passed := rolling.length() > PASSED_MPS and rolling.dot(way) < 0.0
		return way.length() * (PASSED_COST if passed else 1.0)
	var best: Dictionary = from[0]
	var held := {}
	for target in from:
		if cost.call(target) < cost.call(best):
			best = target
		if _latch_key(target) == _lead_kind and target.at.distance_to(_lead_at) < LEAD_STEP_M \
				and (held.is_empty() or target.at.distance_to(_lead_at) < held.at.distance_to(_lead_at)):
			held = target
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	if not held.is_empty() and (now - _lead_since < LEAD_S or cost.call(best) > cost.call(held) * LEAD_GAIN):
		best = held
	else:
		_lead_since = now
	_lead_at = best.at
	_lead_kind = _latch_key(best)
	return best


static func _latch_key(target: Dictionary) -> String:
	var kind := String(target.get("kind", ""))
	if target.has("job_step"):
		return "job:" + kind
	if target.has("pocket"):
		return "pocket:" + String(target["pocket"])
	if target.has("activity"):
		return "act:" + String(target["activity"]) + ":" + kind
	return kind + ":" + String(target.get("icon", ""))


static func _edge_tangent(view: Rect2, tip: Vector2) -> Vector2:
	var on_side := absf(tip.x - view.position.x) < 0.5 or absf(tip.x - view.end.x) < 0.5
	return Vector2.DOWN if on_side else Vector2.RIGHT


# A mark that has made way for a sign stands where it is while its own place moves on: how far that is from `tip` now.
static func held_slide(view: Rect2, spot: Vector2, tip: Vector2) -> float:
	var tangent := _edge_tangent(view, tip)
	var way := spot - tip
	return way.dot(tangent) if spot.is_finite() and absf(way.dot(tangent.orthogonal())) < 0.5 else 0.0


static func arrow_slide(view: Rect2, tip: Vector2, dir: Vector2, span: float, signs: Array[Rect2], held: float, head := false, point := HEAD_POINT) -> float:
	if signs.is_empty():
		return 0.0
	var tangent := _edge_tangent(view, tip)
	var low := (view.position - tip).dot(tangent)
	var high := (view.end - tip).dot(tangent)
	var foot := edge_footprint(tip, dir, span, head, point)
	if held == 0.0:
		if _edge_skip(foot, signs, tangent) == 0.0:
			return 0.0
	elif held >= low and held <= high and absf(held) <= ARROW_SLIDE_MAX and _edge_skip(edge_footprint(tip + tangent * held, dir, span, head, point), signs, tangent) == 0.0:
		return 0.0 if _edge_skip(foot.grow(ARROW_HOLD), signs, tangent) == 0.0 else held
	var first := -1.0 if held < 0.0 else 1.0
	for gap in [ARROW_HOLD, 0.0]:
		var best := INF
		for way: float in [first, -first]:
			var step := 1.0
			while step <= ARROW_SLIDE_MAX and step < absf(best):
				var offset := step * way
				if offset < low or offset > high:
					break
				var box := edge_footprint(tip + tangent * offset, dir, span, head, point).grow(gap)
				var jump := _edge_skip(box, signs, tangent * way)
				if jump == 0.0:
					best = offset
					break
				step += jump
		if is_finite(best):
			return best
	return clampf(held, low, high)


# How far round the edge, in radians, a mark stands from its own place so that it lies on no red spike. It stays where it
# went until its own place has air again. With spikes everywhere it stays too: they lie on top of it.
static func round_danger(view: Rect2, centre: Vector2, dir: Vector2, span: float, corner: Array[Rect2], danger: Array[Rect2], held: float, head: bool) -> float:
	if danger.is_empty():
		return 0.0
	var clear := func(aside: float, gap: float) -> bool:
		var tip := edge_point(view, centre, dir.rotated(aside), corner)
		var foot := edge_footprint(tip, dir, span, head)
		if not head:
			# The lamp behind its arrow, at its largest.
			var lamp := HUNG_SIZE * LAMP_FAR
			foot = foot.merge(Rect2(tip - dir * LAMP_POINT * LAMP_FAR - lamp * 0.5, lamp))
		return not danger.any(func(room: Rect2) -> bool: return room.grow(gap).intersects(foot))
	if clear.call(0.0, 0.0 if held == 0.0 else ARROW_HOLD):
		return 0.0
	if held != 0.0 and clear.call(held, 0.0):
		return held
	var first := -1.0 if held < 0.0 else 1.0
	# A mark that stands aside keeps to that side of the spike while there is any place on it, or it would hop across in a turn.
	for ways: Array in [[first], [-first]] if held != 0.0 else [[first, -first]]:
		var turn := ROUND_STEP
		while turn <= ROUND_MOST:
			for way: float in ways:
				if clear.call(turn * way, ARROW_HOLD):
					return turn * way
			turn += ROUND_STEP
	return held


static func _edge_skip(box: Rect2, signs: Array[Rect2], along: Vector2) -> float:
	var jump := 0.0
	for obstacle in signs:
		if box.intersects(obstacle):
			var gap := maxf((obstacle.end - box.position).dot(along), (obstacle.position - box.end).dot(along))
			jump = maxf(jump, ceilf(gap))
	return jump


static func edge_footprint(tip: Vector2, dir: Vector2, span: float, head := false, point := HEAD_POINT) -> Rect2:
	if head:
		return Rect2(tip - dir * (HEAD_DISC + point), Vector2.ZERO).grow(HEAD_DISC).expand(tip)
	var icon := tip - dir * span * ICON_BACK
	var fin := Vector2(-dir.y, dir.x) * span * 0.8
	var root := tip - dir * span
	var badge := Vector2.ONE * span * 0.62
	var bounds := Rect2(icon - badge, 2.0 * badge)
	return bounds.expand(tip).expand(root + fin).expand(root - fin).grow(1.0)


# What the mark at this place shows, now that its way is `clear` or not. A place without a memory answers at once.
func _steady_sight(key: String, at: Vector3, clear: bool) -> Dictionary:
	var held := {}
	for sight in _sights:
		if sight.key == key and sight.at.distance_to(at) < (SAME_PLACE_M if held.is_empty() else held.at.distance_to(at)):
			held = sight
	if held.is_empty() or held.seen == clear or _clock_s - held.since >= (FULL_AFTER_S if clear else DIM_AFTER_S):
		return {"key": key, "at": at, "seen": clear, "since": _clock_s}
	return {"key": key, "at": at, "seen": held.seen, "since": held.since}


func in_sight(cam: Camera3D, at: Vector3) -> bool:
	if not cam.is_inside_tree():
		return true
	var from := cam.global_position
	var query := PhysicsRayQueryParameters3D.create(from, at, Hitscan.WORLD)
	var hit: Dictionary = cam.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["position"].distance_to(at) <= SIGHT_SLACK_M


func avoid_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(FlourishPlayer.AVOID_GROUP):
		if node is Control and node.is_visible_in_tree():
			out.append(node.get_global_rect().grow(AVOID_GROW))
	return out


static func _group(groups: Array[Dictionary], mark: Dictionary) -> void:
	var took := true
	while took:
		took = false
		for i in range(groups.size() - 1, -1, -1):
			# Use the same footprint as placement. Bare boxes can separate
			# while their pulsing strokes and nameplates still overlap.
			var other := groups[i]
			if other.tag == mark.tag and mark_rect(other.box, other.tag).intersects(mark_rect(mark.box, mark.tag)):
				mark["box"] = mark["box"].merge(groups[i]["box"])
				mark["targets"].append_array(groups[i]["targets"])
				groups.remove_at(i)
				took = true
	groups.append(mark)


func drawn_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for marker in _shown:
		if marker.has("box"):
			out.append(mark_rect(marker["box"], marker["tag"], marker["under"], marker["shift"]))
	return out


# What the marks that say "hit here" cover, their arrows too.
func here_rooms() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for marker in _shown:
		if marker.has("box") and marker["here"]:
			out.append(BossSpot.room_of(marker["box"].get_center(), marker["box"].size.x * 0.5))
	return out


# What the drawn mark on the thing at `at` covers, its arrows too. No area: no mark stands on it.
func mark_room(at: Vector3) -> Rect2:
	for marker in _shown:
		if marker.has("box") and marker.get("of", []).any(func(spot: Vector3): return spot.distance_to(at) < MARK_SAME_M):
			var box: Rect2 = marker["box"]
			if marker["here"]:
				return BossSpot.room_of(box.get_center(), box.size.x * 0.5)
			return mark_rect(box, marker["tag"], marker["under"], marker["shift"]).grow_individual(0.0, MARK_ARROWS_PX, 0.0, 0.0)
	return Rect2()


func tag_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for marker in _shown:
		if marker.has("box") and String(marker["tag"]) != "":
			out.append(tag_rect(marker["box"], marker["tag"], marker["under"], marker["shift"]))
	return out


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	for marker in _shown:
		if marker.get("tag", "") != "":
			out.append(marker["tag"])
	return out


func word_rects() -> Array[Rect2]:
	return tag_rects()


func word_colors() -> Array[Color]:
	var out: Array[Color] = []
	for marker in _shown:
		if String(marker.get("tag", "")) != "":
			var c := Color(marker["color"], 1.0)
			if not out.any(func(x: Color): return x.is_equal_approx(c)):
				out.append(c)
	return out


static func tag_place(box: Rect2, tag: String, room: Rect2, taken: Array[Rect2], clear: Array[Rect2]) -> Dictionary:
	for under in [false, true]:
		var chip := tag_rect(box, tag, under)
		var shifts: Array[float] = [0.0]
		for other in clear:
			shifts.append(other.position.x - chip.end.x - TAG_CLEAR)
			shifts.append(other.end.x - chip.position.x + TAG_CLEAR)
		shifts.sort_custom(func(a: float, b: float): return absf(a) < absf(b))
		for shift in shifts:
			if absf(shift) > chip.size.x * TAG_SLIDE:
				break
			if tag_free(box, tag, under, room, taken, clear, shift):
				return {"under": under, "shift": shift}
	return {}


static func tag_free(box: Rect2, tag: String, under: bool, room: Rect2, taken: Array[Rect2], clear: Array[Rect2], shift := 0.0) -> bool:
	var chip := tag_rect(box, tag, under, shift)
	return _free(mark_rect(box, tag, under, shift), room, taken) and not clear.any(func(other: Rect2): return other.intersects(chip))


static func _free(rect: Rect2, room: Rect2, taken: Array[Rect2]) -> bool:
	return room.encloses(rect) and not taken.any(func(other: Rect2): return other.intersects(rect))


static func _slid(box: Rect2, room: Rect2) -> Rect2:
	var grown := mark_rect(box, "")
	var move := Vector2(maxf(room.position.x - grown.position.x, 0.0) + minf(room.end.x - grown.end.x, 0.0),
		maxf(room.position.y - grown.position.y, 0.0) + minf(room.end.y - grown.end.y, 0.0))
	if absf(move.x) >= box.size.x * 0.5 or absf(move.y) >= box.size.y * 0.5:
		return box
	return Rect2(box.position + move, box.size)


static func mark_rect(box: Rect2, tag: String, under := false, shift := 0.0) -> Rect2:
	var out := box.grow(maxf(box.size.x, box.size.y) * 0.5 * MARK_PULSE + MARK_STROKE)
	return out.merge(tag_rect(box, tag, under, shift)) if tag != "" else out


static func tag_rect(box: Rect2, tag: String, under := false, shift := 0.0) -> Rect2:
	var chip := Vector2(UiDraw.width(tag, TAG_FONT), UiFonts.bold().get_height(TAG_FONT)) + TAG_PAD * 2.0
	var off := maxf(box.size.x, box.size.y) * 0.5 * MARK_PULSE + MARK_STROKE + TAG_GAP
	var top := box.end.y + off if under else box.position.y - off - chip.y
	return Rect2(Vector2(box.get_center().x - chip.x * 0.5 + shift, top), chip)


static func marker_color(target: Dictionary) -> Color:
	if target.has("color"):
		return target["color"]
	if target.has("activity"):
		return EventKinds.activity_color(target["activity"])
	return EventKinds.state_color(target["state"]) if target.has("state") else EventKinds.color(target["kind"])


# The marks with the goal's lamp on its way along the edge. A lamp that was not at the edge before stands
# where it belongs from the start.
func glided(marks: Array[Dictionary], size: Vector2, delta: float) -> Array[Dictionary]:
	var way := Vector2.ZERO
	var aside := Vector2.INF
	for mark in marks:
		if mark.has("hook"):
			aside = mark.lamp - mark.hook
			_aside = _aside.move_toward(aside, ASIDE_PX_S * delta) if _aside.is_finite() else aside
			mark.lamp = (mark.hook + _aside).round()
			mark.erase("hook")
		if not mark.has("at") or mark.has("head"):
			continue
		way = mark.dir
		var left := absf(_lamp_way.angle_to(way)) - GLIDE_RAD_S * delta
		if _lamp_way == Vector2.ZERO or left <= 0.0:
			continue
		way = Vector2.from_angle(rotate_toward(_lamp_way.angle(), way.angle(), GLIDE_RAD_S * delta))
		var view := view_rect(size)
		# What it stands aside for at the end comes in softly.
		var made_way: Vector2 = mark.at - edge_point(view, size * 0.5, mark.dir, corner_rects)
		mark.at = edge_point(view, size * 0.5, way, corner_rects) + made_way * maxf(0.0, 1.0 - left / GLIDE_LANDS)
		mark.dir = way
	_lamp_way = way
	if not aside.is_finite():
		_aside = Vector2.INF
	return marks


# Where the way from the middle meets the edge, or the gauge and the tools before it. `corner` stands in
# the bottom left, so a turning way slides round it and never jumps.
static func edge_point(view: Rect2, centre: Vector2, dir: Vector2, corner: Array[Rect2]) -> Vector2:
	var tip := _on_edge(view, centre, dir)
	for piece in corner:
		var right := piece.end.x + CORNER_AIR
		var top := piece.position.y - CORNER_AIR
		if tip.x >= right or tip.y <= top:
			continue
		var way := tip - centre
		var share := 0.0
		if centre.x > right:
			share = (right - centre.x) / way.x
		if centre.y < top:
			share = maxf(share, (top - centre.y) / way.y)
		tip = centre + way * share
	return tip


static func _on_edge(view: Rect2, centre: Vector2, dir: Vector2) -> Vector2:
	var reach := INF
	if dir.x > 0.0001:
		reach = minf(reach, (view.end.x - centre.x) / dir.x)
	elif dir.x < -0.0001:
		reach = minf(reach, (view.position.x - centre.x) / dir.x)
	if dir.y > 0.0001:
		reach = minf(reach, (view.end.y - centre.y) / dir.y)
	elif dir.y < -0.0001:
		reach = minf(reach, (view.position.y - centre.y) / dir.y)
	return centre + dir * reach


# The mast stands where the job waits, until the fight there has begun.
func _step_mast(delta: float) -> void:
	var mast = game.world.get("goal_mast") if game.world != null else null
	if mast == null:
		return
	var gate := _lamp_gate()
	if gate.is_finite():
		# Its pole is bolted onto the arch, so it comes with the arch.
		var risen := not gate_points.is_empty()
		if not risen:
			mast.leave()
		for offer in game.build.gates.offers if risen else []:
			if gate.is_equal_approx(offer["at"]):
				mast.stand_over(gate, offer["facing"])
		_step_hung(mast, delta)
		return
	var at := _job_place()
	var on_way := _goal_stop().is_finite()
	if on_way and not game.flow.goal_stop_mast():
		at = Vector3.INF
	var place: Dictionary = mast.HANGS.get(String(game.ctx.stages.of(game.run.stage).get("map", "")), {}) if at.is_finite() and not on_way else {}
	if not place.is_empty():
		mast.hang_from(place)
	elif at.is_finite():
		mast.stand_at(at, game.player.shown_position(), Callable(game.world.terrain, "height"))
	else:
		mast.leave()
	_step_hung(mast, delta)


func _step_hung(mast: Node3D, delta: float) -> void:
	var hung := 0.0 if mast.seen(_projection_camera(), delta) else 1.0
	_hung = move_toward(_hung, hung, delta / CABLE_S)


func _job_place() -> Vector3:
	var flow = game.flow
	if not flow.in_play() or engaged or yard_locked or flow.state_name() not in ["stage", "beacon"]:
		return Vector3.INF
	var next := _goal_stop()
	if next.is_finite():
		return next
	if flow.sealed and is_instance_valid(flow.warden):
		# Where a mast would be taken for a part of the fight, only the lamp on the screen shows the way.
		return Vector3.INF if flow.warden.get_meta("hides_goal_mast", false) else flow.warden.global_position
	return game.beacon.global_position if game.beacon != null else Vector3.INF


var _markers_accum := 0.0
# The display's choice of the marks there is room for: call(marks, delta) gives the ones to draw.
var make_room := Callable()


func _process(delta: float) -> void:
	if game == null:
		return
	step_incoming(delta)
	_clock_s += delta
	_step_mast(delta)
	_step_arch_seen(delta)
	var combat = game.get("combat")
	var sh = combat.get("spatial_hash") if combat != null else null
	var about: int = sh.size() if sh != null else 0
	var horde_on := about > CrowdPace.FROM
	if horde_on and delta > 0.0:
		_markers_accum += delta
		if _markers_accum < (0.064 if about > CrowdPace.HORDE_FROM else 0.028):
			return
		delta = _markers_accum
	_markers_accum = 0.0
	note_pockets(get_viewport_rect().size)
	var now := glided(markers(get_viewport_rect().size), get_viewport_rect().size, delta)
	_hang_under_ball(now, get_viewport_rect().size, delta)
	if make_room.is_valid():
		now = make_room.call(now, delta)
	var breathing := false
	for marker in now:
		if marker.has("box"):
			breathing = true
			break
	var breath_bucket := int(SimClock.display_msec() / 80) if breathing else -1
	if (breathing and breath_bucket != _breath_bucket) or now != _shown:
		_breath_bucket = breath_bucket
		_shown = now
		queue_redraw()


func _hang_under_ball(marks: Array[Dictionary], picture: Vector2, delta: float) -> void:
	var cam := _projection_camera()
	var player: PlayerBall = game.player
	var ball := player.shown_position()
	if cam == null or cam.is_position_behind(ball):
		_under = 0.0
		return
	var middle := cam.unproject_position(ball)
	var rim := middle.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS * BALL_RIM)) + UNDER_AIR
	hang_under(marks, middle, rim, picture, delta)


# After the glide, because a lamp on its way along the edge meets the ball too. Danger keeps its room.
func hang_under(marks: Array[Dictionary], middle: Vector2, rim: float, picture: Vector2, delta: float) -> void:
	var danger: Array[Rect2] = []
	if danger_rooms.is_valid():
		danger = danger_rooms.call()
	var was := _under
	var least := maxf(0.0, was - UNDER_BACK_PX_S * delta)
	var hangs := false
	_under = 0.0
	for mark in marks:
		if not mark.has("at") or mark.has("head"):
			continue
		var tip: Vector2 = mark.at
		# Beside the ball it keeps its own place on the edge.
		var beside := clampf(2.0 - absf(lamp_box(tip, mark.dir, mark.scale).get_center().x - middle.x) / rim, 0.0, 1.0)
		var want := maxf(under_ball(middle, rim, tip, mark.dir, mark.scale), least * beside)
		if want == 0.0:
			continue
		hangs = true
		var spot := _hung_at(tip, want, picture)
		var low := lamp_box(spot, mark.dir, mark.scale).expand(spot)
		var gap := ARROW_HOLD if _under_made_way else 0.0
		_under_made_way = danger.any(func(room: Rect2) -> bool: return room.grow(gap).intersects(low))
		if _under_made_way:
			_under_most = maxf(0.0, minf(_under_most, was) - UNDER_AWAY_PX_S * delta)
		elif _under_most < want:
			_under_most += UNDER_AGAIN_PX_S * delta
		else:
			_under_most = INF
		_under = minf(want, _under_most)
		mark.at = _hung_at(tip, _under, picture)
	if not hangs:
		_under_made_way = false
		_under_most = INF


static func _hung_at(tip: Vector2, under: float, picture: Vector2) -> Vector2:
	return tip + Vector2(0.0, minf(roundf(under), maxf(0.0, picture.y - UNDER_EDGE - tip.y)))


static func lamp_box(tip: Vector2, dir: Vector2, scaled: float) -> Rect2:
	var hung := HUNG_SIZE * scaled
	return Rect2(tip - dir * LAMP_POINT * scaled - hung * 0.5, hung)


# How far down the lamp of this arrow has to go to be clear of the ball. It follows the round of the ball, so it never jumps.
static func under_ball(middle: Vector2, rim: float, tip: Vector2, dir: Vector2, scaled: float) -> float:
	var box := lamp_box(tip, dir, scaled)
	var off := clampf(middle.x, box.position.x, box.end.x) - middle.x
	if box.get_center().y <= middle.y or absf(off) >= rim:
		return 0.0
	return maxf(0.0, middle.y + sqrt(rim * rim - off * off) - box.position.y)


# The marks of the last drawn frame.
func shown() -> Array:
	return _shown


func _draw() -> void:
	for marker in _shown:
		if marker.has("lamp"):
			var hook: Vector2 = marker.lamp - Vector2(0.0, LAMP_SIZE.y * marker.scale * 0.45)
			# Its cable comes out of the sky and ends short of the plates above.
			var sky := Color(UiDraw.OUTLINE, 0.0)
			draw_polyline_colors(PackedVector2Array([hook - Vector2(0.0, CABLE), hook]), PackedColorArray([sky, Color(sky, 0.9 * marker.strength)]), 4.0, true)
			_draw_lamp(marker.lamp, marker.scale, marker.strength, marker.get("glyph", ""))
			continue
		if marker.has("box"):
			_draw_mark(marker)
			continue
		var at: Vector2 = marker["at"]
		var dir: Vector2 = marker["dir"]
		var side := Vector2(-dir.y, dir.x)
		if marker.get("head", "") == BLOW:
			_draw_blow(at, dir, side, marker.share)
			continue
		if marker.has("head"):
			_draw_head(marker.head, at, dir, side, marker.get("swell", 1.0), marker.get("open", false))
			continue
		var body: Vector2 = at - dir * LAMP_POINT * marker.scale
		var point := PackedVector2Array([at, at - dir * 20.0 + side * 11.0, at - dir * 20.0 - side * 11.0])
		draw_polyline(PackedVector2Array([point[0], point[1], point[2], point[0], point[1]]), UiDraw.OUTLINE, 5.0, true)
		draw_colored_polygon(point, Palette.SODIUM)
		_draw_lamp(body, marker.scale, 1.0, marker.get("glyph", ""))
		if marker.has("job_step"):
			var number := str(marker.job_step)
			UiDraw.text(self, body.x + 24.0, body.y, number, TAG_FONT, Palette.LEDGER_CREAM, true)


# In steps, so a lamp the ball rolls towards is not drawn again every frame.
static func lamp_scale(far: float) -> float:
	return snappedf(lerpf(1.0, LAMP_FAR, smoothstep(LAMP_GROWS.x, LAMP_GROWS.y, far)), 0.05)


func _draw_lamp(at: Vector2, scaled: float, strength: float, glyph := "") -> void:
	var glow := 150.0 * scaled
	draw_texture_rect(GLOW, Rect2(at - Vector2.ONE * glow * 0.5, Vector2.ONE * glow), false, Color(Palette.SODIUM, 0.6 * strength))
	var hung := HUNG_SIZE * scaled
	draw_texture_rect(InstrumentKit.flat("goal_lamp"), Rect2(at - hung * 0.5, hung), false, Color(1.0, 1.0, 1.0, strength))
	if glyph != "":
		var px := Vector2.ONE * GLYPH_PX * scaled
		draw_texture_rect(Icons.texture(glyph), Rect2(at + Vector2(0.0, GLASS_BELOW_PX * scaled) - px * 0.5, px), false, Color(UiDraw.OUTLINE, strength))


# Red, and a ring of teeth where the others are a smooth disc: it reads without its colour too.
func _draw_blow(at: Vector2, dir: Vector2, side: Vector2, share: float) -> void:
	var middle := at - dir * (HEAD_DISC + HEAD_POINT)
	var teeth := PackedVector2Array()
	for i in 24:
		teeth.append(middle + Vector2.from_angle(dir.angle() + i * TAU / 24.0) * (HEAD_DISC + (6.0 if i % 2 == 0 else -1.0)))
	draw_colored_polygon(teeth, Palette.HAZARD)
	draw_colored_polygon(PackedVector2Array([at, middle + dir * HEAD_DISC * 0.5 + side * HEAD_DISC * 0.8, middle + dir * HEAD_DISC * 0.5 - side * HEAD_DISC * 0.8]), Palette.HAZARD)
	draw_circle(middle, HEAD_DISC - 5.0, UiTokens.STEEL_FILL, true, -1.0, true)
	if share > 0.0:
		draw_circle(middle, (HEAD_DISC - 9.0) * share, Palette.LEDGER_CREAM, true, -1.0, true)
	draw_arc(middle, HEAD_DISC - 9.0, 0.0, TAU, 32, Palette.LEDGER_CREAM, 2.0, true)


# Cream on steel, one plate cut to a point: a place is amber, a blow is red, a machine is neither.
func _draw_head(head: String, at: Vector2, dir: Vector2, side: Vector2, swell: float, open: bool) -> void:
	var disc := HEAD_DISC * swell
	var middle := at - dir * (disc + _point_of(open) * swell)
	if open:
		for i in 2:
			var tip := at - dir * OPEN_ARROWS * i
			var arrow := PackedVector2Array([tip - dir * 9.0 + side * 15.0, tip, tip - dir * 9.0 - side * 15.0])
			draw_polyline(arrow, UiDraw.OUTLINE, 9.0, true)
			draw_polyline(arrow, Palette.LEDGER_CREAM, 5.0, true)
	else:
		var point := PackedVector2Array([at, middle + dir * disc * 0.5 + side * disc * 0.8, middle + dir * disc * 0.5 - side * disc * 0.8])
		draw_colored_polygon(point, Palette.LEDGER_CREAM)
	draw_circle(middle, disc, UiTokens.STEEL_FILL, true, -1.0, true)
	if open:
		draw_arc(middle, disc - 3.0, 0.0, TAU, 48, Palette.LEDGER_CREAM, 5.0, true)
	var across := HEAD_PX * swell
	if head == WAVE:
		draw_texture_rect(WAVE_SIGN, Rect2(middle - Vector2.ONE * across * 0.5, Vector2.ONE * across), false)
	elif head == BOLT:
		draw_set_transform(middle)
		draw_colored_polygon(PackedVector2Array(StrikeRing.BOLT), Palette.LEDGER_CREAM)
		draw_set_transform(Vector2.ZERO)
	elif FoeShapes.PICTURES.has(head):
		FoeShapes.draw_on(self, head, middle, across)
	else:
		UiDraw.text(self, middle.x - UiDraw.width(head, NUMBER_FONT, true) * 0.5, middle.y, head, NUMBER_FONT, Palette.LEDGER_CREAM, true)


# Two cream arrowheads pointing down at a place to go to. What to hit now has the ring as well.
func _draw_mark(marker: Dictionary) -> void:
	var rest: Rect2 = marker["box"]
	if marker.here:
		BossSpot.draw_here(self, rest.get_center(), rest.size.x * 0.5, (marker["color"] as Color).a, 1.0, 1.0 if marker.ring else 0.0)
		return
	var ink := Color(Palette.LEDGER_CREAM, (marker["color"] as Color).a)
	var bob := 0.0 if UiTokens.reduced_motion else 3.0 * sin(SimClock.display_msec() * 0.001 * TAU * MARK_HZ)
	var half := clampf(rest.size.x * 0.24, 11.0, 18.0)
	var top := Vector2(rest.get_center().x, rest.position.y - 6.0 + bob)
	for i in 2:
		var tip := top - Vector2(0.0, i * half * 0.8)
		var line := PackedVector2Array([tip + Vector2(-half, -half * 0.72), tip, tip + Vector2(half, -half * 0.72)])
		draw_polyline(line, Color(UiDraw.OUTLINE, ink.a * 0.8), half * 0.36 + 4.0, true)
		draw_polyline(line, ink, half * 0.36, true)
	var tag: String = marker["tag"]
	if tag == "":
		return
	var chip := tag_rect(rest, tag, marker.get("under", false), float(marker.get("shift", 0.0)))
	UiDraw.steel_plate(self, chip)
	UiDraw.text(self, chip.position.x + TAG_PAD.x, chip.get_center().y, tag, TAG_FONT, Palette.LEDGER_CREAM)
