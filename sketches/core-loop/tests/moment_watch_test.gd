extends SceneTree

const T := preload("res://tests/support/t.gd")
const Watch := preload("res://src/core/moment_watch.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const Profile := preload("res://src/core/profile.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ClassDef := preload("res://src/core/class_def.gd")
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
#   --plant-flat-near      a machine far below the ball counts as near
#   --plant-turn-deaf      a warning does not take the turn down
#   --plant-turn-fights    nor does a fight at the ball
#   --plant-turn-edge      the turn begins with a machine just outside a fight's reach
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
	var state := "stage"
	var quiet_door := false
	var quiet_s := 5.0
	var warden: Node3D

	func engaged() -> bool:
		return true

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return "boss" if boss else state

	func door_quiet() -> bool:
		return quiet_door

	func door_quiet_left() -> float:
		return quiet_s if quiet_door else 0.0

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
	var fighting := false
	var duel := false
	var danger := false
	var turn_room := true
	# Seconds the crew's hello stays up to be read.
	var hello := 0.0
	var hello_cut := false
	var dismissed := 0

	func open_for_line(_urgent: bool, _in_fight := false, _past_marks := false) -> bool:
		return true

	func open_for_first_words() -> bool:
		return true

	func open_for_turn() -> bool:
		return turn_room and up <= 0.0 and not danger

	func in_duel() -> bool:
		return duel

	func danger_due() -> bool:
		return danger

	func hush() -> void:
		up = 0.0

	func say_line(speaker: String, words: String, _urgent := false, _through_fight := false, _to_end := false) -> void:
		lines.append(words)
		up = 2.0
		said.emit("call")

	func open_for_last(_needs: float) -> bool:
		return up <= 0.0

	func give_way() -> void:
		pass

	func say_last(speaker: String, words: String) -> void:
		say_line(speaker, words)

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

	func stand_down() -> void:
		up = 0.0


class HurtLandings extends Watch:
	func _on_player_hit(_amount: float, _source: String) -> void:
		director.hit()


class CutIsSaid extends Watch:
	func _watch_reading(_delta: float) -> void:
		pass


class FlatNear extends Watch:
	func _machine_near(_within := 0.0) -> bool:
		return _game.combat != null and not _game.combat.spatial_hash.near.is_empty()


class TurnEdge extends Watch:
	func _machine_near(_within := 0.0) -> bool:
		return super()


class TurnFights extends Watch:
	func _fought_off() -> bool:
		return false


class TurnDeaf extends Watch:
	func _warned_off() -> bool:
		return false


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
	_over_runs()
	_cut_off()
	_turn()
	_look_back()
	_opening()
	_dry_warden()
	_farewells()
	_saves()
	for game in _games:
		game.events.free()
	quit(_t.verdict())


# A morning's first words, openings and the word after a long quiet come unasked, and after one of
# them another answer may have to wait its turn, so a game has their rows only when it asks.
static func _rows(unasked := []) -> Array:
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
	for who in ["sable", "cannon"]:
		rows.append({"id": "turn.here" if who == "sable" else "turn.only", "speaker": who, "moment": "turn", "text": "turn",
			"words": 1 if who == "sable" else 3, "place": "park_sinkhole", "needs": ["by_the_room"]})
	rows.append({"id": "turn.on", "speaker": "sable", "moment": "turn", "text": "turn on", "words": 2})
	rows.append({"id": "turn.any", "speaker": "rivet", "moment": "turn", "text": "turn", "words": 1})
	rows.append({"id": "evening", "speaker": "moss", "moment": "present_used", "text": "evening", "words": 1,
		"needs": ["evening>=1", "not_yet=where"]})
	rows.append({"id": "evening.again", "speaker": "moss", "moment": "present_used", "text": "evening.again", "words": 1,
		"needs": ["evening>=1", "not_yet=where"]})
	rows.append({"id": "habit", "speaker": "fleet_chaser", "moment": "trick_repeated", "text": "habit", "words": 1,
		"needs": ["move=ram", "step=notice"]})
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
func _game(profile: Profile, run_of = null, pilot := "pylon_engineer", unasked := []) -> Array:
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
		else (FlatNear if T.plant_active("--plant-flat-near")
		else (TurnDeaf if T.plant_active("--plant-turn-deaf")
		else (TurnFights if T.plant_active("--plant-turn-fights")
		else (TurnEdge if T.plant_active("--plant-turn-edge")
		else (NoFarewell if T.plant_active("--plant-no-farewell") else Watch)))))))))).new()
	root.add_child(watch)
	watch.set_physics_process(false)
	watch.setup(game, drawer, _rows(unasked))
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
	combat.spatial_hash.near = [{"kind": "chaser", "global_position": habit[0].player.at}]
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

	var bout := _game(_profile("boss"))
	_settle(bout)
	bout[0].flow.boss = true
	bout[2].fighting = true
	bout[0].events.boss_phase_changed.emit(2, "")
	_play(bout, 0.2)
	_t.eq("a boss speaks at their turn, in the fight", bout[2].lines, ["boss_beat"])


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
	var game := _game(_profile("cut"), null, "pylon_engineer", ["opening"])
	while game[2].lines.is_empty():
		_play(game, 0.1, 0.1)
	game[2].up = 0.0
	game[2].fighting = true
	_play(game, 40.0)
	_t.eq("a cut line stays away while the fight is on", game[2].lines, ["open.0"])
	game[2].fighting = false
	_play(game, 5.0)
	_t.eq("and comes again in the quiet after it", game[2].lines, ["open.0", "open.0"])
	_play(game, 8.0)
	game[2].up = 0.0
	_play(game, 8.0)
	_t.eq("read once, it is said", game[2].lines.count("open.0"), 2)
	var everyday := _game(_profile("cut_everyday"))
	_settle(everyday)
	everyday[0].events.moment_seen.emit("rolled_past", {"by": "cage"})
	_play(everyday, 0.2)
	everyday[2].up = 0.0
	_play(everyday, 8.0)
	_t.eq("an everyday line that is cut is simply gone", everyday[2].lines, ["rolled_past"])


