extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const WakingAttacks := preload("res://src/boss/waking_attacks.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const BotDriver := preload("res://tools/bot_driver.gd")

# The shared weak-point rule. Off, it is the identity: a judged result is the same object, the Warden's
# posture row is the stage's own, no family is removed. On, the Warden asks the judge once a hit, an open
# point holds at least WeakPoints.OPEN_MIN and a break leaves the body bare. Then the bot's weak_point_go
# table. The Waking has no hatches any more; its leaves are guarded in waking_leaves_test.gd.
#
# Evidence limit: hits are judged results handed to the module's judge, not ball contacts.

var _t := T.new("boss_weak_points_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await _off("waking", 2)
	_same_without_removal()
	await _hook()
	_open_min()
	_bare()
	_go_table()
	ChallengeDials.reset()
	quit(_t.verdict())


func _boot(world: int, overrides: Dictionary):
	ChallengeDials.reset()
	var dials := {"waking.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0], "mind.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0]}
	dials.merge(overrides)
	ChallengeDials.set_overrides(dials)
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, world)
	for i in 3:
		await physics_frame
	return [game, Harness.module(game, world)]


func _off(boss: String, world: int) -> void:
	var booted = await _boot(world, {"%s.weak_points" % boss: 0.0})
	var game = booted[0]
	var mod = booted[1]
	var reel := {"gain": 10.0, "punch": 500.0, "reel": true}
	_t.check("%s dial 0: the rule is off" % boss, not mod.weak.active() and mod.weak_open().is_empty(), "")
	_t.check("%s dial 0: the judge hands back the same result" % boss, is_same(mod._weak_judge(reel), reel) and is_same(mod._weak_judge(reel, "hatch_1", "ram"), reel)
			and reel["gain"] == 10.0, "")
	var row: Dictionary = mod.ctx.spawner.warden_spec(mod.ctx.run.stage).get("posture", {})
	var want_scale := float(row.get("contact_gain_scale", 0.0))
	_t.check("%s dial 0: the Warden's contact gain row is the stage's own (%s)" % [boss, want_scale], mod.warden._posture.contact_gain_scale == want_scale
			and (boss != "waking" or want_scale > 0.0), str(mod.warden._posture.contact_gain_scale))
	_t.check("%s dial 0: no part, no listener on the ball, no judge-all flag" % boss, mod._part_nodes.is_empty() and get_nodes_in_group("weak_part").is_empty()
			and not mod.warden.spec.has("weak_judge_all")
			and mod.ctx.player.struck.get_connections().filter(func(c): return c["callable"] == Callable(mod, "_on_player_struck")).is_empty(), "")
	var before: String = mod.objective_text()
	mod._open_weak("hatch_1")
	_t.check("%s dial 0: nothing can open" % boss, mod.weak_open().is_empty() and mod.objective_text() == before, mod.objective_text())
	var fam_ok: bool = mod._removed_families().is_empty()
	var waking_pins := [["burrow"], ["burrow", "cave_in"], ["burrow", "cave_in", "bore"], ["burrow", "cave_in", "bore"]]
	for n in 4:
		fam_ok = fam_ok and WakingAttacks.exposed(n + 1, mod._removed_families()) == waking_pins[n]
	_t.check("%s dial 0: no family is removed, every phase against pinned lists" % boss, fam_ok, "")
	_t.check("%s dial 0: the Warden carries the hook and the pit spray is whole" % boss, mod.warden.spec["weak_judge"] is Callable
			and WakingAttacks.bore(5, Vector3(10, 0, 0), Vector3.ZERO, 4, 36.0, mod._removed_families()).size() == 4, "")
	game.free()
	await physics_frame


# The families and the picks without a removal, against literals pinned from the unchanged base (a63a8ba2). The first
# check also pins that an empty removed list is the no-argument call.
const PIN_WAKING_CHOOSE := [["burrow", "cave_in", "bore", "bore"], ["burrow", "burrow", "burrow", "burrow"],
		["burrow", "cave_in", "bore", "bore"], ["burrow", "cave_in", "cave_in", "cave_in"]]
const PIN_MIND_CHOOSE := [["lane", "split_lane", "rush", "plate"], ["lane", "lane", "lane", "lane"],
		["lane", "split_lane", "rush", "plate"], ["lane", "split_lane", "split_lane", "split_lane"]]
