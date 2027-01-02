extends Node

# Turns what happens in a run into moments for the line director, tells it what each instant is
# like, and hands the line it picks to whoever shows lines. That "drawer" offers
# open_for_line(urgent, in_fight, past_marks), open_for_first_words(), say_line(speaker, words, urgent, through_fight, to_end), showing(), in_combat(), stand_down()
# and the signal said(mood). Other owners report what only they can know through notice().

const Director := preload("res://src/core/line_director.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const Trail := preload("res://src/core/trail.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Hush := preload("res://src/core/hush.gd")
const FightWatch := preload("res://src/core/fight_watch.gd")
const AppShell := preload("res://src/core/app_shell.gd")

# The boss at the end of each world, by the id its lines speak under, and the place its arena
# is to a line.
const BOSSES := {1: "brindle", 2: "waking", 3: "mind"}
const ARENAS := {1: "park_slag_bowl", 2: "park_waking_floors", 3: "park_mind_floor"}
# The rival machines, and the number a line knows each by.
const RIVALS := {"rogue_crane": "rival_1", "rogue_skip": "rival_2", "rogue_tender": "rival_3"}
# The moves a line about a habit names.
const MOVES := {"ram": "ram", "stomp": "slam", "slam": "slam", "hook": "hook"}
# What the line a pilot says once waits for, and the park where it goes on waiting if that
# never came.
const PAIR_TRIGGERS := {"sable": "long_landing", "rivet": "first_beat", "kest": "first_drop",
	"tarn": "big_crash", "tally": "first_quiet", "cannon": "first_shot", "patch": "first_trace"}
const PAIR_FALLBACK_ZONE := "1-2"
const PAIR_KEEPS_WAITING := ["cannon", "patch"]
# Facts that record something the player chose, not just something that happened.
const CHOICES := ["lunch_eaten", "freed", "bell_rung", "brindle_hooked", "lamp_taken", "bolt_home",
	"rival_1", "rival_2", "rival_3", "rival_4", "rogue_crane", "rogue_skip", "rogue_tender",
	"net_mended", "kindness", "sat_with"]
# Kills that were neither a ram nor a weapon.
const ODD_KILLS := ["hazard", "spark", "ring_out", "lightning"]

# How long a waiting line may wait for the next look at the scene.
const LOOK_S := 0.033
const LONG_FLIGHT_S := 3.0
const SETUP_FLIGHT_S := 2.0
const OFF_GROUND_S := 0.15
# Reading a line takes this long, and this much more for each word.
const READ_S := 0.8
const READ_WORD_S := 0.25
# A landing counts once this long has passed without it hurting.
const LANDING_S := 0.3
const BIG_DROP_M := 8.0
const BIG_PIECE_M := 4.0
const WALL_MPS := 8.0
const WALL_UP := 0.5
const QUIET_S := 40.0
const FIRST_QUIET_S := 10.0
const WARDEN_DRY_S := 40.0
const ROLLING_MPS := 3.0
const LOW_HULL := 0.3
const PACK_M := 30.0
# The rest between the crew's hello, once read, and a pilot's first words. It is short: the first
# empty stretch of a park is a few seconds long, and those words belong there.
const FIRST_RUN_REST := 4.0

var director: Director
var memory := LineMemory.blank()
# Writes one line into the game log for every line said and every moment let go. For agent play
# and tests, never for a player.
var logging := false

var _quiet_scene := Hush.new()
var _boss_phase := 1
var _fight := FightWatch.new()
# The physics frames of the last fall and the last landing on a hook: the two come together.
var _fall_frame := -10
var _hook_frame := -10

var _game
var _drawer
var _run_id := ""
var _air := 0.0
var _peak := 0.0
var _spoiled := false
var _landing := {}
var _quiet := 0.0
var _calm := 0.0
var _holes: Array = []
var _pair_done := {}
var _fight_was := false
var _finisher := ""
var _finishers: Array = []
var _habit := ""
# How often this run each move has become a habit: the machines notice, which no line says yet, then get it wrong, then stop.
var _habit_times := {}
var _opening_ready := 0
# The crew's hello went up while the pilot's first words are owed, and has been neither read nor given up.
var _hello_open := false
# The Warden whose dry spell is counted (by run and stage, so a retry keeps the count), the body
# last seen for it and what that had left, the seconds by it without a dent, and whether it has
# had its hint.
var _dry_of := ""
var _warden_body := 0
var _warden_hp := 0.0
var _dry := 0.0
var _unwatched := 0.0
var _dry_told := false
# The line on air that has to be read, and for how long it has been up.
var _leaving := false
# The moments that may be answered in a fight.
var _fight_words: Array = MomentRows.ROWS.keys().filter(func(moment: String) -> bool:
	var rule: Dictionary = MomentRows.ROWS[moment]
	return rule.has("in_fight"))
var _on_air := {}
var _up_for := 0.0
var _first_words_next := false


func setup(game, drawer, rows: Array = LineRows.ROWS) -> void:
	name = "Lines"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_game = game
	_drawer = drawer
	director = Director.new(rows)
	drawer.said.connect(_on_said)
	var events = game.events
	# Set up first, so a new start has ended a scene before this hears of it.
	add_child(_quiet_scene)
	_quiet_scene.setup(events)
	_quiet_scene.began.connect(_on_hush)
	director.quiet = _quiet_scene.hushed
	logging = game.get("test_mode") == true or AppShell.flag_value("--agent-play=", "", true) != ""
	director.picked.connect(func(id: String, moment: String): _log("[said] %s %s" % [id, moment]))
	director.dropped.connect(func(moment: String, why: String): _log("[silent] %s %s" % [moment, why]))
	events.boss_arena_entered.connect(func(): _boss_phase = 1)
	events.stage_content_cleared.connect(func(reason: String):
		if reason == "arena_retry":
			director.drop_held("left"))
	events.stage_entered.connect(_on_stage_entered)
	events.beacon_unsealed.connect(func(_stage: int): _note_warden())
	events.boss_defeated.connect(_on_boss_defeated)
	events.run_ended.connect(func(won: bool):
		RunFacts.note(_run(), "run_died", not won)
		_keep(true))
	events.launched.connect(func(_velocity: Vector3): _open("launch"))
	events.player_hit.connect(_on_player_hit)
	events.player_died.connect(_on_player_died)
	events.near_miss.connect(func(_kind: String, _at: Vector3): notice("near_miss"))
	events.moment_seen.connect(notice)
	# A crew at its trade, overheard from the ball: the machine whose trade it is has the word.
	events.pack_idle.connect(func(kind: String, _at: Vector3): notice("pack_idle", {"by": kind}))
	events.pack_work.connect(func(kind: String, _at: Vector3): notice("pack_work", {"by": kind}))
	var _facts_heard: int = Signal(events, "world_fact").connect(_on_world_fact)
	var _offshift_heard: int = Signal(events, "pack_offshift").connect(_on_pack_offshift)
	events.bumped.connect(_on_bumped)
	# A rescue is named by its quest; a line knows the pilot it lets out.
	events.rescue_completed.connect(func(quest: String):
		var who := String(MomentRows.RESCUES.get(quest, quest))
		RunFacts.add(_run(), "freed", who, _place())
		LineMemory.freed(memory, who))
	events.trade_taken.connect(func(kind: String, _at: Vector3):
		if kind == "trade_safe":
			RunFacts.bump(_run(), "kindness", _place()))
	# The turn into the third phase answers to both names a line may use for it.
	events.boss_phase_changed.connect(func(phase: int, _name: String):
		_boss_phase = phase
		# The new phase's line takes the old one's place; a reaction still waiting would borrow the old one.
		director.forget("boss_cue", "left")
		notice("boss_beat", {"phase": ["3", "2_to_3"] if phase == 3 else phase}))
	events.shot_fired.connect(func(_w: String, _from: Vector3, _to: Vector3): _pair("first_shot"))
	events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float):
		_finisher = MOVES.get(kind, "shoot")
		_fight.struck(enemy))
	events.harpoon_smashed.connect(func(_enemy: Node3D, _at: Vector3, _speed: float):
		_finisher = "hook"
		_hook_frame = Engine.get_physics_frames()
		if _hook_frame - _fall_frame <= 1:
			_fight.last_move("hook"))
	events.enemy_killed.connect(_on_enemy_killed)
	# Raised right after the fall of a special machine.
	events.special_broken.connect(func(_kind: String):
		if Engine.get_physics_frames() == _fall_frame:
			_fight.big())


