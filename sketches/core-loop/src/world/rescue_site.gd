class_name RescueSite
extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const Interactables := preload("res://src/world/interactables.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const Palette := preload("res://src/core/palette.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MODEL := "res://assets/models/world_one/rescue_cage.glb"
const SCARF := "res://assets/models/world_one/rescue_keeper_scarf.glb"
const SCARF_AT := Vector3(1.4, 2.55, 1.4)
const REQUIRED := ["CageFrame", "CageGate", "CageLatch", "CageSeat"]
const PILOT_QUESTS := {"rivet": "runner_gunner", "dig": "demolitions_caster"}
const UNLOCK_CLIP := "unlock"
const IDLE_CLIP := "idle_loop"
const POSE_BLEND_FREED := "big_cheer"
const POSE_BLEND := 0.15
const FREE_MOVE := 0.45
# What a neighbour does where a pilot slumps, heaves and cheers.
const GUEST_CLIPS := {"slump": "idle", "heave": "react", "big_cheer": "move"}
const GUEST_SEAT := Vector3(0.0, 1.3, -0.25)
const GUEST_OUT := Vector3(0.0, 0.0, 2.6)
const GUEST_HOME := Vector3(9.0, 0.0, 2.6)
const GUEST_THANKS_S := 1.4
const GUEST_WALK_S := 4.0
static var model_path := MODEL
static var scarf_path := SCARF


const BREAK_SECONDS := 2.0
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
# Who was found in which cage this run: {} for its pilot, else the neighbour's kind and name.
var _sat := {}
var _pending_specs: Array = []
var _pending_stage_id := -1
var _entry_skip_frame := -1
var _loading_paths: Array[String] = []


class Cage extends "res://src/world/device.gd":
	var quest := ""
	var owner_site
	var progress := 0.0
	var breaking := false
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
	var _free_tween: Tween
	var _scarf: Node3D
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
		var ring_node := ground_ring(RING_RADIUS, Interactables.color(family))
		var dash_mesh := PropMeshes.rescue_ring_dash(RING_RADIUS * TAU / 40.0)
		for child in ring_node.get_children():
			if child is MeshInstance3D:
				child.mesh = dash_mesh
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		else:
			_seal = SalvageSignal.mount(self, Vector3.UP * 4.55, Interactables.row(family).shape, 0.86)
		_visual_state()
		if spec.has("hang"):
			_hang_out(ring_node)

	# The cage hangs from a gallows, out over the edge its ring stands at. Freed or fallen, it ends up on the ring.
	func _hang_out(ring_node: Node) -> void:
		_hang = Vector3(float(spec["hang"][0]), float(spec["hang"][1]), float(spec["hang"][2]))
		_sling = Node3D.new()
		_sling.name = "Sling"
		for child in get_children():
			if child != ring_node and child != _prompt_anchor:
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
			_pilot.position = Vector3(0.0, 1.25, -0.25)
			_pilot.scale = Vector3.ONE * 1.6
			add_child(_pilot)
			var pres = ctx.root.get_node_or_null("Presentation") if ctx != null and ctx.root != null else null
			var shared_assets = pres.hero_assets if pres != null and pres.get("hero_assets") != null else null
			var assets = shared_assets if shared_assets != null else HeroAssets.new()
			var fitted: Dictionary = assets.fit_pilot_into(_pilot, class_id, Interactables.color(family))
			_animator = fitted.get("animator")
			if shared_assets == null:
				assets.free()
			if _animator != null:
				_animator.animation_finished.connect(_on_pilot_clip_done)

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

	func _on_pilot_clip_done(clip: StringName) -> void:
		var cheer_done := String(clip) == POSE_BLEND_FREED and spent
		if (String(clip) == UNLOCK_CLIP or cheer_done) and _animator.has_animation(IDLE_CLIP):
			_pose = IDLE_CLIP
			_animator.play(IDLE_CLIP, 0.1)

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
		_bars.visible = not spent
		if _scarf != null:
			_scarf.visible = spent
		if _model_gate != null:
			_model_gate.visible = not spent
		if _open_walls != null:
			_open_walls.visible = spent
		if _freed_wall != null:
			_freed_wall.visible = spent
			_freed_wall.rotation.x = PI * 0.5 if spent else 0.0
		if _latch == null:
			return
		var fill := clampf(progress / BREAK_SECONDS, 0.0, 1.0)
		_bars.position.y = fill * 0.75 if breaking else 0.0
		_latch.rotation.z = fill * PI * 0.5 if breaking else 0.0
		_signal.albedo_color = Palette.ARC if spent else (Palette.SAND if breaking else Palette.SLATE)
		_signal.emission_enabled = true
		_signal.emission = Palette.ARC if spent else Interactables.color(family)
		_signal.emission_energy_multiplier = 1.0 if spent else (FlashGuard.spike(0.6, 1.2 + fill * 2.0) if breaking else 0.6)
		if _pilot != null:
			_place_pilot(fill)
		if breaking:
			_freed_now = true
		var pose := "big_cheer" if spent else ("heave" if breaking else "slump")
		if spent and _freed_now and _animator != null and _animator.has_animation(UNLOCK_CLIP):
			pose = UNLOCK_CLIP if _pose != IDLE_CLIP else IDLE_CLIP
		elif spent and _pose == IDLE_CLIP:
			pose = IDLE_CLIP
		if guest != "":
			pose = GUEST_CLIPS.get(pose, "idle")
		if pose != _pose and _animator != null and _animator.has_animation(pose):
			var blend := POSE_BLEND if _pose != "" else 0.0
			_pose = pose
			_animator.play(pose, blend)

	# Out, a moment to say thank you, then home, off to the side of the way the ball came.
	func _place_guest() -> void:
		if not spent:
			_pilot.position = GUEST_SEAT + Vector3.UP * (0.25 if breaking else 0.0)
			_pilot.rotation.y = PI
			return
		if _free_tween != null:
			return
		if not _freed_now or not is_inside_tree():
			_pilot.visible = false
			return
		_free_tween = create_tween()
		_free_tween.tween_property(_pilot, "position", GUEST_OUT, FREE_MOVE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_free_tween.tween_interval(GUEST_THANKS_S)
		_free_tween.tween_property(_pilot, "rotation:y", PI * 1.5, 0.3)
		_free_tween.tween_property(_pilot, "position", GUEST_HOME, GUEST_WALK_S)
		_free_tween.tween_property(_pilot, "scale", Vector3.ONE * 0.01, 0.3)
		_free_tween.tween_callback(_pilot.hide)

	func _place_pilot(fill: float) -> void:
		if guest != "":
			_place_guest()
			return
		if not spent:
			if _free_tween != null:
				_free_tween.kill()
				_free_tween = null
			_pilot.position = Vector3(0.0, 1.25 + (0.25 if breaking else 0.0), -0.25)
			_pilot.rotation.y = PI + (0.2 * sin(fill * TAU) if breaking else 0.0)
			return
		if _free_tween != null and _free_tween.is_valid():
			return
		var rest := Vector3(0.0, 1.6, 2.1)
		if _pilot.position.is_equal_approx(rest) or not _freed_now or not is_inside_tree() \
				or EnemyMotion.motion_scale <= 0.0:
			_pilot.position = rest
			_pilot.rotation.y = PI
			return
		_free_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_free_tween.tween_property(_pilot, "position", rest, FREE_MOVE)
		_free_tween.tween_property(_pilot, "rotation:y", PI, FREE_MOVE)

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
	ctx.events.run_started.connect(func(_class_id: String):
		_done.clear()
		_sat.clear())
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
	if "rescue_sites" in map:
		specs.append_array(map.rescue_sites)
	var map_id := String(map.park.get("map", "")) if "park" in map and map.park is Dictionary else ""
	specs.append_array(ShiftVariants.extra_cages(map_id, ctx.run))
	_settle_loads()
	for spec in specs:
		_spawn_cage(spec)


func _spawn_cage(spec: Dictionary) -> void:
	_seat(spec)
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


func _process(_delta: float) -> void:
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
	_pending_specs.clear()
	_pending_stage_id = -1
	var defer_free: bool = ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and is_inside_tree()
	var dying: Array = []
	var old_cages: Array = cages.duplicate()
	for cage in old_cages:
		if is_instance_valid(cage):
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


func _seat(spec: Dictionary) -> void:
	var quest := String(spec.get("quest", ""))
	var def := ClassDef.by_id(String(spec.get("pilot", PILOT_QUESTS.get(quest, ""))))
	if _sat.has(quest) or def == null or ctx.run == null:
		return
	var free: bool = ctx.run.class_id() == def.id or (ctx.root != null and ctx.root.has_method("pilot_unlocked") and ctx.root.pilot_unlocked(def))
	var map = ctx.terrain.map()
	_sat[quest] = AmbientKinds.cage_guest(String(map.park.get("map", ""))) if free and "park" in map and map.park is Dictionary else {}


func is_done(quest: String) -> bool:
	return bool(_done.get(quest, false))


func waiting() -> Array:
	var out := []
	for c in cages:
		if is_instance_valid(c) and not c.spent:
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
	var salvage := ShiftVariants.cage_salvage_scrap(quest)
	if salvage > 0 and ctx.run != null and (ctx.build == null or not ctx.build.scrapless()):
		var found = cage(quest)
		var at: Vector3 = found.global_position if found != null else Vector3.ZERO
		ctx.run.add_scrap(salvage, at)
	ctx.events.rescue_completed.emit(quest)
	if guest_in(quest) != "":
		if ctx.events.has_signal("moment_seen"):
			ctx.events.emit_signal("moment_seen", "cage_thanks", {"by": _sat[quest]["who"]})