const PIN_WAKING_SAFE := [["burrow", 1, "first", ["waking_burrow_0"]], ["burrow", 3, "first", ["waking_burrow_0", "waking_burrow_1"]],
		["burrow", 4, "first", ["waking_burrow_0", "waking_burrow_1"]], ["cave_in", 1, "first", ["waking_cave_in_0", "waking_cave_in_1", "waking_cave_in_2"]],
		["cave_in", 3, "first", ["waking_cave_in_0", "waking_cave_in_1", "waking_cave_in_2"]], ["cave_in", 4, "first", ["waking_cave_in_0", "waking_cave_in_1", "waking_cave_in_2"]],
		["bore", 1, "first", ["waking_bore_0"]], ["bore", 3, "first", ["waking_bore_0"]],
		["bore", 4, "first", ["waking_bore_0", "waking_bore_spray_0", "waking_bore_spray_1", "waking_bore_spray_2"]]]
const PIN_MIND_SAFE := [[1, "first", ["mind_lane_0"]], [2, "first", ["mind_split_lane_0", "mind_split_lane_1"]], [3, "first", ["mind_rush_0"]],
		[4, "first", ["mind_split_lane_0", "mind_split_lane_1"]]]


func _same_without_removal() -> void:
	var waking := []
	var mind := []
	var empty_equal := true
	for seed in [0, 3, 7, 11]:
		var w := []
		var m := []
		for phase in range(1, 5):
			w.append(WakingAttacks.choose(seed, phase, []))
			m.append(MindAttacks.choose(seed, phase, []))
			empty_equal = empty_equal and WakingAttacks.choose(seed, phase, []) == WakingAttacks.choose(seed, phase) \
					and MindAttacks.choose(seed, phase, []) == MindAttacks.choose(seed, phase)
		waking.append(w)
		mind.append(m)
	_t.check("choose with nothing removed matches the pinned picks, seeds 0 3 7 11, every phase", waking == PIN_WAKING_CHOOSE and mind == PIN_MIND_CHOOSE
			and empty_equal, str(waking))
	var ball := Vector3(8.0, 0.0, 5.0)
	var safe := []
	for family in WakingAttacks.FAMILIES:
		for phase in [1, 3, 4]:
			var r := WakingAttacks.commit_safe(family, 5, ball, Vector3.RIGHT * 5.0, Vector3.ZERO, phase, 8.0, 36.0, [])
			safe.append([family, phase, r["path"], r["descriptors"].map(func(d): return d["id"])])
	var safe_mind := []
	for phase in range(1, 5):
		var r := MindAttacks.commit_safe("", 5, ball, Vector3.ZERO, phase, 8.0, 36.0, [])
		safe_mind.append([phase, r["path"], r["descriptors"].map(func(d): return d["id"])])
	_t.check("commit_safe with nothing removed matches the pinned sets and paths", safe == PIN_WAKING_SAFE and safe_mind == PIN_MIND_SAFE, str(safe))


func _empty_bar(mod) -> void:
	mod.warden._posture.posture = 0.0
	mod.warden._posture.idle = 0.0
	mod.warden._posture.staggered = false


# Warden.on_struck applies the judge's answer: a scaled gain is what reaches the bar, and the judge is told the part and the verb.
func _hook() -> void:
	var booted = await _boot(2, {"waking.weak_points": 1.0})
	var game = booted[0]
	var mod = booted[1]
	var asked := []
	# The Waking takes no posture at all and has no weak parts. Set like this it is the shared Warden.
	mod.warden.spec.erase("posture_gate")
	mod.warden.spec["weak_judge_all"] = true
	mod.warden.spec["weak_judge"] = func(r: Dictionary, part: String, kind: String) -> Dictionary:
		asked.append([part, kind])
		var out := r.duplicate()
		out["gain"] = float(r["gain"]) * 0.5
		return out
	await physics_frame
	_empty_bar(mod)
	var raw: Dictionary = mod.warden.judge_hit("slam", 24.0, false, 0)
	mod.warden.on_struck("slam", "hatch_2", raw)
	_t.check("the Warden asks the judge on a struck hit, naming the part and the verb", asked == [["hatch_2", "slam"]], str(asked))
	_t.near("on_struck puts the judge's answer on the bar: half the raw gain", mod.warden.posture(), float(raw["gain"]) * 0.5, 0.0001)
	asked.clear()
	mod.warden._posture.staggered = true
	mod.warden.on_struck("slam", "", mod.warden.judge_hit("slam", 1.0, false, 0))
	mod.warden._posture.staggered = false
	_t.check("a staggered Warden does not ask the judge", asked.is_empty(), "")
	# A hit that skips on_struck (the ultimate's) is judged once by _apply_posture, and one through on_struck only once.
	await physics_frame
	_empty_bar(mod)
	var direct: Dictionary = mod.warden.judge_hit("ram", 24.0, false, 1)
	mod.warden._apply_posture(direct)
	_t.check("a hit straight into _apply_posture is judged once", asked == [["", ""]] and absf(mod.warden.posture() - float(direct["gain"]) * 0.5) < 0.0001, str(asked))
	asked.clear()
	await physics_frame
	mod.warden.on_struck("ram", "", mod.warden.judge_hit("ram", 24.0, false, 1))
	_t.eq("and a hit through on_struck is judged once, not again in _apply_posture", asked.size(), 1)
	game.free()
	await physics_frame