# A moment only its owner can see (the double beat, a cage rolled past), also raised through
# events.moment_seen. See moment_rows.gd.
func notice(moment: String, detail: Dictionary = {}) -> void:
	if director == null or not _playing():
		return
	if moment == "cage_thanks":
		freed(String(detail.get("by", "")))
		return
	if moment == "boss_cue":
		detail = {"phase": _boss_phase}.merged(detail, true)
	if moment == "trace_seen":
		detail = detail.merged({"things": [detail.get("by", ""), detail.get("beside", ""), detail.get("id", "")]})
	# What may be said in a fight does not wait for a greeting to be read.
	if _may_say_in_fight(moment):
		@warning_ignore("unsafe_method_access")
		_drawer.dismiss_exchange()
	director.notice(moment, detail)
	if moment == "beat_felt":
		_pair("first_beat")
	if moment == "trace_seen":
		_open("trace")
		_pair("first_trace")
		if "knocks" in detail.things:
			director.notice("turn", {"things": detail.things})


# A cage has just opened and `who` is out of it, a pilot or a neighbour. Returns at once the id
# of the line they will say, so a gesture and a plate can match it, or "" when they have none.
func freed(who: String) -> String:
	if director == null or not _playing():
		return ""
	var detail := {"by": who, "neighbour_freed": LineMemory.thanked(memory, who)}
	return String(director.choose("cage_thanks", detail, _scene()).get("id", ""))


