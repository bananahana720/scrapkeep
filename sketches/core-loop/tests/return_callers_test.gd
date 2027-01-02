extends SceneTree
# guards: src/movement/player_ball.gd bring_back reset_to
# guards: src/boss/hazard.gd will_burn
# guards: src/boss/waking_floors.gd broom_due

# What needs no running game of a ball that is taken back (return_shelter_test has the rest).
#   callers  PlayerBall.reset_to only places a ball, and one that is taken back goes through bring_back. So the places that
#            call reset_to are listed here. A new one is either an arrival, and is added, or a way back, and calls bring_back;
#   marks    a flat mark burns a ball that lies on it, and no ball beside it or above it;
#   broom    how long until the broom of the Waking is at a place.

const Floors := preload("res://src/boss/waking_floors.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const SafeReturn := preload("res://src/boss/safe_return.gd")
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SRC := "res://src"
const DEV := "res://src/dev"
const PLACERS := [
	"src/boss/boss.gd _place_ball",
	"src/boss/colossal_boss.gd _place_ball",
	"src/boss/waking.gd _place_ball",
	"src/core/flow.gd _place_ball",
	"src/game.gd _park_on_title_ground",
	"src/movement/player_ball.gd bring_back",
	"src/movement/player_ball.gd setup",
	"src/presentation/great_boss.gd _place_ball",
	"src/ui/next_morning.gd _roll",
	"src/world/camp_hub.gd _place_ball",
	"src/world/camp_hub.gd leave_walk",
	"src/world/victory_lap.gd _place",
]

var t := T.new("return_callers_test")


func _initialize() -> void:
	_callers()
	_flat_mark()
	_broom()
	quit(t.verdict())


func _check(label: String, ok: bool, detail := "") -> void:
	var _passed := t.check(label, ok, detail)


func _callers() -> void:
	var found: Array[String] = []
	_read(SRC, found)
	found.sort()
	var more := found.filter(func(one: String) -> bool: return one not in PLACERS or found.count(one) > 1)
	var gone := PLACERS.filter(func(one: String) -> bool: return one not in found)
	_check("only arrivals place the ball with reset_to, every way back calls bring_back", more.is_empty(), "new: %s" % [more])
	_check("the list names no place that is gone", gone.is_empty(), "gone: %s" % [gone])


func _read(folder: String, found: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(folder):
		if folder.path_join(sub) != DEV:
			_read(folder.path_join(sub), found)
	var names := RegEx.create_from_string("\\breset_to\\b")
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "gd":
			continue
		var path := folder.path_join(file)
		var within := ""
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.begins_with("func ") or line.begins_with("static func "):
				within = line.get_slice("func ", 1).get_slice("(", 0)
			elif names.search(line.get_slice("#", 0)) != null:
				found.append("%s %s" % [path.trim_prefix("res://"), within])


# A strip as the broom lays it: no height at all.
func _flat_mark() -> void:
	var strip := Hazard.new()
	strip.commit_sector("strip", Hazard.Threat.Type.WAVE, Vector3.ZERO, Vector2(Floors.BROOM_IN, Floors.BROOM_OUT), 0.0, 1.0, 0.0, 1.0, 1.0)
	var on := Vector3(cos(0.5), 0.0, sin(0.5)) * Floors.RING
	var clear := []
	for up: float in [0.0, 0.02, Tuning.RADIUS]:
		if SafeReturn.clear_of([strip], on + Vector3.UP * up):
			clear.append(up)
	_check("a flat mark burns a ball that lies on it", clear.is_empty(), "clear at %s m up" % [clear])
	_check("and none beside it or high above it", SafeReturn.clear_of([strip], -on + Vector3.UP) and SafeReturn.clear_of([strip], on + Vector3.UP * 4.0))
	strip.free()


func _broom() -> void:
	var floors := Floors.new()
	floors.descend(2)
	var ahead := func(seconds: float, far: float) -> Vector3: return Vector3.BACK.rotated(Vector3.UP, floors.broom + floors.broom_rate() * seconds) * far
	floors.age = Floors.BROOM_START * 0.5
	_check("the broom: none comes before it sweeps", floors.broom_due(ahead.call(0.5, Floors.RING)) == INF)
	floors.age = Floors.BROOM_START + 1.0
	for way: float in [1.0, -1.0]:
		floors.direction = way
		for seconds: float in [0.5, 1.4, 3.0]:
			var _near := t.near("the broom: %.1f s ahead, turning %+.0f" % [seconds, way], floors.broom_due(ahead.call(seconds, Floors.RING)), seconds, 0.01)
		var _under := t.eq("the broom: under it, turning %+.0f" % way, floors.broom_due(ahead.call(-0.05, Floors.RING)), 0.0)
	_check("the broom: none comes inside or outside its reach", floors.broom_due(ahead.call(0.5, 2.0)) == INF and floors.broom_due(ahead.call(0.5, 31.0)) == INF)