func _go_table() -> void:
	_t.check("go: expert always", BotDriver.weak_point_go("expert", 0.0, 0.99), "")
	_t.check("go: learner needs 0.6 s and a roll under 0.5", BotDriver.weak_point_go("learner", 0.6, 0.49)
			and not BotDriver.weak_point_go("learner", 0.59, 0.1) and not BotDriver.weak_point_go("learner", 2.0, 0.5), "")
	_t.check("go: novice never", not BotDriver.weak_point_go("novice", 9.0, 0.0), "")


# An opened point stays open at least OPEN_MIN, whatever closes it: the window running out or a crew fit.
# From a break until the next open the body stands bare: a re-seal by time or by the crew does not cover it.
func _bare() -> void:
	var rule := WeakPoints.new([{"id": "a", "seal_hp": 10.0, "removes": "x"}, {"id": "b", "seal_hp": 10.0, "removes": "y"}])
	_t.near("bare: before any break the body pays the chip", rule.judge({"punch": 5.0})["gain_scale"], WeakPoints.CHIP)
	rule.open("a", 1.0)
	rule.apply(rule.judge({"point": "a", "reel": true, "punch": 50.0}), 1.1)
	_t.check("bare: a break leaves the body bare", rule.state("a") == WeakPoints.BROKEN and rule.bare(), "")
	_t.near("bare: and every hit then pays full", rule.judge({"punch": 5.0})["gain_scale"], 1.0)
	rule.step(100.0)
	_t.check("bare: the clock alone does not cover it", rule.bare(), "")
	rule.open("b", 101.0)
	_t.check("bare: the next open does", not rule.bare() and is_equal_approx(rule.judge({"punch": 5.0})["gain_scale"], WeakPoints.CHIP), "")
	rule.step(200.0)
	_t.check("bare: a re-seal without a break keeps the chip", rule.state("b") == WeakPoints.SHUT and not rule.bare(), "")
	_t.check("bare: the off rule is never bare", not WeakPoints.off().bare(), "")


func _open_min() -> void:
	_t.near("OPEN_MIN is the tell floor", WeakPoints.OPEN_MIN, ChallengeDials.TELL_FLOOR)
	var parts := [{"id": "a", "seal_hp": 60.0, "removes": "x"}]
	var window := WeakPoints.new(parts, {"open_seconds": 0.1})
	window.open("a", 10.0)
	window.step(10.3)
	_t.check("a window shorter than OPEN_MIN still holds the point until OPEN_MIN", window.state("a") == WeakPoints.OPEN, "")
	window.step(10.0 + WeakPoints.OPEN_MIN + 0.01)
	_t.check("and then lets it re-seal", window.state("a") == WeakPoints.SHUT, "")
	var fit := WeakPoints.new(parts, {"fit_seconds": 0.1, "fit_min": 1})
	fit.begin_fit("a", 20.0)
	fit.open("a", 20.0)
	fit.step(20.3)
	_t.check("a fit that completes inside OPEN_MIN waits for it", fit.state("a") == WeakPoints.OPEN, "")
	fit.step(20.0 + WeakPoints.OPEN_MIN + 0.01)
	_t.check("and seals when it has passed", fit.state("a") == WeakPoints.SHUT, "")
	var hit := WeakPoints.new(parts, {"open_seconds": 0.1})
	hit.open("a", 30.0)
	hit.apply({"point": "a", "gain_scale": 1.0, "damage": 1.0, "broke": false}, 30.4)
	hit.step(30.5)
	_t.check("a hit restarts the window but not below OPEN_MIN from the first open", hit.state("a") == WeakPoints.OPEN, "")
	hit.step(30.75)
	_t.check("and the restarted window then runs out", hit.state("a") == WeakPoints.SHUT, "")
