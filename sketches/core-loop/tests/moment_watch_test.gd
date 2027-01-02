extends SceneTree

const T := preload("res://tests/support/t.gd")
const Watch := preload("res://src/core/moment_watch.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const Profile := preload("res://src/core/profile.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const LineMemory := preload("res://src/core/line_memory.gd")

# What happens in a run, turned into moments (moment_watch.gd), and what is kept from run to
# run. The game around it is stood in for; the run state, profile and event bus are real.
#
#   --plant-hurt-landing   a landing that hurt is still remarked on
#   --plant-forgets-runs   nothing is carried from one run to the next
#   --plant-no-facts       the run's facts are not saved with it
#   --plant-cut-is-said    a line taken down unread counts as said
#   --plant-no-farewell     a fallen boss is left without a last word
#   --plant-fresh-clock    the Warden's dry spell starts over whenever the ball leaves
#   --plant-no-hello-rest  a pilot's first words are timed from when the hello went up
#   --plant-full-first-rest  a pilot's first words sit out a full rest after the hello, read or cut

const DIR := "user://moment_watch_test"
const HZ := [60.0, 90.0, 120.0]

var _t := T.new("moment_watch_test")
var _games: Array = []


class Ball extends RefCounted:
	var grounded := true
	var velocity := Vector3(21.0, 0.0, 0.0)


class Player extends RefCounted:
	var state := Ball.new()
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


class Flow extends RefCounted:
	var boss := false
	var warden: Node3D
	var launching := false
	var thrown := false
	var carried := false
	# Seconds the throw still has.
	var left := INF

	func on_the_way_for() -> float:
		return INF if carried else left

	func leaving() -> bool:
		return launching or thrown or carried

	func on_the_way() -> bool:
		return thrown or carried

	func ride_carrying() -> bool:
		return carried

	func engaged() -> bool:
		return true

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return "boss" if boss else "stage"

	func last_hit_source() -> String:
		return "chaser"


class Ctx extends RefCounted:
	var run
	var stages = ParkDefs
	var profile
	var screen_busy = null
	var destructibles = null
	var flow


class Game extends RefCounted:
	var events := GameEvents.new()
	var ctx := Ctx.new()
	var player := Player.new()
	var flow := Flow.new()
	var combat = null


class Hash extends RefCounted:
	var near: Array = []

	func query_radius(_at: Vector3, _radius: float) -> Array:
		return near


class Combat extends RefCounted:
	var spatial_hash := Hash.new()


class Drawer extends RefCounted:
	signal said(mood: String)
	var lines: Array = []
	var up := 0.0
	# Seconds a line stays up.
	var stays := 2.0
	var fighting := false
	var warns := false
	# Seconds the crew's hello stays up to be read.
	var hello := 0.0
	var hello_cut := false
	var dismissed := 0

	func open_for_line(_urgent: bool, _in_fight := false, _past_marks := false) -> bool:
		return true

	func open_for_first_words() -> bool:
		return true

	func say_line(speaker: String, words: String, _urgent := false, _through_fight := false, _to_end := false) -> void:
		lines.append(words)
		up = stays
		said.emit("call")

	func open_on_the_way() -> bool:
		return true

	func tell_on_the_way(speaker: String, words: String) -> void:
		say_line(speaker, words)

	func warned() -> bool:
		return warns

	func end_of_the_way() -> void:
		up = 0.0

	func still_up(words: String) -> bool:
		return up > 0.0 and not lines.is_empty() and lines.back() == words

	func showing() -> bool:
		return up > 0.0

	func greeting() -> bool:
		return hello > 0.0

	func greeted() -> bool:
		return hello <= 0.0 and not hello_cut

	func dismiss_exchange() -> void:
		dismissed += 1

	func cut_hello() -> void:
		hello = 0.0
		hello_cut = true

	func in_combat() -> bool:
		return fighting


class HurtLandings extends Watch:
	func _on_player_hit(_amount: float, _source: String) -> void:
		director.hit()


class CutIsSaid extends Watch:
	func _watch_reading(_delta: float) -> void:
		pass


class Dam extends Node3D:
	var home := Vector3.ZERO
	var hp := 100.0


class FreshClock extends Watch:
	func _warden_left() -> void:
		super()
		_dry_of = ""


class NoHelloRest extends Watch:
	func _watch_greeting() -> void:
		pass


class FullFirstRest extends Watch:
	func _on_said(mood: String) -> void:
		super(mood)
		if mood == "exchange":
			director.spoke()


class NoFarewell extends Watch:
	func _farewell(_boss: String) -> void:
		pass


class NoMemory extends Profile:
	func set_memory(_doc: Dictionary) -> void:
		pass


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_flights()
	_other_moments()
	_bells()
	_shipped_habit()
	_over_runs()
	_cut_off()
	_opening()
	_dry_warden()
	_farewells()
	_rides()
	_spent_warning()
	_saves()
	for game in _games:
		game.events.free()
	quit(_t.verdict())


# A morning's first words, openings and the word after a long quiet come unasked, and after one of
# them another answer may have to wait its turn, so a game has their rows only when it asks.
static func _rows(unasked := [], story_words := 1) -> Array:
	var rows: Array = []
	for moment in ["flight_long", "flight_stupid", "near_miss", "quiet_long", "low_health", "same_hole",
			"odd_win", "boss_beat", "rolled_past"]:
		for i in 3:
			rows.append({"id": "%s.%d" % [moment, i], "speaker": "brindle" if moment == "boss_beat" else "moss",
				"moment": moment, "text": moment, "words": 1})
	rows.append({"id": "morning", "speaker": "moss", "moment": "first_words", "text": "first_words", "words": 1})
	rows.append({"id": "let_out", "speaker": "rivet", "moment": "cage_thanks", "text": "let_out", "words": 1})
	rows.append({"id": "back", "speaker": "moss", "moment": "back_again", "text": "back_again", "words": 1,
		"needs": ["last_freed=rivet"]})
	rows.append({"id": "hint", "speaker": "moss", "moment": "warden_dry", "text": "hint", "words": 1})
	rows.append({"id": "bye", "speaker": "brindle", "moment": "boss_beat", "text": "bye", "words": 1,
		"needs": ["phase=defeat"], "act": [1], "place": "park_slag_bowl"})
	rows.append({"id": "wall", "speaker": "moss", "moment": "turn", "text": "turn", "words": 1, "thing": "knocks"})
	rows.append({"id": "evening", "speaker": "moss", "moment": "present_used", "text": "evening", "words": 1,
		"needs": ["evening>=1", "not_yet=where"]})
	rows.append({"id": "evening.again", "speaker": "moss", "moment": "present_used", "text": "evening.again", "words": 1,
		"needs": ["evening>=1", "not_yet=where"]})
	rows.append({"id": "habit", "speaker": "fleet_chaser", "moment": "trick_repeated", "text": "habit", "words": 1,
		"needs": ["move=ram", "step=notice"]})
	for step: String in ["wrong", "stopped"]:
		rows.append({"id": "habit." + step, "speaker": "fleet_chaser", "moment": "trick_repeated", "text": "habit." + step,
			"words": 1, "needs": ["move=ram", "step=" + step]})
	for i: int in 2:
		rows.append({"id": "offshift.%d" % i, "speaker": "fleet_chaser", "moment": "pack_offshift", "text": "offshift", "words": 1})
	for i in 3:
		rows.append({"id": "own.%d" % i, "speaker": "sable", "moment": "own_story", "text": "own_story", "words": story_words})
	for i in 5:
		rows.append({"id": "open.%d" % i, "speaker": "sable", "moment": "opening", "text": "open.%d" % i, "words": 1,
			"needs": ["runs=0"]})
		rows.append({"id": "their.%d" % i, "speaker": "rivet", "moment": "opening", "text": "their.%d" % i, "words": 1,
			"needs": ["pilot_runs=0"]})
	return rows.filter(func(row): return row.moment not in ["first_words", "opening", "quiet_long"] or row.moment in unasked)


func _profile(name: String) -> Profile:
	var path := DIR.path_join(name + ".json")
	DirAccess.remove_absolute(path)
	var profile: Profile = NoMemory.new(path) if T.plant_active("--plant-forgets-runs") else Profile.new(path)
	profile.load_profile()
	return profile


# A game at the start of a park: `run_of` shares a run with a game already made, as a resume does.
func _game(profile: Profile, run_of = null, pilot := "pylon_engineer", unasked := [], story_words := 1, shipped := false) -> Array:
	var game := Game.new()
	_games.append(game)
	game.ctx.profile = profile
	game.ctx.flow = game.flow
	if run_of == null:
		var run := RunState.new(game.events)
		run.begin(ClassDef.by_id(pilot))
		game.ctx.run = run
	else:
		game.ctx.run = run_of
	var drawer := Drawer.new()
	var watch: Watch = (HurtLandings if T.plant_active("--plant-hurt-landing")
		else (CutIsSaid if T.plant_active("--plant-cut-is-said")
		else (FreshClock if T.plant_active("--plant-fresh-clock")
		else (NoHelloRest if T.plant_active("--plant-no-hello-rest")
		else (FullFirstRest if T.plant_active("--plant-full-first-rest")
		else (NoFarewell if T.plant_active("--plant-no-farewell") else Watch)))))).new()
	root.add_child(watch)
	watch.set_physics_process(false)
	watch.setup(game, drawer, _shipped_answers() if shipped else _rows(unasked, story_words))
	game.events.stage_entered.emit(game.ctx.run.stage, false)
	return [game, watch, drawer]


# Steps the watch, clearing the words off the screen as a player would have read them.
func _play(rig: Array, seconds: float, delta := 1.0 / 90.0) -> void:
	for i in int(round(seconds / delta)):
		rig[2].up = maxf(0.0, rig[2].up - delta)
		rig[2].hello = maxf(0.0, rig[2].hello - delta)
		rig[1].step(delta)


# Gets past the quiet at a park's start and whatever was said there.
func _settle(rig: Array) -> void:
	_play(rig, 100.0, 0.1)
	rig[2].lines.clear()


func _fly(rig: Array, seconds: float, delta: float) -> void:
	rig[0].player.state.grounded = false
	_play(rig, seconds, delta)
	rig[0].player.state.grounded = true


# Brindle falls in its arena, and its last word is heard in the next park.
func _farewells() -> void:
	var rig := _game(_profile("bye"))
	_settle(rig)
	rig[0].flow.boss = true
	rig[0].events.boss_defeated.emit()
	rig[0].flow.boss = false
	rig[0].ctx.run.stage = 3
	rig[0].events.stage_entered.emit(3, false)
	_play(rig, 15.0, 0.1)
	_t.eq("a fallen boss's last word is heard in the next park", rig[2].lines, ["bye"])


# Each ride the water gives brings one line of the pilot's story, which goes down with the ride.
func _rides() -> void:
	var rig := _game(_profile("ride"))
	_settle(rig)
	rig[0].flow.launching = true
	_play(rig, 10.0, 0.1)
	@warning_ignore("return_value_discarded")
	_t.eq("a launch brings no line of the story", rig[2].lines, [])
	rig[0].flow.launching = false
	_play(rig, 1.0, 0.1)
	rig[0].flow.carried = true
	_play(rig, 0.2, 0.1)
	rig[0].flow.carried = false
	_play(rig, 0.1, 0.1)
	@warning_ignore("return_value_discarded")
	_t.check("the end of the ride takes the line down", rig[2].lines == ["own_story"] and rig[2].up == 0.0, str(rig[2].up))
	var heard: Dictionary = rig[1].director.heard
	@warning_ignore("return_value_discarded")
	_t.check("a line whose ride ended before it could be read is unsaid",
		not heard.keys().any(func(id: String) -> bool: return id.begins_with("own.")), str(heard.keys()))
	var said: Array = rig[2].lines
	said.clear()
	_play(rig, 60.0, 0.1)
	rig[0].flow.carried = true
	_play(rig, 30.0, 0.1)
	@warning_ignore("return_value_discarded")
	_t.eq("and one comes on the next ride, once", rig[2].lines, ["own_story"])
	_throws()


# So does a high throw out of a park, which is no ride: the line comes as it begins.
func _throws() -> void:
	for hz: float in HZ:
		var rig := _game(_profile("throw%d" % int(hz)))
		_settle(rig)
		rig[0].flow.thrown = true
		_play(rig, 0.2, 1.0 / hz)
		var at_once: bool = rig[2].lines == ["own_story"] and rig[2].up > 0.0
		rig[0].flow.thrown = false
		_play(rig, 0.1, 1.0 / hz)
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: a high throw brings a line at once, and its end takes it down" % int(hz),
			at_once and rig[2].up == 0.0, "%s, up %.2f s" % [rig[2].lines, rig[2].up])
	_reads_in_time()
	_warnings()


