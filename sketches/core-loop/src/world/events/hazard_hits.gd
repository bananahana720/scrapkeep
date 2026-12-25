extends RefCounted

const DamageDoor := preload("res://src/combat/damage_door.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")

# Braced ballast transmits one tenth of an incoming hit.
const ARC_DAMAGE_SCALE := 10.0

static var plants: Array[String] = []
static var baited_kills := 0
static var ambient_kills := 0
static var on_baited_kill := Callable()


static func reset_for_tests() -> void:
	plants.clear()
	baited_kills = 0
	ambient_kills = 0
	on_baited_kill = Callable()


static func set_baited_kill_handler(handler: Callable) -> void:
	on_baited_kill = handler


static func clear_baited_kill_handler() -> void:
	on_baited_kill = Callable()


static func record_baited_kill(enemy_kind: String, at: Vector3, source: String, bait_cause: String, scrap := 0) -> void:
	baited_kills += 1
	if on_baited_kill.is_valid():
		on_baited_kill.call({
			"kind": enemy_kind,
			"at": at,
			"source": source,
			"bait_cause": bait_cause,
			"scrap": scrap,
		})
const STRUCK := "hazard_struck"


static func applies(stage: int) -> bool:
	return ChallengeDials.by_stage_or("hazard.hits_enemies_by_stage", stage, 0.0) > 0.0


static func applies_to(run) -> bool:
	var stage = run.get("stage") if run != null else null
	return stage != null and applies(int(stage))


static func planted(name: String) -> bool:
	return plants.has(name)


# Weather comes by itself. Everything else here is set off by the ball, so it counts as the player's own hit.
static func strike(tree: SceneTree, inside: Callable, source: String, damage: float, toss: float, struck: Dictionary,
		away := Callable(), weather := false) -> int:
	if tree == null or planted("skip_enemies"):
		return 0
	var count := 0
	for enemy in tree.get_nodes_in_group("enemy"):
		if DamageDoor.dead(enemy) or SiltBoil.set_piece(enemy) or struck.has(enemy.get_instance_id()):
			continue
		var feet: Vector3 = enemy.global_position - Vector3.UP * float(enemy.get("half_height") if enemy.get("half_height") != null else 0.0)
		if not inside.call(feet):
			continue
		struck[enemy.get_instance_id()] = true
		count += 1
		_hit(enemy, source, damage, toss, away.call(feet) if away.is_valid() else Vector3.ZERO, weather)
	return count


# A charged collision can already have killed the first target. Pay
# for each surviving neighbour only after checking it can take the hit.
static func lightning(tree: SceneTree, jump: Callable) -> void:
	if planted("skip_enemies"):
		return
	for enemy in tree.get_nodes_in_group("enemy"):
		if DamageDoor.dead(enemy) or SiltBoil.set_piece(enemy):
			continue
		var feet: Vector3 = enemy.global_position - Vector3.UP * float(enemy.get("half_height") if enemy.get("half_height") != null else 0.0)
		if jump.call(enemy.get_instance_id(), feet):
			_hit(enemy, "lightning", DamageDoor.hp_of(enemy) * ARC_DAMAGE_SCALE, 14.0, Vector3.UP)


static func _hit(enemy: Node3D, source: String, damage: float, toss: float, push: Vector3, weather := false) -> void:
	var was_baited: bool = enemy.has_method("is_player_baited") and bool(enemy.is_player_baited())
	var bait_cause: String = String(enemy.player_bait_cause()) if was_baited and enemy.has_method("player_bait_cause") else ""
	var enemy_pos: Vector3 = enemy.global_position
	var enemy_kind: String = String(enemy.get("kind")) if enemy.get("kind") != null else ""
	var enemy_scrap: int = int(enemy.get("scrap_value")) if enemy.get("scrap_value") != null else 0
	if enemy.has_method("knock"):
		enemy.knock(push if push.length_squared() > 0.0001 else Vector3.UP, toss)
	if not weather and enemy.has_method("note_hand"):
		enemy.note_hand()
	if enemy.has_method("take_damage"):
		enemy.set("last_damage_source", source)
		enemy.set_meta(STRUCK, true)
		enemy.take_damage(damage)
		if is_instance_valid(enemy):
			enemy.remove_meta(STRUCK)
		if not is_instance_valid(enemy) or DamageDoor.dead(enemy):
			if was_baited:
				record_baited_kill(enemy_kind, enemy_pos, source, bait_cause, enemy_scrap)
			else:
				ambient_kills += 1
