extends SceneTree

const T := preload("res://tests/support/t.gd")
const FightWatch := preload("res://src/core/fight_watch.gd")
const Director := preload("res://src/core/line_director.gd")

# When a fight is over (fight_watch.gd), and what the chooser does with the word.
#
#   --plant-any-scrap     one small machine makes a fight
#   --plant-says-again    a line about a fight that was cut off comes later

const HZ := [60.0, 90.0, 120.0]

var _t := T.new("fight_watch_test")


class Foe extends Node3D:
	var down := false

	func is_dead() -> bool:
		return down


class AnyScrap extends FightWatch:
	func fell(kind: String, move: String, around: Array) -> void:
		super(kind, move, around)
		big()


class SaysAgain extends Director:
	func cut() -> void:
		var last := _last.duplicate()
		super()
		if not last.is_empty() and _again.is_empty():
			_again.append({"row": last.row, "moment": last.moment})


func _initialize() -> void:
	await process_frame
	for hz in HZ:
		_over(hz)
	_kinds_of_fight()
	_chooser()
	quit(_t.verdict())


func _watch() -> FightWatch:
	return AnyScrap.new() if T.plant_active("--plant-any-scrap") else FightWatch.new()


func _foe(at: Vector3) -> Foe:
	var foe := Foe.new()
	root.add_child(foe)
	foe.position = at
	return foe


# Every detail handed over in `seconds`, with the time it came.
func _play(watch: FightWatch, seconds: float, delta: float) -> Array:
	var out: Array = []
	for i in int(round(seconds / delta)):
		var over := watch.step(delta, Vector3.ZERO)
		if not over.is_empty():
			over.at = (i + 1) * delta
			out.append(over)
	return out


func _over(hz: float) -> void:
	var delta := 1.0 / hz
	var watch := _watch()
	watch.fell("chaser", "ram", [])
	watch.fell("chaser", "ram", [])
	_t.eq("two small ones are no fight at %d Hz" % int(hz), _play(watch, 10.0, delta).size(), 0)
	var last := _foe(Vector3(4.0, 0.0, 0.0))
	watch.struck(last)
	for i in 3:
		watch.fell("chaser", "ram", [last])
	_t.eq("not over while one in it stands near at %d Hz" % int(hz), _play(watch, 3.0, delta).size(), 0)
	last.down = true
	watch.fell("chaser", "ram", [last])
	var said := _play(watch, 3.0, delta)
	_t.eq("over once when the last one falls at %d Hz" % int(hz), said.size(), 1)
	_t.check("a second after it at %d Hz" % int(hz), said.size() == 1 and absf(said[0].at - 1.0) <= 2.0 * delta, str(said))
	_t.eq("and it counts them at %d Hz" % int(hz), said[0].count if said.size() == 1 else 0, 4)
	last.free()
	var fled := _foe(Vector3(FightWatch.NEAR_M + 5.0, 0.0, 0.0))
	watch.struck(fled)
	for i in 3:
		watch.fell("chaser", "ram", [])
	_t.eq("one that is far off holds nothing up at %d Hz" % int(hz), _play(watch, 2.0, delta).size(), 1)
	fled.free()