# Everybody quiet for `seconds`, for a scene: see hush.gd.
func hush(seconds: float) -> void:
	_quiet_scene.hush(seconds)


func hushed() -> bool:
	return _quiet_scene.hushed()


func _on_hush() -> void:
	# The line the scene takes down is not owed again, save what is asked for until it was heard: a pilot's opening and story.
	if not _on_air.is_empty() and director.last_pick.moment in ["opening", "own_story"]:
		director.cut()
	_on_air = {}
	director.drop_all("hush")
	_drawer.stand_down()


# For whoever picks words of its own: true when they may go up now. See line_director.gd.
func claim_words(id: String, needed: bool) -> bool:
	return director.claim_words(id, needed, _scene())


# Something that may be said in a fight waits to be said.
func danger_due() -> bool:
	return _fight_words.any(func(moment: String) -> bool: return director.is_waiting(moment) and _may_say_in_fight(moment))


# Nothing gives way to a warning that had all its words in this world.
func _may_say_in_fight(moment: String) -> bool:
	return moment in _fight_words and not director.used_up(moment, _world())


# For whoever plays a sound without words: false while somebody speaks or one has just been heard.
func claim_sound() -> bool:
	return director.claim_sound(_drawer.showing())


func speaking() -> bool:
	return _drawer.showing()


# The ball fell out of the world and was put back.
func fell(at: Vector3, caught_by_net: bool) -> void:
	if not _playing():
		return
	if caught_by_net and _air >= LONG_FLIGHT_S:
		notice("flight_stupid", {"into": "net"})
		_spoiled = true
		return
	var times := LineMemory.came_to_grief(memory, _place(), at, "fall")
	if times >= LineMemory.HOLE_TIMES:
		notice("same_hole", {"count": times})
	_spoiled = true


