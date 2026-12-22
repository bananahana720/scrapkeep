class_name RescueSite
extends Node3D

const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const Interactables := preload("res://src/world/interactables.gd")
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
static var model_path := MODEL
static var scarf_path := SCARF


const BREAK_SECONDS := 2.0
const RING_RADIUS := 4.0

var ctx
var system
var cages: Array = []
var _done := {}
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
	var _pilot: Node3D
	var _signal: StandardMaterial3D
	var _seal: SalvageSignal
	var _animator: AnimationPlayer
	var _pose := ""
	var _freed_now := false
	var _free_tween: Tween
	var _scarf: Node3D
	# A quiet cage never shows a ring or a seal. It shows its prompt only in reach, and that only once the machine
	# hung by the row it names in `quiet_until` is down or passed.
	var _quiet := false
	var _asleep := false

	func _init() -> void:
		family = "ally"

	func build() -> void:
		quest = String(spec.get("quest", ""))
		_quiet = String(spec.get("quiet_until", "")) != ""
		if _quiet:
			_asleep = true
			ctx.events.hung_machine_ended.connect(_on_hung_machine_ended)
		else:
			_build_ring()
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

	func _build_ring() -> void:
		var dash_mesh := PropMeshes.rescue_ring_dash(RING_RADIUS * TAU / 40.0)
		for child in ground_ring(RING_RADIUS, Interactables.color(family)).get_children():
			if child is MeshInstance3D:
				child.mesh = dash_mesh
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
		if class_id != "":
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
		_signal.emission_enabled = not _asleep or breaking or spent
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
		if pose != _pose and _animator != null and _animator.has_animation(pose):
			var blend := POSE_BLEND if _pose != "" else 0.0
			_pose = pose
			_animator.play(pose, blend)

	func _place_pilot(fill: float) -> void:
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
		return not spent and not breaking

	func gauge() -> float:
		return progress / BREAK_SECONDS if breaking else -1.0

	func terms() -> String:
		return String(spec.get("prompt", "free the pilot"))

	func fire() -> bool:
		if spent or breaking:
			return false
		breaking = true
		if _seal != null:
			_seal.available(false)
		progress = 0.0
		_visual_state()
		return false

	func tick(delta: float) -> void:
		if not breaking:
			return
		progress += delta
		_visual_state()
		if progress < BREAK_SECONDS:
			return
		breaking = false
		spent = true
		if _seal != null:
			_seal.finish(true)
		_visual_state()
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
	ctx.events.run_started.connect(func(_class_id: String): _done.clear())
	if ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and not AppShell.headless():
		for p in [model_path, scarf_path]:
			if ResourceLoader.exists(p) and not ResourceLoader.has_cached(p) and not _loading_paths.has(p):
				if ResourceLoader.load_threaded_request(p) == OK:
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
		if ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(p)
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
		var status := ResourceLoader.load_threaded_get_status(p)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(p)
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
	_settle_loads()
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
