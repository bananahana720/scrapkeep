extends SceneTree

# Legacy plating/third-stage rule: use the multiworld double, not the alpha route.

const Enemy := preload("res://src/combat/enemy.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageDefs := preload("res://tests/doubles/two_world_defs.gd").FirstWorld

# The vault: a static plated cache. It never moves and never attacks (no player_hit in
# HOLD seconds with the ball parked beside it and rammed into it), its plating is the
# next stage's Warden plating (StageDefs: 80 on stage 1, 140 on stage 2) and combat's
# VAULT_TOP_SCALE (1.2) times its own Warden's on the final stage. Hits land in full only
# when punch reaches the plating (probed just under and just over it at heft 1, against
# the live plating, since each probe's shred lowers it for the next), and breaking it
# publishes enemy_killed with kind "vault".

const HOLD := 10.0
const SCALE := 3.0

# 2026-10-04: retire with F6 the local plating cases; keep the flow regression.
class LegacyGame extends "res://src/game.gd":
	func _chosen_table():
		return preload("res://tests/doubles/two_world_defs.gd").FirstWorld

var _game
var _combat
var _source := Intent.Scripted.new()
var _failures := 0
var _phase := "setup"
var _sim := 0.0
var _vault: Node3D
var _home := Vector3.ZERO
var _drift := 0.0
var _hits := 0
var _kills: Array = []


func _initialize() -> void:
	_game = LegacyGame.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(check: String, ok: bool, detail: String) -> void:
	print("[%s] %s -> %s" % [check, detail, "PASS" if ok else "FAIL"])
	if not ok:
		_failures += 1


func _physics_process(delta: float) -> bool:
	if _game.flow == null:
		return false
	match _phase:
		"setup":
			_setup()
		"hold":
			_sim += delta
			_drift = maxf(_drift, _vault.global_position.distance_to(_home))
			if _sim >= HOLD:
				Engine.time_scale = 1.0
				_report("static", _drift < 0.001 and _hits == 0,
					"over %.0f s with the ball parked against it: moved %.4f m, player_hit %d" % [HOLD, _drift, _hits])
				_plating_rule()
				_crowd_anchor()
				_plating_by_stage()
				return _finish()
	return false


func _setup() -> void:
	_combat = _game.ctx.spawner
	var ctx = _game.ctx
	ctx.calm = true
	ctx._hit_stop = Callable()
	_game.player.source = _source
	_game.events.player_hit.connect(func(_a: float, _s: String): _hits += 1)
	_game.events.enemy_killed.connect(func(kind: String, _at: Vector3, _scrap: int): _kills.append(kind))
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.run.set_max_hp(99999.0)
	_combat.heft_override = 1.0
	var spawn: Vector3 = ctx.terrain.spawn_point(1)
	var heading: Vector3 = ctx.terrain.entry_heading(1)
	var at: Vector3 = spawn + heading * 20.0
	_vault = ctx.spawner.spawn_enemy("vault", at)
	_home = _vault.global_position
	# Park the ball just short of it, rolling into it, and ram it once.
	var ball: Vector3 = _vault.global_position - heading * 3.2
	ball.y = ctx.terrain.height(ball.x, ball.z) + 1.05
	_game.player.reset_to(ball, heading * 6.0)
	_game.player.body().global_position = ball
	_combat.strike(_vault, "ram", 6.0)
	Engine.time_scale = SCALE
	_phase = "hold"


func _plating_rule() -> void:
	var plating: float = _combat.plating_of(_vault)
	var checks := []
	# [kind, force offset from the live threshold, expect full]
	# Forces just under and just over the plating at heft 1: runner punch is its force,
	# ram (14 + 1.3 v) and stomp (30 + 1.1 v).
	for row in [["runner", -10.0, false], ["runner", 0.0, true], ["ram", -5.0, false], ["ram", 1.0, true],
			["stomp", -5.0, false], ["stomp", 1.0, true]]:
		var live: float = _combat.plating_of(_vault)
		var at: float = {"runner": live, "ram": (live - 14.0) / 1.3, "stomp": (live - 30.0) / 1.1}[row[0]]
		var force: float = at + row[1]
		var before: float = _vault.hp
		var deflections: int = _combat.deflections
		var punch: float = _combat.punch_of(row[0], force)
		_combat.strike(_vault, row[0], force)
		var dealt: float = before - _vault.hp
		var full: bool = _combat.deflections == deflections
		var expected: float = punch if row[2] else punch * 0.2
		checks.append("%s %.0f against %.1f: punch %.1f -> %.1f %s" % [row[0], force, live, punch, dealt, "full" if full else "chip"])
		if full != row[2] or not is_equal_approx(dealt, expected):
			_failures += 1
			print("[plating_rule] %s %.0f dealt %.2f, expected %.2f -> FAIL" % [row[0], force, dealt, expected])
	_report("plating_rule", plating == StageDefs.of(2)["warden_plating"], "stage 1 vault plating %.0f; %s" % [plating, "; ".join(checks)])
	while not _vault.is_dead():
		_combat.strike(_vault, "runner", 400.0)
	_report("kill", _kills == ["vault"], "breaking it published enemy_killed %s" % [_kills])


func _crowd_anchor() -> void:
	for hz in [60, 90, 120]:
		var cache = _combat.spawn_enemy("vault", _home + Vector3.RIGHT * 140.0)
		var marker: Vector3 = cache.global_position
		var drift := 0.0
		var swaps := true
		for tier in [Enemy.LodTier.MID, Enemy.LodTier.FAR, Enemy.LodTier.MID, Enemy.LodTier.NEAR]:
			var close: bool = tier == Enemy.LodTier.NEAR
			cache.set_lod_horde_context(0 if close else 40, true)
			cache.set_lod_tier(tier)
			cache.set_lod_separation(Vector3.RIGHT * 0.4 if tier == Enemy.LodTier.MID else Vector3.ZERO)
			swaps = swaps and cache.is_proxy_rendered() == (not close) and cache.visual_root().visible == close
			for tick in hz:
				cache.step_lod_due(1.0 / float(hz), Engine.get_physics_frames() + tick + 1)
				drift = maxf(drift, cache.global_position.distance_to(marker))
		_report("crowd anchor", drift < 0.001 and swaps and cache.get_collision_mask_value(1),
			"%d Hz through middle, far, middle and close: drift %.4f m, display swaps %s" % [hz, drift, swaps])
		cache.free()


func _plating_by_stage() -> void:
	var seen := []
	for stage in [2, StageDefs.COUNT]:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		var ctx = _game.ctx
		var at: Vector3 = ctx.terrain.spawn_point(stage) + ctx.terrain.entry_heading(stage) * 20.0
		var vault: Node3D = ctx.spawner.spawn_enemy("vault", at)
		seen.append([_combat.plating_of(vault), vault.max_hp])
	var want_2: float = StageDefs.of(3)["warden_plating"]
	var want_3: float = roundf(_combat.VAULT_TOP_SCALE * StageDefs.of(StageDefs.COUNT)["warden_plating"])
	_report("by_stage", seen == [[want_2, 800.0], [want_3, 400.0 * StageDefs.COUNT]] and want_3 > StageDefs.of(StageDefs.COUNT)["warden_plating"],
		"stage 2 vault plating %.0f / hp %.0f, final stage plating %.0f / hp %.0f (needs %.0f/800 and %.0f/1200, above final Warden's %.0f)"
			% [seen[0][0], seen[0][1], seen[1][0], seen[1][1], want_2, want_3, StageDefs.of(StageDefs.COUNT)["warden_plating"]])


func _finish() -> bool:
	Engine.time_scale = 1.0
	var ok := _failures == 0
	print("combat_vault_test: %s" % ("PASS" if ok else "FAIL"))
	_game.free()
	quit(0 if ok else 1)
	return true