func _log(line: String) -> void:
	if logging:
		print(line)


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not _playing() or _game.player == null:
		return
	# The shortest touch of the ground ends a flight, so that is asked in every step. All else here only leads to a
	# line somebody says, and is looked at every LOOK_S.
	_watch_flight(delta)
	_unwatched += delta
	if _unwatched < LOOK_S:
		return
	delta = _unwatched
	_unwatched = 0.0
	_watch_quiet(delta)
	_watch_places()
	_watch_fights()
	var over := _fight.step(delta, _game.player.shown_position())
	if not over.is_empty():
		notice("fight_over", over)
	_watch_opening()
	_watch_greeting()
	_watch_leaving()
	_watch_warden(delta)
	_watch_reading(delta)
	# Nobody warns of a hull that has been mended since.
	if director.is_waiting("low_health") and _run().hp >= _run().max_hp * LOW_HULL:
		director.forget("low_health", "mended")
	# A boss may be beaten some time before its fight is over, and nothing is said over its last scene.
	var boss = _game.ctx.boss if "boss" in _game.ctx else null
	if is_instance_valid(boss) and boss.has_method("seating") and boss.seating() > 0.0:
		_end_fight_lines()
	var row := director.step(delta, _glance() if director.waiting() else {})
	_first_words_next = director.first_words_next({"pilot": _pilot(), "whole": _scene})
	if row.is_empty():
		return
	if director.last_pick.moment == "warden_dry":
		_dry_told = true
	var speaker := String(row.speaker)
	var rule: Dictionary = MomentRows.ROWS[director.last_pick.moment]
	var urgent: bool = rule.get("in_fight", false) or Director.is_other_side(speaker)
	if rule.get("on_ride", false):
		@warning_ignore("unsafe_method_access")
		_drawer.tell_on_the_way(speaker, String(row.text))
	else:
		_drawer.say_line(speaker, String(row.text), urgent, rule.get("after_fight", false), rule.get("to_end", false))
	_on_air = row if director.must_be_read(row, director.last_pick.moment) else {}
	_up_for = 0.0
	if Director.question(row) != "":
		memory.told = memory.day
	_keep(false)


# Whether a card that only waits makes way for a pilot's first words. Out of play nobody speaks, so it need not.
func first_words_next() -> bool:
	return _first_words_next and _playing()


# What decides whether anybody may speak now. The rest of the scene takes far longer to gather, and
# is asked for in the step in which a line may be said.
func _glance() -> Dictionary:
	var out := _air_and_voices()
	out["whole"] = _scene
	return out


func _air_and_voices() -> Dictionary:
	var busy = _game.ctx.get("screen_busy")
	return {
		"speaking": _drawer.showing(),
		"fighting": _drawer.in_combat(),
		"leaving": _leaving,
		"aloft": _air > OFF_GROUND_S or (busy != null and busy.held_back()),
	}


# The longest line, in words, that can be read before a throw out of the park is over.
func _ride_words() -> int:
	@warning_ignore("unsafe_method_access")
	var left: float = _game.flow.on_the_way_for() if _leaving and _game.flow.has_method("on_the_way_for") else INF
	return floori((left - READ_S) / READ_WORD_S) if is_finite(left) else Director.WORDS


func _scene() -> Dictionary:
	@warning_ignore("unsafe_method_access")
	var free_ride: bool = _leaving and _drawer.open_on_the_way()
	var world := _world()
	var pilot := _pilot()
	var place := _place()
	return _air_and_voices().merged({
		"free": _drawer.open_for_line(false),
		"free_first": _drawer.open_for_first_words(),
		"free_fight": _drawer.open_for_line(false, true),
		"free_urgent": _drawer.open_for_line(true),
		"free_ride": free_ride,
		"ride_words": _ride_words(),
		"free_marks": _drawer.open_for_line(false, true, true),
		"machines": _machines(),
		"act": world,
		"pilot": pilot,
		"pilot_runs": int(memory.pilot_runs.get(pilot, 1)),
		"crew": LoreRows.WORLD_SITE_CREWS.get(_zone(), ""),
		"boss": BOSSES.get(world, "") if _game.flow.state_name() == "boss" else "",
		"place": place,
		"facts": _facts(),
		"here": _noted_here(),
	})


# The facts that were noted in this park.
func _noted_here() -> Array:
	var where := RunFacts.places(_run())
	return where.keys().filter(func(fact): return _place() in where[fact])