func _kinds_of_fight() -> void:
	var delta := 1.0 / 60.0
	var one := func(watch: FightWatch, kind: String, move: String) -> Dictionary:
		watch.fell(kind, move, [])
		var said := _play(watch, 2.0, delta)
		return said[0] if said.size() == 1 else {}
	var watch := _watch()
	var clean: Dictionary = one.call(watch, "rogue_crane", "hook")
	_t.eq("one big one is a fight", [clean.get("untouched"), clean.get("hook"), clean.get("slam")], [true, true, false])
	watch.blow(0.1)
	var scratched: Dictionary = one.call(watch, "warden", "slam")
	_t.eq("a blow taken is told", [scratched.get("hit"), scratched.get("untouched"), scratched.get("hit_hard"), scratched.get("slam")],
		[true, false, false, true])
	watch.blow(FightWatch.HARD_SHARE)
	var hard: Dictionary = one.call(watch, "rogue_skip", "ram")
	_t.eq("and a hard one", [hard.get("hit_hard"), hard.get("move")], [true, "ram"])
	# In a run every blow is twice its row, and so is what counts as a hard one.
	ChallengeDials.set_rung({"pilot.hurt_mult": 2.0})
	watch.blow(FightWatch.HARD_SHARE)
	var usual: Dictionary = one.call(watch, "rogue_skip", "ram")
	watch.blow(2.0 * FightWatch.HARD_SHARE)
	var harder: Dictionary = one.call(watch, "rogue_skip", "ram")
	var _told := _t.eq("at double size only a blow twice as big is a hard one", [usual.get("hit_hard"), harder.get("hit_hard")], [false, true])
	ChallengeDials.set_rung({})
	watch.blow(0.5)
	_play(watch, FightWatch.LULL_S + 1.0, delta)
	_t.eq("a blow long before is another fight's", one.call(watch, "rogue_tender", "ram").get("untouched"), true)
	watch.fell("rogue_crane", "slam", [])
	watch.last_move("hook")
	var late := _play(watch, 2.0, delta)
	_t.eq("a hook known after the fall still counts", late[0].hook if late.size() == 1 else false, true)


func _chooser() -> void:
	var rows := [
		{"id": "any", "speaker": "moss", "moment": "fight_over", "text": "Done.", "words": 1},
		{"id": "clean", "speaker": "moss", "moment": "fight_over", "text": "Clean.", "words": 1, "needs": ["untouched"]},
		{"id": "hooked", "speaker": "moss", "moment": "fight_over", "text": "Hooked.", "words": 1, "needs": ["hook"]},
		{"id": "other", "speaker": "moss", "moment": "fight_over", "text": "Quiet.", "words": 1},
		{"id": "last", "speaker": "moss", "moment": "fight_over", "text": "Again.", "words": 1},
		{"id": "aside", "speaker": "moss", "moment": "quiet_long", "text": "Nice out.", "words": 2},
		{"id": "aside2", "speaker": "moss", "moment": "quiet_long", "text": "Still nice.", "words": 2},
	]
	var director: Director = SaysAgain.new(rows) if T.plant_active("--plant-says-again") else Director.new(rows)
	director.start_run(7, 1, {})
	var after := {"free": false, "free_fight": false, "free_urgent": false, "free_marks": true, "speaking": false,
		"fighting": true, "aloft": false, "act": 1, "pilot": "sable", "boss": "", "crew": "", "place": "park_dam", "facts": {}}
	var play := func(seconds: float) -> Array:
		var said: Array = []
		for i in int(round(seconds / 0.1)):
			var row := director.step(0.1, after)
			if not row.is_empty():
				said.append(row.id)
		return said
	# Two answers never follow each other: something said of its own accord goes between.
	var aside := func() -> void:
		director.notice("quiet_long")
		director.step(0.1, after.merged({"free": true, "fighting": false}, true))
		play.call(46.0)
	play.call(11.0)
	director.notice("fight_over", {"untouched": true, "hook": false})
	_t.eq("a special line that fits is preferred, past marks and more coming", play.call(0.2), ["clean"])
	play.call(60.0)
	director.notice("fight_over", {"untouched": false, "hook": true})
	_t.eq("not twice in 75 seconds", play.call(3.0), [])
	aside.call()
	director.notice("fight_over", {"untouched": false, "hook": true})
	_t.eq("and then the hook line", play.call(0.2), ["hooked"])
	director.cut()
	_t.eq("one cut off is not said late", play.call(60.0), [])
	play.call(30.0)
	aside.call()
	director.notice("fight_over", {"untouched": false, "hook": false})
	var said: Array = play.call(0.2)
	_t.check("and a special line stays out when its case is not there",
		said.size() == 1 and said[0] in ["any", "other", "last"], str(said))
