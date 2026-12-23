class_name RescueSite
extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const Interactables := preload("res://src/world/interactables.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Counterweight := preload("res://src/world/counterweight_rescue.gd")
const HungMachine := preload("res://src/world/hung_machine.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const Palette := preload("res://src/core/palette.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const MODEL := "res://assets/models/world_one/rescue_cage.glb"
const SCARF := "res://assets/models/world_one/rescue_keeper_scarf.glb"
const SCARF_AT := Vector3(1.4, 2.55, 1.4)
const REQUIRED := ["CageFrame", "CageGate", "CageLatch", "CageSeat"]
const PILOT_QUESTS := {"rivet": "runner_gunner", "dig": "demolitions_caster", "isles": "tally"}
const POSE_BLEND := 0.15
# What a neighbour does where a pilot slumps and heaves.
const GUEST_CLIPS := {"slump": "idle", "heave": "react"}
const GUEST_SEAT := Vector3(0.0, 1.3, -0.25)
const PILOT_SEAT := Vector3(0.0, 1.25, -0.25)
static var model_path := MODEL
static var scarf_path := SCARF


# The door flies on the hit itself. This is how long whoever sits there takes to get up.
const BREAK_SECONDS := 0.25
# For this long after a cage opens nothing else asks for a look: no new goal, no new attack, no new arrival.
const THANKS_S := 3.0
const RING_RADIUS := 4.0
# A cage on a gallows.
const GALLOWS_OVER_M := 7.5
const GALLOWS_WIDE_M := 3.4
const GALLOWS_COLOUR := Color("8a7a62")
const ROPE_COLOUR := Color("4a3b2e")
const DROP_G := 30.0
const NET_GIVES_M := 4.0
const LAND_FROM_M := 5.0

var ctx
var system
var cages: Array = []
var _done := {}
# Who sits in a park's cage once its pilot is free: map id in, {"kind", "who"} or {} out.
var guests := AmbientKinds.cage_guest
# Who was found in which cage this run: {} for its pilot, else the neighbour's kind and name.
var _sat := {}
var _pending_specs: Array = []
var _pending_stage_id := -1
var _entry_skip_frame := -1
var _thanks_left := 0.0
var _loading_paths: Array[String] = []


class Cage extends "res://src/world/device.gd":
	var quest := ""
	var owner_site
	var progress := 0.0
	var breaking := false
	var quiet := false
	var _bars: Node3D
	var _freed_wall: Node3D
	var _model_gate: MeshInstance3D
	var _open_walls: Node3D
	var _latch: Node3D
	var guest := ""
	var _pilot: Node3D
	var _signal: StandardMaterial3D
	var _seal: SalvageSignal
	var _animator: AnimationPlayer
	var _pose := ""
	var _freed_now := false
	var _scarf: Node3D
	# A quiet cage never shows a ring or a seal. It shows its prompt only in reach, and that only once the machine
	# hung by the row it names in `quiet_until` is down or passed.
	var _quiet := false
	var _asleep := false
	var _sling: Node3D
	var _hang := Vector3.ZERO
	var _drop := -1.0
	var _swing := 0.0
	var _rope: MeshInstance3D

	func _init() -> void:
		family = "ally"

	func build() -> void:
		quest = String(spec.get("quest", ""))
		guest = owner_site.guest_in(quest) if owner_site != null else ""
		_quiet = String(spec.get("quiet_until", "")) != ""
		if _quiet:
			_asleep = not HungMachine.beaten(ctx, String(spec["quiet_until"]))
			ctx.events.hung_machine_ended.connect(_on_hung_machine_ended)
		var ring_node: Node = null if _quiet else _build_ring()
		var kit := RescueSite.parts()
		if kit.is_empty():
			_build_greybox()
		else:
			_build_model(kit)
		_scarf = RescueSite._scarf()
		if _scarf != null:
			_scarf.position = SCARF_AT
			add_child(_scarf)
		if owner_site != null and owner_site.is_done(quest):
			_bars.visible = false
			spent = true
		elif not _quiet:
			_seal = SalvageSignal.mount(self, Vector3.UP * 4.55, Interactables.row(family).shape, 0.86)
		_visual_state()
		if spec.has("hang"):
			_hang_out(ring_node)

	# The cage hangs from a gallows, out over the edge its ring stands at. Freed or fallen, it ends up on the ring. Its seal
	# stands on the deck beside the gallows.
	func _hang_out(ring_node: Node) -> void:
		_hang = Vector3(float(spec["hang"][0]), float(spec["hang"][1]), float(spec["hang"][2]))
		_sling = Node3D.new()
		_sling.name = "Sling"
		for child in get_children():
			if child not in [ring_node, _prompt_anchor, _seal]:
				remove_child(child)
				_sling.add_child(child)
		add_child(_sling)
		var wood := PropMeshes.weathered_material(GALLOWS_COLOUR, 0.86, 0.1, 0.0, "cage_gallows")
		var out := Vector3(_hang.x, 0.0, _hang.z)
		var top := _hang.y + GALLOWS_OVER_M
		var yaw := atan2(out.x, out.z)
		var side := Vector3.UP.cross(out.normalized()) * GALLOWS_WIDE_M
		for s in [-1.0, 1.0]:
			_add_part(self, PropMeshes.bevel_prop_box(Vector3(0.7, top + 1.0, 0.7)), out * 0.3 + side * s + Vector3.UP * (top - 1.0) * 0.5, wood)
			var arm := _add_part(self, PropMeshes.bevel_prop_box(Vector3(0.55, 0.7, out.length() * 1.25)), out * 0.55 + side * s * 0.6 + Vector3.UP * top, wood)
			arm.rotation.y = yaw + s * -0.12
		if _seal != null:
			_seal.position += out * 0.3 + side * 1.6
		var beam := _add_part(self, PropMeshes.bevel_prop_box(Vector3(GALLOWS_WIDE_M * 1.6, 0.6, 0.6)), out + Vector3.UP * (top + 0.4), wood)
		beam.rotation.y = yaw
		if not spent:
			_rope = _add_part(self, PropMeshes.rescue_cage_bar(0.16, GALLOWS_OVER_M - 3.0), Vector3.ZERO, PropMeshes.weathered_material(ROPE_COLOUR, 0.95, 0.0, 0.0, "cage_rope"))
		_place_sling()

	func _place_sling() -> void:
		if _sling == null:
			return
		if _rope != null:
			_rope.visible = not spent and _drop < 0.0
		if spent:
			_sling.transform = Transform3D.IDENTITY
			return
		if _drop >= 0.0:
			_sling.transform = Transform3D(Basis(Vector3.FORWARD, 0.35 * sin(_drop * 5.0) * (1.0 - _drop / _drop_seconds())), _drop_at(_drop))
			return
		var pulled := smoothstep(0.0, 1.0, progress / BREAK_SECONDS) if breaking else 0.0
		var top := _hang + Vector3.UP * GALLOWS_OVER_M
		var tilt := Basis(Vector3.RIGHT, 0.07 * sin(_swing * 1.1)) * Basis(Vector3.BACK, 0.10 * sin(_swing * 0.83))
		_sling.transform = Transform3D(tilt, (top + tilt * Vector3.DOWN * GALLOWS_OVER_M).lerp(Vector3.ZERO, pulled))
		if _rope != null:
			var foot := _sling.transform * (Vector3.UP * 3.2)
			_rope.position = (top + foot) * 0.5
			_rope.basis = Basis(Quaternion(Vector3.UP, (top - foot).normalized())).scaled_local(Vector3(1.0, top.distance_to(foot) / (GALLOWS_OVER_M - 3.0), 1.0))

	# Down to the net, up again higher than the deck, and down onto the ring.
	func _low() -> float:
		return minf(float(spec.get("net_y", global_position.y)) - NET_GIVES_M - global_position.y, 0.0)

	func _drop_times() -> Vector3:
		return Vector3(sqrt(2.0 * (_hang.y - _low()) / DROP_G), sqrt(2.0 * (LAND_FROM_M - _low()) / DROP_G), sqrt(2.0 * LAND_FROM_M / DROP_G))

	func _drop_seconds() -> float:
		var t := _drop_times()
		return t.x + t.y + t.z

	func _drop_at(t: float) -> Vector3:
		var parts := _drop_times()
		if t < parts.x:
			return _hang + Vector3.DOWN * DROP_G * 0.5 * t * t
		var up := t - parts.x
		var y := _low() + DROP_G * parts.y * up - DROP_G * 0.5 * up * up
		var share := clampf(up / (parts.y + parts.z), 0.0, 1.0)
		return Vector3(_hang.x * (1.0 - share), y, _hang.z * (1.0 - share))

	# Its ropes are cut.
	func drop() -> void:
		if spent or breaking or _drop >= 0.0 or _sling == null:
			return
		_drop = 0.0
		_seal.available(false)

	func _build_ring() -> Node:
		var ring_node := ground_ring(RING_RADIUS, Interactables.color(family))
		var dash_mesh := PropMeshes.rescue_ring_dash(RING_RADIUS * TAU / 40.0)
		for child in ring_node.get_children():
			if child is MeshInstance3D:
				child.mesh = dash_mesh
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return ring_node

	func asleep() -> bool:
		return _asleep

	func _on_hung_machine_ended(holder_id: String, _how: String, _at: Vector3) -> void:
		if holder_id == String(spec["quiet_until"]):
			_asleep = false
			_visual_state()

	func refresh_prompt(ball: Vector3, targeted: bool) -> void:
		if not _quiet or (targeted and not _asleep):
			super(ball, targeted)
		elif _prompt_live:
			prompt.set_interact("", "", "", -1.0)
			_prompt_live = false

	static func _add_part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material, yaw := 0.0) -> MeshInstance3D:
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.position = at
		view.rotation.y = yaw
		view.material_override = mat
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)
		return view

	func _build_greybox() -> void:
		var steel := PropMeshes.salvage_wear_material(Palette.CHARCOAL.lightened(0.06), Palette.STEEL, Palette.CHARCOAL, 0.66, 0.44, 0.0, "cage_iron")
		var accent := PropMeshes.weathered_material(Interactables.color(family), 0.58, 0.28, 1.2, "cage_accent")
		_bars = Node3D.new()
		add_child(_bars)
		_freed_wall = Node3D.new()
		_freed_wall.name = "FreedWallHinge"
		_freed_wall.position = Vector3(0.0, 0.0, 1.4)
		add_child(_freed_wall)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_add_part(_bars, PropMeshes.rescue_cage_post(0.3, 3.2), Vector3(sx * 1.4, 1.6, sz * 1.4), steel)
		for s in [-1.0, 1.0]:
			_add_part(_bars, PropMeshes.rescue_cage_rail(3.1, 0.20), Vector3(0.0, 3.2, s * 1.4), steel)
			_add_part(_bars, PropMeshes.rescue_cage_rail(3.1, 0.20), Vector3(s * 1.4, 3.2, 0.0), steel, PI * 0.5)
			_add_part(_bars, PropMeshes.rescue_cage_bar(0.12, 3.0), Vector3(s * 0.5, 1.6, 1.4), steel)
			_add_part(_freed_wall, PropMeshes.rescue_cage_bar(0.12, 3.0), Vector3(s * 0.5, 1.6, 0.0), steel)
		_add_part(_bars, PropMeshes.rescue_cage_lockbox(Vector3(0.7, 0.5, 0.2)), Vector3(0.0, 1.4, 1.5), accent)
		_add_part(_freed_wall, PropMeshes.rescue_cage_lockbox(Vector3(0.7, 0.5, 0.2)), Vector3(0.0, 1.4, 0.1), accent)
		_add_part(self, PropMeshes.bevel_prop_box(Vector3(0.8, 1.2, 0.8)), Vector3(0.0, 0.6, 0.0), accent)

	func _build_model(parts: Array) -> void:
		_bars = Node3D.new()
		_bars.name = "LockedGate"
		add_child(_bars)
		for part in parts:
			var view := MeshInstance3D.new()
			view.name = part.name
			view.mesh = part.mesh
			view.transform = part.xform
			if part.name != "CageFrame":
				view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part.name == "CageGate":
				_bars.add_child(view)
				_model_gate = view
			elif part.name == "CageLatch":
				_bars.add_child(view)
			else:
				add_child(view)
			if part.name == "CageLatch":
				_latch = view
				_signal = view.mesh.surface_get_material(0).duplicate()
				view.set_surface_override_material(0, _signal)
		_open_walls = Node3D.new()
		_open_walls.name = "FreedWalls"
		_open_walls.visible = false
		add_child(_open_walls)
		_build_freed_walls()
		var class_id := String(spec.get("pilot", RescueSite.PILOT_QUESTS.get(quest, "")))
		if guest != "":
			_seat_guest()
		elif class_id != "":
			_pilot = Node3D.new()
			_pilot.name = "RescuedPilot"
			_pilot.position = PILOT_SEAT
			_pilot.scale = Vector3.ONE * 1.6
			add_child(_pilot)
			var pres = ctx.root.get_node_or_null("Presentation") if ctx != null and ctx.root != null else null
			var shared_assets = pres.hero_assets if pres != null and pres.get("hero_assets") != null else null
			var assets = shared_assets if shared_assets != null else HeroAssets.new()
			var fitted: Dictionary = assets.fit_pilot_into(_pilot, class_id, Interactables.color(family))
			_animator = fitted.get("animator")
			if shared_assets == null:
				assets.free()

	func _seat_guest() -> void:
		var pres = ctx.root.get_node_or_null("Presentation") if ctx != null and ctx.root != null else null
		var people = pres.get("neighbours") if pres != null else null
		_pilot = Node3D.new()
		_pilot.name = "CageGuest"
		_pilot.position = GUEST_SEAT
		add_child(_pilot)
		var body: Node3D = people.somebody(guest) if people != null else null
		if body == null:
			return
		_pilot.add_child(body)
		_animator = body.find_child("AnimationPlayer", true, false) as AnimationPlayer

	func _build_freed_walls() -> void:
		var steel := PropMeshes.salvage_wear_material(Palette.CHARCOAL.lightened(0.06), Palette.STEEL, Palette.CHARCOAL, 0.66, 0.44, 0.0, "cage_freed_iron")
		var edge := 0.08
		var bar_mesh := PropMeshes.rescue_cage_bar(edge, 3.0)
		var rail_mesh := PropMeshes.rescue_cage_rail(2.8, edge)
		_freed_wall = Node3D.new()
		_freed_wall.name = "FreedWallHinge"
		_freed_wall.position = Vector3(0.0, 0.0, 1.4)
		_open_walls.add_child(_freed_wall)
		for side in 4:
			var wall := Node3D.new()
			wall.name = "FreedWall%d" % side
			if side == 0:
				_freed_wall.add_child(wall)
			else:
				_open_walls.add_child(wall)
			var turn: float = [0.0, PI, PI * 0.5, -PI * 0.5][side]
			wall.rotation.y = turn
			if side == 1:
				wall.position = Vector3(0.0, 0.0, -1.4)
			elif side == 2:
				wall.position = Vector3(1.4, 0.0, 0.0)
			elif side == 3:
				wall.position = Vector3(-1.4, 0.0, 0.0)
			for x in [-1.4, -0.5, 0.5, 1.4]:
				_add_part(wall, bar_mesh, Vector3(x, 1.5, 0.0), steel)
			for y in [0.06, 2.94]:
				_add_part(wall, rail_mesh, Vector3(0.0, y, 0.0), steel)

	func _visual_state() -> void:
		var open := spent or breaking
		_bars.visible = not open
		if _scarf != null:
			_scarf.visible = spent
		if _model_gate != null:
			_model_gate.visible = not open
		if _open_walls != null:
			_open_walls.visible = open
		if _freed_wall != null:
			_freed_wall.visible = open
			_freed_wall.rotation.x = PI * 0.5 * (1.0 if spent else lerpf(0.4, 1.0, clampf(progress / BREAK_SECONDS, 0.0, 1.0))) if open else 0.0
		if _latch == null:
			return
		var fill := clampf(progress / BREAK_SECONDS, 0.0, 1.0)
		_latch.rotation.z = fill * PI * 0.5 if breaking else 0.0
		_signal.albedo_color = Palette.ARC if spent else (Palette.SAND if breaking else Palette.SLATE)
		_signal.emission_enabled = not _asleep or breaking or spent
		_signal.emission = Palette.ARC if spent else Interactables.color(family)
		_signal.emission_energy_multiplier = 1.0 if spent else (FlashGuard.spike(0.6, 1.2 + fill * 2.0) if breaking else 0.6)
		if _pilot != null:
			_place_pilot(fill)
		if breaking:
			_freed_now = true
		if _pilot == null:
			return
		var pose := "heave" if breaking else "slump"
		if guest != "":
			pose = GUEST_CLIPS.get(pose, "idle")
		if pose != _pose and _animator != null and _animator.has_animation(pose):
			var blend := POSE_BLEND if _pose != "" else 0.0
			_pose = pose
			_animator.play(pose, blend)

	func _place_pilot(fill: float) -> void:
		if spent:
			_let_out()
			return
		_pilot.position = (GUEST_SEAT if guest != "" else PILOT_SEAT) + Vector3.UP * (0.25 if breaking else 0.0)
		_pilot.rotation.y = PI + (0.2 * sin(fill * TAU) if breaking else 0.0)

	# Out of the cage and into the open, where the ball sees them (neighbours.gd). An old cage stands empty.
	func _let_out() -> void:
		var body := _pilot
		_pilot = null
		var pres = ctx.root.get_node_or_null("Presentation") if ctx != null and ctx.root != null else null
		var people = pres.get("neighbours") if pres != null else null
		if _freed_now and is_inside_tree() and people != null:
			people.let_out(body, _animator, owner_site.who_in(quest))
		else:
			body.queue_free()
		_animator = null

	func ready_now() -> bool:
		return not spent and not breaking and _drop < 0.0

	func gauge() -> float:
		return progress / BREAK_SECONDS if breaking else -1.0

	func terms() -> String:
		return String(spec.get("prompt", "free the pilot"))

	func fire() -> bool:
		if spent or breaking or _drop >= 0.0:
			return false
		breaking = true
		if _seal != null:
			_seal.available(false)
		progress = 0.0
		_visual_state()
		return false

	func tick(delta: float) -> void:
		if _sling != null and not spent:
			_swing += delta
			if _drop >= 0.0:
				_drop += delta
				if _drop >= _drop_seconds():
					_freed_now = true
					_free()
			_place_sling()
		if not breaking:
			return
		progress += delta
		_visual_state()
		if progress < BREAK_SECONDS:
			return
		_free()

	func _free() -> void:
		breaking = false
		spent = true
		if _seal != null:
			_seal.finish(true)
		_visual_state()
		_place_sling()
		system.fired(self)
		owner_site.complete(quest)


