extends "res://tests/graze_test.gd"
# guards: src/movement/player_ball.gd _turned_from _finishes _bounces_back _left_after _try_crush _rebound
# smoke: solo fixed-fps=60 timeout=300s

# A light machine that lives through a ram gives way: the ball rolls on with most of its speed, straight ahead, and the
# machine flies to the side, out of its way. A row of them slows the ball, one after another. The side of one costs less.
# Two or three met at once, or one a step after the other, all give way, and the ball stays on its line.
# A heavy machine that lives through the ram throws the ball back. One that the ram wrecks costs a third and never does.
# Seen red by hand: `_finishes` in _rebound() of player_ball.gd answering false (the wrecks), `_turned_from` answering false (the plated
# brute at 90 Hz), and only `_rigid.is_unlaunched()` in _knocks_aside() of player_ball.gd (the packs).
# PLANT --plant-stands -> [90 Hz, a ram at 26 m/s: the ball rolls on]: no machine gives way, so the ball bounces back

const LIGHT := "chaser"
const SHARE := 0.85
const SHARE_OFF := 0.03
const STRAIGHT := 0.05
# Where the machine is a third of a second after the ram: this far beside the ball's way.
const ASIDE_M := 1.5
# Machines side by side, by how far they stand to the side and how much farther ahead than the nearest.
const PACKS := {
	"two side by side": [Vector2(-1.65, 0.0), Vector2(1.65, 0.0)],
	"two, one 0.05 m behind": [Vector2(-1.65, 0.0), Vector2(1.65, 0.05)],
	"two, one 0.2 m behind": [Vector2(-1.65, 0.0), Vector2(1.65, 0.2)],
	"two, one 0.5 m behind": [Vector2(-1.65, 0.0), Vector2(1.65, 0.5)],
	"two, askew": [Vector2(-1.9, 0.0), Vector2(1.7, 0.6)],
	"three": [Vector2(-1.65, 0.0), Vector2(1.65, 0.0), Vector2(0.0, 0.8)],
	"three, each a little behind": [Vector2(-1.65, 0.0), Vector2(1.65, 0.2), Vector2(0.0, 0.9)],
}
const PACK_STRAIGHT := 0.12
# A rammed machine stays within reach: this far from where it stood once it has come to rest, and not behind.
const REACH_M := 10.0
const RESTS_S := 1.2
# Heavy machines in full health and the speeds of a ram that wrecks them.
const WRECKS := {"boom_tender": [22.0, 29.0, 34.0], "hooker": [22.0, 29.0, 34.0]}
const WRECK_SHARE := 0.67
const ROW := 4
const ROW_GAP_M := 5.0

var _rams := {}


func _suite() -> String:
	return "roll_on_test"


func _all() -> void:
	_game.player.heft_of = func() -> float: return 1.0
	_game.combat.heft_override = 1.0
	_game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram":
			_rams[enemy] = int(_rams.get(enemy, 0)) + 1)
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for speed: float in [14.0, 26.0, 34.0]:
			await _one(speed, 0.0, hz)
		await _one(26.0, 1.6, hz)
		for kind: String in WRECKS:
			for speed: float in WRECKS[kind]:
				await _heavy(kind, speed, true, hz)
			await _heavy(kind, 29.0, false, hz)
		await _plated(hz)
		await _row(hz)
		for label: String in PACKS:
			await _pack(label, hz)


func _light(at: Vector3) -> Node3D:
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(LIGHT), at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	enemy.max_hp = 100000.0
	enemy.hp = enemy.max_hp
	_stand(enemy, at.x, at.z)
	if T.plant_active("--plant-stands"):
		enemy.kind = "warden"
	return enemy


# The ball goes back first, or the next machine is set down on it.
func _clear_ground() -> void:
	_game.player.reset_to(_spot("open"))
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _one(speed: float, beside: float, hz: int) -> void:
	_clear_ground()
	var spot := _spot("open")
	var enemy := _light(spot + Vector3(beside, 0.0, 9.0))
	for i in 2:
		await physics_frame
	_rams.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	var came := speed
	var met := -1
	for i in hz:
		if met < 0:
			came = _game.player.planar_velocity().length()
		await physics_frame
		if met < 0 and _rams.has(enemy):
			met = i
			# From here on it flies by its own rules.
			enemy.set_physics_process(true)
		@warning_ignore("integer_division")
		if met >= 0 and i >= met + hz / 3:
			break
	var now: Vector3 = _game.player.planar_velocity()
	var label := "%d Hz, a ram at %.0f m/s%s: " % [hz, speed, " on its side" if beside > 0.0 else ""]
	var share := now.length() / came
	_t.check(label + "the ball rolls on", met >= 0 and now.z > 0.0 and share >= SHARE - SHARE_OFF and share <= (1.0 if beside > 0.0 else SHARE + SHARE_OFF), "%.0f %% left" % (share * 100.0))
	_t.check(label + "straight ahead", absf(now.x) <= now.length() * STRAIGHT, "%.1f m/s to the side" % now.x)
	_t.check(label + "the machine lies beside its way", absf(enemy.global_position.x - spot.x) >= ASIDE_M, "%.1f m" % (enemy.global_position.x - spot.x))
	for i in int(RESTS_S * hz):
		await physics_frame
	var flew: Vector3 = (enemy.global_position - spot - Vector3(beside, 0.0, 9.0)).slide(Vector3.UP)
	_t.check(label + "it comes to rest within reach, not behind", flew.length() <= REACH_M and flew.z >= 0.0, "%.1f m, %.1f of them ahead" % [flew.length(), flew.z])
	_t.check(label + "it took its damage, once", enemy.hp < enemy.max_hp and _rams.get(enemy, 0) == 1, "%d rams" % _rams.get(enemy, 0))