# A game on its way to the room of the turn, or at `stage`, with everything said that a park's start brings.
func _on_the_way(name: String, pilot := "pylon_engineer", stage := 4, run_of = null) -> Array:
	var rig := _game(_profile(name) if name != "" else run_of[0].ctx.profile, run_of[0].ctx.run if run_of != null else null, pilot)
	rig[0].combat = Combat.new()
	rig[0].ctx.run.stage = stage
	rig[0].player.at = Vector3(0.0, 0.0, -320.0)
	rig[0].events.stage_entered.emit(stage, false)
	_play(rig, 60.0, 0.1)
	rig[2].lines.clear()
	return rig


# The pilot looks back a moment before the turn goes up and forward again when it has been read. A blow, a jump, a slam
# or the Warden's fight ends the look at once.
func _look_back() -> void:
	var inside := Vector3(0.0, 0.0, -20.0)
	var begun := func(name: String, delta: float) -> Array:
		var rig := _on_the_way(name)
		rig[0].player.at = inside
		for i in int(20.0 / delta):
			if rig[1].looking_back():
				break
			_play(rig, delta, delta)
		return rig
	for hz in HZ:
		var delta := 1.0 / float(hz)
		var rig: Array = begun.call("look%d" % int(hz), delta)
		_t.check("the look comes before the line at %d Hz" % int(hz), rig[1].looking_back() and rig[2].lines.is_empty())
		_play(rig, Watch.LOOK_LEAD_S * 0.8, delta)
		_t.eq("which is still to come at %d Hz" % int(hz), rig[2].lines, [])
		_play(rig, Watch.LOOK_LEAD_S * 0.4, delta)
		_t.check("then both are there at %d Hz" % int(hz), rig[1].looking_back() and rig[2].lines == ["turn"], str(rig[2].lines))
		_play(rig, Watch.READ_S + Watch.READ_WORD_S, delta)
		_t.check("and the way ahead comes with the words still up at %d Hz" % int(hz), not rig[1].looking_back() and rig[2].up > 0.0)
	var ends := {
		"a blow": func(rig): rig[0].events.player_hit.emit(1.0, "chaser"),
		"a jump": func(rig): rig[0].events.jumped.emit(false),
		"a slam": func(rig): rig[0].events.slammed.emit(Vector3.ZERO, 1.0, 1.0)}
	for what in ends:
		var rig: Array = begun.call("look_" + what, 0.05)
		_play(rig, 0.5, 0.05)
		var before: bool = rig[1].looking_back()
		ends[what].call(rig)
		var after: bool = rig[1].looking_back()
		_play(rig, 0.3, 0.05)
		_t.check("%s ends the look and not the line" % what, before and not after and not rig[1].looking_back() and rig[2].up > 0.0)
	var fought: Array = begun.call("look_fight", 0.05)
	fought[2].duel = true
	_play(fought, 5.0, 0.05)
	_t.check("a fight ends the look, and no line comes of it", not fought[1].looking_back() and fought[2].lines.is_empty())
	_t.check("nothing was heard", not fought[0].ctx.profile.memory().heard.has("turn.here"))
	fought[2].duel = false
	_play(fought, 20.0, 0.05)
	_t.eq("so it comes after the fight", fought[2].lines, ["turn"])