# A throw with just enough time for a line brings it, and the line has been read when the throw is over. With a moment less
# it does not begin. The water has all the time there is.
@warning_ignore_start("return_value_discarded")
func _reads_in_time() -> void:
	const EDGE_S := 0.002
	for hz: float in HZ:
		for words: int in [1, 9, 12]:
			var label := "%d Hz, %d words: " % [int(hz), words]
			var read_s := Watch.READ_S + Watch.READ_WORD_S * words
			var rig := _thrown_for(read_s + EDGE_S, words, hz)
			_t.eq(label + "a line that can just be read begins", rig[2].lines, ["own_story"])
			_t.check(label + "and was read when the throw ended", _told_story(rig), "")
			rig = _thrown_for(read_s - EDGE_S, words, hz)
			_t.eq(label + "one a moment too long does not", rig[2].lines, [])
			rig = _thrown_for(read_s - EDGE_S, words, hz, true)
			_t.eq(label + "on the water it does", rig[2].lines, ["own_story"])
@warning_ignore_restore("return_value_discarded")


# A throw, or the water, that has `left` seconds to go when the watch looks up first, played to its end.
func _thrown_for(left: float, words: int, hz: float, water := false) -> Array:
	var rig := _game(_profile("edge"), null, "pylon_engineer", [], words)
	_settle(rig)
	var flow: Flow = rig[0].flow
	var drawer: Drawer = rig[2]
	drawer.stays = INF
	flow.carried = water
	flow.thrown = not water
	flow.left = left + ceilf(Watch.LOOK_S * hz) / hz
	while flow.left > 0.0:
		flow.left -= 1.0 / hz
		_play(rig, 1.0 / hz, 1.0 / hz)
	flow.carried = false
	flow.thrown = false
	_play(rig, 0.1, 1.0 / hz)
	return rig