func _heavy(kind: String, speed: float, wrecked: bool, hz: int) -> void:
	_clear_ground()
	var spot := _spot("open")
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(kind), spot + Vector3(0.0, 30.0, 9.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	if not wrecked:
		enemy.max_hp = 100000.0
	enemy.hp = enemy.max_hp
	_stand(enemy, spot.x, spot.z + 9.0)
	for i in 2:
		await physics_frame
	_rams.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	var came := speed
	var met := -1
	for i in hz:
		if met < 0:
			came = _game.player.planar_velocity().length()
		await physics_frame
		if met < 0 and not _rams.is_empty():
			met = i
		@warning_ignore("integer_division")
		if met >= 0 and i >= met + hz / 6:
			break
	var now: Vector3 = _game.player.planar_velocity()
	var fell: bool = not is_instance_valid(enemy) or enemy.is_dead()
	var says := "%.1f m/s of %.1f, wrecked %s" % [now.z, came, fell]
	var label := "%d Hz, a ram at %.0f m/s on a heavy %s: " % [hz, speed, kind]
	if wrecked:
		_t.check(label + "it is wrecked and the ball rolls on", fell and now.z >= came * (WRECK_SHARE - SHARE_OFF) and absf(now.x) <= now.length() * STRAIGHT, says)
	else:
		_t.check(label + "it lives and throws the ball back", met >= 0 and not fell and now.z < 0.0, says)


# A plated machine that throws the ball back takes one blow for it, not one more while the ball flies away.
func _plated(hz: int) -> void:
	for speed: float in [22.0, 25.0, 29.0]:
		await _heavy("plated_brute", speed, false, hz)
		var blows: int = _rams.values().max() if not _rams.is_empty() else 0
		_t.check("%d Hz, a ram at %.0f m/s on a plated brute is one blow" % [hz, speed], blows == 1, "%d" % blows)


func _row(hz: int) -> void:
	_clear_ground()
	var spot := _spot("open")
	var row := range(ROW).map(func(k: int) -> Node3D: return _light(spot + Vector3(0.0, 0.0, 8.0 + ROW_GAP_M * k)))
	for i in 2:
		await physics_frame
	_rams.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, 30.0))
	for i in 2 * hz:
		await physics_frame
		if _game.player.ball_position().z > spot.z + 8.0 + ROW_GAP_M * ROW:
			break
	var left: float = _game.player.planar_velocity().length()
	var least := 30.0 * pow(SHARE - SHARE_OFF, ROW)
	_t.check("%d Hz, a row of %d: each is rammed once and each costs its share" % [hz, ROW],
		row.all(func(enemy) -> bool: return _rams.get(enemy, 0) == 1) and left >= least and left <= 30.0 * pow(SHARE + SHARE_OFF, ROW),
		"%.1f m/s left of 30, rams %s" % [left, str(_rams.values())])


func _pack(label: String, hz: int) -> void:
	_clear_ground()
	var spot := _spot("open")
	var pack: Array = PACKS[label].map(func(at: Vector2) -> Node3D: return _light(spot + Vector3(at.x, 0.0, 9.0 + at.y)))
	for i in 2:
		await physics_frame
	_rams.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, 26.0))
	var came := 26.0
	var met := -1
	for i in hz:
		if met < 0:
			came = _game.player.planar_velocity().length()
		await physics_frame
		if met < 0 and not _rams.is_empty():
			met = i
		@warning_ignore("integer_division")
		if met >= 0 and i >= met + hz / 5:
			break
	var now: Vector3 = _game.player.planar_velocity()
	var rammed := pack.filter(func(enemy) -> bool: return _rams.get(enemy, 0) == 1).size()
	var says := "%s m/s of %.1f, rams %s" % [now.snapped(Vector3.ONE * 0.1), came, str(_rams.values())]
	_t.check("%d Hz, %s: the ball rolls on through all of them" % [hz, label],
		now.z >= came * pow(SHARE - SHARE_OFF, pack.size()) and now.z <= came * (1.0 - (1.0 - SHARE) * 0.5) and absf(now.x) <= now.length() * PACK_STRAIGHT, says)
	_t.check("%d Hz, %s: each takes its blow once" % [hz, label], rammed == pack.size(), says)