static func _scarf() -> Node3D:
	var packed := ModelKit.packed_scene(scarf_path, "rescue_site: %s missing; freed cages stand without the scarf" % scarf_path)
	if packed == null:
		return null
	var scene := packed.instantiate()
	var holder := Node3D.new()
	holder.name = "KeeperScarf"
	for source: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var view := MeshInstance3D.new()
		view.name = source.name
		view.mesh = source.mesh
		view.transform = source.transform
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in source.mesh.get_surface_count():
			var original := source.mesh.surface_get_material(i)
			var slot := String(original.resource_name) if original != null else ""
			if RecipeProps.is_slot_role(slot):
				view.set_surface_override_material(i, RecipeProps.slot_material(slot))
		holder.add_child(view)
	scene.free()
	return holder


static func parts() -> Array:
	return ModelKit.device_parts(model_path, REQUIRED, ModelKit.CAGE_SLOTS, Callable(), 1)


func setup(ctx_ref, interact_ref) -> void:
	ctx = ctx_ref
	system = interact_ref
	name = "RescueSites"
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(func(_reason: String): clear())
	ctx.events.run_started.connect(func(_class_id: String): forget())
	if ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and not AppShell.headless():
		for p in [model_path, scarf_path]:
			if ResourceLoader.exists(p) and not ResourceLoader.has_cached(p) and not _loading_paths.has(p):
				BackgroundLoads.request(p)
				_loading_paths.append(p)