func _told_story(rig: Array) -> bool:
	var watch: Watch = rig[1]
	var heard: Dictionary = watch.director.heard
	return heard.keys().any(func(id: String) -> bool: return id.begins_with("own."))


# A warning in the air goes before the line. On the water it changes nothing.
@warning_ignore_start("return_value_discarded")
func _warnings() -> void:
	var rig := _game(_profile("warned"))
	_settle(rig)
	rig[2].warns = true
	rig[0].flow.thrown = true
	_play(rig, 0.5)
	_t.eq("no line comes up in the air under a warning", rig[2].lines, [])
	rig[2].warns = false
	_play(rig, 0.5)
	_t.check("it comes once the warning is gone", rig[2].lines == ["own_story"] and rig[2].up > 0.0, str(rig[2].lines))
	rig[2].warns = true
	_play(rig, 0.1)
	_t.check("a warning takes it down", rig[2].up == 0.0, "up %.2f s" % rig[2].up)
	rig[2].warns = false
	_play(rig, 0.5)
	_t.check("and it may come back", rig[2].lines == ["own_story", "own_story"] and rig[2].up > 0.0, str(rig[2].lines))
	rig = _game(_profile("warned_ride"))
	_settle(rig)
	rig[2].warns = true
	rig[0].flow.carried = true
	_play(rig, 0.5)
	_t.check("on the water a line comes under a warning all the same", rig[2].lines == ["own_story"] and rig[2].up > 0.0, str(rig[2].lines))
