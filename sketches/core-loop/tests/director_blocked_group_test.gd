extends SceneTree

# Run: godot --headless --path sketches/core-loop --script res://tests/director_blocked_group_test.gd
# A group of which nobody may come, by a broken camp or the limit on big machines, must not be waited for: another comes.
# With nothing blocked the groups of a seed are the ones they always were. A director on a park's map, no game.
# guards: src/world/director.gd _authored_arrival _draw_authored

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const BALL := Vector2(0.0, 300.0)
const SECONDS := 120
# Taken from the director as it was before a blocked group could be passed over.
const AS_EVER := "brutes runners elite camp runners camp runners brutes runners brutes camp brutes camp brutes camp runners camp brutes runners camp brutes camp brutes camp"

var _t := T.new("director_blocked_group_test")


func _initialize() -> void:
	var camp := _director()
	var _broken := camp.break_home("ledge_lobbers")
	_comes_on("a broken camp", "camp", camp)

	var thin := _director()
	thin.authored[0]["kinds"] = ["lobber", "chaser"]
	var _half := thin.break_home("ledge_lobbers")
	_comes_on("a camp that leaves one machine of a group", "camp", thin)

	var limit := _director()
	limit.crowd = {"large": ["plated_brute"], "large_max": 1}
	limit.large_near = 1
	_comes_on("the limit on big machines", "brutes", limit)

	var free := _director()
	free.elite = {"id": "elite", "kinds": ["plated_brute", "hooker"]}
	free.elite_arrival = 3
	var _c := _t.eq("nothing blocked: the same groups in the same order", " ".join(_play(free)), AS_EVER)
	quit(_t.verdict())


func _director() -> Director:
	var director := Director.new(11)
	director.use_row(ParkDefs.DEFS[0])
	director.rhythm = null
	director.play_rect = Rect2(-800.0, -800.0, 1600.0, 1600.0)
	director.authored = [{"id": "camp", "kinds": ["lobber", "lobber"]}, {"id": "brutes", "kinds": ["plated_brute", "plated_brute"]}, {"id": "runners", "kinds": ["chaser", "chaser"]}]
	director.elite = {}
	director.elite_arrival = 0
	return director


func _comes_on(why: String, blocked: String, director: Director) -> void:
	var came := _play(director)
	var _a := _t.check("%s holds up no other group" % why, came.size() >= 12 and not came.has(blocked), " ".join(came))


# The ids of the groups that come in two minutes in which nobody stays near the ball.
func _play(director: Director) -> PackedStringArray:
	for _i in SECONDS * 10:
		var _landed: Variant = director.advance(0.1, 0, BALL, Vector2(0.0, 20.0), Vector2(0.0, 1.0))
	return PackedStringArray(director.packs.map(func(pack: Dictionary) -> String: return pack["id"]))