func _on_stage_entered(_stage: int, retry: bool) -> void:
	clear()
	if retry:
		for quest in _done.keys():
			if ShiftVariants.cage_salvage_scrap(String(quest)) > 0:
				_done.erase(quest)
	var map = ctx.terrain.map()
	var specs: Array = []
	var given = ctx.get("given")
	if "rescue_sites" in map:
		specs.append_array(map.rescue_sites)
	var map_id := String(map.park.get("map", "")) if "park" in map and map.park is Dictionary else ""
	specs.append_array(ShiftVariants.extra_cages(map_id, ctx.run))
	_settle_loads()
	for spec in specs:
		var quest := String(spec.get("quest", ""))
		if given != null and given.taken("cage/" + quest):
			_done[quest] = true
		_spawn_cage(spec)


func _spawn_cage(spec: Dictionary) -> void:
	if String(spec.get("by", "")) == Counterweight.BY:
		var rig := Counterweight.new()
		add_child(rig)
		rig.setup(ctx, self, spec)
		cages.append(rig)
		return
	if not _seat(spec):
		ctx.run.bring_home(String(spec["quest"]))
		return
	var cage := Cage.new()
	cage.owner_site = self
	add_child(cage)
	var at: Vector2 = spec["at"]
	cage.global_position = ctx.terrain.drop_point(at.x, at.y, 0.0)
	var face: Vector2 = spec.get("face", Vector2(0.0, 1.0))
	cage.rotation.y = atan2(face.x, face.y)
	cage.setup(ctx, system, spec)
	system.register(cage)
	cages.append(cage)