@warning_ignore_restore("return_value_discarded")


# The word about a low hull is said once in a world. After that a hit ends no greeting and keeps none back, until the next world.
@warning_ignore_start("return_value_discarded")
func _spent_warning() -> void:
	var rig := _game(_profile("spent"))
	_settle(rig)
	var game: Game = rig[0]
	var watch: Watch = rig[1]
	var drawer: Drawer = rig[2]
	var run: RunState = game.ctx.run
	var hit := func() -> Array:
		drawer.dismissed = 0
		run.hp = run.max_hp * 0.2
		game.events.player_hit.emit(1.0, "test")
		return [drawer.dismissed, watch.danger_due()]
	_t.eq("a hit at low hull ends a greeting and keeps others back", hit.call(), [1, true])
	_play(rig, 30.0, 0.1)
	_t.eq("its word is said", drawer.lines, ["low_health"])
	_t.eq("the next hit in this world does neither", hit.call(), [0, false])
	_play(rig, 30.0, 0.1)
	_t.eq("and brings no word", drawer.lines, ["low_health"])
	while ParkDefs.world_of(run.stage) == 1:
		run.stage += 1
	game.events.stage_entered.emit(run.stage, false)
	_settle(rig)
	_t.eq("in the next world it does both again", hit.call(), [1, true])
	_play(rig, 30.0, 0.1)
	_t.eq("and brings its word", drawer.lines, ["low_health"])
@warning_ignore_restore("return_value_discarded")


# A fast ball is on a Warden's ground in short visits, and a retry gives the Warden a new body.
func _dry_warden() -> void:
	for hz in HZ:
		var delta := 1.0 / float(hz)
		var rig := _game(_profile("dam%d" % int(hz)))
		_settle(rig)
		var bodies: Array = [_dam(), _dam()]
		rig[0].flow.warden = bodies[0]
		for visit in 2:
			rig[0].player.at = Vector3.ZERO
			_play(rig, 15.0, delta)
			rig[0].player.at = Vector3(150.0, 0.0, 0.0)
			_play(rig, 5.0, delta)
		rig[0].flow.warden = bodies[1]
		rig[0].player.at = Vector3.ZERO
		_play(rig, 8.0, delta)
		_t.eq("thirty-eight seconds by the Warden ask for nothing at %d Hz" % int(hz), rig[2].lines, [])
		_play(rig, 4.0, delta)
		_t.eq("the dry spell adds up over visits and a retry at %d Hz" % int(hz), rig[2].lines, ["hint"])
		rig[0].flow.warden = null
		for body in bodies:
			body.free()


func _dam() -> Dam:
	var dam := Dam.new()
	dam.set_meta("intro_within_m", 96.0)
	return dam


func _flights() -> void:
	for hz in HZ:
		var delta := 1.0 / float(hz)
		var rig := _game(_profile("fly%d" % int(hz)))
		_settle(rig)
		rig[0].player.state.velocity = Vector3(5.0, 0.0, 0.0)
		_fly(rig, 2.5, delta)
		_play(rig, 2.0, delta)
		_t.eq("a short hop is not a flight at %d Hz" % int(hz), rig[2].lines, [])
		_play(rig, 50.0, 0.1)
		rig[2].lines.clear()
		_fly(rig, 3.5, delta)
		_t.eq("nothing is said in the air at %d Hz" % int(hz), rig[2].lines, [])
		_play(rig, 1.0, delta)
		_t.eq("a long flight is answered on landing at %d Hz" % int(hz), rig[2].lines, ["flight_long"])

		var hurt := _game(_profile("hurt%d" % int(hz)))
		_settle(hurt)
		_play(hurt, 50.0, 0.1)
		hurt[2].lines.clear()
		_fly(hurt, 3.5, delta)
		_play(hurt, 0.1, delta)
		hurt[0].events.player_hit.emit(10.0, "chaser")
		_play(hurt, 5.0, delta)
		_t.eq("a landing that hurt is not remarked on at %d Hz" % int(hz), hurt[2].lines, [])

	var wall := _game(_profile("wall"))
	_settle(wall)
	wall[0].player.state.grounded = false
	_play(wall, 3.4)
	wall[0].events.bumped.emit(Vector3.ZERO, Vector3(1.0, 0.0, 0.0), 20.0)
	wall[0].player.state.grounded = true
	_play(wall, 1.0)
	_t.eq("a long flight into a wall is the other thing", wall[2].lines, ["flight_stupid"])