# The turn is said in the room or after it, with nothing near, until it was read once in the run.
func _turn() -> void:
	var inside := Vector3(0.0, 0.0, -20.0)
	var beyond := Vector3(200.0, 0.0, 80.0)
	for hz in HZ:
		var delta := 1.0 / float(hz)
		var rig := _on_the_way("turn%d" % int(hz))
		_t.eq("nothing on the way there at %d Hz" % int(hz), rig[2].lines, [])
		rig[0].player.at = inside
		rig[0].combat.spatial_hash.near = [{"kind": "chaser", "global_position": inside}]
		_play(rig, 20.0, delta)
		_t.eq("nor with a machine near at %d Hz" % int(hz), rig[2].lines, [])
		# The screen goes on calling it a fight, and one is left far down in a pit.
		rig[2].fighting = true
		rig[0].combat.spatial_hash.near = [{"kind": "pit_jaw", "global_position": inside + Vector3.DOWN * 68.0}]
		_play(rig, Watch.TURN_ALONE_S * 0.5, delta)
		_t.eq("nor as soon as it is gone at %d Hz" % int(hz), rig[2].lines, [])
		_play(rig, Watch.TURN_ALONE_S, delta)
		_t.eq("but in the quiet after it at %d Hz" % int(hz), rig[2].lines, ["turn"])
		rig[2].up = 0.0
		rig[0].combat.spatial_hash.near = [{"kind": "chaser", "global_position": inside}]
		_play(rig, 20.0, delta)
		_t.eq("taken down unread, it waits for the machines at %d Hz" % int(hz), rig[2].lines, ["turn"])
		rig[0].combat.spatial_hash.near = []
		rig[0].player.at = beyond
		_play(rig, 8.0, delta)
		_t.eq("and comes again just past the room at %d Hz" % int(hz), rig[2].lines, ["turn", "turn"])
		_play(rig, 120.0, 0.1)
		_t.eq("once it was read, no more at %d Hz" % int(hz), rig[2].lines, ["turn", "turn"])
		_t.check("nor is it asked for any more at %d Hz" % int(hz), not rig[1].director.is_waiting("turn"))

	var ended := _on_the_way("turn_kept")
	ended[0].player.at = inside
	_play(ended, 5.0, 0.1)
	var goes_on := _on_the_way("", "pylon_engineer", 4, ended)
	goes_on[0].player.at = inside
	_play(goes_on, 60.0, 0.1)
	_t.eq("a run that is continued does not say it twice", ended[2].lines + goes_on[2].lines, ["turn"])

	var broken := _on_the_way("turn_broken")
	broken[0].player.at = inside
	while broken[2].lines.is_empty():
		_play(broken, 0.1, 0.1)
	var resumed := _on_the_way("", "pylon_engineer", 4, broken)
	resumed[0].player.at = beyond
	_play(resumed, 60.0, 0.1)
	_t.eq("left before it was read, it comes in the run that is continued, past the room in other words", resumed[2].lines, ["turn on"])

	_turn_far_off(inside, beyond)
	_turn_fought(inside)
	_turn_warned(inside)

	var missed := _on_the_way("turn_missed", "runner_gunner")
	missed[0].player.at = inside
	missed[2].duel = true
	_play(missed, 60.0, 0.1)
	missed[2].duel = false
	missed[0].flow.boss = true
	_play(missed, 30.0, 0.1)
	_t.eq("a boss's ground is no place for it", missed[2].lines, [])
	missed[0].flow.boss = false
	missed[0].ctx.run.stage = 5
	missed[0].events.stage_entered.emit(5, false)
	_play(missed, 40.0, 0.1)
	_t.eq("the next park has it, in words that fit any park", missed[2].lines, ["turn"])

	# Hunted through the last two parks: the way from the last Warden to the first blow of the last boss is the last
	# chance. The screen goes on calling it a fight for a while after the last machine.
	for state in ["stage", "gates", "launch", "boss"]:
		var hunted := _on_the_way("turn_hunted_" + state, "runner_gunner")
		var near: Array = [{"kind": "chaser", "global_position": hunted[0].player.at}]
		hunted[0].combat.spatial_hash.near = near
		hunted[2].fighting = true
		for stage in [5, 6]:
			hunted[0].ctx.run.stage = stage
			hunted[0].events.stage_entered.emit(stage, false)
			_play(hunted, 30.0, 0.1)
		hunted[0].flow.state = state
		_play(hunted, 10.0, 0.1)
		var out: bool = state in ["gates", "launch"]
		_t.eq("not in a fight, state %s" % state, hunted[2].lines, [])
		hunted[0].combat.spatial_hash.near = []
		hunted[0].flow.quiet_door = true
		_play(hunted, 1.0, 0.1)
		_t.eq("with the last machine gone, only on the way out, state %s" % state, hunted[2].lines, [] if state == "stage" else ["turn"])
		if out:
			hunted[0].combat.spatial_hash.near = near
			_play(hunted, 10.0, 0.1)
			hunted[0].combat.spatial_hash.near = []
			_play(hunted, 10.0, 0.1)
			_t.eq("a new fight leaves it standing, state %s" % state, hunted[2].lines, ["turn"])
	var short := _on_the_way("turn_short", "runner_gunner")
	short[2].duel = true
	short[0].ctx.run.stage = 6
	short[0].events.stage_entered.emit(6, false)
	_play(short, 30.0, 0.1)
	short[0].flow.state = "boss"
	short[0].flow.quiet_door = true
	short[0].flow.quiet_s = 0.5
	_play(short, 3.0, 0.1)
	_t.eq("not begun where the last boss strikes before it is read", short[2].lines, [])
	_t.check("and still owed", not short[0].ctx.profile.memory().heard.has("turn.any"))
	# The last boss's own fight, in a pause between two blows.
	var facing := _on_the_way("turn_facing", "runner_gunner")
	facing[2].duel = true
	facing[0].ctx.run.stage = 6
	facing[0].events.stage_entered.emit(6, false)
	facing[0].flow.state = "boss"
	_play(facing, 5.0, 0.1)
	facing[2].duel = false
	_play(facing, 30.0, 0.1)
	_t.eq("nor in a pause of the last boss's fight", facing[2].lines, [])
	_t.check("nor does it stand in line before the boss's words", not facing[1].director.is_waiting("turn"))
	var bound := _on_the_way("turn_bound", "remembered_cannon", 5)
	_play(bound, 60.0, 0.1)
	_t.eq("words about the room stay there", bound[2].lines, [])
	var other := _on_the_way("turn_elsewhere", "runner_gunner", 3)
	other[0].player.at = inside
	_play(other, 60.0, 0.1)
	_t.eq("the same spot in the park before is only a spot", other[2].lines, [])


