# smoke: solo timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Five places in the yard, from the foot of a gate to the river's mouth.
const PLACES := [Vector2(0, 530), Vector2(-20, 505), Vector2(22, 575), Vector2(0, 490), Vector2(-20, 594)]
const SECONDS := 20.0

var t := T.new("dam_wait_test")
var game
var hits := 0
var _hz := Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


# Whoever waits in the yard pays for it, at every clock and with the first piece still hanging. Whoever rolls and
# turns once under the warning does not.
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
	game.events.player_hit.connect(func(_amount, source): if source == "warden": hits += 1)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		game.flow.enter_stage(1, Vector3.ZERO, false)
		await physics_frame
		await physics_frame
		var w = game.flow.warden
		game.player.reset_to(game.ctx.terrain.drop_point(0, 530, 1.05))
		game.ctx.spawner.strike(w, "ram", 1.0)
		for place: Vector2 in PLACES:
			await _wait(place, hz)
		await _turn(w.mount_driver, hz)
	Engine.physics_ticks_per_second = _hz
	game.free()
	quit(t.verdict())


func _wait(place: Vector2, hz: int) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(place.x, place.y, 1.05))
	hits = 0
	var first := -1.0
	for tick in int(SECONDS * hz):
		await physics_frame
		game.run.hp = game.run.max_hp
		if hits > 0 and first < 0.0:
			first = float(tick) / hz
	t.check("%d Hz: ten still seconds at %s cost a big hit" % [hz, place], first >= 0.0 and first <= 10.0, "first after %.1f s, %d hits" % [first, hits])


func _turn(d, hz: int) -> void:
	var p = game.player
	for speed in [15.0, 24.0]:
		d.vent.clear()
		p.reset_to(game.ctx.terrain.drop_point(-10, 490, 1.05), Vector3.BACK * speed)
		game.camera.yaw = PI
		p.source.hold = {"move": Vector2.UP * -1.0}
		await physics_frame
		hits = 0
		d.vent.arm(game, game.ctx.terrain, d.vent.predict(p.shown_position(), p.planar_velocity()))
		for tick in int(1.4 * hz):
			if tick == int(0.45 * hz):
				p.source.hold = {"move": Vector2.RIGHT}
			await physics_frame
			d.vent.cooldown = 3.0
		p.source.hold.clear()
		t.eq("%d Hz: one turn at %d m/s is enough" % [hz, speed], hits, 0)