func _other_moments() -> void:
	var rig := _game(_profile("near"))
	_settle(rig)
	rig[0].events.near_miss.emit("threat_instant", Vector3.ZERO)
	_play(rig, 0.2)
	_t.eq("a near miss", rig[2].lines, ["near_miss"])

	var still := _game(_profile("still"), null, "pylon_engineer", ["quiet_long"])
	still[0].player.state.velocity = Vector3.ZERO
	_play(still, 200.0, 0.1)
	_t.eq("standing still is not a quiet stretch", still[2].lines.filter(func(l): return l == "quiet_long"), [])
	still[0].player.state.velocity = Vector3(12.0, 0.0, 0.0)
	_play(still, 39.0, 0.1)
	_t.eq("not before forty seconds of rolling", still[2].lines.filter(func(l): return l == "quiet_long"), [])
	_play(still, 2.0, 0.1)
	_t.eq("forty seconds of rolling is", still[2].lines.filter(func(l): return l == "quiet_long").size(), 1)

	var low := _game(_profile("low"))
	_settle(low)
	low[2].fighting = true
	low[0].ctx.run.hp = low[0].ctx.run.max_hp * 0.2
	low[0].events.player_hit.emit(10.0, "chaser")
	_play(low, 0.9)
	_t.eq("not within a second of the blow", low[2].lines, [])
	_play(low, 0.5)
	_t.eq("low health is answered, fight or not", low[2].lines, ["low_health"])

	var fall := _game(_profile("fall"))
	_settle(fall)
	for i in 2:
		fall[1].fell(Vector3(100.0, 0.0, 100.0 + i), false)
	_play(fall, 1.0)
	_t.eq("two falls are chance", fall[2].lines, [])
	fall[1].fell(Vector3(105.0, 0.0, 100.0), false)
	_play(fall, 1.0)
	_t.eq("the third in one place is not", fall[2].lines, ["same_hole"])

	var odd := _game(_profile("odd"))
	_settle(odd)
	odd[0].events.moment_seen.emit("rolled_past", {"by": "cage"})
	_play(odd, 0.2)
	_t.eq("a moment only its owner sees needs one emit", odd[2].lines, ["rolled_past"])

	var cage := _game(_profile("cage"))
	_settle(cage)
	_t.eq("a cage hands back its line's id at once", cage[1].freed("rivet"), "let_out")
	_play(cage, 0.2)
	_t.eq("and that line is said", cage[2].lines, ["let_out"])
	_t.eq("nobody to say one, no id", cage[1].freed("tally"), "")

	var habit := _game(_profile("habit"))
	_settle(habit)
	var combat := Combat.new()
	combat.spatial_hash.near = [{"kind": "chaser"}]
	habit[0].combat = combat
	for bout_number in 3:
		habit[2].fighting = true
		_play(habit, 0.2)
		habit[0].events.enemy_struck.emit(null, "ram", 9.0)
		habit[2].fighting = false
		_play(habit, 0.2)
	_t.eq("a habit is nothing while nobody is there", habit[2].lines.filter(func(l): return l == "habit"), [])
	habit[2].fighting = true
	_play(habit, 0.2)
	_t.check("the next crew met knows it", habit[2].lines.has("habit"), str(habit[2].lines))
	# Two answers never follow each other, so a machine of another mind speaks in between.
	for again: String in ["habit.wrong", "habit.stopped"]:
		habit[2].fighting = false
		_play(habit, 60.0, 0.1)
		_tell(habit, "pack_offshift", "chaser")
		_play(habit, 60.0, 0.1)
		for bout_number: int in 3:
			_ram_bout(habit)
		habit[2].fighting = true
		_play(habit, 0.2)
		var said: Array = habit[2].lines
		var _next: bool = _t.check("the same habit again gets the next answer: " + again, said.has(again), str(said))

	var bout := _game(_profile("boss"))
	_settle(bout)
	bout[0].flow.boss = true
	bout[2].fighting = true
	bout[0].events.boss_phase_changed.emit(2, "")
	_play(bout, 0.2)
	_t.eq("a boss speaks at their turn, in the fight", bout[2].lines, ["boss_beat"])