# The room's own words belong within near_m of it, or after_s after it. Then others are said, or none, and never late.
func _turn_far_off(inside: Vector3, beyond: Vector3) -> void:
	var edge := inside + Vector3.RIGHT * (Watch.MomentRows.TURN.near_m - 1.0)
	for spot in [["at the edge", edge, 60.0, ["turn"], ["turn"]], ["just past it", beyond, 10.0, ["turn"], ["turn"]],
			["long past it", beyond, 30.0, ["turn on"], []]]:
		for who in ["pylon_engineer", "remembered_cannon"]:
			var rig := _on_the_way("turn_far_%s_%s" % [spot[0], who], who)
			rig[2].turn_room = false
			rig[0].player.at = inside
			_play(rig, 5.0, 0.1)
			rig[0].player.at = spot[1]
			_play(rig, spot[2], 0.1)
			rig[2].turn_room = true
			_play(rig, 3.0, 0.1)
			_t.eq("%s, %s" % [spot[0], who], rig[2].lines, spot[3] if who == "pylon_engineer" else spot[4])
	var cut := _on_the_way("turn_cut_far")
	cut[0].player.at = inside
	while cut[2].lines.is_empty():
		_play(cut, 0.1, 0.1)
	cut[2].up = 0.0
	cut[0].player.at = beyond
	cut[2].turn_room = false
	_play(cut, 30.0, 0.1)
	cut[2].turn_room = true
	_play(cut, 30.0, 0.1)
	_t.eq("taken down unread and long past the room, it comes in other words", cut[2].lines, ["turn", "turn on"])


