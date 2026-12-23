# smoke: solo timeout=200s fixed-fps=90
extends "res://tests/attack_budget_test.gd"

# Two pods a splitter threw off light their fuses together, as one blow to roll out of once,
# while two chasers of another pack are after the same ball. A third pod of the pack waits.
# PLANT --plant-no-volley -> [two pods of one pack light their fuses together]
# PLANT --plant-all-volley -> [two chasers of one pack never warn together]

const ROUNDS := 6
const ROUND_S := 6.0
const PODS_FROM := 9.0
const CHASERS_FROM := 12.0
# Half the angle between two neighbouring pods, seen from the ball.
const APART := 0.5


func _initialize() -> void:
	_test = T.new("pod_volley_test")
	super()


func _run() -> void:
	_read_rows()
	if not await _boot():
		_finish()
		return
	_game.ctx.root.remove_meta(AttackBudget.OFF_META)
	var together := 0
	var chasers_together := 0
	var most := 0
	for turn in ROUNDS:
		var did := await _round(TAU * turn / ROUNDS)
		print("pod_volley round %d: pods warn at %s s, chasers at %s s, %d fuses at once" % [turn, did.pods, did.chasers, did.most])
		together += int(_pairs(did.pods) > 0)
		chasers_together += _pairs(did.chasers)
		most = maxi(most, did.most)
	_test.check("two pods of one pack light their fuses together", together >= ROUNDS / 2, "in %d of %d rounds" % [together, ROUNDS])
	_test.check("never more than two of them at once", most <= AttackBudget.MARKS_OF_A_PACK, "%d" % most)
	_test.eq("two chasers of one pack never warn together", chasers_together, 0)
	_finish()


# Neighbouring starts that lie closer than the gap between two threats.
static func _pairs(starts: Array) -> int:
	var close := 0
	for i in range(1, starts.size()):
		close += int(starts[i] - starts[i - 1] < AttackBudget.MIN_GAP - 0.5 / BASE_TICKS)
	return close


func _round(yaw: float) -> Dictionary:
	_clear()
	AttackBudget.reset_tree(self)
	_game.player.reset_to(_ball_at)
	var pods := []
	for i in 3:
		pods.append(_put("splitter_pod", 40, yaw + (i - 1) * 2.0 * APART, PODS_FROM))
	var chasers := [_put("chaser", 41, yaw + PI - APART, CHASERS_FROM), _put("chaser", 41, yaw + PI + APART, CHASERS_FROM)]
	var out := {"pods": [], "chasers": [], "most": 0}
	var was := {}
	for i in roundi(ROUND_S * BASE_TICKS):
		await physics_frame
		_game.player.reset_to(_ball_at)
		LandingBook.watch(_ball_at, ROLLING_MPS, false, 1)
		for group in [["pods", pods], ["chasers", chasers]]:
			var live := 0
			for n in group[1].size():
				var key := "%s%d" % [group[0], n]
				var now := _attacking(group[1][n])
				live += int(now)
				if now and not was.get(key, false):
					out[group[0]].append(snappedf(i / float(BASE_TICKS), 0.01))
				was[key] = now
			if group[0] == "pods":
				out.most = maxi(out.most, live)
	return out


func _put(kind: String, pack: int, yaw: float, far: float) -> Node3D:
	var at := _ball_at + Vector3(sin(yaw), 0.0, cos(yaw)) * far
	var unit: Node3D = _game.ctx.spawner.spawn_enemy(kind, _game.ctx.terrain.drop_point(at.x, at.z, 1.8))
	unit.set_meta(AttackBudget.PACK_META, pack)
	return unit