func _tell(rig: Array, happening: String, what: String) -> void:
	var events: Object = rig[0].events
	var _told: Error = events.emit_signal(happening, what, Vector3.ZERO)


func _ram_bout(rig: Array) -> void:
	var events: Object = rig[0].events
	rig[2].fighting = true
	_play(rig, 0.2)
	var _told: Error = events.emit_signal("enemy_struck", null, "ram", 9.0)
	rig[2].fighting = false
	_play(rig, 12.0, 0.1)


static func _shipped_answers() -> Array:
	return LineRows.ROWS.filter(func(row: Dictionary) -> bool: return row["moment"] == "trick_repeated")


# The game's own lines: nobody has one for the first step, and the second must still come.
func _shipped_habit() -> void:
	var rig := _game(_profile("shipped_habit"), null, "pylon_engineer", [], 1, true)
	var combat := Combat.new()
	combat.spatial_hash.near = [{"kind": "ramp_flipper"}]
	rig[0].combat = combat
	_play(rig, 120.0, 0.1)
	for again: int in 2:
		for bout_number: int in 3:
			_ram_bout(rig)
		_play(rig, 60.0, 0.1)
		rig[2].fighting = true
		_play(rig, 2.0, 0.1)
	var said: Array = rig[2].lines
	var answer: String = _shipped_answers().filter(func(row: Dictionary) -> bool: return row["id"] == "fleet.ramp_flipper.trick_repeated.7")[0]["text"]
	var _answered: bool = _t.check("the game's own machines answer a habit met twice", said.has(answer), str(said))


func _bells() -> void:
	var rig := _game(_profile("bells"))
	_settle(rig)
	var run: Object = rig[0].ctx.run
	_tell(rig, "world_fact", "bell_passed")
	var _unrung: bool = _t.check("a bell rolled past is a bell not rung", RunFacts.happened(run, "bell_rung=false"))
	_tell(rig, "world_fact", "overtime_rung")
	var _wheel: bool = _t.check("a wheel that only sounds like it rings no bell", RunFacts.happened(run, "bell_rung=false"))
	_tell(rig, "world_fact", "bell_rung")
	var _rung: bool = _t.check("coming back to ring it counts", RunFacts.happened(run, "bell_rung"))
	_tell(rig, "world_fact", "bell_passed")
	var _kept: bool = _t.check("the next bell rolled past takes nothing back", RunFacts.happened(run, "bell_rung"))
	_tell(rig, "pack_offshift", "chaser")
	_play(rig, 0.2)
	var said: Array = rig[2].lines
	var _spoke: bool = _t.check("a machine off its shift may speak", said.has("offshift"), str(said))


func _over_runs() -> void:
	var profile := _profile("runs")
	var first := _game(profile, null, "pylon_engineer", ["first_words"])
	_play(first, 17.0, 0.1)
	_t.eq("a new run has its first words", first[2].lines, ["first_words"])
	first[0].events.rescue_completed.emit("rivet")
	first[0].events.run_ended.emit(false)

	var resumed := _game(profile, first[0].ctx.run, "pylon_engineer", ["first_words"])
	_play(resumed, 12.0, 0.1)
	_t.eq("a run taken up again has none", resumed[2].lines, [])
	_t.eq("and keeps its facts", RunFacts.of(resumed[0].ctx.run).get("freed"), ["rivet"])

	var second := _game(profile)
	_t.eq("the next run knows the last", second[1].memory.last.get("freed", []), ["rivet"])
	_play(second, 120.0, 0.1)
	_t.check("and remarks on the place it changed", second[2].lines.has("back_again"), str(second[2].lines))

	var holes := _profile("holes")
	var spot := Vector3(40.0, 0.0, -60.0)
	for i in 3:
		var doomed := _game(holes)
		doomed[1].fell(spot + Vector3(i, 0.0, 0.0), false)
		doomed[0].events.run_ended.emit(false)
	var back := _game(holes)
	_settle(back)
	back[0].player.at = spot + Vector3(80.0, 0.0, 0.0)
	_play(back, 1.0)
	_t.eq("away from the hole, nothing", back[2].lines, [])
	back[0].player.at = spot + Vector3(10.0, 0.0, 0.0)
	_play(back, 1.0)
	_t.eq("at the hole that took them three times", back[2].lines, ["same_hole"])

	var shot := _profile("shot")
	for i in 3:
		var fallen := _game(shot)
		fallen[0].player.at = spot
		fallen[0].events.player_died.emit()
		fallen[0].events.run_ended.emit(false)
	var there := _game(shot)
	_settle(there)
	there[0].player.at = spot
	_play(there, 1.0)
	_t.eq("being shot there is not a hole", there[2].lines, [])

	var knocked := _game(_profile("knocked"))
	_settle(knocked)
	knocked[0].events.moment_seen.emit("trace_seen", {"by": "knocks", "beside": "", "id": "b"})
	_play(knocked, 0.2)
	_t.eq("the knocked wall has its own line", knocked[2].lines, ["turn"])

	var nights := _profile("nights")
	var tonight := _game(nights)
	_settle(tonight)
	tonight[0].events.moment_seen.emit("present_used", {"by": "rivet"})
	_play(tonight, 0.2)
	_t.eq("an evening answers what is still open", tonight[2].lines.size(), 1)
	tonight[0].events.run_ended.emit(false)
	var same_night := _game(nights)
	_settle(same_night)
	same_night[0].events.moment_seen.emit("present_used", {"by": "rivet"})
	_play(same_night, 0.2)
	_t.eq("once, even in the next run", same_night[2].lines, [])

	var hello := _game(_profile("hello"), null, "pylon_engineer", ["first_words"])
	hello[2].said.emit("exchange")
	_play(hello, 60.0, 0.1)
	_t.eq("after a hello the first words are not said", hello[2].lines.filter(func(l): return l == "first_words"), [])


