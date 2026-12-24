# smoke: solo timeout=300s fixed-fps=120
extends SceneTree

# What the Lamp Warden's fight tells a newcomer without a word. A blow on him while his cage is shut has no look of a hit
# and rings the cage; one on the open Warden breaks him, and the ball that leans on him just after is not told no. His cage falls
# open before he can be struck and shuts again. Of two lit tubes one is pointed out, and it stays so while the ball swings
# between them, until the ball is clearly at the other. And the torn plate's lid lies flat.
# PLANT --plant-never-shut -> [a blow on the shut Warden is refused]
# PLANT --plant-mark-jumps -> [the mark stays on its tube while the ball swings]
# Evidence limit: the blows are struck by the test and the ball is placed. How it looks is for the drawn run
# (scripts/caisson-moments.mjs reads).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("lamp_warden_reads_test")
var _game
var _warden
var _fight
var _refused := 0


func _initialize() -> void:
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(4):
			break
	_warden = _game.flow.warden
	for i in 900:
		if _warden.mount_driver.caisson != null:
			break
		await physics_frame
	_fight = _warden.mount_driver.caisson
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", _fight != null):
		if T.plant_active("--plant-never-shut"):
			_warden.spec.erase("is_shut")
		if T.plant_active("--plant-mark-jumps"):
			_fight.point_gain = 0.0
		_game.events.strike_deflected.connect(func(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
			_refused += int(enemy == _warden))
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _shut_and_open(hz)
			for left in [3, 2]:
				await _one_mark(hz, left)
		_lid()
	Engine.physics_ticks_per_second = rate
	StageLocks.active = locks
	_game.free()
	quit(t.verdict())


func _shut_and_open(hz: int) -> void:
	var cage = _fight.cage
	_fight.rig.drain(4)
	_fight.lose(4)
	_warden.posture_model().chunks = 4
	_at_rest(_fight.centre + Vector3(0, 2, 26))
	await _pass(1.5)
	t.eq("%d Hz: his cage stands shut" % hz, cage.open_share(), 0.0)
	var hp: float = _warden.hp
	_refused = 0
	_strike()
	t.check("%d Hz: a blow on the shut Warden is refused" % hz, _refused == 1 and _warden.hp == hp and _warden.chunks_left() == 4,
		"%d refused, %d pieces left" % [_refused, _warden.chunks_left()])
	t.check("%d Hz: and the cage rings" % hz, cage.ringing())
	await _pass(1.0)
	t.check("%d Hz: once" % hz, not cage.ringing())
	_warden.open_guard(3.0)
	await _pass(0.3)
	t.eq("%d Hz: his cage is down when he can be struck" % hz, cage.open_share(), 1.0)
	_refused = 0
	_strike()
	t.check("%d Hz: a blow on the open Warden breaks him" % hz, _refused == 0 and _warden.chunks_left() == 3, "%d pieces left" % _warden.chunks_left())
	await _pass(0.1)
	_strike()
	t.check("%d Hz: the ball that has just broken him is not told no" % hz, not cage.ringing())
	await _pass(1.5)
	t.eq("%d Hz: then the cage is shut again" % hz, cage.open_share(), 0.0)


# The ball swings across the line on which both mouths are equally far, then goes to the mouth that is not pointed out.
func _one_mark(hz: int, left: int) -> void:
	var label := "%d Hz, %d pieces" % [hz, left]
	_fight.rig.drain(left)
	_warden.posture_model().chunks = left
	_fight.lose(left)
	_at_rest(_fight.centre + Vector3(0, 2, 10))
	await _pass(1.2)
	if not t.check(label + ": two tubes are lit", _fight.lit >= 0 and _fight.alternate >= 0 and _fight.lit != _fight.alternate):
		return
	var here: Vector3 = _fight.mouth(_fight.lit)
	var there: Vector3 = _fight.mouth(_fight.alternate)
	var across := (there - here).slide(Vector3.UP).normalized()
	var middle := (here + there) * 0.5
	var seen := []
	for swing in 8:
		_at_rest(_over(middle + across * (8.0 if swing % 2 == 0 else -8.0)))
		await _pass(0.15)
		seen.append(_marked())
	var jumps := range(1, seen.size()).filter(func(i: int) -> bool: return seen[i] != seen[i - 1]).size()
	t.eq(label + ": the mark stays on its tube while the ball swings", jumps, 0)
	var other: int = _fight.alternate if _marked() == _fight.lit else _fight.lit
	_at_rest(_over(_fight.mouth(other).lerp(_fight.centre, 0.35)))
	await _pass(0.15)
	t.eq(label + ": a ball clearly at the other one moves it", _marked(), other)


# The tube the one mark is at.
func _marked() -> int:
	var marks: Array = _fight.targets(_warden)
	if marks.size() != 1:
		return -1
	var at: Vector3 = marks[0]["at"]
	return _fight.lit if at.distance_to(_fight.mouth(_fight.lit)) < at.distance_to(_fight.mouth(_fight.alternate)) else _fight.alternate


func _lid() -> void:
	_fight.rig.drain(1)
	var plates: Array = _fight.rig.deck.find_children("KnockPlate", "MeshInstance3D", true, false).filter(func(plate: MeshInstance3D) -> bool:
		return plate.is_visible_in_tree())
	t.eq("one plate lies in the floor", plates.size(), 1)
	t.check("nothing on it stands up like a ramp", (plates[0].global_transform * plates[0].get_aabb()).size.y < 1.0)


func _strike() -> void:
	_warden.fleet.combat.strike(_warden, "ram", 60.0)


func _over(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.3)


func _at_rest(at: Vector3) -> void:
	_game.player.reset_to(at, Vector3.ZERO)


func _pass(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		_game.run.hp = 100000.0
		await physics_frame
