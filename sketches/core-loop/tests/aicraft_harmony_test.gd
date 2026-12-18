# aicraft round 1: rollie-pollie bowling ribbons, stall surge, harpoon yank-cancel/brace, lobber reel-interrupt & bowl scatter, dunk chain bonus, and bounded volley cadence
extends SceneTree

const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Dunk := preload("res://src/combat/dunk.gd")
const Habits := preload("res://src/combat/habits.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PlatedBrute := preload("res://src/combat/plated_brute.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const T := preload("res://tests/support/t.gd")


class FakeKit:
	var hooked := false
	var on_body := false
	var winching := false
	var anchor_body: Node3D = null


class FakePlayer extends Node3D:
	var at := Vector3.ZERO
	var v := Vector3.ZERO
	var kit := FakeKit.new()

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3(v.x, 0.0, v.z)


class FakeTerrain:
	func height(_x: float, _z: float) -> float:
		return 0.0


class FakeEnemy extends Node3D:
	var kind := "chaser"
	var knocks := 0
	var last_knock_dir := Vector3.ZERO
	var last_knock_force := 0.0

	func is_dead() -> bool:
		return false

	func knock(dir: Vector3, force: float) -> void:
		knocks += 1
		last_knock_dir = dir
		last_knock_force = force


var _t := T.new("aicraft_harmony_test")


func _initialize() -> void:
	_run.call_deferred()


func _make_floor(stage: Node3D) -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(80.0, 1.0, 80.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	stage.add_child(floor_body)


func _run() -> void:
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		PackPressure.reset_for_tests()
		_ribbons_and_stall(hz)
		_dunk_chain(hz)
		_harpoon_helpers(hz)
		await _volley_cap(hz)
	Engine.physics_ticks_per_second = hz_before
	await _brute_brace_and_yank()
	await _lobber_reel_and_bowl()
	PackPressure.reset_for_tests()
	AttackBudget.reset_tree(self)
	quit(_t.verdict())


func _ribbons_and_stall(hz: int) -> void:
	var player := FakePlayer.new()
	player.at = Vector3.ZERO
	player.v = Vector3(0.0, 0.0, 14.0)
	var dt := 1.0 / float(hz)
	for i in hz:
		PackPressure.observe_tick(player.planar_velocity(), dt, 14.0, i == 0)
	var at := Vector3(0.0, 0.0, -18.0)
	var to_ball := player.at - at
	var left := PackPressure.carve_ribbon_desired(at, player, 0, 6.0, to_ball)
	var right := PackPressure.carve_ribbon_desired(at, player, 1, 6.0, to_ball)
	_t.check("%dHz: fast roll fans chasers into tight opposing crescent ribbons" % hz,
		left.x * right.x < -0.02 and absf(left.x) < 1.5, "left=%s right=%s" % [left, right])
	_t.near("%dHz: ribbon steering keeps full pace magnitude" % hz, left.length(), 6.0, 0.05)

	# Far pursuers collapse straight inward so distant hordes never peel off-screen.
	var far_at := Vector3(0.0, 0.0, -40.0)
	var far_d := PackPressure.carve_ribbon_desired(far_at, player, 0, 6.0, player.at - far_at)
	_t.near("%dHz: far pursuers surge straight inward" % hz, far_d.x, 0.0, 0.01)

	# Close range collapses back to direct intercept so enemies still commit strikes.
	var close_at := Vector3(0.0, 0.0, -9.0)
	var close_d := PackPressure.carve_ribbon_desired(close_at, player, 0, 6.0, player.at - close_at)
	_t.near("%dHz: close range drops ribbon offset" % hz, close_d.x, 0.0, 0.01)

	# Planted control: slow ball disables ribbon fanning completely.
	player.v = Vector3(0.0, 0.0, 2.0)
	_t.check("%dHz: planted slow ball disables ribbon_active" % hz, not PackPressure.ribbon_active(player, 18.0))
	var slow_d := PackPressure.carve_ribbon_desired(at, player, 0, 6.0, to_ball)
	_t.near("%dHz: planted slow ball runs straight chase" % hz, slow_d.x, 0.0, 0.001)

	# Stall surge rewards momentum and presses stopped balls harder.
	player.v = Vector3.ZERO
	var stall_m := PackPressure.stall_press_mult(player, at)
	_t.check("%dHz: stalled ball inside range gets surge pressure" % hz,
		stall_m > 1.1, "mult=%.3f" % stall_m)
	player.v = Vector3(14.0, 0.0, 0.0)
	_t.near("%dHz: cruising ball gets zero surge penalty" % hz,
		PackPressure.stall_press_mult(player, at), 1.0, 0.001)

	# Turning curves the ribbon asymmetrically across the drift arc.
	var turn_player := FakePlayer.new()
	var w := 1.5
	for i in hz:
		var ang := w * float(i) * dt
		turn_player.v = Vector3(cos(ang), 0.0, sin(ang)) * 14.0
		PackPressure.observe_tick(turn_player.planar_velocity(), dt, 14.0, i == 0)
	var turn_left := PackPressure.carve_ribbon_desired(Vector3(0.0, 0.0, -18.0), turn_player, 0, 6.0, Vector3(0.0, 0.0, 18.0))
	var turn_right := PackPressure.carve_ribbon_desired(Vector3(0.0, 0.0, -18.0), turn_player, 1, 6.0, Vector3(0.0, 0.0, 18.0))
	_t.check("%dHz: turning drift shifts ribbon balance" % hz,
		absf(turn_left.x + turn_right.x) > 0.12 and absf(turn_left.length() - 6.0) < 0.05,
		"tl=%s tr=%s" % [turn_left, turn_right])
	player.free()
	turn_player.free()


func _dunk_chain(hz: int) -> void:
	var zero := Dunk.dunk_chain_bonus(0)
	_t.eq("%dHz: zero chain gives neutral bonus" % hz, zero, {"blast_mult": 1.0, "heat_gain": 0.0, "refund_share": 0.0})
	var three := Dunk.dunk_chain_bonus(3)
	_t.check("%dHz: 3-peer bowl chain grants rising blast/heat/refund" % hz,
		float(three.blast_mult) > 1.3 and float(three.heat_gain) == 12.0 and float(three.refund_share) > 0.2,
		str(three))
	var huge := Dunk.dunk_chain_bonus(99)
	_t.near("%dHz: bowl chain refund caps cleanly at 0.40" % hz, float(huge.refund_share), 0.40, 0.001)
	_t.near("%dHz: ram habit tightens ribbon bias" % hz, float(Habits.counter_bias_for("ram").ribbon_scale), 0.78, 0.001)
	_t.near("%dHz: grapple habit rewards brute brace" % hz, float(Habits.counter_bias_for("grapple").brace_bonus), 1.25, 0.001)


func _harpoon_helpers(hz: int) -> void:
	var enemy := Node3D.new()
	var player := FakePlayer.new()
	_t.check("%dHz: unhooked enemy is false" % hz, not PackPressure.is_harpooned_by(enemy, player))
	player.kit.hooked = true
	player.kit.on_body = true
	player.kit.anchor_body = enemy
	_t.check("%dHz: hooked enemy is true" % hz, PackPressure.is_harpooned_by(enemy, player))
	_t.check("%dHz: winching flag reads accurately" % hz, not PackPressure.is_winching_enemy(enemy, player))
	player.kit.winching = true
	_t.check("%dHz: winching enemy is true" % hz, PackPressure.is_winching_enemy(enemy, player))
	enemy.free()
	player.free()


func _volley_cap(hz: int) -> void:
	AttackBudget.reset_tree(self)
	await physics_frame
	var pack: Array[Node3D] = []
	var s := GDScript.new()
	s.source_code = "extends Node3D\nvar kind := \"chaser\"\nvar world_root = null\n"
	s.reload()
	for i in 4:
		var u := Node3D.new()
		u.set_script(s)
		u.set_meta(AttackBudget.PACK_META, 42)
		root.add_child(u)
		pack.append(u)
	var admitted := 0
	for u in pack:
		if AttackBudget.ask(u):
			admitted += 1
	_t.eq("%dHz: same-pack burst caps at MAX_VOLLEY_JOIN (%d)" % [hz, AttackBudget.MAX_VOLLEY_JOIN],
		admitted, AttackBudget.MAX_VOLLEY_JOIN)
	for u in pack:
		u.free()
	AttackBudget.reset_tree(self)


func _brute_brace_and_yank() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	_make_floor(stage)
	var player := FakePlayer.new()
	player.at = Vector3(16.0, 1.0, 0.0)
	stage.add_child(player)
	var brute := PlatedBrute.new()
	stage.add_child(brute)
	brute.setup(player, FakeTerrain.new(), stage, func(): return true, 1.0, {"kind": "plated_brute"})
	brute.global_position = Vector3(0.0, 1.5, 0.0)
	for _i in 10:
		await physics_frame
	var x_before := brute.global_position.x
	for _i in 15:
		await physics_frame
	_t.check("unhooked brute walks toward ball", brute.global_position.x > x_before + 0.05,
		"before=%.3f after=%.3f" % [x_before, brute.global_position.x])

	# Harpooning during roam braces the brute as an orbit-whip anchor.
	player.kit.hooked = true
	player.kit.on_body = true
	player.kit.anchor_body = brute
	for _i in 12:
		await physics_frame
	_t.check("harpooned brute records anchor_braced state", brute.anchor_braced and brute.braced_ticks >= 1,
		"braced=%s ticks=%d" % [brute.anchor_braced, brute.braced_ticks])

	# Mid-windup winch yank cancels the attack and opens stagger window.
	player.kit.hooked = false
	player.kit.winching = false
	player.at = brute.global_position + Vector3(4.0, 0.0, 0.0)
	var entered_warn := false
	for _i in ceili(Engine.physics_ticks_per_second * 3.0):
		await physics_frame
		if brute.phase == PlatedBrute.Phase.WARN:
			entered_warn = true
			break
	_t.check("brute entered WARN before winch yank", entered_warn)
	player.kit.hooked = true
	player.kit.on_body = true
	player.kit.anchor_body = brute
	player.kit.winching = true
	await physics_frame
	await physics_frame
	_t.eq("winch yank cancels brute WARN to ROAM", brute.phase, PlatedBrute.Phase.ROAM)
	_t.check("winch yank increments yank_cancels and staggers brute", brute.yank_cancels == 1 and brute.stun_left > 0.5,
		"yank_cancels=%d stun=%.3f" % [brute.yank_cancels, brute.stun_left])
	stage.free()


func _lobber_reel_and_bowl() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	_make_floor(stage)
	var player := FakePlayer.new()
	player.at = Vector3(14.0, 1.0, 0.0)
	stage.add_child(player)
	var lobber := Lobber.new()
	stage.add_child(lobber)
	lobber.setup(player, FakeTerrain.new(), stage, func(): return true, 1.0, {"kind": "lobber"})
	lobber.global_position = Vector3(0.0, 2.05, 0.0)
	var peer := FakeEnemy.new()
	peer.add_to_group("enemy")
	stage.add_child(peer)
	peer.global_position = lobber.global_position + Vector3(3.0, 0.0, 0.0)
	for _i in 10:
		await physics_frame
	# Harpooning interrupts the lobber once per hook edge.
	player.kit.hooked = true
	player.kit.on_body = true
	player.kit.anchor_body = lobber
	for _i in 5:
		await physics_frame
	_t.eq("harpooning lobber triggers reel_interrupts edge once", lobber.reel_interrupts, 1)
	_t.near("harpooning lobber clears charge glow", lobber.charge, 0.0, 0.001)
	# Release hook and verify bowl scatter gates on reeling/knocked state.
	player.kit.hooked = false
	for _i in 3:
		await physics_frame
	lobber.on_struck("ram", "", {})
	_t.eq("unreeling ram does not trigger bowl scatter", peer.knocks, 0)
	player.kit.hooked = true
	player.kit.on_body = true
	player.kit.anchor_body = lobber
	await physics_frame
	lobber.on_struck("ram", "", {})
	_t.eq("harpooned lobber ram scatters nearby pack mate", peer.knocks, 1)
	_t.eq("lobber increments bowl_scatters", lobber.bowl_scatters, 1)
	_t.check("scatter pushes peer outward", peer.last_knock_dir.x > 0.9, str(peer.last_knock_dir))
	# Verify Lobber suppresses giant cluster wedges at point-blank and against fast rolls.
	_t.check("point-blank lobber suppresses cluster wedge", not Lobber.should_cluster(3.0, 0.0, false))
	_t.check("mid-range slow target still triggers lobber cluster", Lobber.should_cluster(7.0, 0.0, false))
	_t.check("fast rolling ball suppresses lobber cluster wedge", not Lobber.should_cluster(7.0, 14.0, false))
	_t.check("cover-hidden slow target still triggers lobber cluster", Lobber.should_cluster(18.0, 2.0, true))
	stage.free()