# The run's facts, what earlier runs left, and where this is.
func _facts() -> Dictionary:
	var run := RunFacts.of(_run())
	var out := LineMemory.past(memory, _place())
	out.merge(run, true)
	out.place = _place().trim_prefix("park_")
	out.pilot_runs = maxi(0, int(memory.pilot_runs.get(_pilot(), 1)) - 1)
	out.joined = _joined()
	out.evening = int(memory.days)
	out.trail = Trail.ridden(_game.ctx.profile)
	out.not_yet = LineMemory.not_yet(memory)
	out.told_tonight = memory.told == memory.day
	out.all_home = _game.ctx.profile != null and _game.ctx.profile.is_seen("all_home")
	for rogue in RIVALS:
		if run.has(rogue):
			out[RIVALS[rogue]] = run[rogue]
	for rival in ["rival_1", "rival_2", "rival_3", "rival_4"]:
		if out.get(rival, "") in ["finished", "spared"]:
			out["rival_" + String(out[rival])] = true
	return out


func _joined() -> Array:
	if not _game.has_method("pilot_unlocked"):
		return []
	return _game.flow.classes.filter(func(def): return _game.pilot_unlocked(def) and String(def.id) != _run().class_id()) \
		.map(func(def): return PilotStory.SHORT_TOKENS.get(String(def.id), ""))


# The kinds of machine near the ball.
# A Warden that has not been dented for a long while gets one hint, once no machine of its wave is
# left standing by the ball. The while adds up over every visit: it stands still while the ball is
# away, and starts over after a dent or for another Warden.
func _watch_warden(delta: float) -> void:
	# Untyped: the flow may still name a Warden that has been freed.
	var warden = _game.flow.get("warden")
	if not is_instance_valid(warden) or not _game.flow.engaged() or _away_from(warden):
		_warden_left()
		return
	var which := "%s/%d" % [_run().run_id, _run().stage]
	if which != _dry_of:
		_dry_of = which
		_dry = 0.0
		_dry_told = false
		_warden_body = 0
	if warden.get_instance_id() != _warden_body:
		_warden_body = warden.get_instance_id()
		_warden_hp = warden.hp
	_dry += delta
	if warden.hp < _warden_hp:
		_dry = 0.0
		director.forget("warden_dry")
	_warden_hp = warden.hp
	if _dry_told or _dry < WARDEN_DRY_S or hushed():
		return
	if _wave_standing(warden):
		director.forget("warden_dry", "fight")
	else:
		notice("warden_dry")


func _warden_left() -> void:
	director.forget("warden_dry")


# Off the ground the Warden is introduced on (see moss_bubble.gd).
func _away_from(warden: Node3D) -> bool:
	if not warden.has_meta("intro_within_m"):
		return false
	var off: Vector3 = _game.player.shown_position() - warden.home
	return Vector2(off.x, off.z).length() > float(warden.get_meta("intro_within_m"))


func _wave_standing(warden: Node3D) -> bool:
	var combat = _game.get("combat")
	if combat == null:
		return false
	return combat.spatial_hash.query_radius(_game.player.shown_position(), FightWatch.NEAR_M).any(
		func(enemy): return enemy != warden and "kind" in enemy)


func _machines() -> Array:
	var combat = _game.get("combat")
	if combat == null:
		return []
	var out: Array = []
	for enemy in combat.spatial_hash.query_radius(_game.player.shown_position(), PACK_M):
		if "kind" in enemy and not enemy.kind in out:
			out.append(enemy.kind)
	return out


func _watch_flight(delta: float) -> void:
	_tick_landing(delta)
	var state = _game.player.state
	var busy = _game.ctx.get("screen_busy")
	if busy != null and busy.riding():
		_air = 0.0
		_spoiled = false
		return
	var height: float = _game.player.shown_position().y
	if not state.grounded:
		if _air == 0.0:
			_peak = height
		_peak = maxf(_peak, height)
		_air += delta
		return
	if _air > 0.0 and not _spoiled and (_air >= SETUP_FLIGHT_S or _peak - height >= BIG_DROP_M):
		_landing = {"air": _air, "drop": _peak - height, "age": 0.0}
	_air = 0.0
	_spoiled = false


func _tick_landing(delta: float) -> void:
	if _landing.is_empty():
		return
	_landing.age += delta
	if _landing.age < LANDING_S:
		return
	if _landing.air >= LONG_FLIGHT_S:
		notice("flight_long", {"seconds": int(_landing.air)})
	if _landing.air >= SETUP_FLIGHT_S:
		_pair("long_landing")
	if _landing.drop >= BIG_DROP_M:
		_pair("first_drop")
	_landing = {}


