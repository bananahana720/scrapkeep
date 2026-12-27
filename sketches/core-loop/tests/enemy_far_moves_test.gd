extends SceneTree
# smoke: fixed-fps=60 timeout=120s
# Enemy.OWN_FAR_MOVES names exactly the scripts that move a far body in their own way. The chaser, the counter
# and the plated brute have a _move too, but only for a body near the ball.
# PLANT --plant-forgets-one -> [burrower.gd is listed exactly when it moves its own way]

const Enemy := preload("res://src/combat/enemy.gd")
const T := preload("res://tests/support/t.gd")
const MOVES := ["_move", "_move_body", "_move_distant"]
const NEAR_ONLY := ["res://src/combat/chaser.gd", "res://src/combat/counter.gd", "res://src/combat/plated_brute.gd"]
const ENEMY := "res://src/combat/enemy.gd"

var _t := T.new("enemy_far_moves_test")


func _initialize() -> void:
	if _t.refused:
		return
	var seen := 0
	for path in _scripts("res://src"):
		if not _is_enemy(path):
			continue
		seen += 1
		var listed: bool = path in Enemy.OWN_FAR_MOVES and not (path.ends_with("burrower.gd") and T.plant_active("--plant-forgets-one"))
		_t.check("%s is listed exactly when it moves its own way" % path.get_file(), listed == (_moves_itself(path) and path not in NEAR_ONLY))
	_t.check("every listed script was found", seen > Enemy.OWN_FAR_MOVES.size() and Enemy.OWN_FAR_MOVES.all(func(path): return ResourceLoader.exists(path)), "%d enemy scripts" % seen)
	_t.check("whoever builds on a listed script has its move", not Enemy.is_standard_far_script(load("res://src/combat/anchor_crew.gd")))
	_t.check("a plain one goes the shared way", Enemy.is_standard_far_script(load("res://src/combat/lobber.gd")))
	quit(_t.verdict())


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(sub)))
	return out


func _is_enemy(path: String) -> bool:
	while path != "":
		var above := _above(path)
		if above == ENEMY:
			return true
		path = above
	return false


func _above(path: String) -> String:
	var found := RegEx.create_from_string("(?m)^extends \"([^\"]+)\"").search(FileAccess.get_file_as_string(path))
	return found.get_string(1) if found != null else ""


func _moves_itself(path: String) -> bool:
	var source := FileAccess.get_file_as_string(path)
	return MOVES.any(func(name: String) -> bool: return RegEx.create_from_string("(?m)^func %s\\(" % name).search(source) != null)
