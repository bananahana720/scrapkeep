extends SceneTree
# smoke: solo fixed-fps=90

const T := preload("res://tests/support/t.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

var t := T.new("caisson_fight_test")
var game
var player
var warden
var fight
var knocks := []
var clock := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(4):
			break
	warden = game.flow.warden
	fight = warden.mount_driver.caisson
	game.events.caisson_knock.connect(func(at: Vector3, speed: float): knocks.append([clock, at, speed]))
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", fight != null):
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _knock(hz)
		Engine.physics_ticks_per_second = rate
		await _wrong_tube()
		await _fall(false)
		await _fall(true)
	StageLocks.active = locks
	quit(t.verdict())


func _knock(hz: int) -> void:
	fight.lose(4)
	knocks.clear()
	var centre: Vector3 = fight.centre
	player.reset_to(centre + Vector3(0, 4, -13), Vector3.BACK * 16)
	for tick in 2 * hz:
		clock = float(tick) / hz
		await physics_frame
		if knocks.size() == 3:
			break
	if not t.check("%d Hz: one knock, two answers" % hz, knocks.size() == 3, str(knocks)):
		return
	var mouth: Vector3 = fight.mouth(fight.lit)
	t.check("%d Hz: the echo comes from the lit mouth" % hz,
		knocks[0][1] == centre and knocks[1][1] == mouth and knocks[2][1] == mouth)
	t.near("silence before the answer", knocks[1][0] - knocks[0][0], Fight.ANSWER, 2.0 / hz)
	t.near("one extra knock", knocks[2][0] - knocks[1][0], Fight.ECHO, 2.0 / hz)
	t.check("the dust lasts until the slab lands", not fight.rig.falls.is_empty())
	player.reset_to(centre + Vector3(0, 13, 26), Vector3.FORWARD * 4)
	for tick in hz / 2:
		await physics_frame


func _wrong_tube() -> void:
	var way = fight.ways[(fight.lit + 1) % 3]
	var lip: Transform3D = way.frame(way.total - 3.0)
	player.reset_to(lip.origin + lip.basis.y * way.lift(way.total - 3.0), lip.basis.z * 30.0)
	var seen := false
	for i in 30:
		await physics_frame
		seen = seen or fight.riding >= 0
	t.check("another tube still launches without opening the core", seen and fight.lit == -1 and not warden.staggered())


# Plant a stop on the actual hit signal. Sample before the next tick can cover it up.
func _fall(plant: bool) -> void:
	var rig: Rig = fight.rig
	var p: Vector3 = fight.centre + Vector3.UP * 1.2
	var speeds := []
	warden.hit_player.connect(func(_damage: float, _shove: Vector3):
		if plant:
			player.set_velocity_now(Vector3.ZERO)
		speeds.append(player.state.velocity.length()), CONNECT_ONE_SHOT)
	rig.loosen(warden.terrain, p)
	player.reset_to(p, Vector3.RIGHT * 14.0)
	await physics_frame
	rig.drop(Rig.WARN, warden, null)
	if t.check("the falling slab hit once", speeds.size() == 1, str(speeds)):
		t.eq("planted stop detected" if plant else "slab preserves the roll", speeds[0] < 6.0, plant)
	t.check("cruise carries a ball beyond the mark", 14.0 * Rig.WARN > Rig.DANGER + 1.0)
