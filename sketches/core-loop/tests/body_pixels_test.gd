extends SceneTree
# smoke: timeout=120s
# The red of a danger mark lies on the ground and never on who stands in it: every solid paint of every machine, pilot and
# ball writes the number that the light leaves out (src/core/body_pixels.gd).
# guards: src/core/body_pixels.gd mark mark_part
# guards: src/combat/enemy.gd _list_drawn
# guards: src/presentation/ink_outline.gd apply
# PLANT --plant-lit-everywhere -> [the light leaves out what wrote the number]
# PLANT --plant-bare-machine -> [chaser: no paint of it takes the light], [boom_tender: no paint of it takes the light]
# PLANT --plant-heap-hides -> [earth that a machine heaps up takes the light]

const T := preload("res://tests/support/t.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Roster := preload("res://src/combat/roster.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const CharacterSurface := preload("res://src/presentation/character_surface.gd")
const Accretion := preload("res://src/build/accretion.gd")
const Parts := preload("res://src/build/parts.gd")
const PICKUP := preload("res://assets/shaders/pickup.gdshader")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const SlagTongue := preload("res://src/combat/slag_tongue.gd")
const LaidPart := preload("res://src/combat/laid_part.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const CodeMaterials := preload("res://tools/code_materials.gd")
const CodeMaterialList := preload("res://src/presentation/code_materials.gd")
const WardenReactor := preload("res://src/combat/warden_reactor.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const EliteMaterials := preload("res://src/combat/elite_attachment_materials.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Palette := preload("res://src/core/palette.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")

# The thrown net of src/combat/netcaster.gd is known by this.
const NET := "uniform vec2 weave;"
const WARDENS: Array[Dictionary] = [{"family": "reactor", "stage": 1}, {"family": "swarm", "stage": 3}, {"family": "mind", "stage": 5}]

var _t := T.new("body_pixels_test")
var _world := Node3D.new()
# The bodies' shaders that the game writes as text.
var _written := {}
var _ball := Ball.new()


class Ball extends Node3D:
	func shown_position() -> Vector3:
		return Vector3.UP

	func ball_position() -> Vector3:
		return Vector3.UP

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Ground extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Boss extends Node:
	func _get(_name: StringName) -> Variant:
		return null


# What the first park's Warden hands to the picture that it is drawn with.
class DamWarden extends RefCounted:
	var terrain := Ground.new()
	var home := Vector3.ZERO
	var fleet: Object
	var mount_driver: Object


class StillWinch extends Winch:
	func pose(_w: Variant, _driver: Variant, _dt: float) -> void:
		pass


class MindRoom extends Node3D:
	const PAD_THICK := 1.0
	const PAD_RADIUS := 8.0
	var ctx := {"run": {"class_def": null}}
	var pad := Node3D.new()
	var warden: Enemy


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	_world.add_child(_ball)
	var light := GroundLight.shared_material().shader.code
	if T.plant_active("--plant-lit-everywhere"):
		light = light.replace("stencil_mode", "// stencil_mode")
	_check("the light leaves out what wrote the number", light.contains("\nstencil_mode read, compare_not_equal, %d;" % BodyPixels.NUMBER), "")
	for kind: String in Roster.ROWS:
		var kit := BakeWarm.kit_of(kind)
		if kit != null:
			await _machine(kind, kit, {"kind": kind})
	for warden: Dictionary in WARDENS:
		await _machine("warden " + String(warden.family), BakeWarm.kit_of("warden"), warden.merged({"kind": "warden", "harpoon_anchor": true}))
	for kind: String in Rogue.ROWS:
		var row: Dictionary = Rogue.ROWS[kind]
		await _states(kind, load(String(row.get("script", "res://src/combat/rogue.gd"))) as Script, [Rogue.State.WEAK, Rogue.State.CUE], 2)
	await _states("miniboss", Miniboss, [Miniboss.State.CHARGE_BRACE, Miniboss.State.WEAK], 1)
	await _bosses()
	_pilot()
	_worn_parts()
	_pickups()
	_shipped()
	_ground()
	_world.queue_free()
	await process_frame
	quit(_t.verdict())


func _check(what: String, good: bool, seen: String) -> void:
	@warning_ignore("return_value_discarded")
	_t.check(what, good, seen)


func _machine(kind: String, kit: Script, spec: Dictionary) -> void:
	@warning_ignore("unsafe_method_access")
	var body: Enemy = kit.new()
	_world.add_child(body)
	@warning_ignore("unsafe_method_access")
	body.setup(_ball, Ground.new(), _world, func() -> bool: return false, 1.0, spec)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	if T.plant_active("--plant-bare-machine") and kind in ["chaser", "boom_tender"]:
		body.drawn_parts()[0].material_override = Palette.solid(Color.RED)
	_check(kind + ": it is drawn", not body.drawn_parts().is_empty(), "")
	var bare := _bare(body.drawn_parts())
	_check(kind + ": no paint of it takes the light", bare.is_empty(), ", ".join(bare))
	body.flash()
	body.set_tint("amber")
	await process_frame
	bare = _bare(body.drawn_parts())
	_check(kind + ", struck: no paint of it takes the light", bare.is_empty() or T.plant_active("--plant-bare-machine"), ", ".join(bare))
	body.queue_free()
	await process_frame


# Some put on a paint for one state only. `new_paints` is how many at least, so that a state nobody reaches cannot pass.
func _states(kind: String, kit: Script, states: Array, new_paints: int) -> void:
	@warning_ignore("unsafe_method_access")
	var body: Enemy = kit.new()
	_world.add_child(body)
	@warning_ignore("unsafe_method_access")
	body.setup(_ball, Ground.new(), _world, func() -> bool: return false, 1.0, {"kind": kind})
	await process_frame
	var rest := _paints_of(body)
	var fresh := {}
	var bare := _bare(body.drawn_parts())
	for state: int in states:
		body.set("state", state)
		await physics_frame
		await physics_frame
		bare += _bare(body.drawn_parts())
		for paint: Material in _paints_of(body):
			if not rest.has(paint):
				fresh[paint] = true
	body.call("begin_attack_seq", Vector3.FORWARD * 6.0, 0)
	await physics_frame
	await physics_frame
	bare += _bare(body.drawn_parts())
	_check(kind + ", open and about to strike: no paint of it takes the light", fresh.size() >= new_paints and bare.is_empty(),
		"%d new paints, %s" % [fresh.size(), ", ".join(bare)])
	body.queue_free()
	await process_frame


func _paints_of(body: Enemy) -> Dictionary:
	var out := {}
	for part: GeometryInstance3D in body.drawn_parts():
		for paint in BodyPixels.paints(part):
			out[paint] = true
	return out


func _bosses() -> void:
	var ship := Requisition.new()
	_world.add_child(ship)
	var boss := Boss.new()
	_world.add_child(boss)
	ship.build(boss)
	await process_frame
	_say_bare("the crane", ship)
	ship.free()
	var winch := StillWinch.new()
	_world.add_child(winch)
	winch.build(DamWarden.new())
	winch.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	for part: Node3D in winch.figure():
		# The game marks the plain paints when the Warden takes the picture in. A shader has to have the line itself.
		BodyPixels.mark_all(part)
	var drum: Node3D = winch.figure()[0]
	_say_bare("the first one's drum", drum)
	winch.free()
	var room := MindRoom.new()
	room.process_mode = Node.PROCESS_MODE_DISABLED
	_world.add_child(room)
	room.add_child(room.pad)
	@warning_ignore("unsafe_method_access")
	room.warden = BakeWarm.kit_of("warden").new()
	_world.add_child(room.warden)
	@warning_ignore("unsafe_method_access")
	room.warden.setup(_ball, Ground.new(), _world, func() -> bool: return false, 1.0, {"kind": "warden", "family": "mind", "stage": 6})
	room.warden.process_mode = Node.PROCESS_MODE_DISABLED
	var dress: Node3D = MindDress.attach(room)
	dress.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	_say_bare("the last one's machine", dress)
	var kit: Node3D = dress.get("kit")
	_say_bare("the last one's body", kit)


func _say_bare(what: String, body: Node3D) -> void:
	var parts := body.find_children("*", "GeometryInstance3D", true, false).filter(func(part: GeometryInstance3D) -> bool: return part.is_visible_in_tree())
	var bare := _bare(parts)
	_check(what + ": no paint of it takes the light", not parts.is_empty() and bare.is_empty(), ", ".join(bare))


func _note_texts(parts: Array) -> void:
	for part: GeometryInstance3D in parts:
		for paint in BodyPixels.paints(part):
			var look := paint as ShaderMaterial
			if look != null and look.shader.resource_path == "" and look.shader.code.contains(BodyPixels.LINE):
				_written[look.shader.code] = part.name


# Every part the ball can wear, whichever way its shape is made.
func _worn_parts() -> void:
	var bare := PackedStringArray()
	for id: String in Parts.ids():
		var piece := Accretion.piece(id)
		_world.add_child(piece)
		if not _bare(piece.find_children("*", "GeometryInstance3D", true, false)).is_empty():
			bare += PackedStringArray([id])
	_check("no part that the ball wears takes the light", Parts.ids().size() > 20 and bare.is_empty(), ", ".join(bare))


# A pick-up is read in a fight, so it keeps its colour in a mark: loose scrap, cogs and a boss's pay all wear this one.
func _pickups() -> void:
	var loose := ShaderMaterial.new()
	loose.shader = PICKUP
	_check("loose scrap, cogs and a boss's pay take no light", _leaves_out(loose), "")


# An export translates a shader that is not in this list on the player's machine, and the picture stands still for it.
func _shipped() -> void:
	for shader: Shader in [InkOutline.ink("enemy"), EnemyModelKit.shared_archetype_material("burrow_basalt")].map(func(paint: ShaderMaterial) -> Shader: return paint.shader) + [EliteMaterials.shader(), WardenReactor.sheet_material().shader]:
		_written[shader.code] = "a shared paint"
	var listed := {}
	for paint: Material in (load(CodeMaterials.OUT) as CodeMaterialList).materials:
		var look := paint as ShaderMaterial
		if look != null and look.shader != null:
			listed[look.shader.code] = true
	var missing := _written.keys().filter(func(code: String) -> bool: return not listed.has(code)).map(func(code: String) -> String: return _written[code])
	_check("every body's shader is shipped as the game writes it", _written.size() > 2 and missing.is_empty(), "%d, missing for %s" % [_written.size(), missing])


# Whether the light leaves out what this paint draws. What lets the ground through needs no number.
static func _leaves_out(paint: Material) -> bool:
	var own := paint as BaseMaterial3D
	if own != null:
		return not BodyPixels.solid(own) or own.stencil_mode == BaseMaterial3D.STENCIL_MODE_CUSTOM and own.stencil_reference == BodyPixels.NUMBER
	var code: String = (paint as ShaderMaterial).shader.code
	return code.contains("\nstencil_mode write, compare_always, %d;" % BodyPixels.NUMBER) or code.contains("depth_draw_never") or code.contains("blend_add")


# What a machine lays on the ground is ground to the player: the mark goes on over it.
static func _lies(paint: Material) -> bool:
	var look := paint as ShaderMaterial
	return look != null and (look.shader in [SlagTongue.SHADER, LaidPart.SHADER] or look.shader.code.contains(NET))


func _bare(parts: Array) -> PackedStringArray:
	_note_texts(parts)
	var out := PackedStringArray()
	for part: GeometryInstance3D in parts:
		if part.get_meta(BodyPixels.GROUND, false):
			continue
		for paint in BodyPixels.paints(part):
			if not _lies(paint) and not _leaves_out(paint):
				@warning_ignore("return_value_discarded")
				out.append("%s %s" % [part.name, paint.resource_name])
	return out


func _pilot() -> void:
	var shaders := CharacterSurface.SHADERS.filter(func(shader: Shader) -> bool: return shader != CharacterSurface.FUR_SHADOW)
	shaders.append_array([CraftBall.METAL, BallLooks.CUTAWAY_SHADER_RES, BallLooks.CUTAWAY_BANDS_SHADER_RES, BallLooks.CUTAWAY_FUSE_SHADER_RES])
	for shader: Shader in shaders:
		var paint := ShaderMaterial.new()
		paint.shader = shader
		_check(shader.resource_path.get_file() + " takes no light", _leaves_out(paint), "")
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	part.material_override = Palette.solid(Color.WHITE)
	@warning_ignore("return_value_discarded")
	InkOutline.apply(part, "pilot")
	_check("what is dressed as a part of a pilot takes no light", _bare([part]).is_empty(), "")
	part.free()


# What nobody called a body still takes it, and glass never hides the red on the ground behind it.
func _ground() -> void:
	var plate := ShaderMaterial.new()
	plate.shader = LaidPart.SHADER
	_check("a plate laid at the ball takes the light", not _leaves_out(plate), "")
	var heap := MeshInstance3D.new()
	heap.material_override = Palette.solid(Color.BROWN)
	heap.set_meta(BodyPixels.GROUND, not T.plant_active("--plant-heap-hides"))
	BodyPixels.mark_part(heap)
	_check("earth that a machine heaps up takes the light", not _leaves_out(heap.material_override), "")
	heap.free()
	var scenery := ShaderMaterial.new()
	scenery.shader = BodyPixels.SHARED
	var post := MeshInstance3D.new()
	post.material_override = scenery
	BodyPixels.mark_part(post)
	_check("a body wears a copy of what is on scenery too, and the scenery takes the light", _leaves_out(post.material_override) and not _leaves_out(scenery), "")
	FlashGuard.on = true
	BodyPixels.mark_part(post)
	var next := MeshInstance3D.new()
	next.material_override = scenery
	BodyPixels.mark_part(next)
	var copy := next.material_override as ShaderMaterial
	_check("the copy is one for all, and softer when the player asks for that", copy == post.material_override and copy.get_shader_parameter("reduce_flashes") == true, "")
	FlashGuard.on = false
	next.free()
	post.free()
	var once := BodyPixels.for_ground(WornPaint.SHADER)
	_check("a second machine with heaped earth makes no new shader", once != WornPaint.SHADER and BodyPixels.for_ground(once) == once, "")
	_check("a floor takes the light", not _leaves_out(StandardMaterial3D.new()), "")
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	BodyPixels.mark(glass)
	_check("glass does not hide the red behind it", glass.stencil_mode == BaseMaterial3D.STENCIL_MODE_DISABLED, "")
