# smoke: solo timeout=300s fixed-fps=360
extends SceneTree

# In the real game: four chasers and the rest of a mixed pack start heaped on one spot beside a ball
# held still by an awake Warden. A few seconds on, the waiting chasers stand apart from each other.
# PLANT --plant-heap -> [90 Hz: waiting chasers do not stand in a heap]

const HandsOff := preload("res://tests/support/hands_off.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const T := preload("res://tests/support/t.gd")

const SETTLE_S := 6
const WATCH_S := 6
const HEAP_AT_M := 11.0
# Less than the places' own 5 m, for a machine still on its way back from a turn.
const APART_M := 3.5

var _t := T.new("waiting_heap_test")
var _yard := HandsOff.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _yard.boot(self)
	_yard.held = true
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		await _heap(hz)
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _heap(hz: int) -> void:
	await _yard.begin(hz, true)
	for enemy in _yard.pack:
		_yard.put_off(enemy, HEAP_AT_M)
		enemy.global_position = _yard.pack[0].global_position
	var pairs := 0
	var apart := 0
	for i in (SETTLE_S + WATCH_S) * hz:
		if T.plant_active("--plant-heap"):
			WaitingPlaces.forget()
		await _yard.tick()
		if i < SETTLE_S * hz:
			continue
		var waiting := _yard.pack.filter(func(e) -> bool:
			return is_instance_valid(e) and not e.is_dead() and e.kind == "chaser" and _yard.free_to_go(e))
		for a in waiting.size():
			for b in range(a + 1, waiting.size()):
				var gap: Vector3 = waiting[a].global_position - waiting[b].global_position
				pairs += 1
				apart += int(Vector2(gap.x, gap.z).length() >= APART_M)
	_t.check("%d Hz: waiting chasers do not stand in a heap" % hz, pairs > 0 and apart >= pairs * 0.85,
		"%d of %d pairs at least %.1f m apart" % [apart, pairs, APART_M])