# A line the story needs, taken down by a fight before it could be read, comes again.
func _cut_off() -> void:
	var game := _game(_profile("cut"))
	_settle(game)
	game[0].events.moment_seen.emit("trace_seen", {"by": "knocks", "beside": "", "id": "b"})
	_play(game, 0.2)
	game[2].up = 0.0
	game[2].fighting = true
	_play(game, 40.0)
	_t.eq("a cut line stays away while the fight is on", game[2].lines, ["turn"])
	game[2].fighting = false
	_play(game, 5.0)
	_t.eq("and comes again in the quiet after it", game[2].lines, ["turn", "turn"])
	_play(game, 8.0)
	game[2].up = 0.0
	_play(game, 8.0)
	_t.eq("read once, it is said", game[2].lines.count("turn"), 2)
	var everyday := _game(_profile("cut_everyday"))
	_settle(everyday)
	everyday[0].events.moment_seen.emit("rolled_past", {"by": "cage"})
	_play(everyday, 0.2)
	everyday[2].up = 0.0
	_play(everyday, 8.0)
	_t.eq("an everyday line that is cut is simply gone", everyday[2].lines, ["rolled_past"])


# Sable's first lines in a new game: in order, each after what it waits for, never again.
func _opening() -> void:
	var profile := _profile("opening")
	var first := _game(profile, null, "pylon_engineer", ["opening", "first_words"])
	var told := func() -> Array: return first[2].lines.filter(func(l): return l.begins_with("open."))
	_play(first, 14.0, 0.1)
	_t.eq("nothing in the first seconds", first[2].lines, [])
	_play(first, 2.0, 0.1)
	_t.eq("rolling brings the first line", first[2].lines, ["open.0"])
	_play(first, 60.0, 0.1)
	_t.eq("a quiet stretch the second", told.call(), ["open.0", "open.1"])
	_play(first, 60.0, 0.1)
	_t.eq("the third waits for a trace", told.call(), ["open.0", "open.1"])
	var traced := _game(_profile("traced"), null, "pylon_engineer", ["opening"])
	_play(traced, 110.0, 0.1)
	traced[0].events.moment_seen.emit("trace_seen", {"by": "track", "beside": "", "id": "a"})
	_play(traced, 2.0, 0.1)
	_t.eq("a trace brings it", traced[2].lines.filter(func(l): return l.begins_with("open.")), ["open.0", "open.1", "open.2"])
	first[0].ctx.run.stage = 2
	first[0].events.stage_entered.emit(2, false)
	_play(first, 25.0, 0.1)
	_t.eq("or, in the next park, a quiet stretch", told.call(), ["open.0", "open.1", "open.2"])
	_play(first, 60.0, 0.1)
	_t.eq("then one more quiet one", told.call(), ["open.0", "open.1", "open.2", "open.3"])
	first[0].events.launched.emit(Vector3.UP)
	_play(first, 60.0, 0.1)
	_t.eq("and the last waits for a launch", told.call().size(), 5)
	first[0].events.run_ended.emit(false)
	profile.add_stat("deaths", 1)
	var second := _game(profile, null, "pylon_engineer", ["opening"])
	_play(second, 120.0, 0.1)
	_t.eq("a later run has none of it", second[2].lines.filter(func(l): return l.begins_with("open.")), [])

	# The first run ends under the first line: at once, just before the line's own end, and after it.
	var next := {0.0: ["open.0"], 1.7: ["open.0"], 2.5: []}
	for at in next:
		var early := _game(_profile("ended_early%d" % int(at * 10.0)), null, "pylon_engineer", ["opening"])
		while early[2].lines.is_empty():
			_play(early, 0.1, 0.1)
		_play(early, at, 0.1)
		early[0].events.run_ended.emit(false)
		var early_save: Profile = early[0].ctx.profile
		early_save.add_stat("deaths", 1)
		var after_it := _game(early_save, null, "pylon_engineer", ["opening"])
		_play(after_it, 60.0, 0.1)
		_t.eq("the next run brings the first line unless it was up for its whole time, %.1f s" % at,
			after_it[2].lines.slice(0, 1), next[at])

	# The crew's hello is slow to be read: the pilot's first words leave a short rest after it, whoever rode
	# before, and in a later run too while they are still owed.
	var ridden := _profile("hello_other")
	ridden.add_stat("deaths", 1)
	var again := _profile("hello_later")
	again.add_stat("deaths", 1)
	var once := LineMemory.blank()
	once.runs = 1
	once.pilot_runs = {"rivet": 1}
	again.set_memory(once)
	for start in [["a new game", _profile("hello_first"), "pylon_engineer", "open.0"], ["another pilot", ridden, "runner_gunner", "their.0"],
			["a later run", again, "runner_gunner", "their.0"]]:
		var met := _game(start[1], null, start[2], ["opening"])
		met[2].hello = 20.0
		met[2].said.emit("exchange")
		_play(met, 23.5, 0.1)
		_t.eq("%s: the first words wait after the hello is read" % start[0], met[2].lines, [])
		_play(met, 1.0, 0.1)
		_t.eq("%s: and follow it soon" % start[0], met[2].lines.slice(0, 1), [start[3]])

	# A fight takes the hello down before it can be read: it stays away, and the pilot is next.
	var broken := _game(_profile("hello_cut"), null, "runner_gunner", ["opening"])
	broken[2].hello = 40.0
	broken[2].said.emit("exchange")
	_play(broken, 20.0, 0.1)
	broken[2].cut_hello()
	broken[2].fighting = true
	_play(broken, 1.0, 0.1)
	_t.eq("a hello the fight took down is given up", broken[2].dismissed, 1)
	broken[2].fighting = false
	_play(broken, 1.0, 0.1)
	_t.eq("a cut hello has its rest", broken[2].lines, [])
	_play(broken, 1.5, 0.1)
	_t.eq("and the pilot's first words come soon after it", broken[2].lines.slice(0, 1), ["their.0"])
	var carded := _game(_profile("hello_aside"), null, "runner_gunner", ["opening"])
	carded[2].hello = 20.0
	carded[2].said.emit("exchange")
	_play(carded, 1.0, 0.1)
	carded[2].cut_hello()
	_play(carded, 1.0, 0.1)
	_t.eq("one that only gave way to a card is not", carded[2].dismissed, 0)

	# Another pilot's runs from the first quiet stretch to the last without a launch.
	var other := _game(_profile("other_opening"), null, "runner_gunner", ["opening"])
	var theirs := func() -> Array: return other[2].lines.filter(func(l): return l.begins_with("their."))
	_play(other, 17.0, 0.1)
	_t.eq("another pilot's first roll", theirs.call(), ["their.0"])
	_play(other, 300.0, 0.1)
	_t.eq("and the rest in quiet stretches, a trace or none", theirs.call(),
		["their.0", "their.1", "their.2", "their.3", "their.4"])


