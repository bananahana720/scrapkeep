extends RefCounted

# When a fight is over, and what kind it was. It is told of every strike, blow and fall, and is
# asked each step. A fight counts once MANY machines have fallen in it, or one big one, and is
# over when the last machine in it that is still near the ball has fallen.

const MANY := 3
# A machine this near the ball when another falls is in the fight, struck or not.
const JOIN_M := 15.0
# One that is farther off than this has left it.
const NEAR_M := 30.0
# Nothing struck, hit or felled for this long, and what comes next is another fight.
const LULL_S := 6.0
# How long after the last fall the word is that it is over.
const AFTER_S := 1.0
# One blow taking this much of a full hull is a hard one, while blows land at the size of their rows.
const HARD_SHARE := 0.25

var _in: Array = []
var _fell := 0
var _big := false
var _hurt := false
var _hard := false
var _move := ""
var _lull := 0.0
var _felled := false
var _over := {}
var _wait := 0.0


func reset() -> void:
	_next()
	_over = {}


func struck(enemy: Node3D) -> void:
	_lull = 0.0
	if not enemy in _in:
		_in.append(enemy)


# The ball took a blow of `share` of its full hull.
func blow(share: float) -> void:
	_lull = 0.0
	_hurt = true
	_hard = _hard or share >= HARD_SHARE * ChallengeDials.blow_size()


# A machine of `kind` fell near the ball to `move`; `around` are the machines close by.
func fell(kind: String, move: String, around: Array) -> void:
	_lull = 0.0
	_fell += 1
	if kind == "warden" or kind.begins_with("rogue_"):
		big()
	_move = move
	_felled = true
	for enemy in around:
		if not enemy in _in:
			_in.append(enemy)


# The one that just fell counts as a fight by itself.
func big() -> void:
	_big = true


# What felled the last one, where that is only known once it has fallen.
func last_move(move: String) -> void:
	_move = move
	if not _over.is_empty():
		_name_move(_over, move)


# The detail of a fight that has been over for AFTER_S, once; otherwise empty.
func step(delta: float, ball: Vector3) -> Dictionary:
	_lull += delta
	_in = _in.filter(func(enemy): return is_instance_valid(enemy) and enemy.is_inside_tree() and not (enemy.has_method("is_dead") and enemy.is_dead()) \
		and enemy.global_position.distance_to(ball) <= NEAR_M)
	if _felled and _in.is_empty() and (_big or _fell >= MANY):
		_over = {"count": _fell, "hit": _hurt, "untouched": not _hurt, "hit_hard": _hard}
		_name_move(_over, _move)
		_wait = AFTER_S
		_next()
	_felled = false
	if _lull > LULL_S:
		_next()
	if _over.is_empty():
		return {}
	_wait -= delta
	if _wait > 0.0:
		return {}
	var out := _over
	_over = {}
	return out


func _next() -> void:
	_in.clear()
	_fell = 0
	_big = false
	_hurt = false
	_hard = false
	_move = ""
	_lull = 0.0
	_felled = false


static func _name_move(detail: Dictionary, move: String) -> void:
	detail.move = move
	detail.hook = move == "hook"
	detail.slam = move == "slam"
