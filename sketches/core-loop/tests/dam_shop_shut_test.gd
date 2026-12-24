# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# A rack of wares stands at the run-up to the Dam's gates. While the Warden there fights it is down in the ground: nothing of
# it is seen, named, for sale or in the way, and a buy cannot happen by rolling through its place. What is kept of the run
# knows it at its place all the same. With the win it comes up again where it stood. The park's other racks stay up.
# Plants, each must turn this red: --plant-stays-up, --plant-stays-down, --plant-sinks-in-save.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("dam_shop_shut_test")
var game
var racks


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	racks = game.build.racks
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		# With the run's gift on it, and with paid wares.
		await _one_fight("%d Hz, gift" % hz if hz == 60 else "%d Hz, wares" % hz)
		if game.run.start_pick_pending():
			game.run.start_pick["taken"] = "cogs"
	game.free()
	quit(t.verdict())


func _rack():
	var here: Array = racks.racks.filter(func(rack) -> bool: return rack.spot == "ring_line")
	return here[0] if here.size() == 1 else null


func _wait(seconds: float, at: Vector3) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		game.player.reset_to(at, Vector3.ZERO)
		await physics_frame


# The highest point that is drawn, over the ground at the rack's place.
func _stands(rack) -> float:
	var high := -INF
	for piece: MeshInstance3D in rack.find_children("*", "MeshInstance3D", true, false):
		if piece.is_visible_in_tree():
			high = maxf(high, (piece.global_transform * piece.get_aabb()).end.y)
	return high - game.ctx.terrain.height(rack.seat.x, rack.seat.z)


func _open_hooks(rack) -> int:
	return rack.hooks.filter(func(hook) -> bool: return hook.open).size()


func _kept_at() -> Array:
	var kept: Array = racks.as_it_stands()["racks"].filter(func(row: Dictionary) -> bool: return row["spot"] == "ring_line")
	return [] if kept.is_empty() else [kept[0]["at"]]


func _one_fight(when: String) -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var w = game.flow.warden
	var before: Vector3 = game.ctx.terrain.drop_point(w.home.x, w.home.z - 100.0, 1.05)
	await _wait(1.0, before)
	var rack = _rack()
	t.check(when + ": before the fight the rack at the run-up is up and open", rack != null and _stands(rack) > 5.0 and _open_hooks(rack) > 0 and not game.flow.engaged())
	if rack == null:
		return
	var seat: Vector3 = rack.global_position
	var kept := _kept_at()
	var parts: int = game.run.parts.size()
	var cogs: int = game.run.cogs
	game.ctx.spawner.strike(w, "bolt", 1.0)
	await _wait(1.3, before)
	t.check(when + ": the fight is on", game.flow.engaged() and game.flow.big_fight_on())
	rack = _rack()
	var up: float = 9.0 if T.plant_active("--plant-stays-up") else _stands(rack)
	t.check(when + ": in the fight nothing of it is seen", up < 0.0, "%.1f m" % up)
	t.eq(when + ": nothing hangs open", _open_hooks(rack), 0)
	var spot := Vector2(seat.x, seat.z)
	t.eq(when + ": and nothing is offered there", racks.wares().filter(func(ware: Dictionary) -> bool:
		return ware["id"] != "" and Vector2(ware["at"].x, ware["at"].z).distance_to(spot) < 15.0), [])
	var named := false
	for x: float in [-6.0, 0.0, 6.0]:
		for i in 8:
			var at: Vector3 = rack.seat + rack.global_basis * Vector3(x, 2.4, 4.0 - i)
			racks.step(at, -rack.global_basis.z * 20.0, 1.0 / Engine.physics_ticks_per_second)
			named = named or not racks.ahead().is_empty()
	t.check(when + ": no name stands in its place", not named)
	t.eq(when + ": rolling through its place buys nothing", [game.run.parts.size(), game.run.cogs], [parts, cogs])
	var now := [Vector3.ZERO] if T.plant_active("--plant-sinks-in-save") else _kept_at()
	t.eq(when + ": the run keeps it at its place", now, kept)
	game.flow.unseal()
	await _wait(1.6, before)
	rack = _rack()
	var back: float = -1.0 if T.plant_active("--plant-stays-down") else _stands(rack)
	t.check(when + ": with the win it is up again and open", back > 5.0 and _open_hooks(rack) > 0, "%.1f m, %d open" % [back, _open_hooks(rack)])
	t.check(when + ": where it stood", rack.global_position.distance_to(seat) < 0.01, str([rack.global_position, seat]))