# Saves from before the lines had a memory, or a run had facts.
func _saves() -> void:
	var path := DIR.path_join("old.json")
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify({"schema": Profile.SCHEMA, "generation": 3, "pilots": ["tally"]}))
	var old := Profile.new(path)
	_t.check("a profile from before loads", old.load_profile() and old.has_pilot("tally") and old.memory().is_empty())
	old.set_memory({"runs": 2, "heard": {"a": 1}})
	_t.check("and saves", old.save())
	var again := Profile.new(path)
	again.load_profile()
	_t.eq("what the lines remember comes back", int(again.memory().get("runs", 0)), 2)
	var merged := Profile.merge(
		{"generation": 1, "achievements": {}, "stats": {}, "equipped": {}, "camp": {}, "memory": {"runs": 3, "heard": {"a": 3}}},
		{"generation": 2, "achievements": {}, "stats": {}, "equipped": {}, "camp": {}, "memory": {"runs": 2, "heard": {"a": 1, "b": 2}}})
	_t.check("two writers keep the later run and every hearing", merged.memory.runs == 3 and merged.memory.heard == {"a": 3, "b": 2}, str(merged.memory))

	var events := GameEvents.new()
	var run := RunState.new(events)
	run.begin(ClassDef.by_id("pylon_engineer"))
	run.stage = 1
	var doc: Dictionary = run.to_entrance_doc()
	var bare := RunState.new(events)
	_t.check("a run saved before there were facts loads", bare.from_entrance_doc(doc) and RunFacts.of(bare).is_empty())
	RunFacts.note(run, "bell_rung", true, "park_flume")
	RunFacts.bump(run, "kindness")
	RunFacts.bump(run, "kindness")
	doc = JSON.parse_string(JSON.stringify(run.to_entrance_doc()))
	if T.plant_active("--plant-no-facts"):
		doc.erase(RunFacts.KEY)
	var back := RunState.new(events)
	_t.check("a run with facts loads", back.from_entrance_doc(doc))
	_t.check("and they come back",
		RunFacts.holds(RunFacts.of(back), "bell_rung") and RunFacts.holds(RunFacts.of(back), "kindness=2")
		and RunFacts.places(back).get("bell_rung", []) == ["park_flume"], str(RunFacts.of(back)))
	events.free()
