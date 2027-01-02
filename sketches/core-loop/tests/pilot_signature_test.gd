extends SceneTree
# guards: src/presentation/active_fx.gd _process
# guards: src/presentation/tarn_gauntlets.gd step

const Augments := preload("res://src/movement/augments.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Signature := preload("res://src/presentation/pilot_signature.gd")
const TarnClaw := preload("res://src/combat/tarn_claw.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const Vanes := preload("res://src/presentation/active_fx.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("pilot_signature_test")
var _done := false


class Player:
	signal line_spliced(start: Vector3, end: Vector3)

	var state := preload("res://src/movement/ball_state.gd").new()
	var kit := preload("res://src/movement/augment_kit.gd").new()
	var juice: Node3D

	func juice_node() -> Node3D:
		return juice

	func shown_position() -> Vector3:
		return Vector3(6, 3, -7)

	func planar_velocity() -> Vector3:
		return state.velocity.slide(Vector3.UP)


# A run with nothing aboard, seen by a camera turned away from the pod.
class EmptyRun extends Player:
	var panels := []
	var parts := []
	var relics := {}

	func in_play() -> bool:
		return true

	func alive() -> bool:
		return true

	func is_visible_in_tree() -> bool:
		return true

	func active_synergies() -> Array:
		return []

	func yaw_basis() -> Basis:
		return Basis(Vector3.UP, 0.5)


class Combat extends Node:
	var last_shot := {"beat": 1}
	var ultimate := Knobs.new()

	class Knobs:
		func knob(_key: String, fallback: int) -> int:
			return fallback


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var events := GameEvents.new()
	var combat := Combat.new()
	var claw := TarnClaw.new()
	claw.name = "TarnClaw"
	claw.combat = combat
	combat.add_child(claw)
	root.add_child(combat)
	var context := {"events": events, "spawner": combat}
	_check_roster(context)
	_check_fallbacks(context)
	_check_tarn(context, claw)
	_check_strikes(context)
	_check_ride(context)
	_check_weight(context)
	_check_tools(context)
	_check_splice(context)
	_check_contacts()
	_check_cast()
	_t.check("retiring pilot disconnects gestures", events.shot_fired.get_connections().is_empty() and claw.snatch_swung.get_connections().is_empty())
	combat.free()
	events.free()
	quit(_t.verdict())
	return true


func _shell(id: String) -> Dictionary:
	var pod: Node3D
	if id == "tarn":
		var shell := (load(HeroAssets.SHELLS[id]) as PackedScene).instantiate() as Node3D
		pod = shell.find_child("Pod", true, false) as Node3D
		pod.get_parent().remove_child(pod)
		shell.free()
		HeroAssets.add_bracket_carrier(pod)
	else:
		pod = Node3D.new()
	root.add_child(pod)
	var pilot := (load(HeroAssets.PILOTS[id]) as PackedScene).instantiate() as Node3D
	pod.add_child(pilot)
	return {"class": id, "pilot": pilot, "pod": pod, "player": Player.new()}


func _check_roster(context: Dictionary) -> void:
	var shapes := {}
	for id in HeroAssets.PILOTS:
		var record := _shell(id)
		Signature.fit(record, context)
		var fitted_count: int = record.pod.get_child_count()
		Signature.fit(record, context)
		_t.eq(id + " refit adds no duplicate rig", record.pod.get_child_count(), fitted_count)
		var gear := record.pilot.find_children("SpeciesGear*", "BoneAttachment3D", true, false) as Array
		if id == "pylon_engineer":
			_t.check("Sable keeps her own gear", gear.is_empty() and not record.pod.has_node("PilotSignature"))
		else:
			_t.check(id + " mounts once on head", gear.size() == 1 and gear[0].bone_idx >= 0)
			if not gear.is_empty():
				var frame: Node3D = gear[0].get_node("HeadFrame")
				var left: MeshInstance3D = frame.get_child(0).get_node("Plate")
				var right: MeshInstance3D = frame.get_child(1).get_node("Plate")
				_t.check(id + " mirrors one surface", left.mesh == right.mesh and left.mesh.get_surface_count() == 1 and left.scale.x * right.scale.x < 0)
				shapes[left.mesh.get_aabb().size] = true
				context.events.jumped.emit(false)
				record.pod.get_node("PilotSignature").step(0.05)
				_t.check(id + " flares in opposite directions", frame.get_child(0).rotation.z * frame.get_child(1).rotation.z < 0)
		record.pod.free()
	_t.eq("six different silhouettes", shapes.size(), 6)


func _check_weight(context: Dictionary) -> void:
	var parts := {"tarn": "Redjaw", "line_splicer": "Spool", "runner_gunner": "Ratchet",
		"remembered_cannon": "Mirror", "tally": "Semaphore", "demolitions_caster": "Pinion"}
	var events := context.events as GameEvents
	for id in parts:
		var record := _shell(id)
		Signature.fit(record, context)
		var rig := record.pod.get_node("PilotSignature") as Signature
		var left := record.pod.find_child(parts[id] + "_L", true, false) as Node3D
		var right := record.pod.find_child(parts[id] + "_R", true, false) as Node3D
		var rest := left.position
		var reference := Vector2.ZERO
		for rate in [60, 90, 120]:
			events.stage_content_cleared.emit("test")
			_t.check(id + " resets both mounts", left.position.is_equal_approx(rest) and is_equal_approx(right.position.y, rest.y))
			events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
			for frame in int(rate / 10):
				rig.step(1.0 / rate)
			_t.check(id + " independent compression %d Hz" % rate, left.position.y < rest.y - 0.21 and right.position.y > left.position.y + 0.018)
			for frame in int(rate / 5):
				rig.step(1.0 / rate)
			var rebound := Vector2(left.position.y, right.position.y)
			if rate == 60:
				reference = rebound
			_t.check(id + " delayed return %d Hz" % rate, rebound.is_equal_approx(reference) and rebound.x > rest.y + 0.1 and rebound.x > rebound.y + 0.01)
		rig.step(0.6)
		_t.check(id + " settles at rest", left.position.is_equal_approx(rest))
		record.player.state.velocity = Vector3(18, 0, 0)
		rig.step(0.2)
		_t.check(id + " banks on travel", absf(left.position.y - right.position.y) > 0.1)
		record.player.state.velocity = Vector3.ZERO
		rig.step(0.05)
		_t.check(id + " weight lags braking", left.position.y > rest.y + 0.03 and right.position.y < rest.y - 0.03)
		if id != "tarn":
			var head := left.get_node("Rotor") as MeshInstance3D
			var idle := head.rotation.z
			events.shot_fired.emit("test", Vector3.ZERO, Vector3.FORWARD)
			rig.step(0.0)
			_t.check(id + " kick reaches the tool", absf(head.rotation.z - idle) > 0.25 and head.mesh == right.get_node("Rotor").mesh)
			var host := left.get_parent() as Node3D
			var arm_ok := true
			for suffix in ["_L", "_R"]:
				var base := host.get_node_or_null("ArmBase" + suffix) as Node3D
				var fore := host.get_node_or_null("ArmFore" + suffix) as Node3D
				var cap := host.get_node_or_null("ElbowCap" + suffix) as Node3D
				var mount := host.get_node_or_null(parts[id] + suffix) as Node3D
				if base == null or fore == null or cap == null or mount == null:
					arm_ok = false
				else:
					arm_ok = arm_ok and (base.transform * Vector3.RIGHT).is_equal_approx(fore.position)
					arm_ok = arm_ok and (fore.transform * Vector3.RIGHT).is_equal_approx(mount.position)
					arm_ok = arm_ok and cap.position.is_equal_approx(fore.position)
					arm_ok = arm_ok and base.position.length() >= 0.60 and base.position.length() <= 1.05
			_t.check(id + " articulated arms bridge chassis to outriggers", arm_ok)
			var rotor_mat := head.mesh.surface_get_material(0) as StandardMaterial3D
			var arm_mat := (host.get_node("ArmBase_L") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
			_t.check(id + " hardware is lit with normals", rotor_mat != null and rotor_mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and arm_mat != null and arm_mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and head.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] != null)
			if id in ["runner_gunner", "demolitions_caster", "tally", "remembered_cannon", "line_splicer"]:
				var vc_ok := head.mesh.get_surface_count() >= 2
				for s in head.mesh.get_surface_count():
					var sm := head.mesh.surface_get_material(s) as StandardMaterial3D
					if (head.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0:
						vc_ok = vc_ok and sm != null and sm.vertex_color_use_as_albedo
				_t.check(id + " uses sculpted 2-surface GLB with vertex colors", vc_ok)
			if id == "line_splicer":
				var wire_mat := (left.get_node("Splice") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
				_t.check("splice VFX stays unshaded", wire_mat != null and wire_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
		else:
			var blade_mat := (left.get_node("Sickle") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
			var strut_mat := (left.get_parent().get_node("Hydraulic_L") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
			var rake_mat := (left.get_node("Rake") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
			var spark_mat := (left.get_node("KnuckleSpark") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
			_t.check("tarn blades struts rake and spark match unshaded comic ink", blade_mat != null and blade_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and strut_mat != null and strut_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and rake_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and spark_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
			_t.check("tarn blades stay below HDR bloom threshold", blade_mat != null and not blade_mat.backlight_enabled and blade_mat.albedo_color.r <= 1.0 and blade_mat.albedo_color.g <= 1.0 and blade_mat.albedo_color.b <= 1.0)
		events.player_died.emit()
		record.reduced_pref = true
		events.landed.emit(28.0)
		rig.step(0.1)
		_t.check(id + " reduced landing still registers", rest.y - left.position.y > 0.02 and rest.y - left.position.y < 0.06)
		record.pod.free()


func _check_splice(context: Dictionary) -> void:
	var record := _shell("line_splicer")
	Signature.fit(record, context)
	var rig := record.pod.get_node("PilotSignature") as Signature
	var left := record.pod.get_node("Spool_L") as Node3D
	var right := record.pod.get_node("Spool_R") as Node3D
	var rest := right.position
	var events := context.events as GameEvents
	var center: Vector3 = record.player.shown_position()
	var line = record.player.kit
	var drum := left.get_node("Rotor") as Node3D
	var guide := left.get_node("Lever") as Node3D
	for rate in [60, 90, 120]:
		Augments.attach(line, center, center + Vector3.LEFT * 12.0)
		events.grapple_fired.emit(line.anchor)
		for frame in int(rate / 5):
			rig.step(1.0 / rate)
		_t.check("fire loads only near spool %d Hz" % rate, left.position.y > right.position.y + 0.2 and not left.get_node("Splice").visible)
		_t.check("payout follows twelve metres %d Hz" % rate, drum.rotation.z < -7.5 and drum.rotation.z > -8.0 and guide.rotation.z > 0.7)
		line.anchor = center + Vector3.RIGHT * 5.0
		_advance(rig, rate, 2)
		_t.check("slack lowers guide without changing drums %d Hz" % rate, guide.rotation.z < -0.35 and left.position.y > right.position.y + 0.05)
		line.winching = true
		line.rope = 7.0
		_advance(rig, rate, 2)
		_t.check("shortening rope winds back under tension %d Hz" % rate, drum.rotation.z < -4.4 and drum.rotation.z > -4.9 and guide.rotation.z > 0.7)
		line.winching = false
		Augments.attach(line, center, center + Vector3.RIGHT * 9.0)
		events.grapple_fired.emit(line.anchor)
		record.player.line_spliced.emit(center + Vector3.LEFT, center + Vector3.RIGHT)
		for frame in int(rate / 10):
			rig.step(1.0 / rate)
		_t.check("transfer crosses both wires %d Hz" % rate, left.get_node("Splice").visible and right.get_node("Splice").visible and left.get_node("Splice").scale.x > 0.99)
		_t.check("splice exchanges drums below face %d Hz" % rate, drum.rotation.z > -2.1 and right.get_node("Rotor").rotation.z < -4.5 and _outside_face(left, "Splice"))
		for frame in int(rate / 5):
			rig.step(1.0 / rate)
		_t.check("wires withdraw together %d Hz" % rate, right.get_node("Splice").visible and absf(right.get_node("Splice").scale.x - 0.56236) < 0.01)
		for frame in int(rate / 5):
			rig.step(1.0 / rate)
		_t.check("only far spool stays loaded %d Hz" % rate, right.position.y > left.position.y + 0.2 and not right.get_node("Splice").visible)
		line.drop_line()
		events.grapple_released.emit()
		_advance(rig, rate, 1)
		_t.check("release rewinds instead of snapping %d Hz" % rate, right.get_node("Rotor").rotation.z < -2.2 and right.get_node("Rotor").rotation.z > -2.9)
		rig.step(0.7)
		_t.check("release lets go %d Hz" % rate, right.position.distance_to(rest) < 0.02)
		record.player.line_spliced.emit(center, center + Vector3.LEFT)
		rig.step(0.05)
		events.stage_content_cleared.emit("test")
		_t.check("clear strands and tension %d Hz" % rate, not left.get_node("Splice").visible and right.position.is_equal_approx(rest) and is_zero_approx(drum.rotation.z))
		Augments.attach(line, center, center + Vector3.LEFT * 10.0)
		events.grapple_fired.emit(line.anchor)
		_advance(rig, rate, 2)
		line.drop_line()
		_advance(rig, rate, 2)
		_t.check("cut unwinds before delayed release signal", drum.rotation.z > -1.4)
		events.stage_content_cleared.emit("test")
		_t.check("clear zeros a turning drum", is_zero_approx(drum.rotation.z))
	record.pod.free()
	_t.check("detach spool signals", record.player.line_spliced.get_connections().is_empty() and events.grapple_fired.get_connections().is_empty())
	var attached := _shell("line_splicer")
	Augments.attach(attached.player.kit, center, center + Vector3.LEFT * 12.0)
	Signature.fit(attached, context)
	attached.pod.get_node("PilotSignature").step(0.2)
	_t.check("refit picks up a live attachment", attached.pod.get_node("Spool_L/Rotor").rotation.z < -7.5)
	attached.pod.free()


func _advance(rig: Signature, rate: int, tenths: int) -> void:
	for frame in int(rate * tenths / 10):
		rig.step(1.0 / rate)


func _outside_face(mount: Node3D, part: String) -> bool:
	var model := mount.get_node(part) as MeshInstance3D
	var pose := mount.transform * model.transform
	for vertex in model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var point: Vector3 = pose * vertex
		if absf(point.x) < 0.46 and point.y > -0.22:
			return false
	return true


func _check_tools(context: Dictionary) -> void:
	var parts := {"runner_gunner": "Ratchet", "remembered_cannon": "Mirror", "tally": "Semaphore", "demolitions_caster": "Pinion"}
	var events := context.events as GameEvents
	for id in parts:
		var record := _shell(id)
		Signature.fit(record, context)
		var rig := record.pod.get_node("PilotSignature") as Signature
		var left := record.pod.get_node(parts[id] + "_L") as Node3D
		var lever := left.get_node("Lever") as Node3D
		var rest := lever.rotation.z
		for rate in [60, 90, 120]:
			events.line_skill_fired.emit("test", null, Vector3.ZERO, "world")
			rig.step(0.0)
			_t.check(id + " splits clear of face", absf(lever.rotation.z - rest) > 0.45 and _outside_face(left, "Lever") and _outside_face(left, "Rotor"))
			var host := left.get_parent() as Node3D
			var b_l := host.get_node("ArmBase_L") as Node3D
			var f_l := host.get_node("ArmFore_L") as Node3D
			_t.check(id + " arm stays locked during recoil %d Hz" % rate, (b_l.transform * Vector3.RIGHT).is_equal_approx(f_l.position) and (f_l.transform * Vector3.RIGHT).is_equal_approx(left.position))
			record.player.kit.reel_left = 0.5
			_advance(rig, rate, 4)
			_t.check(id + " reel keeps lever extended %d Hz" % rate, absf(lever.rotation.z - rest) > 0.4)
			record.player.kit.reel_left = 0.0
			events.player_died.emit()
			_t.check(id + " lever resets", is_equal_approx(lever.rotation.z, rest))
		record.pod.free()


func _check_strikes(context: Dictionary) -> void:
	var record := _shell("tarn")
	Signature.fit(record, context)
	var rig := record.pod.get_node("PilotSignature") as Signature
	var left := record.pod.get_node("CarrierBank/Redjaw_L") as Node3D
	var right := record.pod.get_node("CarrierBank/Redjaw_R") as Node3D
	var ruff := record.pilot.find_child("TigerRuff", true, false) as MeshInstance3D
	var jaw := Vector3(0, -0.189, 0.184)
	var brow := Vector3(0, 0.18, 0.143)
	var rake := left.get_node("Rake") as MeshInstance3D
	var spark := left.get_node("KnuckleSpark") as MeshInstance3D
	_t.check("lightweight slash and flash", rake.mesh.get_faces().size() <= 600 and spark.mesh.get_faces().size() <= 240)
	var ear := record.pilot.find_child("OcellusLeft", true, false) as Node3D
	var rest := right.position.y
	var events := context.events as GameEvents
	for rate in [60, 90, 120]:
		for beat in [1, 2]:
			var arm := left if beat == 1 else right
			var other := right if beat == 1 else left
			context.spawner.last_shot.beat = beat
			events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
			events.enemy_struck.emit(null, "ram", 1.0)
			_advance(rig, rate, 1)
			_t.check("no false spark %d Hz" % rate, not arm.get_node("KnuckleSpark").visible)
			events.enemy_struck.emit(null, "claw", 1.0)
			_advance(rig, rate, 1)
			var arc: Basis = arm.basis * arm.get_node("Rake").basis
			_t.check("alternating slash %d Hz" % rate, arc.y.y * (1 if beat == 1 else -1) > 0.75 and _outside_face(arm, "Rake"))
			_t.check("spark on striking hand %d Hz" % rate, arm.get_node("KnuckleSpark").visible and not other.get_node("KnuckleSpark").visible and _outside_face(arm, "KnuckleSpark"))
			_advance(rig, rate, 1)
			_t.check("spark extinguishes %d Hz" % rate, not arm.get_node("KnuckleSpark").visible)
		_advance(rig, rate, 2)
		events.enemy_struck.emit(null, "claw", 1.0)
		rig.step(0.01)
		_t.check("expired sweep ignores late hit", not right.get_node("KnuckleSpark").visible)
		events.stage_content_cleared.emit("test")
		events.enemy_struck.emit(null, "claw", 1.0)
		rig.step(0.01)
		_t.check("idle rig ignores stray claw damage", not left.get_node("KnuckleSpark").visible)
		record.player.state.contact_normal = Vector3(0.6, 0.8, 0)
		_advance(rig, rate, 1)
		_t.check("rough ground loads independently %d Hz" % rate, left.position.y > rest + 0.14 and right.position.y < rest - 0.18)
		_advance(rig, rate, 1)
		_t.check("first strut rebounds ahead %d Hz" % rate, left.position.y < rest + 0.03 and right.position.y < rest - 0.01)
		record.player.state.contact_normal = Vector3.UP
		events.stage_content_cleared.emit("test")
		events.slammed.emit(Vector3.ZERO, 0.4, 1.0)
		_advance(rig, rate, 1)
		_t.check("light plant leaves jaw alone", ruff.transform.is_equal_approx(Transform3D.IDENTITY))
		events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
		_advance(rig, rate, 1)
		_t.check("heavy brace %d Hz" % rate, (ruff.transform * jaw).y > jaw.y + 0.04 and ear.rotation.z > 0.65 and right.get_node("KnuckleSpark").visible)
		_t.check("brow stays seated", (ruff.transform * brow).is_equal_approx(brow))
		_advance(rig, rate, 2)
		_t.check("brace releases %d Hz" % rate, ruff.transform.is_equal_approx(Transform3D.IDENTITY) and is_zero_approx(ear.rotation.z))
		record.reduced_pref = true
		events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
		_advance(rig, rate, 1)
		_t.check("reduced brace no flash", (ruff.transform * jaw).y < jaw.y + 0.01 and not left.get_node("KnuckleSpark").visible)
		record.reduced_pref = false
		events.player_died.emit()
		_t.check("reset clears brace and shocks", ruff.transform.is_equal_approx(Transform3D.IDENTITY) and is_equal_approx(left.position.y, rest) and not right.get_node("KnuckleSpark").visible)
	events.ultimate_started.emit("redjaw_rend", "arc", Vector3.ZERO, Vector3.UP, 1.0)
	events.ultimate_landed.emit("redjaw_rend", Vector3.ZERO, 0, 0.0)
	rig.step(0.1)
	_t.check("empty finisher braces but does not spark", (ruff.transform * jaw).y > jaw.y + 0.04 and not right.get_node("KnuckleSpark").visible)
	events.ultimate_landed.emit("redjaw_rend", Vector3.ZERO, 2, 10.0)
	rig.step(0.1)
	_t.check("finisher contact flashes both knuckles", left.get_node("KnuckleSpark").visible and right.get_node("KnuckleSpark").visible)
	record.pod.free()


func _check_ride(context: Dictionary) -> void:
	var record := _shell("tarn")
	var juice := Node3D.new()
	record.pod.add_child(juice)
	record.player.juice = juice
	Signature.fit(record, context)
	var rig := record.pod.get_node("PilotSignature") as Signature
	var bank := record.pod.get_node("CarrierBank") as Node3D
	var pilot := record.pilot as Node3D
	var ear := pilot.find_child("OcellusLeft", true, false) as Node3D
	var rest := pilot.transform
	for rate in [60, 90, 120]:
		context.events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
		_advance(rig, rate, 1)
		_t.check("a slam presses the seat no deeper than the rim %d Hz" % rate, pilot.position.y > rest.origin.y - 0.10 and pilot.position.y < rest.origin.y and ear.rotation.x < -0.2)
		_advance(rig, rate, 2)
		_t.check("shoulders and ears rebound %d Hz" % rate, pilot.position.y > rest.origin.y + 0.06 and ear.rotation.x > 0.2)
		_advance(rig, rate, 4)
		_t.check("shoulders settle %d Hz" % rate, pilot.transform.is_equal_approx(rest) and is_zero_approx(ear.rotation.x))
		record.player.state.contact_normal = Vector3(0.6, 0.8, 0)
		record.player.state.velocity = Vector3(0, 16, 0)
		_advance(rig, rate, 1)
		_t.check("bump rolls and loads seat %d Hz" % rate, pilot.rotation.z > 0.12 and pilot.position.y < rest.origin.y - 0.03)
		_advance(rig, rate, 1)
		_t.check("bump reverses lean %d Hz" % rate, pilot.rotation.z < -0.03 and pilot.position.y > rest.origin.y)
		record.player.state.velocity = Vector3(0, 0, -20)
		record.player.state.contact_normal = Vector3.UP
		_advance(rig, rate, 10)
		var rolling := pilot.transform
		_advance(rig, rate, 2)
		_t.check("steady roll follows alternate cams %d Hz" % rate, absf(pilot.rotation.z - rolling.basis.get_euler().z) > 0.08 and absf(pilot.position.y - rolling.origin.y) > 0.02)
		context.events.ultimate_started.emit("redjaw_rend", "arc", Vector3.ZERO, Vector3.UP, 1.0)
		context.events.ultimate_peak.emit("redjaw_rend", Vector3.UP)
		var linked := true
		var clear := true
		for frame in rate:
			if frame == int(rate / 2):
				context.events.ultimate_landed.emit("redjaw_rend", Vector3.ZERO, 1, 10.0)
			rig.step(1.0 / rate)
			for suffix in ["_L", "_R"]:
				var link := bank.get_node("Hydraulic" + suffix) as Node3D
				var forearm := bank.get_node("Forearm" + suffix) as Node3D
				var wrist := bank.get_node("Redjaw" + suffix) as Node3D
				linked = linked and (link.transform * Vector3.RIGHT).is_equal_approx(forearm.position)
				linked = linked and (forearm.transform * Vector3.RIGHT).is_equal_approx(wrist.position)
				clear = clear and _outside_face(wrist, "Sickle") and _outside_face(wrist, "Fang") and _outside_face(wrist, "Rake")
		_t.check("continuous elbow and wrist %d Hz" % rate, linked)
		_t.check("both blades and rake stay outside head %d Hz" % rate, clear)
		record.player.state.velocity = Vector3.ZERO
		record.player.state.contact_normal = Vector3.UP
		context.events.stage_content_cleared.emit("test")
		_t.check("clear resets pilot pose %d Hz" % rate, pilot.transform.is_equal_approx(rest))
	record.pod.free()


func _check_contacts() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	var record := _shell("tarn")
	record.player.juice = world
	var context := {"root": world, "player": record.player, "events": events, "camera": null, "run": {"run_seed": 7}}
	var parent := world
	for part in ["Presentation", "PanelFx", "InductionVanes", "Vane0"]:
		var child := Node3D.new()
		child.name = part
		parent.add_child(child)
		parent = child
	var vane := parent
	vane.position = Vector3(1.1, 0.6, 0)
	vane.get_parent().rotation.y = PI / 2.0
	var effects := Vfx.new()
	world.add_child(effects)
	effects.setup(context)
	var carrier := Node3D.new()
	carrier.name = "PlayerFxRoot"
	world.add_child(carrier)
	var meter := MeshInstance3D.new()
	meter.name = "DunkGlow"
	carrier.add_child(meter)
	Signature.fit(record, context)
	var rig := record.pod.get_node("PilotSignature") as Signature
	var at: Vector3 = record.player.shown_position()
	rig.step(0.08)
	rig.step(0.08)
	_t.check("meter follows below seat without drift", meter.visible and meter.global_position.is_equal_approx(at - Vector3.UP * 0.53))
	meter.hide()
	meter.global_position = at
	rig.step(0.08)
	_t.check("inactive meter left alone", meter.global_position == at and not meter.visible)
	var brace := record.pod.get_node("CarrierBank/VaneBrace_R") as Node3D
	var wrist := record.pod.get_node("CarrierBank/Redjaw_R") as Node3D
	_t.check("broadside wrist clears head and brace reaches hinge", wrist.position.z < -0.9 and brace.to_global(Vector3.RIGHT).is_equal_approx(vane.global_position))
	vane.hide()
	rig.step(0.05)
	_t.check("no brace on inactive vane", not brace.visible)
	var ring := effects.glyph("near_miss", at, 1.0, 4.0, 0.3, Vector3.UP, "ring")
	var unrelated := effects.glyph("slammed", at, 1.0, 2.0, 0.3, Vector3.UP, "ring", Color.BLUE)
	events.near_miss.emit("test", at)
	_t.check("near miss ring stays anchored around ball", absf(ring.node.global_position.y - at.y) < 0.05 and unrelated.node.global_position == at)
	effects.end_glyph(ring, ring.node.global_position)
	effects.end_glyph(unrelated, at)
	var other := at + Vector3.LEFT * 4.0
	effects.glyph("slammed", other, 1.0, 2.0, 0.3)
	var normal := Vector3(0.0, 0.8, 0.6)
	record.player.state.contact_normal = normal
	events.slammed.emit(at, 1.0, 1.0)
	var floor_hit := at - normal * 0.91
	var ground := 0
	var sides := 0
	var untouched := 0
	for node in effects.root.get_children():
		if node is MeshInstance3D and node.visible and node.material_override is ShaderMaterial and ((node.material_override as ShaderMaterial).shader == Vfx.GLYPH_SHADER or node.get_instance_shader_parameter(&"tint") != null):
			if node.global_position == other:
				untouched += 1
			elif node.global_position.distance_to(floor_hit) < 0.1:
				ground += 1
			elif absf(node.global_position.x - at.x) > 1.4:
				sides += 1
	_t.check("rings follow slope, points split and unrelated cue stays", ground == 2 and sides == 5 and untouched == 1)
	_t.check("stamp clear of the seat", effects.kill_mark.get_child(0).global_position.x < at.x - 1.5)
	_t.check("dust splits to opposite ground strikes", effects.root.get_node("Fx_slam_dust_0").global_position.x > at.x + 1.4 and effects.root.get_node("Burst_dust_0").global_position.x < at.x - 1.4)
	_t.check("debris clears shell and outer band follows floor", effects.root.get_node("Burst_debris_0").global_position.x > at.x + 1.4 and effects.root.get_node("Fx_slam_ring_0").global_position.is_equal_approx(floor_hit))
	record.pod.free()
	world.free()
	events.free()


func _check_fallbacks(context: Dictionary) -> void:
	var partial := _shell("tarn")
	partial.pod.get_node("CarrierBank/ClawPivot_R").free()
	Signature.fit(partial, context)
	_t.check("missing hinge leaves stock pair intact", partial.pod.get_node("CarrierBank/ClawUpper_L").visible and not partial.pod.has_node("CarrierBank/Redjaw_L"))
	partial.pod.free()
	var pod := Node3D.new()
	Signature.fit({"class": "tarn", "pod": pod, "pilot": pod}, context)
	_t.check("no skeleton or bank needs no parts", pod.get_child_count() == 1 and not pod.has_node("SpeciesGear"))
	pod.free()
	var headless := Node3D.new()
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("spine")
	headless.add_child(skeleton)
	Signature.fit({"class": "tarn", "pod": headless, "pilot": headless}, context)
	_t.check("no head bone leaves the skeleton untouched", skeleton.get_child_count() == 0)
	headless.free()
	var still := _shell("tarn")
	Signature.fit(still, {})
	_t.check("without events keep original claws", still.pod.get_node("CarrierBank/ClawUpper_R").visible and not still.pod.has_node("CarrierBank/Redjaw_R"))
	still.pod.free()
	var preview := _shell("tarn")
	Signature.fit(preview, {"events": context.events})
	context.events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
	preview.pod.get_node("PilotSignature").step(0.1)
	_t.check("no combat beat sweeps both", preview.pod.get_node("CarrierBank/Redjaw_L/Rake").visible and preview.pod.get_node("CarrierBank/Redjaw_R/Rake").visible)
	preview.pod.free()


func _check_tarn(context: Dictionary, claw: TarnClaw) -> void:
	var record := _shell("tarn")
	Signature.fit(record, context)
	var events := context.events as GameEvents
	var rig := record.pod.get_node("PilotSignature") as Signature
	var bank := record.pod.get_node("CarrierBank") as Node3D
	var left := bank.get_node("Redjaw_L") as Node3D
	var right := bank.get_node("Redjaw_R") as Node3D
	var ear := record.pilot.find_child("OcellusLeft", true, false) as Node3D
	_t.check("pivot aligned and no duplicate jaw", left.position == bank.get_node("ClawPivot_L").position and not bank.get_node("ClawUpper_L").visible)
	events.shot_fired.emit("revolver", Vector3.ZERO, Vector3.FORWARD)
	rig.step(0.06)
	_t.check("other shots do not rake", not left.get_node("Rake").visible and not right.get_node("Rake").visible)
	events.ultimate_started.emit("other", "arc", Vector3.ZERO, Vector3.FORWARD, 1.0)
	events.ultimate_peak.emit("other", Vector3.UP)
	events.ultimate_landed.emit("other", Vector3.ZERO, 0, 0.0)
	rig.step(0.08)
	_t.check("unrelated ultimate leaves claws idle", not left.get_node("Rake").visible and not right.get_node("Rake").visible)
	for beat in [1, 2, 3]:
		context.spawner.last_shot.beat = beat
		events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
		rig.step(0.16)
		_t.check("sweep %d uses the right hand(s)" % beat, left.get_node("Rake").visible == (beat != 2) and right.get_node("Rake").visible == (beat != 1))
	rig.step(0.2)
	_t.check("sweep clears before the next beat", not left.get_node("Rake").visible and not right.get_node("Rake").visible)
	for ability in ["claw_pull", "claw_drag"]:
		events.slot_cast.emit("special", ability, Vector3.ZERO)
		rig.step(0.16)
		_t.check(ability + " closes both jaws", right.get_node("Sickle").rotation.z < 0.0 and left.get_node("Sickle").rotation.z > 0.0)
	var baseline := Transform3D.IDENTITY
	for rate in [60, 90, 120]:
		events.stage_content_cleared.emit("test")
		events.slot_cast.emit("special", "clamp", Vector3.ZERO)
		for frame in int(rate / 10):
			rig.step(1.0 / rate)
		var windup: float = right.get_node("Sickle").rotation.z
		for frame in int(rate / 10):
			rig.step(1.0 / rate)
		var shut: float = right.get_node("Sickle").rotation.z
		_t.check("clamp snaps at %d Hz" % rate, windup > 0.35 and shut < 0.0 and right.get_node("Fang").rotation.z > 0.0)
		if rate == 60:
			baseline = right.transform
		_t.check("same clamp timing %d Hz" % rate, baseline.is_equal_approx(right.transform))
	events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "test")
	rig.step(0.6)
	_t.check("tether holds jaw shut", right.rotation.y > 0.8 and right.get_node("Sickle").rotation.z < 0.0)
	events.line_state_changed.emit("idle", null, Vector3.ZERO, "test")
	rig.step(0.16)
	_t.check("release kicks jaw up", right.rotation.z > 0.5 and right.get_node("Sickle").rotation.z > 0.0)
	events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	rig.step(0.17)
	var slam_size: float = right.get_node("Rake").scale.x
	_t.check("slam drives both claws down", right.rotation.z < -1.0 and left.rotation.z > 1.0 and slam_size > 1.0)
	rig.step(0.19)
	_t.check("heavy slam cuts outlast the sweep", right.get_node("Rake").visible and left.get_node("Rake").visible)
	events.ultimate_started.emit("redjaw_rend", "arc", Vector3.ZERO, Vector3.FORWARD, 1.0)
	context.spawner.last_shot.beat = 1
	events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
	rig.step(0.1)
	_t.check("ordinary shot cannot replace rend", right.get_node("Rake").visible and left.get_node("Rake").visible)
	for beat in [1, 2]:
		claw.tech("redjaw_rend", beat, Vector3.ZERO, Vector3.FORWARD, 1.0)
		rig.step(0.16)
		_t.check("snatch %d follows actual tech" % beat, right.get_node("Rake").visible == (beat == 1) and left.get_node("Rake").visible == (beat == 2))
	events.ultimate_peak.emit("redjaw_rend", Vector3.UP)
	rig.step(0.14)
	_t.check("peak opens pair", left.rotation.z < -0.5 and right.rotation.z > 0.5 and not is_zero_approx(ear.rotation.z))
	events.ultimate_cancelled.emit("redjaw_rend", "test", true)
	_t.check("cancel resets ears and blades immediately", is_zero_approx(ear.rotation.z) and not left.get_node("Rake").visible)
	events.ultimate_landed.emit("redjaw_rend", Vector3.ZERO, 1, 10.0)
	rig.step(0.17)
	_t.check("finisher spreads wider than slam", right.get_node("Rake").scale.x > slam_size)
	rig.step(0.5)
	_t.check("no lingering cuts", not right.get_node("Rake").visible and not left.get_node("Rake").visible)
	claw.hurled.emit()
	rig.step(0.16)
	_t.check("seized target release lifts both claws", right.rotation.z > 0.5 and left.rotation.z < -0.5)
	record.reduced_pref = true
	events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	rig.step(0.12)
	_t.check("reduced motion keeps pose without trails", absf(right.rotation.z) < 0.4 and not right.get_node("Rake").visible)
	record.pod.free()


# The arms show for a moment on a cast. The claws must already sit at the camera's sides and stay there.
func _check_cast() -> void:
	var events := GameEvents.new()
	var empty := EmptyRun.new()
	var world := Node3D.new()
	root.add_child(world)
	var parent := world
	for part: String in ["Presentation", "PanelFx"]:
		var child := Node3D.new()
		child.name = part
		parent.add_child(child)
		parent = child
	var vanes := Vanes.new()
	parent.add_child(vanes)
	vanes.setup({"events": events, "player": empty, "camera": empty, "flow": empty, "run": empty, "build": empty})
	vanes.set_process(false)
	var record := _shell("tarn")
	record.player = empty
	record.pod.rotation.y = -0.6
	Signature.fit(record, {"root": world, "events": events})
	var pod: Node3D = record.pod
	var rig: Signature = pod.get_node("PilotSignature")
	var bank: Node3D = pod.get_node("CarrierBank")
	var seats: Array[Vector3] = []
	var shown := []
	for wait: float in [0.0, 0.1, 1.0]:
		if wait == 0.1:
			events.active_fired.emit("lift_pulse", Vector3.ZERO, 1)
		vanes._process(wait)
		# No time passes for the claws, so only their carriage can move them.
		rig.step(0.0)
		shown.append(vanes.visible)
		for claw: String in ["Redjaw_L", "Redjaw_R"]:
			var held: Node3D = bank.get_node(claw)
			seats.append((held.global_position - bank.global_position) * empty.yaw_basis())
	var _shown := _t.eq("a cast on an empty run shows the arms briefly", shown, [false, true, false])
	var jump := 0.0
	for index in range(2, seats.size()):
		jump = maxf(jump, seats[index].distance_to(seats[index % 2]))
	var _still := _t.check("claws stay put through a cast", jump < 0.001, "moved %.2f m" % jump)
	pod.free()
	world.free()
	events.free()
