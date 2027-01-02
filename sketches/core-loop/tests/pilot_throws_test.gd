extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=15 timeout=180s
# slow: every throw flies out for real, at 60 and at 120 steps a second, as a machine and as a wreck
# guards: src/combat/combat.gd _wire_throw
# guards: src/combat/machine_throw.gd skips_on _skip_from lobs _live_lands _lands

# Each pilot throws a rammed machine in their own way. Sable's goes straight through the row. On the beat Rivet's skips from
# machine to machine, three at most, wherever they stand. The Cannon's flies over the front row and comes down on the machine
# looked at, and on the beat those close to it feel it too. Off the beat each stops in one machine. Nobody in line, no help.
# PLANT --plant-same-throw -> [Rivet's throw skips to machines off the line]: every pilot throws as Sable does
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const ClassDef := preload("res://src/core/class_def.gd")
const SABLE := "pylon_engineer"
const RIVET := "runner_gunner"
const CANNON := "remembered_cannon"
const PLACES := {
	# Ahead, and then to either side: no straight line goes through the three.
	"zigzag": [Vector2(7.0, 0.0), Vector2(11.0, 6.5), Vector2(15.0, -4.5), Vector2(19.0, 6.0)],
	# One close in front, a pile behind it. The look is on the pile.
	"lone": [Vector2(9.0, 0.0)],
	"pile": [Vector2(15.0, 0.0), Vector2(16.5, 3.4), Vector2(16.5, -3.4), Vector2(5.0, 0.6)],
}


func _suite() -> String:
	return "pilot_throws_test"


func _scenes() -> void:
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for weak: bool in [true, false]:
			var label := "%d Hz, %s: " % [hz, "a wreck" if weak else "a machine"]
			var plain := await _into(hz, weak, SABLE, "zigzag", 0.0)
			_t.check(label + "Sable's throw keeps to its line", plain.size() == 1 and plain[0] == 0, str(plain))
			var skips := await _into(hz, weak, RIVET, "zigzag", 0.0)
			_t.check(label + "Rivet's throw skips to machines off the line", skips.size() == 3, str(skips))
			# The planted fault has shown by now. The other throws would only cost it minutes on a busy machine.
			if T.plant_active("--plant-same-throw"):
				return
			_t.check(label + "off the beat it stops in the first", (await _into(hz, weak, RIVET, "zigzag", BEAT_S * 0.5)) == [0])
			_since_beat = 0.0
			var lone := await _into(hz, weak, RIVET, "lone", 0.0)
			_t.check(label + "Rivet's throw meets a lone machine once", lone.size() == 1 and _hit.size() == 1, "%d hits" % _hit.size())
			var through := await _into(hz, weak, SABLE, "pile", 0.0)
			_t.check(label + "Sable's throw meets the one in front", 3 in through, str(through))
			var lob := await _into(hz, weak, CANNON, "pile", 0.0)
			_t.check(label + "the Cannon's flies over it and lands on the pile", not 3 in lob and 0 in lob and lob.size() == 3, str(lob))
			_t.check(label + "off the beat it lands on one", (await _into(hz, weak, CANNON, "pile", BEAT_S * 0.5)) == [0])
		await _far_down(hz)


func _all() -> void:
	_listen()
	await _scenes()
	MusicBeat.heard = Callable()


# A machine far below takes longer to fall on than a flight lasts. The lob is still in the air by then.
func _far_down(hz: int) -> void:
	_game.run.class_def = ClassDef.by_id(CANNON)
	_hold([])
	_since_beat = 0.0
	var from := await _rings_at(hz, false)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var stands := _still(from + way * 15.0)
	stands.global_position.y = from.y - 20.0
	await _press((stands.global_position - _game.player.ball_position()).slide(Vector3.UP))
	for i in int(1.25 * hz):
		await physics_frame
	var thrown := instance_from_id(_first) as Node3D
	_t.check("%d Hz, a lob at a machine far below is not cut short" % hz, thrown != null and _game.combat.machine_throw.is_aloft(thrown))


# Which of the machines that stand there a throw hits, in the order of PLACES.
func _into(hz: int, weak: bool, pilot: String, stand: String, since: float) -> Array:
	# The game itself asks the pilot who plays how they throw.
	_game.run.class_def = ClassDef.by_id(SABLE if T.plant_active("--plant-same-throw") else pilot)
	_hold([])
	_since_beat = since
	var from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var aside := way.cross(Vector3.UP)
	var ids: Array[int] = []
	for place: Vector2 in PLACES[stand]:
		var stands := _still(from + way * place.x + aside * place.y)
		stands.max_hp = 1000.0
		stands.hp = 1000.0
		ids.append(stands.get_instance_id())
	await _press((instance_from_id(ids[0]).global_position - _game.player.ball_position()).slide(Vector3.UP))
	for i in int(2.5 * hz):
		await physics_frame
	var out := []
	for i in ids.size():
		if ids[i] in _hit:
			out.append(i)
	return out