func is_built() -> bool:
	return _pending_specs.is_empty()


func finish_build() -> void:
	_settle_loads()
	while not _pending_specs.is_empty():
		_spawn_cage(_pending_specs.pop_front())


func _settle_loads() -> void:
	for p: String in _loading_paths:
		if BackgroundLoads.status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			BackgroundLoads.take(p)
	_loading_paths.clear()


func _process(delta: float) -> void:
	_thanks_left -= delta
	if _pending_specs.is_empty():
		return
	if Engine.get_process_frames() <= _entry_skip_frame:
		return
	_entry_skip_frame = -1
	if ctx == null or ctx.run.stage != _pending_stage_id:
		_pending_specs.clear()
		return
	for p: String in _loading_paths.duplicate():
		var status := BackgroundLoads.status(p)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			BackgroundLoads.take(p)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(p)
		_loading_paths.erase(p)
	var next_spec: Dictionary = _pending_specs[0]
	var q := String(next_spec.get("quest", ""))
	var cid := String(next_spec.get("pilot", PILOT_QUESTS.get(q, "")))
	if cid != "":
		var pres = ctx.root.get_node_or_null("Presentation") if ctx.root != null else null
		var hero = pres.hero_assets if pres != null and pres.get("hero_assets") != null else null
		if hero != null and hero.has_method("poll_pilot_scene") and not hero.poll_pilot_scene(cid):
			return
	_spawn_cage(_pending_specs.pop_front())