func _watch_quiet(delta: float) -> void:
	if _drawer.showing() or _drawer.in_combat():
		_quiet = 0.0
		_calm = 0.0
		return
	if _game.player.state.velocity.length() < ROLLING_MPS:
		return
	_quiet += delta
	_calm += delta
	if _quiet >= QUIET_S:
		_quiet = 0.0
		notice("quiet_long")
		_open("long_quiet")
	if _calm >= FIRST_QUIET_S:
		_calm = 0.0
		_open("quiet")
		_pair("first_quiet")
		if _zone() == PAIR_FALLBACK_ZONE and not _pilot() in PAIR_KEEPS_WAITING:
			_pair(PAIR_TRIGGERS.get(_pilot(), ""))


# Water carries the ball out of the park, or the arches have thrown it high over it: whoever drives may go on with their
# story until that is over. In the air a warning takes their words down. A plain launch takes less than a second, too short to read in.
func _watch_leaving() -> void:
	var was := _leaving
	@warning_ignore("unsafe_method_access")
	_leaving = _game.flow.has_method("on_the_way") and _game.flow.on_the_way() and (_game.flow.ride_carrying() or not _drawer.warned())
	if _leaving and not was:
		# The park a greeting is about is behind, so what is left of it does not hold the pilot up.
		@warning_ignore("unsafe_method_access")
		_drawer.dismiss_exchange()
		notice("own_story")
	elif was and not _leaving:
		@warning_ignore("unsafe_method_access")
		_drawer.end_of_the_way()


# Where the player keeps dying.
func _watch_places() -> void:
	var ball: Vector3 = _game.player.shown_position()
	for hole in _holes.duplicate():
		if Vector2(ball.x - hole[0].x, ball.z - hole[0].z).length() <= LineMemory.HOLE_M:
			_holes.erase(hole)
			notice("same_hole", {"count": hole[1]})


# Three fights in a row ended by the same move are a habit, and the next crew met knows it.
func _watch_fights() -> void:
	var fighting: bool = _drawer.in_combat()
	if _fight_was and not fighting and _finisher != "":
		_finishers.append(_finisher)
		if _finishers.size() > 3:
			_finishers.pop_front()
		if _finishers.size() == 3 and _finishers.all(func(m): return m == _finisher):
			_finishers.clear()
			_habit = _finisher
		_finisher = ""
	elif fighting and not _fight_was and _habit != "":
		var times: int = _habit_times.get(_habit, 0)
		_habit_times[_habit] = times + 1
		notice("trick_repeated", {"move": _habit}.merged([{"step": "notice"}, {"step": "wrong"}, {"step": "stopped"}][mini(times, 2)]))
		_habit = ""
	_fight_was = fighting


func _has_traces() -> bool:
	var terrain = _game.ctx.get("terrain")
	var map = terrain.map() if terrain != null else null
	return map != null and "park" in map and not (map.park.get("trace_rows", []) as Array).is_empty()


# A fight or a higher card may take a line down before anybody could have read it.
func _watch_reading(delta: float) -> void:
	if _on_air.is_empty():
		return
	_up_for += delta
	var up: bool = _drawer.still_up(String(_on_air.text))
	if _up_for >= READ_S + READ_WORD_S * int(_on_air.words):
		# One that stands to its end is heard when that has come.
		if not (up and MomentRows.ROWS[director.last_pick.moment].get("to_end", false)):
			_on_air = {}
			_keep(false)
	elif not up:
		director.cut()
		if Director.question(_on_air) != "":
			memory.told = ""
		_on_air = {}
		_keep(false)


# The next line of the pilot's opening is ready once what it waits for has happened; from then
# on it is offered until it has been said.
func _open(happened: String) -> void:
	var opening: Dictionary = MomentRows.OPENINGS.get(_pilot(), MomentRows.OPENING)
	var zones: Array = opening.get("zones", [])
	var next := director.told_of("opening", _pilot())
	if next >= opening.waits.size() or not (zones.is_empty() or _zone() in zones):
		return
	var waits: String = opening.waits[next]
	var met := waits == happened
	if waits == "first_trace":
		met = happened == "trace" if _zone() == zones[0] else happened == "quiet"
	elif waits == "trace" and happened == "quiet":
		met = not _has_traces()
	if met:
		_opening_ready = next + 1