# A fight that begins at the ball takes it down, height counted, and it comes back after it, however often. One far
# below or above the ball, or a machine near without a fight, does not.
func _turn_fought(inside: Vector3) -> void:
	for case in [["a machine at the ball", Vector3(29.0, 0.0, 0.0), true, false, true], ["one just too far", Vector3(31.0, 0.0, 0.0), true, false, false],
			["one far below", Vector3.DOWN * 60.0, true, false, false], ["one far above", Vector3.UP * 60.0, true, false, false],
			["one that does not fight", Vector3(10.0, 0.0, 0.0), false, false, false], ["a Warden's fight", Vector3(200.0, 0.0, 0.0), true, true, true]]:
		var rig := _on_the_way("turn_fought_" + String(case[0]).md5_text().left(8), "remembered_cannon")
		rig[0].player.at = inside
		var goes: bool = case[4]
		for time in 3 if goes else 1:
			for i in 300:
				if rig[2].up > 0.0:
					break
				_play(rig, 0.1, 0.1)
			_play(rig, 0.3, 0.1)
			rig[2].fighting = case[2]
			rig[2].duel = case[3]
			rig[0].combat.spatial_hash.near = [{"kind": "chaser", "global_position": inside + case[1]}]
			_play(rig, 0.2, 0.1)
			_t.check("%s %s, time %d" % [case[0], "takes it down" if goes else "leaves it up", time + 1],
				(rig[2].up <= 0.0) == goes and rig[1].director.said_now("turn") != goes, "up %.1f, said %s" % [rig[2].up, rig[2].lines])
			_play(rig, 5.0, 0.1)
			rig[2].fighting = false
			rig[2].duel = false
			rig[0].combat.spatial_hash.near = []
		_play(rig, 60.0, 0.1)
		_t.eq("%s: %s" % [case[0], "it comes back until it was read" if goes else "said once"], rig[2].lines, ["turn", "turn", "turn", "turn"] if goes else ["turn"])
	# A machine that hangs about at the edge of the fight does not make it come and go.
	var edge := _on_the_way("turn_edge", "remembered_cannon")
	edge[0].player.at = inside
	edge[2].fighting = true
	var at := func(metres: float) -> void:
		edge[0].combat.spatial_hash.near = [{"kind": "chaser", "global_position": inside + Vector3(metres, 0.0, 0.0)}]
	for i in 60:
		at.call(29.0 if i % 2 == 0 else 33.0)
		_play(edge, 5.0, 0.1)
	_t.eq("a machine at the edge of the fight: it does not begin", edge[2].lines, [])
	at.call(41.0)
	for i in 300:
		if edge[2].up > 0.0:
			break
		_play(edge, 0.1, 0.1)
	at.call(33.0)
	_play(edge, 60.0, 0.1)
	_t.eq("with the machine off it does, and stands when that comes back to the edge", edge[2].lines, ["turn"])


# A warning about a danger that is there now goes before it. It was not heard then, and comes back once.
func _turn_warned(inside: Vector3) -> void:
	var up := func(rig: Array) -> void:
		for i in 300:
			if rig[2].up > 0.0:
				return
			_play(rig, 0.1, 0.1)
	var hull := _on_the_way("turn_warned_hull", "remembered_cannon")
	hull[0].player.at = inside
	up.call(hull)
	hull[0].ctx.run.hp = hull[0].ctx.run.max_hp * 0.1
	hull[0].events.player_hit.emit(1.0, "chaser")
	_play(hull, 0.8, 0.1)
	_t.eq("it stands in the breath after a blow", hull[2].lines, ["turn"])
	_play(hull, 0.7, 0.1)
	_t.eq("the hull's warning takes its place", hull[2].lines, ["turn", "low_health"])
	_t.check("and it was not heard", not hull[1].director.said_now("turn"))
	_play(hull, 30.0, 0.1)
	_t.eq("it comes back", hull[2].lines, ["turn", "low_health", "turn"])
	var warden := _on_the_way("turn_warned_warden", "remembered_cannon")
	warden[0].player.at = inside
	for time in 2:
		up.call(warden)
		_play(warden, 0.3, 0.1)
		warden[2].danger = true
		_play(warden, 0.2, 0.1)
		_t.check("a Warden's call takes it down, time %d" % (time + 1), warden[2].up <= 0.0 and not warden[1].director.said_now("turn"))
		warden[2].danger = false
	_play(warden, 60.0, 0.1)
	_t.eq("and it came back only once", warden[2].lines, ["turn", "turn"])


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
