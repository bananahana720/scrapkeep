extends RefCounted

const Rules := preload("res://src/boss/boss_rules.gd")
const Posture := preload("res://src/combat/boss_posture.gd")

const ID_PREFIX := "waking_floor_"
const SPACING := 4.0
const ANTHEM_BPM_DELTA := [0, 10, 20, 20]

var names: Array
var chunks: int
var shattered := 0
var ignored := 0


func _init(phase_names: Array = Rules.PHASE_NAMES, chunk_count: int = Posture.CHUNKS) -> void:
	names = phase_names.duplicate()
	chunks = chunk_count


func floor_count() -> int:
	return names.size()


func floor_id(k: int) -> String:
	return "%s%d" % [ID_PREFIX, k]


func floor_height(k: int) -> float:
	return float(floor_count() - k + 1) * SPACING


func live(k: int) -> bool:
	return k >= 1 and k <= floor_count() and k > shattered


func live_floors() -> Array[int]:
	var out: Array[int] = []
	for k in range(1, floor_count() + 1):
		if live(k):
			out.append(k)
	return out


func overlays() -> Array:
	var out := []
	for k in range(1, floor_count() + 1):
		out.append({"id": floor_id(k), "height": floor_height(k), "live": live(k)})
	return out


func overlay_height(id: String, ground: float) -> float:
	if not id.begins_with(ID_PREFIX):
		return -INF
	var tail := id.substr(ID_PREFIX.length())
	if not tail.is_valid_int():
		return -INF
	var k := tail.to_int()
	return ground + floor_height(k) if live(k) else -INF


func chunks_shattered(n: int) -> bool:
	if n < shattered:
		ignored += 1
		return false
	shattered = mini(n, chunks)
	return true


func on_posture(chunks_left: int) -> bool:
	return chunks_shattered(chunks - chunks_left)


func current_floor() -> int:
	var open := live_floors()
	return open[0] if not open.is_empty() else 0


func defeated() -> bool:
	return shattered >= chunks


func music_phase() -> int:
	return clampi(shattered + 1, 1, ANTHEM_BPM_DELTA.size())


func phase_name() -> String:
	var k := current_floor()
	if k > 0 and k <= names.size():
		return String(names[k - 1])
	return "Pit"


func anthem_bpm_delta() -> int:
	return ANTHEM_BPM_DELTA[music_phase() - 1]


func objective() -> String:
	if defeated():
		return "The Waking is down"
	var k := current_floor()
	if k == 0:
		return "In the pit: shatter the last chunk"
	return "%s floor: shatter a chunk to drop it" % names[k - 1]