func _exit_tree() -> void:
	for p: String in _loading_paths:
		BackgroundLoads.drop(p)
	_loading_paths.clear()
	StageReaper.flush(self)


func clear() -> void:
	_thanks_left = 0.0
	_pending_specs.clear()
	_pending_stage_id = -1
	var defer_free: bool = ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and is_inside_tree()
	var dying: Array = []
	var old_cages: Array = cages.duplicate()
	for cage in old_cages:
		if is_instance_valid(cage) and cage is Cage:
			system.unregister(cage)
			if defer_free:
				for child in cage.get_children():
					dying.append(child)
	cages.clear()
	if defer_free and not dying.is_empty():
		StageReaper.take(self, dying, 1000)
	for cage in old_cages:
		if is_instance_valid(cage):
			cage.queue_free()


# Nobody is in two places at once. A pilot who has been freed before, or who is driving, is not in the cage:
# one of the park's neighbours is. This is their kind, "" while the cage is the pilot's own.
func guest_in(quest: String) -> String:
	return String(_sat.get(quest, {}).get("kind", ""))


# The person the lines know: the neighbour in the cage, else its pilot.
func who_in(quest: String) -> String:
	return String(_sat.get(quest, {}).get("who", MomentRows.RESCUES.get(quest, quest)))


# Somebody has just been freed. The player looks at them now, and nothing else should ask for a look.
func thanking() -> bool:
	return _thanks_left > 0.0


