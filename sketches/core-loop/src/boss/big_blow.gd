extends RefCounted

# Every boss has one big blow. It costs as much as his blows always did and warns longest of all he does in that part of
# the fight. Its mark has a second rim and a deep gong tells of it. His other blows cost less. At least
# three of those come before each big one, so it is never more than one in four and never two in a row.

# What an ordinary blow of each boss costs, of his big one. A fight has to take as much health as it did when all his blows
# cost the same, so the share follows from how many more of them he can fit in: many on the second boss's floors, few on
# the third one's clock. The first boss's cranes, crates and rings come sooner than they did; his charges do not. Two
# ordinary blows of the first two never end a full ball.
const COMMON := {"brindle": 0.74, "waking": 0.7, "mind": 0.9}
# A big bank glows this much further round, and the lane of the Mind's hand is this much wider. An arm keeps its arc.
const WIDER := 1.4
const BETWEEN := 3
# How much longer it warns than the same blow without its weight. The Mind counts, so its hand warns one count longer. All
# that time the empty mark follows the ball, and a ring runs out from the furnace. Then it locks and fills as any other.
const LONGER_S := 1.0
const SOUND := "tele_big_blow"

var _common := 0


# Whether the next blow may be the big one.
func due() -> bool:
	return _common >= BETWEEN


# A blow is marked on the floor.
func marked(big: bool) -> void:
	_common = 0 if big else _common + 1


static func cost(boss: String, big: bool) -> float:
	var common: float = COMMON[boss]
	return 1.0 if big else common


static func wider(big: bool) -> float:
	return WIDER if big else 1.0


static func longer(big: bool) -> float:
	return LONGER_S if big else 0.0


# The gong, at the start of its warning and from where the blow comes.
static func sound(audio: Variant, at: Vector3) -> void:
	if audio != null:
		@warning_ignore("unsafe_method_access")
		audio.play_at("boss_attack_telegraphed", at, 0.0, 1.0, "SFX", SOUND)
