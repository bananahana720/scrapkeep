extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd sends_on
# guards: src/combat/machine_throw.gd _send_on

# A throw on the beat takes the ball's moves along: so many of the machines it hits fly on and hit another. One machine
# stands in the throw's way, another to the side behind it, where only the first one can reach it. Off the beat the moves
# are kept. The throw leaves the ball alone.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const BESIDE_M := 12.0
const BESIDE := deg_to_rad(17.0)

var _ready_to_send := 0
var _taken := 0


func _suite() -> String:
	return "throw_sends_on_test"


func _take() -> int:
	_taken = _ready_to_send
	return _ready_to_send


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	TornTools.on = false
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	_game.combat.machine_throw.fly_on = func() -> int: return _ready_to_send
	_game.combat.machine_throw.take_fly_on = _take
	_game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: _hit.append(victim.get_instance_id()))
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for sturdy: bool in [false, true]:
			_sturdy = sturdy
			var label := "%d Hz, %s: " % [hz, "the one it hits lives" if sturdy else "the one it hits ends"]
			var plain := await _sends(hz, 0, 0.0)
			_t.check(label + "without moves only the one in the way is hit", plain.first and not plain.beside, str(plain))
			var moves := await _sends(hz, 1, 0.0)
			_t.check(label + "with one move it flies on into the next", moves.first and moves.beside and moves.taken == 1, str(moves))
			_t.check(label + "and no further", not moves.last, str(moves))
			var two := await _sends(hz, 2, 0.0)
			_t.check(label + "with two moves that one flies on as well", two.beside and two.last, str(two))
			_t.check(label + "the ball rolls as without", moves.going.distance_to(plain.going) < 0.6, "%s and %s" % [moves.going, plain.going])
			var off := await _sends(hz, 1, BEAT_S * 0.5)
			_t.check(label + "off the beat the moves are kept", off.first and not off.beside and off.taken == 0, str(off))
	_keeps_the_ring()
	# The engine aborts as it closes if this is still set.
	MusicBeat.heard = Callable()


func _sends(hz: int, moves: int, since: float) -> Dictionary:
	_ready_to_send = moves
	_taken = 0
	_since_beat = since
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	for i in 2:
		await physics_frame
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var met := -1
	var ids: Array[int] = []
	var going := Vector3.ZERO
	var due := int(WAIT_S * hz)
	for i in 3 * hz:
		await physics_frame
		if met < 0:
			if first.hp < first.max_hp:
				met = i
				first.set_physics_process(true)
				_hit.clear()
			continue
		if i == met + due:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(-30.0))
			var hit := first.global_position + way * 6.0
			var aside := way.rotated(Vector3.UP, -BESIDE)
			var beside := hit + aside * BESIDE_M
			for at: Vector3 in [hit, beside, beside + aside.rotated(Vector3.UP, -BESIDE) * BESIDE_M]:
				var stands := _still(at)
				# Else it is as strong as ever: the shot of the same press leaves it standing, the throw does not.
				if _sturdy or ids.size() > 0:
					stands.max_hp = 1000.0
					stands.hp = 1000.0
				# One that was sent on has to move by itself.
				stands.set_physics_process(ids.size() < (2 if moves > 0 else 1))
				ids.append(stands.get_instance_id())
			_game.camera.snap((instance_from_id(ids[0]).global_position - _game.player.ball_position()).slide(Vector3.UP))
		if i == met + due + 1:
			_source.press = {"fire_pressed": true}
		if i == met + due + int(0.2 * hz):
			going = _game.player.state.velocity
		if i > met + due + int(1.5 * hz):
			break
	return {"first": not ids.is_empty() and ids[0] in _hit, "beside": ids.size() > 1 and ids[1] in _hit, "last": ids.size() > 2 and ids[2] in _hit, "taken": _taken, "going": going}


# The machine that rings for the next press is not sent off by the last throw, nor is one that joins it.
func _keeps_the_ring() -> void:
	_clear_away()
	var throws: MachineThrow = _game.combat.machine_throw
	# Close enough to the ball to be carried.
	var held := _still(_game.player.ball_position() + Vector3(0.0, 0.0, 9.0))
	var other := _still(_game.player.ball_position() + Vector3(4.0, 0.0, 0.0))
	var hulk := {"sends": MachineThrow.Sends.new()}
	hulk["sends"].left = 1
	throws.ringing = MachineThrow.Ring.new()
	throws.ringing.id = held.get_instance_id()
	throws.ringing.enemy = held
	throws.ringing.since = -1.0
	throws.sends_on(null, hulk, held, Vector3.BACK, RAM_MPS)
	_t.check("the one that rings stays for the next press", throws.ringing != null and hulk["sends"].left == 1)
	throws.wrecked(held, {})
	throws.sends_on(null, hulk, held, Vector3.BACK, RAM_MPS)
	_t.check("and as a wreck too", throws.ringing != null and hulk["sends"].left == 1)
	throws.wrecked(other, {})
	throws.sends_on(null, hulk, other, Vector3.BACK, RAM_MPS)
	_t.check("so does one that joins it", throws.carries(other.get_instance_id()) and hulk["sends"].left == 1)
	throws.carried(1).since = INF
	throws.sends_on(null, hulk, other, Vector3.BACK, RAM_MPS)
	_t.check("one that this hit made ring is sent on, the first stays", throws.carries(held.get_instance_id()) and not throws.carries(other.get_instance_id()) and hulk["sends"].left == 0)
	_t.check("and flies on as a wreck if it ends in the air", other.died.get_connections().any(func(link: Dictionary) -> bool: return link.callable.get_method() == &"_ended"))
	# The Cannon's throw comes down from above, and sends on those it lands beside.
	throws.ringing = null
	hulk["sends"].left = 1
	held.max_hp = 1000.0
	held.hp = 1000.0
	var down := held.global_position
	hulk.merge({"at": down, "vel": Vector3.ZERO, "radius": 0.5, "heft": 1.0, "once": false, "hit": {other.get_instance_id(): true},
		"lob": {"from": down + Vector3.FORWARD * 20.0, "to": down, "lasts": 0.01, "since": 0.0, "mps": RAM_MPS}})
	throws.lobs(hulk, 0.02)
	_t.check("a throw from above sends on the one it falls on", hulk["sends"].left == 0)
	_hits_once(throws)


# A machine that is sent on, hits one that lives and ends of its own hit flies on as a wreck. It does not hit that one again.
func _hits_once(throws: MachineThrow) -> void:
	_clear_away()
	var flies := _still(_spot("open") + Vector3(0.0, 0.0, 9.0))
	var lives := _still(_spot("open") + Vector3(0.0, 0.0, 14.0))
	flies.max_hp = 1000.0
	flies.hp = 1000.0
	var hulk := {"sends": MachineThrow.Sends.new()}
	hulk["sends"].left = 2
	hulk["sends"].any = true
	throws.sends_on(null, hulk, flies, Vector3.BACK, RAM_MPS)
	flies.hp = 1.0
	flies.velocity = Vector3.BACK * RAM_MPS
	throws.has_hit(flies, lives, RAM_MPS)
	var wrecks: Array = throws.sent.filter(func(one: Dictionary) -> bool: return one.get("of") == flies.get_instance_id())
	_t.check("its wreck does not hit the same one again", wrecks.size() == 1 and wrecks[0]["hit"].has(lives.get_instance_id()), str(wrecks))
