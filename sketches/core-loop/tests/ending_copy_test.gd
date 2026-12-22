# smoke: solo (builds the whole ending)
extends SceneTree

# Rule (src/ui/ending_sequence.gd, unit ST3): world k's picture shows world k's two ENDING lines
# in order; no words stand under the supper, but the table still turns to what each closing line is
# about, and to the empty place when nobody was brought home. Every ENDING line is at most 14 words.
# ending_pictures_test owns what each picture shows.

const Game := preload("res://src/game.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Sequence := preload("res://src/ui/ending_sequence.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")

const MAX_WORDS := 14
# Each world's first line names what that world's win left behind.
const ANCHORS := {1: "Brindle", 2: "Waking", 3: "Mind"}

var _t := T.new("ending_copy_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_copy_table()
	# Every closing line has someone to be about only for a run that brought Tally home.
	await _ending_of(["isles"], Worlds.ENDING.close_to)
	await _ending_of([], [Worlds.ENDING.close_to[0], Worlds.ENDING.empty_to])
	quit(_t.verdict())


func _ending_of(freed: Array, looked_at: Array) -> void:
	await _boot()
	await _frames(2)
	_game.flow.enter_stage(StageDefs.COUNT, Vector3.ZERO, false)
	await _frames(2)
	_t.check("fixture has no Dig geometry", not _game.ctx.terrain.is_built(StageDefs.first_of(2)))
	_game.run.extra[_game.run.FREED_KEY] = freed
	_force_win()
	var seq = _game.screens.ending_sequence
	if _t.check("ending sequence starts", is_instance_valid(seq) and seq.active):
		seq.set_process(false)
		_play_copy(seq, looked_at)
		seq.skip()
	_game.free()


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "default"
	root.add_child(_game)
	await _frames(5)
	_game.bot_driven = false
	_game.ctx.calm = true
	# The fly-over is the ending when the crater lap cannot place (flow._begin_ending); victory_lap_test owns the lap.
	_game.flow.victory_lap = false
	_game.flow.press_start()
	_game.flow.choose_class(1)


func _copy_table() -> void:
	var lines: Array = []
	for world in Worlds.ROWS:
		var rows: Array = Worlds.ENDING.log[int(world.id)]
		_t.eq("world %d has two lines" % int(world.id), rows.size(), 2)
		_t.check("ST3-1 world %d's first line is about its own world" % int(world.id), String(rows[0]).contains(ANCHORS[int(world.id)]), String(rows[0]))
		lines.append_array(rows)
	lines.append_array(Worlds.ENDING.close)
	lines.append(Worlds.ENDING.sign)
	_t.eq("close has two lines", Worlds.ENDING.close.size(), 2)
	_t.eq("each closing line says who it is about", Worlds.ENDING.close_about.size(), Worlds.ENDING.close.size())
	_t.eq("with Tally home both closing lines play", Worlds.ending_close(["tally"]), Worlds.ENDING.close)
	_t.eq("without Tally the Tally line stays unsaid", Worlds.ending_close(["runner_gunner"]), [Worlds.ENDING.close[0]])
	_t.eq("with nobody home no further words come", Worlds.ending_close([]), [Worlds.ENDING.close[0]])
	_t.eq("and the table still looks at the empty place", Worlds.ending_close_to([], 1), Worlds.ENDING.empty_to)
	var longest := 0
	var fragment := false
	for line in lines:
		longest = maxi(longest, String(line).split(" ", false).size())
		fragment = fragment or String(line).to_lower().contains("fragment")
	_t.check("every ENDING line is at most %d words" % MAX_WORDS, longest <= MAX_WORDS, "longest %d" % longest)
	_t.check("no ENDING line says fragment", not fragment)
	_t.eq("no ENDING line repeats", _unique(lines).size(), lines.size())


func _play_copy(seq, looked_at: Array) -> void:
	var seen: Array = []
	var under_supper: Array = []
	var looks: Array = []
	var step := 0.25
	var t := 0.0
	var phase_seen: Array = []
	while t < Sequence.TOTAL_SECONDS - 0.5:
		t += step
		seq.advance(t - seq.elapsed)
		if not phase_seen.has(seq.phase):
			phase_seen.append(seq.phase)
		var spoken: bool = seq._copy.visible and seq._copy.text != ""
		if seq.phase in ["credits", "supper"]:
			if spoken:
				under_supper.append(seq._copy.text)
			var look: String = seq.supper.heeding()
			if look != "" and not _tail_is(looks, look):
				looks.append(look)
		elif seq.phase != "flyover" and spoken and not _tail_is(seen, seq._copy.text):
			seen.append(seq._copy.text)
	var want: Array = []
	for world in Worlds.ROWS:
		want.append_array(Worlds.ENDING.log[int(world.id)])
	_t.eq("ST3-1 copy plays each world's rows once each", seen, want)
	_t.check("no words stand under the supper", under_supper.is_empty(), str(under_supper.slice(0, 1)))
	_t.eq("the table turns to what each closing line is about", looks, looked_at)
	_t.eq("phases run fly-over, copy, credits, supper", phase_seen, ["flyover", "copy", "credits", "supper"])


func _tail_is(seen: Array, text: String) -> bool:
	return not seen.is_empty() and seen[-1] == text


func _unique(lines: Array) -> Array:
	var out: Array = []
	for line in lines:
		if not out.has(line):
			out.append(line)
	return out


func _force_win() -> void:
	_game.flow._set_state(_game.flow.BOSS)
	_game.events.boss_defeated.emit()
	_game.flow.physics_step(_game.flow.VICTORY_SECONDS + _game.flow.victory_veil + _game.flow.WIN_TELL_CAP + 0.01)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
