extends Node

# A stand-in for combat's spawner, so the spine tests can check the Warden gate, the
# objective and the crush pass-through without depending on writer A's module. It
# follows A's plating rule from DEMO-SPEC: ball contacts punch for heft times their
# force, weapons punch for their damage, a hit below plating chips 20%. It lives in a
# subfolder so the smoke runner does not run it as a test.

const STRIKE_DAMAGE := {
	"stomp": [30.0, 1.1],
	"ram": [14.0, 1.3],
	"slam": [0.0, 1.2],
}
const CONTACT_KINDS := ["stomp", "ram", "slam"]
const CRUISE_TIER := 1
const CHASER_HP := 80.0

var ctx
var strikes: Array[Dictionary] = []
# Combat's name for the blow being told; these blows have none of their own, so it stays empty.
var last_impact := {}
# A test can hold deaths back to model a spawner that records the kill late; the
# contract says the kill is recorded on the tick HP reaches 0, and flow must not open
# the gates early if one does not.
var delay_deaths := false
var _pending: Array[Node3D] = []
var _strike := {}


class DoubleEnemy:
	extends CharacterBody3D

	signal died(at: Vector3, scrap_value: int)

	var kind := ""
	var hp := 1.0
	var max_hp := 1.0
	var plating := 0.0
	var dead := false
	var knocks := 0

	func knock(_direction: Vector3, _force: float) -> void:
		knocks += 1

	func flash() -> void:
		pass

	func hang(at: Vector3, lean: Basis, _delta: float) -> void:
		global_transform = Transform3D(lean, at)

	func unhang(_thrown: Vector3) -> void:
		global_basis = Basis.IDENTITY

	func resting_place() -> Callable:
		return Callable()


# What a blow would do, asked before it lands: this stand-in promises nothing.
func resolve(_enemy: Node3D, _kind: String, _force: float) -> Dictionary:
	return {"dealt": 0.0}


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "SpawnerDouble"


func read_ahead(_kind: String) -> void:
	pass


func spawn_enemy(kind: String, at: Vector3, _affix_id := "") -> Node3D:
	var enemy := DoubleEnemy.new()
	enemy.kind = kind
	var def: Dictionary = ctx.flow.stage_def()
	match kind:
		"warden":
			enemy.max_hp = def["warden_hp"]
			enemy.plating = def["warden_plating"]
		_:
			enemy.max_hp = CHASER_HP
	enemy.hp = enemy.max_hp
	enemy.add_to_group("enemy")
	enemy.collision_layer = 0
	enemy.collision_mask = 0
	enemy.set_collision_layer_value(3, true)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.0
	capsule.height = 3.0
	shape.shape = capsule
	enemy.add_child(shape)
	ctx.root.add_child(enemy)
	enemy.global_position = at + Vector3.UP * 1.5
	ctx.events.enemy_spawned.emit(enemy, kind)
	return enemy


func punch_of(kind: String, force: float) -> float:
	if STRIKE_DAMAGE.has(kind):
		var row: Array = STRIKE_DAMAGE[kind]
		return (row[0] + force * row[1]) * ctx.run.heft()
	return force


func strike(enemy: Node3D, kind: String, force: float) -> void:
	if not is_instance_valid(enemy) or enemy.dead:
		return
	var punch := punch_of(kind, force)
	var plating := plating_of(enemy)
	strikes.append({"kind": kind, "force": force, "punch": punch, "plating": plating})
	var full := punch >= plating
	var amount := punch if full else 0.2 * punch
	_strike = {"enemy": enemy, "result": {"punch": punch, "plating": plating, "full": full, "dealt": amount, "part": ""}}
	ctx.events.enemy_struck.emit(enemy, kind, force)
	if not full:
		ctx.events.strike_deflected.emit(enemy, kind, punch, plating)
	_strike = {}
	enemy.hp -= amount
	if enemy.hp <= 0.0:
		enemy.dead = true
		if delay_deaths:
			_pending.append(enemy)
		else:
			_die(enemy)


func pending_strike_source() -> String:
	return ""


func nearest_enemies(_at: Vector3, _reach: float, _limit: int, _exclude: Array = []) -> Array[Node3D]:
	return []


func pending_strike_result(enemy: Node3D) -> Dictionary:
	return _strike.result if _strike.get("enemy") == enemy else {}


func finish_pending() -> void:
	for enemy in _pending:
		if is_instance_valid(enemy):
			_die(enemy)
	_pending.clear()


func _die(enemy: Node3D) -> void:
	ctx.run.record_kill(enemy.kind, enemy.global_position, 0)
	enemy.died.emit(enemy.global_position, 0)
	enemy.queue_free()


func punch_now() -> float:
	var speed: float = ctx.player.planar_velocity().length()
	return punch_of("ram", speed) if ctx.player.speed_tier() >= CRUISE_TIER else 0.0


func plating_of(enemy: Node3D) -> float:
	return enemy.plating if is_instance_valid(enemy) else 0.0


func integrity_of(enemy: Node3D) -> float:
	if not is_instance_valid(enemy):
		return 1.0
	return clampf(enemy.hp / enemy.max_hp, 0.0, 1.0)


func would_crush(enemy: Node3D, kind: String, force: float) -> bool:
	if not is_instance_valid(enemy) or enemy.dead:
		return false
	return plating_of(enemy) == 0.0 and punch_of(kind, force) >= enemy.hp
