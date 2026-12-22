extends SceneTree

const Warden := preload("res://src/combat/warden.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const T := preload("res://tests/support/t.gd")

# W1-67, the Wardens escalate (gameplay critique finding 5). The pulse cycle shrinks by the stage's
# ratchet (challenge dial warden.pulse_ratchet_by_stage) for each chunk lost, the tell never shrinks,
# the rest never drops under REST_FLOOR, and a drained bar never relaxes the fight.
#
# Evidence limit: the Warden's chunk count is a stand-in stepped by hand; the fight's length on the
# park is the posture bands' and the band read's to judge.

class Held extends "res://src/combat/warden.gd":
	var left := 4
	func phase_chunks_left() -> int:
		return left


var _t := T.new("warden_ratchet_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ChallengeDials.reset()
	_ratchet()
	ChallengeDials.reset()
	quit(_t.verdict())


func _ratchet() -> void:
	var w := Held.new()
	for stage in [2]:
		w.stage = stage
		w._lost_peak = 0
		w._cycle_lost = 0
		var base: float = Warden.pulse_cycle(stage)
		var last := INF
		for lost in BossPosture.CHUNKS:
			w.left = BossPosture.CHUNKS - lost
			var running: float = w.cycle_now()
			_t.near("stage %d, %d lost mid-cycle: the running cycle keeps its length" % [stage, lost], running, last if lost > 0 else base, 0.0001)
			w._cycle_lost = w.chunks_lost()
			var cycle: float = w.cycle_now()
			_t.near("stage %d, %d chunks lost: cycle is base x 0.9^%d" % [stage, lost, lost], cycle, base * pow(0.9, lost), 0.0001)
			_t.check("stage %d, %d lost: tighter than before" % [stage, lost], cycle < last, "%.3f after %.3f" % [cycle, last])
			_t.check("stage %d, %d lost: rest at least REST_FLOOR" % [stage, lost], cycle - Warden.pulse_telegraph(stage) >= Warden.REST_FLOOR - 0.0001)
			last = cycle
		_t.near("stage %d: the tell is unchanged" % stage, Warden.pulse_telegraph(stage), Warden.PULSE_TELEGRAPH)
	w.stage = 2
	w._lost_peak = 0
	w.left = 2
	w._cycle_lost = w.chunks_lost()
	var tight: float = w.cycle_now()
	w.left = 4
	w._cycle_lost = w.chunks_lost()
	_t.near("a drained bar keeps the tighter cycle", w.cycle_now(), tight)
	for flat in [1, 5, 6]:
		w.stage = flat
		w._lost_peak = 0
		w.left = 1
		w._cycle_lost = w.chunks_lost()
		_t.near("stage %d (the dam, and past world 1) stays flat" % flat, w.cycle_now(), Warden.pulse_cycle(flat))
	w.stage = 3
	w._lost_peak = 0
	w.left = 3
	w._cycle_lost = w.chunks_lost()
	_t.near("stage 3 (pit, calibrated 0.85 ratchet) tightens after 1 lost", w.cycle_now(), Warden.pulse_cycle(3) * 0.85, 0.0001)
	w.left = 1
	w._cycle_lost = w.chunks_lost()
	_t.near("stage 3 floors at tell + REST_FLOOR after 3 lost", w.cycle_now(), Warden.pulse_telegraph(3) + Warden.REST_FLOOR, 0.0001)
	ChallengeDials.set_overrides({"warden.pulse_ratchet_by_stage": [0.1, 0.1, 1.0, 1.0, 1.0, 1.0]})
	w.stage = 1
	w._lost_peak = 0
	w.left = 1
	w._cycle_lost = w.chunks_lost()
	_t.near("a steep ratchet floors at tell + REST_FLOOR", w.cycle_now(), Warden.pulse_telegraph(1) + Warden.REST_FLOOR)
	ChallengeDials.reset()
	w.free()


# smoke: solo timeout=60s
