extends RefCounted

# How loud the player's own gear may be: quiet between hits, loud on the hit. Danger marks,
# the ball and the enemies are read first, so every effect the player owns asks here how
# big it may be, how long it may stay, and whether a warning needs the room.

# A moment is over in this long.
const MOMENT_S := 0.4
# What a moment that lost the slot, or one too small to count, is drawn at.
const SPARK_M := 0.7
const HUSH_IN_S := 0.06
const HUSH_OUT_S := 0.3
# What is left of an own effect while a warning is up.
const HUSHED_ALPHA := 0.3
const HUSHED_SIZE := 0.65
# Marks that show how far an attack reaches keep their size and stay readable.
const HUSHED_REACH_ALPHA := 0.6
# A lamp on the player's gear is off closer to the lens than x, and full past y.
const LAMP_NEAR := Vector2(4.0, 11.0)
# Glyphs this close in time and space are one moment drawn in several pieces.
const SAME_S := 0.05
const SAME_M := 3.0

# The player's glyphs by event kind: the widest each may be drawn, in metres, and its rank.
# Rank 0 is a small accent; higher ranks are big moments, one at a time. "reach" marks show
# an attack's real radius. A kind with no row here is the world's or an enemy's, and is left alone.
const GLYPHS := {
	"shot_fired": {"size": 1.1, "rank": 0},
	"enemy_struck": {"size": 2.6, "rank": 0},
	"cause_armed": {"size": 0.7, "rank": 0},
	"cause_fired": {"size": 1.1, "rank": 0},
	"interaction_found": {"size": 0.9, "rank": 0},
	"grapple_fired": {"size": 0.7, "rank": 0},
	"harpoon_bit": {"size": 1.0, "rank": 0},
	"launched": {"size": 1.45, "rank": 0},
	"dismounted": {"size": 1.6, "rank": 0},
	"mounted": {"size": 8.0, "rank": 0, "reach": true},
	"landed": {"size": 3.0, "rank": 0},
	"overdrive": {"size": 2.0, "rank": 0},
	"part_gained": {"size": 1.1, "rank": 0},
	"milestone_won": {"size": 1.4, "rank": 0},
	"core_gained": {"size": 2.0, "rank": 1},
	"element_resolved": {"size": 2.4, "rank": 1},
	"enemy_killed": {"size": 3.0, "rank": 1},
	"near_miss": {"size": 2.4, "rank": 1},
	"scrap_lost": {"size": 3.0, "rank": 2},
	"harpoon_smashed": {"size": 3.5, "rank": 2},
	"shockwave_glyph": {"size": 4.5, "rank": 2},
	"sticky_detonated": {"size": 6.0, "rank": 2},
	"slammed": {"size": 20.0, "rank": 2, "reach": true},
	"redline_blast": {"size": 20.0, "rank": 2, "reach": true},
	"reward_payoff": {"size": 3.5, "rank": 2},
	"reward_rare": {"size": 4.0, "rank": 3},
	"fusion_glyph": {"size": 4.5, "rank": 3},
	"heft_class_changed": {"size": 5.0, "rank": 3},
}

static var _rank := 0
static var _left := 0.0
static var _at := Vector3.ZERO
static var _age := 0.0
static var _hush := 0.0
static var _warnings: Array[Rect2] = []


static func reset_for_tests() -> void:
	_rank = 0
	_left = 0.0
	_at = Vector3.ZERO
	_age = 0.0
	_hush = 0.0
	_warnings.clear()


# Once a frame. `warnings` are the screen rects of live danger marks, `near` the patch of
# screen around the ball that they must not have to share.
static func step(delta: float, near: Rect2, warnings: Array[Rect2]) -> void:
	_age += delta
	_left = maxf(0.0, _left - delta)
	if _left <= 0.0:
		_rank = 0
	_warnings = warnings
	var warned := false
	for rect in warnings:
		if rect.intersects(near):
			warned = true
			break
	_hush = move_toward(_hush, 1.0 if warned else 0.0, delta / (HUSH_IN_S if warned else HUSH_OUT_S))


# 0 while the screen is ours, 1 while a warning has it.
static func hush() -> float:
	return _hush


static func hushed() -> bool:
	return _hush > 0.5


static func alpha(value: float) -> float:
	return value * lerpf(1.0, HUSHED_ALPHA, _hush)


# How bright a small standing light may be at this distance from the lens.
static func lamp(value: float, depth: float) -> float:
	return alpha(value) * smoothstep(LAMP_NEAR.x, LAMP_NEAR.y, depth)


static func under_warning(screen: Rect2) -> bool:
	return _warnings.any(func(rect: Rect2) -> bool: return rect.intersects(screen))


static func moment_rank() -> int:
	return _rank


# Asks for the one big moment. A stronger one takes it over; anything else must wait.
static func claim(rank: int, at: Vector3, seconds := MOMENT_S) -> bool:
	var same := rank == _rank and _age <= SAME_S and at.distance_to(_at) <= SAME_M
	if _left > 0.0 and rank <= _rank and not same:
		return false
	if not same:
		_rank = rank
		_at = at
		_age = 0.0
		_left = minf(seconds, MOMENT_S)
	return true


# How one glyph is drawn: its two sizes, life, alpha share and rank. Empty for a kind that
# is not the player's.
static func glyph(kind: String, at: Vector3, size_from: float, size_to: float, life: float) -> Dictionary:
	var row: Dictionary = GLYPHS.get(kind, {})
	if row.is_empty():
		return {}
	var rank: int = row.rank
	var reach: bool = row.get("reach", false)
	var big := maxf(size_from, size_to)
	var scale := minf(1.0, float(row.size) / maxf(big, 0.001))
	var share := 1.0
	if reach:
		share = lerpf(1.0, HUSHED_REACH_ALPHA, _hush)
	else:
		share = lerpf(1.0, HUSHED_ALPHA, _hush)
		scale *= lerpf(1.0, HUSHED_SIZE, _hush)
	if rank > 0 and not claim(rank, at, life):
		rank = 0
		scale = minf(scale, SPARK_M / maxf(big, 0.001))
	return {"from": size_from * scale, "to": size_to * scale, "life": minf(life, MOMENT_S), "alpha": share, "rank": rank}
