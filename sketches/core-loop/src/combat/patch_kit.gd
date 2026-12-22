extends Node

const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# Patch's two hooks in a row, once a turn has replaced the wire they laid.
# - "tie_crash": the machine hooked last flies into the machine hooked now.
# - "tie_pin": the machine hooked last flies to the wall hooked now and hangs there.

var ctx
var combat
var _flights: Array = []
var _pins: Array = []


func setup(ctx_ref, combat_ref) -> void:
	name = "PatchKit"
	ctx = ctx_ref
	combat = combat_ref
	ctx.player.line_tied.connect(_on_line_tied)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): reset())
	ctx.events.stage_content_cleared.connect(func(_reason: String): reset())
	ctx.events.player_died.connect(reset)


func reset() -> void:
	_flights.clear()
	_pins.clear()


func flying() -> Array:
	return _flights.map(func(f): return f["body"])


func pinned() -> Array:
	return _pins.map(func(p): return p["body"])


func _alive(body) -> bool:
	return is_instance_valid(body) and not DamageDoor.dead(body)


func _machine(body) -> bool:
	return _alive(body) and body.is_in_group("enemy")


# Bosses and rank machines stay where they are.
func _movable(body) -> bool:
	return _machine(body) and body.has_method("end_throw") and not body.has_method("_apply_posture") \
		and combat.target_class(body) != "boss"


func _on_line_tied(last: Node3D, now: Node3D, at: Vector3) -> void:
	if not _movable(last) or last == now:
		return
	var into_machine := _machine(now)
	if into_machine != bool(ctx.player.tree.knob("tie_crash")):
		return
	_flights = _flights.filter(func(f): return f["body"] != last)
	_pins = _pins.filter(func(p): return p["body"] != last)
	_flights.append({"body": last, "into": now if into_machine else null, "at": at, "left": Weapons.TIE_SECONDS, "hit": {}})
	combat.effects.arc(last.global_position, at, ctx.player.class_color())
	ctx.player.keep_chain()


func step(delta: float) -> void:
	for i in range(_flights.size() - 1, -1, -1):
		if not _fly(_flights[i], delta):
			_flights.remove_at(i)
	for i in range(_pins.size() - 1, -1, -1):
		var p: Dictionary = _pins[i]
		p["left"] = float(p["left"]) - delta
		if not _alive(p["body"]) or float(p["left"]) <= 0.0:
			_pins.remove_at(i)
			continue
		p["body"].end_throw()
		p["body"].velocity = Vector3.ZERO
		p["body"].global_position = p["at"]


# One step of a machine on its way. False once it is there, broken or out of time.
func _fly(f: Dictionary, delta: float) -> bool:
	var body = f["body"]
	if not _alive(body):
		return false
	var into = f["into"]
	if into != null and _alive(into):
		f["at"] = into.global_position
	var way: Vector3 = f["at"] - body.global_position
	var reach: float = combat.enemy_hull(body) + Weapons.TIE_TOUCH
	if into != null and _alive(into):
		reach += combat.enemy_hull(into)
	f["left"] = float(f["left"]) - delta
	if way.length() <= maxf(reach, Weapons.TIE_SPEED * delta):
		_arrive(f)
		return false
	if float(f["left"]) <= 0.0:
		return false
	body.end_throw()
	body.velocity = way.normalized() * Weapons.TIE_SPEED
	body.move_and_slide()
	return true


func _arrive(f: Dictionary) -> void:
	var body: Node3D = f["body"]
	var at: Vector3 = body.global_position
	var damage: float = Weapons.TIE_DAMAGE * combat.damage_mod(Weapons.ARC_CASTER)
	combat.effects.ring(at, Weapons.TIE_RADIUS, ctx.player.class_color())
	if f["into"] == null:
		body.knockdown(Weapons.PIN_SECONDS, Vector3.UP, 0.0)
		_pins.append({"body": body, "at": at, "left": Weapons.PIN_SECONDS})
	for other in combat.nearest_enemies(at, Weapons.TIE_RADIUS, 16):
		if not _alive(other):
			continue
		if not _movable(other):
			combat.strike(other, "arc", damage, "", "line")
			continue
		var aside: Vector3 = other.global_position - at
		var still: bool = f["into"] == null or other == f["into"]
		combat.apply_kit_hit(other, "arc", damage, Vector3(aside.x, 0.0, aside.z).normalized() + Vector3.UP * 0.3,
			{"knock": 0.0 if still else Weapons.TIE_KNOCK, "source": "line", "impact": "arc"})
	ctx.player.keep_chain()
