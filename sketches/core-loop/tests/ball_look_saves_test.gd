extends SceneTree

# A run kept with the hand-built balls on goes on with them off, and the other way round: nothing of the run changes,
# and the pilot sits in the ball that is on now. Each run lives in a folder of this test.
# With --plant-lost-file the kept run is gone, which must turn this red. --only=<pilot> runs one pilot's part.

const ContinuedRun := preload("res://tests/support/continued_run.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const OLD := "cutaway"


class Kept extends ContinuedRun:
	var look := ""

	func boot():
		super()
		game.tuning.set_option(Tuning.BALL_LOOK_KEY, look)
		# The pilot who waits in a new game was dressed before the look was set. Another one takes the seat, so that
		# whoever comes next is dressed anew.
		var other: Resource = ClassDef.by_id("line_splicer")
		game.run.class_def = other
		game.player.fit_class(other)
		game.player.tree.reset(other.id)
		return game


var _t := T.new("ball_look_saves_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	var pilots: Array = CraftBall.KITS.keys().filter(func(id): return only in ["", String(id)])
	_t.check("there is a pilot to try", not pilots.is_empty())
	for pilot: String in pilots:
		for looks in [[CraftBall.LOOK, OLD], [OLD, CraftBall.LOOK]]:
			await _goes_on(pilot, looks[0], looks[1])
	quit(_t.verdict())


func _goes_on(pilot: String, before: String, after: String) -> void:
	var who := "%s, kept with %s, goes on with %s" % [pilot, before, after]
	var kept := Kept.new(self, "ball-look-saves")
	kept.look = before
	await kept.start(1, _place(pilot))
	_t.eq("%s: the run has begun with that pilot" % who, String(kept.game.run.class_def.id), pilot)
	kept.game.player.tree.restore_turns(CraftTurns.rows(pilot).map(func(row): return row["pair"][0]["id"]))
	await kept.ticks(4)
	_t.eq("%s: it sits in its ball" % who, await _hand_built(kept), before == CraftBall.LOOK)
	kept.game.flow.keep_now()
	var was := kept.held()
	kept.look = after
	_t.check("%s: it goes on" % who, await kept.again())
	await kept.built()
	_t.eq("%s: nothing of the run changed" % who, ContinuedRun.difference(was, kept.held()), "")
	_t.eq("%s: it sits in the ball that is on now" % who, await _hand_built(kept), after == CraftBall.LOOK)
	kept.close()


func _place(pilot: String) -> int:
	return ClassDef.all().map(func(def): return String(def.id)).find(pilot)


func _hand_built(kept: Kept) -> bool:
	for i in 60:
		await process_frame
	return kept.game.presentation.hero_assets.shell_of(kept.game.player).pod.has_node(CraftBall.NODE_NAME)