func _watch_opening() -> void:
	if _game.player.state.velocity.length() >= ROLLING_MPS:
		_open("roll")
	if not hushed() and _opening_ready == director.told_of("opening", _pilot()) + 1:
		notice("opening")


# A pilot's first words leave a rest after the crew's hello: it starts when the hello has been
# read, not when it went up. One taken down unread leaves no more than a cut line does, and once
# a fight has come it stays away: the pilot's words are next.
func _watch_greeting() -> void:
	var up: bool = _drawer.greeting()
	if not (up or _hello_open):
		return
	if not _first_words_owed():
		_hello_open = false
	elif up:
		_hello_open = true
		director.spoke(_world(), Director.CUT_REST)
	elif _hello_open and _drawer.greeted():
		_hello_open = false
		director.spoke(_world(), FIRST_RUN_REST)
	elif _hello_open and _drawer.in_combat():
		_hello_open = false
		_drawer.dismiss_exchange()


func _first_words_owed() -> bool:
	return director.first_call_due({"pilot": _pilot(), "facts": _facts()})


func _world() -> int:
	return _game.ctx.stages.world_of(_run().stage)


func _pair(trigger: String) -> void:
	var pilot := _pilot()
	if trigger == "" or PAIR_TRIGGERS.get(pilot, "") != trigger or _pair_done.has(pilot):
		return
	director.notice("pair_setup", {"pilot_moment": trigger})


func _on_said(mood: String) -> void:
	director.spoke(_world(), Director.CUT_REST if mood == "exchange" and _first_words_owed() else 0.0)
	# The crew's hello is the first words of a morning when it plays.
	if mood == "exchange":
		director.forget("first_words")


func _on_stage_entered(_stage: int, retry: bool) -> void:
	var run = _run()
	_air = 0.0
	_spoiled = false
	_landing = {}
	_quiet = 0.0
	_calm = 0.0
	_finisher = ""
	_fight.reset()
	director.enter_place()
	if run.run_id != _run_id:
		_run_id = run.run_id
		memory = LineMemory.read(_game.ctx.profile)
		LineMemory.play_on(memory, Time.get_date_string_from_system())
		var profile = _game.ctx.profile
		var won := int(profile.stat("runs_won")) if profile != null else 0
		var ended := won + (int(profile.stat("deaths")) if profile != null else 0)
		var new_run := LineMemory.begin(memory, run.run_id, _pilot(), ended, won)
		director.start_run(int(run.run_seed), int(memory.runs), memory.heard)
		if not new_run:
			director.recent = memory.marks
		director.enter_place()
		_pair_done.clear()
		_finishers.clear()
		_habit = ""
		_habit_times.clear()
		_opening_ready = 0
		_on_air = {}
		if new_run:
			director.notice("first_words")
	var breakables = _game.ctx.destructibles
	if breakables != null and breakables.has_signal("piece_shattered") and not breakables.piece_shattered.is_connected(piece_broke):
		breakables.piece_shattered.connect(piece_broke)
	_holes = LineMemory.holes(memory, _place())
	if not retry:
		var place := _place()
		if memory.last_where.values().any(func(where): return where.has(place)):
			director.notice("back_again")
		var facts := RunFacts.of(run)
		if CHOICES.any(func(choice): return facts.has(choice)):
			director.notice("gave_away")
	_keep(false)


func _on_pack_offshift(kind: String, _at: Vector3) -> void:
	notice("pack_offshift", {"by": kind})


# A bell rung stays rung for the run; one the ball rolled past counts only where none was rung.
func _on_world_fact(fact: String, _at: Vector3) -> void:
	if fact == "bell_rung":
		RunFacts.note(_run(), "bell_rung", true, _place())
	elif fact == "bell_passed" and not RunFacts.happened(_run(), "bell_rung"):
		RunFacts.note(_run(), "bell_rung", false, _place())


