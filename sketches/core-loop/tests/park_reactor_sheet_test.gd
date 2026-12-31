# PLANT --plant-no-lift -> [60 Hz at 0 m lifts on the visible water]
extends SceneTree

const Dam := preload("res://src/combat/warden_dam.gd")
const Events := preload("res://src/core/game_events.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("park_reactor_sheet_test")


# Hold a measured contact fixed for longer than the damage grace period.
# Only the drum, the pressure clock and the wave advance.
class Yard extends Node:
	var home := Vector3(0, 22, 590)
	var hp := 100.0
	var at := Vector3.ZERO
	var linear_velocity := Vector3.BACK * 20.0
	var intent := {"brake_held": false}
	var shoves: Array[Vector3] = []
	var lift := 0.0
	var facts := Events.new()
	var state := {"grounded": true}
	var posture := Dam.GatePosture.new()
	var fleet: Yard:
		get: return self
	var ctx: Yard:
		get: return self
	var player: Yard:
		get: return self
	var flow: Yard:
		get: return self
	var tuning: Yard:
		get: return self
	var terrain: Yard:
		get: return self
	var root: Yard:
		get: return self
	var world: Yard:
		get: return self

	func held_heading() -> Vector3:
		return Vector3.ZERO

	func engaged() -> bool: return true
	func shut_launcher(_id: String, _shut: bool) -> void: pass
	func shown_position() -> Vector3: return at
	func planar_velocity() -> Vector3: return linear_velocity
	func body() -> Yard: return self
	func height(_x: float, _z: float) -> float: return 0.0
	func f(_key: String) -> float: return 26.0
	func events(): return facts
	func family_point_at() -> Vector3: return home
	func posture_model(): return posture
	func add_external_accel(a: Vector3) -> void: lift += 0.0 if T.plant_active("--plant-no-lift") else a.y
	# The game turns every marked blow's push by the ball's own roll before it lands.
	func deal_big_hit(push: Vector3) -> bool:
		shoves.append(DamageRule.shove(linear_velocity, push))
		return true


func _initialize() -> void:
	for hz in [60, 90, 120]:
		for offset in [-40, -20, 0, 20, 40]:
			var yard := Yard.new()
			yard.add_child(yard.facts)
			var d := Dam.new()
			d.count.lose_chunk()
			d.count.lose_chunk()
			d.count.time = d.count.COUNT - 0.5 / hz
			yard.at = d.foot(yard) + Vector3(offset, 1, 5)
			for tick in hz * 2:
				d.step(yard, 1.0 / hz)
			var label := "%d Hz at %d m" % [hz, offset]
			t.check(label + " lifts on the visible water", d.riding and yard.lift > 0.0)
			t.eq(label + " breaking lip hits only once", yard.shoves.size(), 1 if offset == 0 else 0)
			for push in yard.shoves:
				t.check(label + " moving rider keeps forward speed", push.dot(yard.linear_velocity) >= 0.0, str(push))
			yard.free()
	quit(t.verdict())
