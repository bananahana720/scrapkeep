@warning_ignore_start("return_value_discarded")
extends SceneTree
# guards: src/combat/enemy.gd _casts_shadow _casting_parts _apply_near_looks _dress_bake apply_shadow_lod _ensure_status_rig
# guards: src/presentation/armour_marks.gd icon_view

# Without a shadow on the ground nobody sees how high a body hovers, so each kind of few parts casts one while it is near.
# One of many parts would cost too much. Crew machines and the kinds in ALWAYS cast whatever they are made of and are not looked at here.
# PLANT --plant-bare -> [ballast_heavy: near, it casts a shadow]
# PLANT --plant-stuck -> [ballast_heavy: farther off, it casts none]
# PLANT --plant-many -> [mind_hand: of many parts, it casts none]
# PLANT --plant-many -> [splitter_pod: of many parts, it casts none]
# PLANT --plant-net -> [gap_net: with its net strung, it still casts a shadow]
# PLANT --plant-mark -> [plated_brute: what is hung on it casts none]

const ArmourMarks := preload("res://src/presentation/armour_marks.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

const PLANTED := "ballast_heavy"
const ALWAYS := ["miniboss", "warden", "linker"]
const MANY := ["mind_hand", "splitter_pod"]
# It hangs up a net of many parts at its first step.
const STRINGS := "gap_net"
const STRUNG_WITHIN := 30
# It wears the sign of its plates and all that a status can hang on a body.
const WEARS := "plated_brute"
const STATUSES := ["frost", "arc", "slag", "stagger"]
const LEAST_WORN := 9
const LEAST_KINDS := 15


class Flat:
	extends RefCounted

	func height(_x: float, _z: float, _from: Variant = null) -> float:
		return 0.0

	func normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP


var t := T.new("few_parts_shadow_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# They only stand here: no step, no blow.
	paused = true
	var yard := Node3D.new()
	root.add_child(yard)
	var stood: Dictionary[String, Enemy] = {}
	for kind: String in Roster.ROWS:
		if MachineBody.built(kind) or kind in ALWAYS:
			continue
		var row: Dictionary = Roster.ROWS[kind]
		var script: GDScript = load(String(row.get("script", "res://src/combat/%s.gd" % kind)))
		var enemy: Enemy = script.new()
		yard.add_child(enemy)
		enemy.call("setup", null, Flat.new(), yard, func() -> bool: return false, 1.0, {"kind": kind})
		stood[kind] = enemy
	# Their paint and their first shadow come at the end of the frame.
	await process_frame
	for kind: String in stood:
		_look(kind, stood[kind])
	await _look_at_net(stood[STRINGS])
	_look_at_marks(stood[WEARS])
	t.check("the kinds without a machine were looked at", stood.size() >= LEAST_KINDS and stood.has(PLANTED) and stood.has_all(MANY), "%d kinds" % stood.size())
	yard.free()
	quit(t.verdict())


func _look(kind: String, enemy: Enemy) -> void:
	var planted := kind == PLANTED
	if kind in MANY:
		if T.plant_active("--plant-many"):
			enemy.apply_shadow_lod(true)
		t.check("%s: of many parts, it casts none" % kind, _casting(enemy) == 0, "%d parts cast" % _casting(enemy))
		return
	var first := _casting(enemy)
	enemy.set_lod_tier(Enemy.LodTier.MID)
	if planted and T.plant_active("--plant-stuck"):
		enemy.apply_shadow_lod(true)
	var off := _casting(enemy)
	enemy.set_lod_tier(Enemy.LodTier.NEAR)
	if planted and T.plant_active("--plant-bare"):
		enemy.apply_shadow_lod(false)
	var again := _casting(enemy)
	t.check("%s: near, it casts a shadow" % kind, first > 0 and again > 0, "%d parts cast at first, %d when it is near again" % [first, again])
	t.check("%s: farther off, it casts none" % kind, off == 0, "%d parts cast" % off)


func _look_at_net(enemy: Enemy) -> void:
	var before := _casting(enemy)
	var nets: Array = enemy.get("nets")
	enemy.process_mode = Node.PROCESS_MODE_ALWAYS
	for i in STRUNG_WITHIN:
		if not nets.is_empty():
			break
		await physics_frame
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy.set_lod_tier(Enemy.LodTier.MID)
	enemy.set_lod_tier(Enemy.LodTier.NEAR)
	if T.plant_active("--plant-net"):
		enemy.apply_shadow_lod(false)
	var again := _casting(enemy)
	t.check("%s: with its net strung, it still casts a shadow" % STRINGS, not nets.is_empty() and before > 0 and again >= before, "%d nets, %d parts cast before, %d after" % [nets.size(), before, again])


# Hidden ones too: a status shows them one by one.
func _look_at_marks(enemy: Enemy) -> void:
	var before := _casting(enemy)
	for status: String in STATUSES:
		enemy.set_diegetic_status(status, true)
	var icon := ArmourMarks.icon_view(ArmourMarks.icon_mesh(), ArmourMarks.icon_material())
	enemy.add_child(icon)
	var worn := enemy.status_rig().find_children("*", "GeometryInstance3D", true, false)
	worn.append(icon)
	enemy.set_lod_tier(Enemy.LodTier.MID)
	enemy.set_lod_tier(Enemy.LodTier.NEAR)
	if T.plant_active("--plant-mark"):
		icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var wrong := worn.filter(func(view: GeometryInstance3D) -> bool: return view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var names := ", ".join(wrong.map(func(view: Node) -> String: return String(view.name)))
	t.check("%s: what is hung on it casts none" % WEARS, worn.size() >= LEAST_WORN and wrong.is_empty() and before > 0 and _casting(enemy) >= before, "%d hung on it, casting: %s; %d parts of the body" % [worn.size(), names, before])


# How many of the parts one sees cast a shadow.
static func _casting(enemy: Enemy) -> int:
	return enemy.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool:
		return view.mesh != null and view.is_visible_in_tree() and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON).size()
