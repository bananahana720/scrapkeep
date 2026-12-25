extends RefCounted

var node: Node3D
var _kind: String
var _offset: Vector3
var _swarm


func _init(enemy: Node3D, kind: String, offset: Vector3) -> void:
	_kind = kind
	_offset = offset
	_track(enemy)


func _track(enemy: Node3D) -> void:
	node = enemy
	if node == null:
		return
	if _kind == "swarm_remnant":
		_swarm = node.swarm
	node.died.connect(_vacate, CONNECT_ONE_SHOT)


func _vacate(_at: Vector3, _scrap: int) -> void:
	node = null


func maintain(ball: Vector3, spawner, ground: Callable) -> void:
	if is_instance_valid(node) and not node.is_queued_for_deletion() and not node.is_dead():
		if node.global_position.distance_squared_to(ball) > 35.0 * 35.0:
			node.global_position = ground.call(ball + _offset)
		return
	var lead: Node3D = _swarm.lead() if _swarm != null else null
	_track(lead if is_instance_valid(lead) else spawner.spawn_enemy(_kind, ground.call(ball + _offset)))


static func living(slots: Array) -> int:
	var bodies := {}
	for slot in slots:
		# A freed machine cannot go into a typed variable.
		var enemy = slot.node
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and not enemy.is_dead():
			bodies[enemy] = true
	return bodies.size()
