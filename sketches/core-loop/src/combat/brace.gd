extends Node3D

@warning_ignore_start("return_value_discarded")

# Steel a machine holds in front of itself against one way to fight. A row of spikes stops a ram, a broad shield stops
# shots. The other way works at once, and so does either from behind or a slam from above. At half its health
# the steel falls, and everything works.
# combat.gd asks it like a linker's dish: guarding, holds_partner, blocks.

const Self := preload("res://src/combat/brace.gd")
const Combat := preload("res://src/combat/combat.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const EliteMaterials := preload("res://src/combat/elite_attachment_materials.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Player := preload("res://src/movement/player_ball.gd")
const RunHabit := preload("res://src/core/run_habit.gd")

const DISH_PLATING := 999.0
const HALF_ANGLE := deg_to_rad(70.0)
const FALLS_AT := 0.5
# How far ahead of its middle each machine holds it, half its width and half its height: the drawn body is larger than the
# solid one.
const HELD: Dictionary[String, Vector3] = {
	"plated_brute": Vector3(1.9, 1.75, 1.15),
	"drill_crew": Vector3(1.35, 1.35, 1.2),
	"anchor_crew": Vector3(1.35, 1.35, 1.3),
}
const HELD_ELSE := Vector3(1.5, 1.4, 1.2)
const FALL_S := 0.7
# What a shield does not stop: the ball itself, what is thrown, and what burns, freezes or jumps over.
const PAST_SHIELD := ["ram", "stomp", "slam", "pin", "shell", "flail", "blast", "debris", "synergy", "arc", "electrify", "frost"]

var against := ""

var _falling := 0.0
var _wearer: EnemyBase
var _combat: Combat
var _player: Player


static func fit(wearer: EnemyBase, combat: Combat, player: Player, way: String, draw: bool) -> void:
	var steel := new()
	steel.name = "Brace"
	steel.against = way
	steel._wearer = wearer
	steel._combat = combat
	steel._player = player
	steel.visible = draw
	steel._build(HELD.get(wearer.kind, HELD_ELSE))
	wearer.crowd_model_root().add_child(steel)
	combat.guard(wearer, steel)
	wearer.died.connect(steel._end.unbind(2), CONNECT_ONE_SHOT)
	wearer.tree_exiting.connect(steel._end, CONNECT_ONE_SHOT)


static func take_off(wearer: EnemyBase) -> void:
	var steel := wearer.crowd_model_root().get_node_or_null("Brace")
	if steel != null:
		(steel as Self)._end()


func _physics_process(delta: float) -> void:
	if _falling > 0.0:
		_falling -= delta
		var fallen := clampf(1.0 - _falling / FALL_S, 0.0, 1.0)
		rotation.x = PI * 0.5 * fallen * fallen
		scale = Vector3.ONE * (1.0 - 0.9 * fallen * fallen)
		if _falling <= 0.0:
			queue_free()
		return
	if guarding(_wearer) and _wearer.hp <= _wearer.max_hp * FALLS_AT:
		_fall()


func holds_partner(enemy: Node3D) -> bool:
	return against != "" and is_instance_valid(_wearer) and enemy == _wearer and not _wearer.is_dead()


func guarding(enemy: Node3D) -> bool:
	return holds_partner(enemy)


func blocks(kind: String) -> bool:
	if not guarding(_wearer) or (kind != "ram" if against == RunHabit.RAM else kind in PAST_SHIELD):
		return false
	var to_ball := _player.ball_position() - _wearer.global_position
	var front := _wearer.crowd_model_root().global_basis.z
	return absf(Vector2(front.x, front.z).angle_to(Vector2(to_ball.x, to_ball.z))) < HALF_ANGLE


func _fall() -> void:
	_let_go()
	_falling = FALL_S


func _end() -> void:
	_let_go()
	if not is_queued_for_deletion():
		queue_free()


func _let_go() -> void:
	against = ""
	if is_instance_valid(_combat) and is_instance_valid(_wearer):
		_combat.unguard(_wearer, self)


func _build(held: Vector3) -> void:
	position = Vector3(0.0, 0.0, held.x)
	var wide := held.y
	var high := held.z
	var iron := SurfaceTool.new()
	var paint := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	if against == RunHabit.RAM:
		# They point up and outwards, so that their outline shows from straight ahead too.
		for row: int in 2:
			var up := high * (0.35 - row * 0.95)
			iron.append_from(EliteAffixes.bevel_box(Vector3(wide * 2.1, 0.34, 0.3)), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, up, 0.0)))
			for i: int in 4 - row:
				var root := Vector3(wide * (i - (3 - row) * 0.5) * 0.56, up, 0.1)
				EliteAffixes.add_blade(paint, root, root + Vector3(root.x * 0.35, 1.05, 0.15), 0.32, 0.32)
	else:
		for side: int in [-1, 0, 1]:
			var turned := Basis(Vector3.UP, side * 0.45)
			var at := Vector3(side * wide * 0.72, 0.0, -0.17 * absi(side) * wide)
			paint.append_from(EliteAffixes.bevel_box(Vector3(wide * 0.76, high * 2.0, 0.16)), 0, Transform3D(turned, at))
			for up: float in [-0.8, 0.0, 0.8]:
				iron.append_from(EliteAffixes.bevel_box(Vector3(wide * 0.8, 0.22, 0.32)), 0, Transform3D(turned, at + Vector3.UP * high * up))
	for part: Array in [[iron, "ea_iron_dark"], [paint, "ea_steel_worn"]]:
		var tool: SurfaceTool = part[0]
		var slot: String = part[1]
		var view := MeshInstance3D.new()
		view.mesh = tool.commit()
		view.material_override = EliteMaterials.material_for(slot)
		add_child(view)
