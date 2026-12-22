# smoke: solo fixed-fps=90 timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("park_reactor_jump_release_test")
var game


func _initialize() -> void:
	_run.call_deferred()


# The water carries a ball from below and never holds it: a jump leaves it, and above it only gravity rules.
func _run() -> void:
	for along in [4.0, 17.0, 30.0]:
		var height := Count.RISE * pow(along / Count.RUN, 2.0)
		var climb: float = 2.0 * Count.RISE * along / (Count.RUN * Count.RUN) * 24.0
		var on := Vector3(0, climb, 24.0)
		t.check("the water holds a ball at %d m" % along, Count.lift(Count.RUN - along, height, on, 26.0).y > 0.0)
		t.eq("it leaves a jumping ball alone at %d m" % along, Count.lift(Count.RUN - along, height + 0.5, on + Vector3.UP * 13.0, 26.0), Vector3.ZERO)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	game.player.reset_to(game.ctx.terrain.drop_point(0, 520, 1.05))
	game.ctx.spawner.strike(game.flow.warden, "ram", 1.0)
	var plain := await _ride(false)
	var jumped := await _ride(true)
	t.check("both balls ride the sheet", plain.rode and jumped.rode)
	t.check("a jump off the sheet rises clear of the ride", jumped.high >= plain.high + 1.5, str([plain, jumped]))
	t.check("and keeps its speed", jumped.speed >= plain.speed - 1.0, str([plain, jumped]))
	game.free()
	quit(t.verdict())


# How high the ball is, half a second after the foot of the ride.
func _ride(jump: bool) -> Dictionary:
	var p = game.player
	var d = game.flow.warden.mount_driver
	var hz := Engine.physics_ticks_per_second
	for tick in hz * 12:
		if d.sheet_live() and d.count.time < Count.COUNT + 0.5:
			break
		await physics_frame
	var foot: Vector3 = d.foot(game.flow.warden)
	p.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z + 1.0, 1.05), Vector3.BACK * 24.0)
	var rode := false
	for tick in hz / 2:
		if jump and tick == hz / 5:
			p.source.press["jump_pressed"] = true
		await physics_frame
		rode = rode or d.riding
	var out := {"rode": rode, "high": p.shown_position().y, "speed": p.planar_velocity().length()}
	p.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))
	return out