# Who sits in this cage for the run. False where nobody does: its pilot was let out of it in an earlier run, and the
# park has no neighbour for it. Then no cage stands there. One that was opened in this run stands open, also after Continue.
func _seat(spec: Dictionary) -> bool:
	var quest := String(spec.get("quest", ""))
	var def := ClassDef.by_id(String(spec.get("pilot", PILOT_QUESTS.get(quest, ""))))
	if _sat.has(quest) or is_done(quest) or def == null or ctx.run == null:
		return true
	var free: bool = ctx.run.class_id() == def.id or (ctx.root != null and ctx.root.has_method("pilot_unlocked") and ctx.root.pilot_unlocked(def))
	var map = ctx.terrain.map()
	var guest: Dictionary = guests.call(String(map.park.get("map", ""))) if free and "park" in map and map.park is Dictionary else {}
	if free and guest.is_empty() and ctx.root != null and ctx.root.has_method("rescue_earned") and ctx.root.rescue_earned(quest):
		return false
	_sat[quest] = guest
	return true


# A new run has rescued nobody yet.
func forget() -> void:
	_done.clear()
	_sat.clear()


func is_done(quest: String) -> bool:
	return bool(_done.get(quest, false))


func waiting() -> Array:
	var out := []
	for c in cages:
		if is_instance_valid(c) and not c.spent and not c.quiet:
			out.append({"quest": c.quest, "at": c.global_position})
	return out


func cage(quest: String):
	for c in cages:
		if c.quest == quest:
			return c
	return null


# The ropes a cage hangs on are cut.
func drop(quest: String) -> void:
	var found = cage(quest)
	if found != null:
		found.drop()


func complete(quest: String) -> void:
	if is_done(quest):
		return
	_done[quest] = true
	if ctx.get("given") != null:
		ctx.given.take("cage/" + quest)
	var salvage := ShiftVariants.cage_salvage_scrap(quest)
	if salvage > 0 and ctx.run != null and (ctx.build == null or not ctx.build.scrapless()):
		var found = cage(quest)
		var at: Vector3 = found.global_position if found != null else Vector3.ZERO
		ctx.run.add_scrap(salvage, at)
	_thanks_left = THANKS_S
	AttackBudget.hold_new(THANKS_S)
	if ctx.root != null and ctx.root.get("world") != null and ctx.root.world.get("events") != null:
		ctx.root.world.events.hold_new(THANKS_S)
	ctx.events.rescue_completed.emit(quest)
