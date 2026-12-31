extends Node3D

const EventGround := preload("res://src/world/events/event_ground.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const NaturalFootprint := preload("res://src/world/events/natural_footprint.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")

var world
var _prepared := {}
var _overlay_map: EventGround.OverlayMap
var _plan := {}
var _pending_plan_items: Array = []
var _plan_wait := 0


func setup(world_ref) -> void:
	world = world_ref
	name = "AncientEvents"
	var items := []
	for row in world.terrain.map().park.event_rows:
		if row.kind == "machine_eruption":
			var site := _site(row)
			if not site.is_empty():
				items.append({"id": str(row.id), "kind": row.kind, "marked": true,
					"geometry": _geometry(site, Vector3(float(site.at[0]), 0.0, float(site.at[1])))})
	if world.terrain.has_method("worker_builds") and world.terrain.worker_builds():
		_pending_plan_items = items
		_plan_wait = 2
	else:
		_plan = EventGround.plan_overlays(world, items)


func _process(_delta: float) -> void:
	if _pending_plan_items.is_empty():
		return
	if _plan_wait > 0:
		_plan_wait -= 1
		return
	var items := _pending_plan_items
	_pending_plan_items = []
	if world != null and world.terrain != null:
		_plan = EventGround.plan_overlays(world, items)


func handle(action: String, row: Dictionary, ctx: Dictionary) -> void:
	if row.kind != "machine_eruption":
		return
	match action:
		"telegraph":
			_prepare(row)
		"land":
			_land(row, ctx)
		"end":
			_end(row)


func _prepare(row: Dictionary) -> void:
	var site := _site(row)
	var x := float(site.at[0])
	var z := float(site.at[1])
	var at := Vector3(x, world.terrain.height(x, z), z)
	var record := {"site": site, "at": at, "overlay": null, "geometry": _geometry(site, at)}
	_overlay_map = EventGround.prepare_overlay(world, self, row, record, Callable(), EventGround.planned_overlay(world, _plan, str(row.id)))
	# Nothing else on the ground says where the machine will break through.
	var surfaces := EventGround.planned_mark(world, _plan, str(row.id))
	if surfaces.is_empty():
		surfaces = EventGround.mark_arrays(world, record.geometry)
	record["mark"] = EventGround.footprint_mark(record.geometry, "Stir", surfaces)
	add_child(record["mark"])
	_prepared[row.id] = record


func _site(row: Dictionary) -> Dictionary:
	for site in world.terrain.map().park.park_rows:
		if site.id == row.site:
			return NaturalFootprint.resolve(row, site)
	return NaturalFootprint.resolve(row, {})


static func _geometry(site: Dictionary, at: Vector3) -> Dictionary:
	return {"site": site, "at": at, "half": ParkMap.footprint_half_extents(site), "yaw": deg_to_rad(float(site.yaw_deg)), "strike_m": 0.0}


func _land(row: Dictionary, ctx: Dictionary) -> void:
	var record: Dictionary = _prepared[row.id]
	_lift_mark(record)
	EventGround.set_overlay(world, row, record, true)
	var kind := str(row.effect.get("miniboss", ""))
	var spawner = world.ctx.spawner
	if kind == "" or world.ctx.calm or spawner == null or not spawner.has_method("spawn_enemy"):
		return
	var stage := int(world.ctx.run.stage)
	for rank in crew_for(kind, int(world.ctx.stages.world_of(stage)), stage):
		PackMuster.send(spawner, rank, world.terrain.drop_point(ctx.at.x, ctx.at.z, 2.4))


static func crew_for(kind: String, home: int, stage: int) -> Array[Dictionary]:
	if ParkSchema.WORLD_ANCIENTS.get(home) == kind:
		return PackMuster.ranks([kind])
	return PackMuster.form([kind], home, stage)


func _end(row: Dictionary) -> void:
	if _prepared.has(row.id):
		_lift_mark(_prepared[row.id])
		EventGround.set_overlay(world, row, _prepared[row.id], false)


func _lift_mark(record: Dictionary) -> void:
	var mark: Node3D = record.get("mark")
	if mark != null:
		mark.free()
		record["mark"] = null


func release() -> void:
	_pending_plan_items.clear()
	_plan_wait = 0
	EventGround.settle_overlays(_plan)
	_plan = {}
	for id in _prepared:
		_end({"id": id})
	EventGround.restore_map(world, _overlay_map)
	_prepared.clear()
	_overlay_map = null
	world = null


func _exit_tree() -> void:
	EventGround.settle_overlays(_plan)