func _note_warden() -> void:
	LineMemory.cleared(memory, _place())
	RunFacts.note(_run(), "warden_beaten", true, _place())
	_keep(false)


# What still waits of a fight that is over is never said.
func _end_fight_lines() -> void:
	director.forget("boss_beat", "left")
	director.forget("boss_cue", "left")


func _on_boss_defeated() -> void:
	_end_fight_lines()
	var boss: String = BOSSES.get(_game.ctx.stages.world_of(_run().stage), "")
	if boss != "":
		LineMemory.cleared(memory, _place(), boss)
		RunFacts.note(_run(), boss + "_beaten", true, _place())
		_keep(false)
		_farewell(boss)


# The boss's last word is chosen where it fell, and waits out the victory for the next park.
func _farewell(boss: String) -> void:
	var arena: String = ARENAS.get(_game.ctx.stages.world_of(_run().stage), "")
	director.choose("boss_farewell", {"phase": "defeat"}, _scene().merged({"boss": boss, "place": arena}, true))


func _on_player_hit(amount: float, _source: String) -> void:
	director.hit()
	_fight.blow(amount / maxf(1.0, _run().max_hp))
	# A landing that hurt is not one to boast of.
	_spoiled = _air > 0.0
	_landing = {}
	var run = _run()
	if run.hp > 0.0 and run.hp < run.max_hp * LOW_HULL:
		notice("low_health")


func _on_player_died() -> void:
	_fight.reset()
	if _game.player != null:
		LineMemory.came_to_grief(memory, _place(), _game.player.shown_position(), _game.flow.last_hit_source())
		LineMemory.died(memory, _place())
		_keep(false)


func _on_bumped(_at: Vector3, normal: Vector3, speed: float) -> void:
	if _air >= LONG_FLIGHT_S and speed >= WALL_MPS and absf(normal.y) < WALL_UP:
		_spoiled = true
		notice("flight_stupid", {"into": "wall"})


func _on_enemy_killed(kind: String, at: Vector3, _scrap: int) -> void:
	var cause := String(_run().last_kill_source)
	if _playing() and at.distance_to(_game.player.shown_position()) <= PACK_M:
		_note_fall(kind, cause)
	if not cause in ODD_KILLS:
		return
	var combat = _game.get("combat")
	if combat != null and combat.spatial_hash.query_radius(at, PACK_M).is_empty():
		notice("odd_win", {"cause": cause})


func _note_fall(kind: String, cause: String) -> void:
	_fall_frame = Engine.get_physics_frames()
	var move := "" if cause in ODD_KILLS else (_finisher if _finisher != "" else "shoot")
	if _fall_frame - _hook_frame <= 1:
		move = "hook"
	var combat = _game.get("combat")
	_fight.fell(kind, move, combat.spatial_hash.query_radius(_game.player.shown_position(), FightWatch.JOIN_M) if combat != null else [])


# A big thing came apart.
func piece_broke(bounds: AABB) -> void:
	if bounds.get_longest_axis_size() >= BIG_PIECE_M:
		_pair("big_crash")


# Keeps what this run has done and heard; `disk` writes it out now.
func _keep(disk: bool) -> void:
	var profile = _game.ctx.profile
	if profile == null or _run_id == "":
		return
	# A run that ends under a line nobody has read yet still owes it.
	memory.heard = director.heard if _on_air.is_empty() else director.heard_but_last()
	memory.marks = director.recent
	memory.now = RunFacts.of(_run())
	memory.now_where = RunFacts.places(_run())
	profile.set_memory(memory)
	if disk:
		profile.save()


func _playing() -> bool:
	return _game != null and _game.flow != null and _game.flow.in_play()


func _run() -> Variant:
	return _game.ctx.run


func _pilot() -> String:
	return PilotStory.SHORT_TOKENS.get(_run().class_id(), "")


func _zone() -> String:
	var stages = _game.ctx.stages
	return "%d-%d" % [stages.world_of(_run().stage), stages.local(_run().stage)]


func _place() -> String:
	var stages = _game.ctx.stages
	if _game.flow.state_name() == "boss":
		return ARENAS.get(stages.world_of(_run().stage), "")
	return String(stages.of(_run().stage).get("map", ""))
