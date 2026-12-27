extends Node3D

const InPieces := preload("res://src/core/in_pieces.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const FlumeLock := preload("res://src/world/flume_lock.gd")
const Interactables := preload("res://src/world/interactables.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const RiskSites := preload("res://src/world/park/risk_sites.gd")
const RollThrough := preload("res://src/world/roll_through.gd")
const SalvageHardware := preload("res://src/world/salvage_hardware.gd")
const Secrets := preload("res://src/core/secrets.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const TravelDevice := preload("res://src/world/travel_device.gd")

# The interact key's system (LOOP-REDESIGN section 9). Each physics tick it finds the
# device E would reach, runs that device's consent and steps every device. The player
# asks claims() before it lets E mount a pylon, so an interactable in reach always wins
# over a face. World creates it; its devices are the stage's map's PLACEMENTS plus any a map
# module registers (the lift, writer L1).
#
# Consent, by the family row:
#   roll   E inside the lane arms the device's RollThrough; it fires on the mouth.
#   hold   E held HOLD_SECONDS, the class ring round the reticle filling; release or
#          leave reach first and nothing happens, so a tap never fires.
#   press  E once.
#
# Facts (game_events.gd): interact_armed when consent is given, interact_fired when the
# device acts; the altar adds ambush_ended and the crate bet_resolved.

const DEVICES := {
	"salvage_lock": preload("res://src/world/salvage_lock.gd"),
	"ambush_altar": preload("res://src/world/ambush_altar.gd"),
	"cracked_cache": preload("res://src/world/cracked_cache.gd"),
	"bet_crate": preload("res://src/world/bet_crate.gd"),
	# Stake devices (SI2): one script, its kind read from the spec's `device`. Each draws
	# from luck(spec id), the stream bet_crate.gd uses, so a restart rebuilds the same offer.
	"trade_chest": preload("res://src/world/stake_devices.gd"),
	"blood_shrine": preload("res://src/world/stake_devices.gd"),
	"healing_ward": preload("res://src/world/stake_devices.gd"),
}


var ctx
const StakeDevices := preload("res://src/world/stake_devices.gd")
const CHALLENGE := "challenge"
var devices: Array = []
# The device E reaches this tick, or null, and the lock it keeps (see find_target).
var target = null
var lock = null
var _hold := {}
var _last_ball := Vector3.INF
var _owned: Array = []
var _pending_extras: Array = []
var _queue_extras_pending := false
var _pending_stage_id := -1
var _entry_skip_frame := -1
var _loading_glbs: Array[String] = []
var _salvage_prep := {}
const EXTRA_SLICE_USEC := 1500


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Interact"
	ctx.events.stage_entered.connect(_on_stage_entered)
	if ctx.get("given") != null:
		ctx.given.keep(CHALLENGE, func() -> int: return StakeDevices.challenge_stacks(ctx.run))
	ctx.events.stage_cleared.connect(_on_stage_cleared)
	ctx.events.stage_content_cleared.connect(func(_reason: String): clear())
	if ctx.events.has_signal("interact_fired"):
		ctx.events.interact_fired.connect(_on_interact_fired_hook)
	var terrain = ctx.get("terrain") if ctx != null else null
	if terrain != null and terrain.has_signal("stage_built"):
		terrain.stage_built.connect(_on_stage_built)
	if terrain != null and terrain.has_method("worker_builds") and terrain.worker_builds():
		_start_salvage_prep()
		for p in [
			"res://assets/models/world_one/cracked_cache.glb",
			"res://assets/models/world_one/keeper_flag.glb",
			"res://assets/models/world_one/ambush_altar.glb",
			"res://assets/models/world_one/bet_crate.glb",
			"res://assets/models/props/foreman_kindness_pillar.glb",
		]:
			_request_glb(p)


func _on_stage_built(stage: int) -> void:
	if ctx == null or ctx.terrain == null or not ctx.terrain.has_method("worker_builds") or not ctx.terrain.worker_builds():
		return
	if ctx.stages != null:
		var tool := FieldTools.for_world(ctx.stages.world_of(stage))
		if tool != "":
			_request_glb("res://assets/models/field_tools/%s.glb" % tool)
	var m = ctx.terrain.map_for(stage)
	if m != null and "park" in m and m.park is Dictionary and not m.park.is_empty():
		_start_salvage_prep()
		return
	var map_id := String(ctx.stages.of(stage).get("map", ""))
	for spec in Interactables.PARK_PLACEMENTS.get(map_id, []):
		if String(spec.get("device", "")) == "salvage_lock":
			_start_salvage_prep()
			return


func _start_salvage_prep() -> void:
	if not _salvage_prep.is_empty():
		return
	if CraftPropMeshes.has_cached_mesh("salvage_PenstockArch") and CraftPropMeshes.has_cached_mesh("salvage_PumpTools"):
		return
	var out := {}
	_salvage_prep = {
		"out": out,
		"task": WorkerThreadPool.add_task(_salvage_prep_task.bind(out), false, "salvage lock meshes"),
	}


static func _salvage_prep_task(out: Dictionary) -> void:
	out.merge(SalvageHardware.build_all_arrays())
	out.merge(FlumeLock.build_all_arrays())


func _poll_salvage_prep(blocking: bool) -> bool:
	if _salvage_prep.is_empty():
		return true
	var tid: int = _salvage_prep["task"]
	if not blocking and not WorkerThreadPool.is_task_completed(tid):
		return false
	WorkerThreadPool.wait_for_task_completion(tid)
	var arrays_map: Dictionary = _salvage_prep["out"]
	_salvage_prep = {}
	SalvageHardware.commit_arrays(arrays_map)
	return true


func _request_glb(path: String) -> void:
	if AppShell.headless() or path.is_empty() or _loading_glbs.has(path) or ResourceLoader.has_cached(path):
		return
	if ResourceLoader.exists(path):
		BackgroundLoads.request(path)
		_loading_glbs.append(path)


func _poll_glbs(blocking: bool) -> void:
	for p: String in _loading_glbs.duplicate():
		var status := BackgroundLoads.status(p)
		if blocking and status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			BackgroundLoads.take(p)
			_loading_glbs.erase(p)
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			BackgroundLoads.take(p)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(p)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_loading_glbs.erase(p)


func _extra_glbs(item: Dictionary) -> Array[String]:
	var spec: Dictionary = item["spec"]
	var paths: Array[String] = []
	match String(spec.get("device", "")):
		"cracked_cache":
			paths.append("res://assets/models/world_one/cracked_cache.glb")
			paths.append("res://assets/models/world_one/keeper_flag.glb")
		"ambush_altar":
			paths.append("res://assets/models/world_one/ambush_altar.glb")
		"bet_crate":
			paths.append("res://assets/models/world_one/bet_crate.glb")
		"trade_chest", "blood_shrine", "healing_ward":
			paths.append("res://assets/models/props/foreman_kindness_pillar.glb")
	if spec.has("risk") and ctx != null and ctx.stages != null:
		var tool := FieldTools.for_world(ctx.stages.world_of(_pending_stage_id))
		if tool != "" and not FieldTools.fitted(ctx.run, tool):
			paths.append("res://assets/models/field_tools/%s.glb" % tool)
	return paths


func _on_stage_cleared(_stage: int) -> void:
	if ctx == null or ctx.run == null:
		return
	var status := TradePockets.contract_status(ctx.run)
	if status.overtime_signed and not status.overtime_settled:
		var at: Vector3 = ctx.player.shown_position() if ctx.player != null else Vector3.ZERO
		TradePockets.settle_overtime_contract(ctx.run, ctx.run.stage_time, at)


func _on_stage_entered(stage: int, _retry: bool) -> void:
	if ctx.get("given") != null:
		StakeDevices.take_back_challenge(ctx.run, int(ctx.given.kept(CHALLENGE, 0)))
	clear()
	var map_id := String(ctx.stages.of(stage).get("map", ""))
	if Interactables.PLACEMENTS.has(map_id):
		for spec in Interactables.PLACEMENTS[map_id]:
			_spawn_device_on_ground(stage, spec)
	var m = ctx.terrain.map_for(stage)
	var has_relic: bool = (m != null and "relic_spot" in m) or Interactables.relic_spot_for(map_id) != Vector2.INF
	var has_park: bool = Interactables.PARK_PLACEMENTS.has(map_id) or (m != null and "park" in m)
	if has_relic or has_park:
		_pending_stage_id = stage
		_queue_extras_pending = true
		InPieces.last(_place_stage_extras.bind(stage, has_relic, has_park))


func _place_stage_extras(stage: int, has_relic: bool, has_park: bool) -> void:
	if stage != _pending_stage_id:
		return
	_queue_extras_pending = false
	if not is_inside_tree() or ctx == null or ctx.terrain.stage != stage or ctx.run.stage != stage:
		return
	_poll_salvage_prep(true)
	_poll_glbs(true)
	if has_relic:
		_place_relic_cache(stage)
	if has_park:
		_place_park_extras(stage)


func _queue_extras(stage: int, map_id: String, m) -> void:
	_queue_extras_pending = false
	if not is_inside_tree() or ctx == null or ctx.terrain.stage != stage or ctx.run.stage != stage:
		return
	_pending_extras.clear()
	_pending_stage_id = stage
	_entry_skip_frame = Engine.get_process_frames() + 1
	var spawn_at: Vector2 = m.spawn if m != null and "spawn" in m else Vector2.ZERO
	var queued: Array = []
	var spot := Vector2.INF
	if m != null and "relic_spot" in m:
		spot = m.relic_spot
	else:
		spot = Interactables.relic_spot_for(map_id)
	if spot != Vector2.INF:
		var rface: Vector2 = (spawn_at - spot).normalized()
		if rface.length_squared() < 0.01:
			rface = Vector2(0.0, -1.0)
		queued.append({"d2": spot.distance_squared_to(spawn_at), "spec": {"id": "relic_cache", "device": "cracked_cache", "at": spot, "face": rface}, "relic_only": true})
	for spec in Interactables.PARK_PLACEMENTS.get(map_id, []):
		var pat: Vector2 = spec["at"]
		queued.append({"d2": pat.distance_squared_to(spawn_at), "spec": spec, "relic_only": false})
	if m != null and "park" in m and not m.park.is_empty():
		for payload in RiskSites.risk_payloads(map_id, m.park):
			var pid := "risk_" + String(payload["id"])
			var pat: Vector2 = payload["at"]
			var face := (spawn_at - pat).normalized()
			if face.length_squared() < 0.01:
				face = Vector2(0.0, -1.0)
			var offer := {"id": pid, "at": pat, "face": face, "risk": payload, "device": "cracked_cache"}
			if payload.kind == "cursed_altar":
				offer.merge({"device": "blood_shrine", "tier": payload.tier, "pay": "health", "owner": "gamble"}, true)
			queued.append({"d2": pat.distance_squared_to(spawn_at), "spec": offer, "relic_only": payload.kind == "relic_vault"})
		for vc in PocketDraw.stage_vertical_caches(ctx.run, stage):
			var vid := "vertical_line_perch_%d" % vc.node
			var vat: Vector2 = vc["at"]
			queued.append({"d2": vat.distance_squared_to(spawn_at), "spec": vc.merged({"id": vid, "device": "cracked_cache"}), "relic_only": false})
		for w in Secrets.ward_sites(m.park):
			if int(w.get("world", 1)) <= 1:
				continue
			var wid := "ward_" + String(w["id"])
			var wat: Vector2 = w["at"]
			queued.append({"d2": wat.distance_squared_to(spawn_at), "spec": {"id": wid, "device": "healing_ward", "tier": 1, "pay": "cores", "at": wat, "face": Vector2(0.0, -1.0)}, "relic_only": false})
		var seed := hash([ctx.rng.seed, ctx.run.run_seed, "world_finds"])
		for fspec in Secrets.find_sites(map_id, seed, Secrets.WORLD_FINDS):
			if fspec.has("front"):
				continue  # Activities builds the breakable front and its log.
			var fid := "find_" + String(fspec["find"])
			var fat: Vector2 = fspec["at"]
			var fdata := Secrets.find_entry(String(fspec["find"]))
			if ctx.get("codex") != null and fdata.get("codex") is Dictionary:
				ctx.codex.declare(fdata["codex"])
			var fspec_entry := {"id": fid, "device": "cracked_cache", "at": fat, "face": fspec["face"]}
			Secrets.copy_front(fspec_entry, fspec)
			queued.append({"d2": fat.distance_squared_to(spawn_at), "spec": fspec_entry, "relic_only": false, "world_find": fspec})
		var contract_at := Interactables.contract_spot_for(map_id, m.play_rect if m != null and "play_rect" in m else Rect2())
		if contract_at != Vector2.INF:
			for cspec in TradePockets.stage_contract_devices(stage, ctx.run.run_seed, contract_at):
				var cid := "contract_" + String(cspec["id"])
				var cdict: Dictionary = cspec.merged({"id": cid, "face": Vector2(0.0, -1.0)}, true)
				var cat: Vector2 = cdict["at"]
				queued.append({"d2": cat.distance_squared_to(spawn_at), "spec": cdict, "relic_only": false, "trade_contract": String(cspec["contract"])})
	queued.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d2"]) < float(b["d2"]))
	_pending_extras = queued
	for item in _pending_extras:
		if String(item["spec"].get("device", "")) == "salvage_lock":
			_start_salvage_prep()
		for gp in _extra_glbs(item):
			_request_glb(gp)


func _spawn_queued_extra(item: Dictionary) -> void:
	var spec: Dictionary = item["spec"]
	var sid := String(spec["id"])
	if _owned.any(func(d): return is_instance_valid(d) and d.id == sid):
		return
	var dev := _spawn_device_on_ground(_pending_stage_id, spec, bool(item["relic_only"]))
	if item.has("world_find"):
		dev.set_meta("world_find", item["world_find"])
	if item.has("trade_contract"):
		dev.set_meta("trade_contract", item["trade_contract"])


func is_built() -> bool:
	return not _queue_extras_pending and _pending_extras.is_empty()


func finish_build() -> void:
	_poll_salvage_prep(true)
	_poll_glbs(true)
	if _queue_extras_pending and _pending_stage_id > 0:
		var map_id := String(ctx.stages.of(_pending_stage_id).get("map", ""))
		var m = ctx.terrain.map_for(_pending_stage_id)
		var has_relic: bool = (m != null and "relic_spot" in m) or Interactables.relic_spot_for(map_id) != Vector2.INF
		var has_park: bool = Interactables.PARK_PLACEMENTS.has(map_id) or (m != null and "park" in m)
		_place_stage_extras(_pending_stage_id, has_relic, has_park)
	if _pending_extras.is_empty() or ctx == null or ctx.terrain.stage != _pending_stage_id or ctx.run.stage != _pending_stage_id:
		_pending_extras.clear()
		return
	while not _pending_extras.is_empty():
		_spawn_queued_extra(_pending_extras.pop_front())


func _process(_delta: float) -> void:
	if not _salvage_prep.is_empty() and WorkerThreadPool.is_task_completed(_salvage_prep["task"]):
		if _pending_extras.is_empty() and (BuildBudget.priority_active() or not BuildBudget.has_room()):
			return
		var p0 := Time.get_ticks_usec()
		_poll_salvage_prep(false)
		BuildBudget.record(Time.get_ticks_usec() - p0)
		return
	if _pending_extras.is_empty():
		return
	if Engine.get_process_frames() <= _entry_skip_frame:
		return
	_entry_skip_frame = -1
	if not is_inside_tree() or ctx == null or ctx.terrain.stage != _pending_stage_id or ctx.run.stage != _pending_stage_id:
		_pending_extras.clear()
		return
	_poll_glbs(false)
	var next_item: Dictionary = _pending_extras[0]
	if String(next_item["spec"].get("device", "")) == "salvage_lock":
		if not _poll_salvage_prep(false):
			return
	for gp in _extra_glbs(next_item):
		if _loading_glbs.has(gp):
			return
	_spawn_queued_extra(_pending_extras.pop_front())


func _exit_tree() -> void:
	_poll_salvage_prep(true)
	_poll_glbs(true)
	StageReaper.flush(self)


func _spawn_device_on_ground(stage: int, spec: Dictionary, relic_only := false) -> Node3D:
	var device: Node3D = DEVICES[spec["device"]].new()
	if relic_only and "relic_guaranteed" in device:
		device.relic_guaranteed = true
	add_child(device)
	var at: Vector2 = spec["at"]
	if spec.has("at3"):
		device.global_position = spec.at3
	elif not ctx.terrain.has_method("ground_callable"):
		device.global_position = ctx.terrain.drop_point(at.x, at.y, 0.0)
	else:
		var ground: Callable = ctx.terrain.ground_callable(stage)
		device.global_position = ground.call(at.x, at.y, 0.0) if ground.is_valid() else Vector3(at.x, 0.0, at.y)
	var face: Vector2 = spec.get("face", Vector2(0.0, 1.0))
	device.rotation.y = atan2(face.x, face.y)
	if relic_only and spec.has("risk"):
		spec.hook = device.global_position + Vector3.UP * PocketDraw.CACHE_HOOK_M
	device.setup(ctx, self, spec)
	if device.has_method("roll_on"):
		device.roll_on()
	_owned.append(device)
	devices.append(device)
	return device


# Deferred from _on_stage_entered, so it can land after this node or its game is gone.
func _place_relic_cache(stage: int) -> void:
	if not is_inside_tree() or ctx == null:
		return
	if ctx.terrain.stage != stage or ctx.run.stage != stage:
		return
	if _owned.any(func(d): return is_instance_valid(d) and d.id == "relic_cache"):
		return
	var m = ctx.terrain.map_for(stage)
	var map_id := String(ctx.stages.of(stage).get("map", ""))
	var spot := Vector2.INF
	if m != null and "relic_spot" in m:
		spot = m.relic_spot
	else:
		spot = Interactables.relic_spot_for(map_id)
	if spot == Vector2.INF:
		return
	var spawn_at: Vector2 = m.spawn if m != null and "spawn" in m else Vector2.ZERO
	var face: Vector2 = (spawn_at - spot).normalized()
	if face.length_squared() < 0.01:
		face = Vector2(0.0, -1.0)
	_spawn_device_on_ground(stage, {"id": "relic_cache", "device": "cracked_cache", "at": spot, "face": face}, true)


func _place_park_extras(stage: int) -> void:
	if not is_inside_tree() or ctx == null:
		return
	if ctx.terrain.stage != stage or ctx.run.stage != stage:
		return
	var map_id := String(ctx.stages.of(stage).get("map", ""))
	var m = ctx.terrain.map_for(stage)
	for spec in Interactables.PARK_PLACEMENTS.get(map_id, []):
		var sid := String(spec["id"])
		if not _owned.any(func(d): return is_instance_valid(d) and d.id == sid):
			_spawn_device_on_ground(stage, spec)
	if m != null and "park" in m and not m.park.is_empty():
		var spawn_at: Vector2 = m.spawn if "spawn" in m else Vector2.ZERO
		for payload in RiskSites.risk_payloads(map_id, m.park):
			var pid := "risk_" + String(payload["id"])
			if _owned.any(func(d): return is_instance_valid(d) and d.id == pid):
				continue
			var pat: Vector2 = payload["at"]
			var face := (spawn_at - pat).normalized()
			if face.length_squared() < 0.01:
				face = Vector2(0.0, -1.0)
			var offer := {"id": pid, "at": pat, "face": face, "risk": payload, "device": "cracked_cache"}
			if payload.kind == "cursed_altar":
				offer.merge({"device": "blood_shrine", "tier": payload.tier, "pay": "health", "owner": "gamble"}, true)
			_spawn_device_on_ground(stage, offer, payload.kind == "relic_vault")
		for vc in PocketDraw.stage_vertical_caches(ctx.run, stage):
			var vid := "vertical_line_perch_%d" % vc.node
			if _owned.any(func(d): return is_instance_valid(d) and d.id == vid):
				continue
			_spawn_device_on_ground(stage, vc.merged({"id": vid, "device": "cracked_cache"}))
		for w in Secrets.ward_sites(m.park):
			if int(w.get("world", 1)) <= 1:
				continue
			var wid := "ward_" + String(w["id"])
			if _owned.any(func(d): return is_instance_valid(d) and d.id == wid):
				continue
			var wat: Vector2 = w["at"]
			_spawn_device_on_ground(stage, {"id": wid, "device": "healing_ward", "tier": 1, "pay": "cores", "at": wat, "face": Vector2(0.0, -1.0)})
		var seed := hash([ctx.rng.seed, ctx.run.run_seed, "world_finds"])
		for fspec in Secrets.find_sites(map_id, seed, Secrets.WORLD_FINDS):
			if fspec.has("front"):
				continue  # Activities builds the breakable front and its log.
			var fid := "find_" + String(fspec["find"])
			if _owned.any(func(d): return is_instance_valid(d) and d.id == fid):
				continue
			var fspec_entry := {"id": fid, "device": "cracked_cache", "at": fspec["at"], "face": fspec["face"]}
			Secrets.copy_front(fspec_entry, fspec)
			var d := _spawn_device_on_ground(stage, fspec_entry)
			d.set_meta("world_find", fspec)
			var fdata := Secrets.find_entry(String(fspec["find"]))
			if ctx.get("codex") != null and fdata.get("codex") is Dictionary:
				ctx.codex.declare(fdata["codex"])
		var contract_at := Interactables.contract_spot_for(map_id, m.play_rect if m != null and "play_rect" in m else Rect2())
		if contract_at != Vector2.INF:
			for cspec in TradePockets.stage_contract_devices(stage, ctx.run.run_seed, contract_at):
				var cid := "contract_" + String(cspec["id"])
				if _owned.any(func(d): return is_instance_valid(d) and d.id == cid):
					continue
				var cdict: Dictionary = cspec.merged({"id": cid, "face": Vector2(0.0, -1.0)}, true)
				var cd := _spawn_device_on_ground(stage, cdict)
				cd.set_meta("trade_contract", String(cspec["contract"]))


func _on_interact_fired_hook(_fam: String, id: String, at: Vector3) -> void:
	if ctx == null or ctx.run == null:
		return
	for d in _owned:
		if not is_instance_valid(d) or d.id != id:
			continue
		if d.has_meta("world_find"):
			var fspec: Dictionary = d.get_meta("world_find")
			var fdata := Secrets.find_entry(String(fspec["find"]))
			if ctx.get("codex") != null and fdata.get("codex") is Dictionary:
				ctx.codex.mark_discovered(String(fdata["codex"]["id"]), at)
		break


# Frees this system's own devices. A registered device stays registered: it is live
# only while it is visible in the tree, so one under a parked stage root sleeps.
func clear() -> void:
	_queue_extras_pending = false
	_pending_extras.clear()
	_pending_stage_id = -1
	var defer_free: bool = ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and is_inside_tree()
	var dying: Array = []
	var old_owned: Array = _owned.duplicate()
	for device in old_owned:
		if is_instance_valid(device):
			device.stand_down()
			if defer_free:
				for child in device.get_children():
					dying.append(child)
	devices = devices.filter(func(d): return is_instance_valid(d) and not d in old_owned)
	_owned.clear()
	if defer_free and not dying.is_empty():
		StageReaper.take(self, dying, 1200)
	for device in old_owned:
		if is_instance_valid(device):
			device.queue_free()
	target = null
	lock = null
	_hold = {}
	_last_ball = Vector3.INF


# A device built by someone else joins the E routing for as long as it lives. The lift
# adopts roll-through this way (CONTRACTS, Interact seam).
func register(device: Node3D) -> void:
	if not device in devices:
		devices.append(device)


# Whether the player has opened a box of this kind here. The lamp leads to none of these, but they look like those it does.
func any_open(kind: String) -> bool:
	return devices.any(func(d) -> bool: return is_instance_valid(d) and d.has_method("box_stands_open") and String(d.spec.get("device", "")) == kind and d.box_stands_open())


func unregister(device: Node3D) -> void:
	devices.erase(device)


# A roll-through travel device around a fire callable (ball, velocity) -> void. Under
# `parent` (a stage's geometry root) it is registered for good and sleeps while that
# stage is parked; with no parent it is this stage's own and goes at the next change.
func travel(device_id: String, mouth: Vector3, heading: Vector3, on_fire: Callable, parent: Node = null) -> Node3D:
	var device := TravelDevice.new()
	(parent if parent != null else self).add_child(device)
	device.global_position = mouth
	device.setup_travel(ctx, self, device_id, RollThrough.new(mouth, heading), on_fire)
	register(device)
	if parent == null:
		_owned.append(device)
	return device


static func live(device) -> bool:
	return is_instance_valid(device) and device.is_inside_tree() and device.is_visible_in_tree()


func _forward() -> Vector3:
	return -ctx.player.view_basis().z


# The device E would reach now. While a hold runs it is the held device, as long as its
# lock holds. Otherwise the nearest ready device it can lock, and failing that the last
# lock while it holds, so a device the ball has just passed keeps E.
func find_target():
	if ctx == null or not ctx.flow.in_stage():
		return null
	var ball: Vector3 = ctx.player.ball_position()
	if not _hold.is_empty():
		var held = _hold["device"]
		return held if live(held) and held.ready_now() and held.holds_lock(ball) else null
	var forward := _forward()
	var best = null
	var best_d := INF
	for device in devices:
		if not live(device) or not device.acquirable(ball, forward) or not device.ready_now():
			continue
		var d: float = ball.distance_squared_to(device.reach_point())
		if d < best_d:
			best = device
			best_d = d
	if best == null and live(lock) and lock.ready_now() and lock.holds_lock(ball):
		best = lock
	return best


# The player's question before E mounts: does an interactable take this press? A lock
# beyond REACH yields when Sable has a face to mount (face_in_reach).
func claims(face_in_reach := false) -> bool:
	var device = find_target()
	if device != null:
		return not face_in_reach or device.near(ctx.player.shown_position())
	var racks = _racks()
	if racks != null and racks.can_buy():
		return true
	return not face_in_reach and (_call_available() or racks != null and racks.in_reach())


# Where the parts for sale hang. They have no body and no ring, and the use key buys there when no device wants it.
func _racks() -> Node3D:
	return ctx.build.racks if ctx != null and ctx.build != null else null


func _call_available() -> bool:
	return ctx != null and ctx.build != null and ctx.build.called_shot != null and ctx.build.called_shot.can_call()


# The class ring round the reticle while a hold arms, 0 to 1.
func hold_fraction() -> float:
	return clampf(float(_hold.get("seconds", 0.0)) / Interactables.HOLD_SECONDS, 0.0, 1.0) if not _hold.is_empty() else 0.0


func _find_refused(ball: Vector3):
	var forward := _forward()
	var best = null
	var best_score := -INF
	for device in devices:
		if not live(device) or device.spent or not device.near(ball) or device.refusal_reason(ball) == "":
			continue
		var facing: float = forward.dot((device.reach_point() - ball).normalized())
		if facing > best_score:
			best = device
			best_score = facing
	return best


func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.flow.in_stage():
		_hold = {}
		target = null
		lock = null
		_last_ball = Vector3.INF
		return
	var ball: Vector3 = ctx.player.ball_position()
	var intent = ctx.player.intent
	target = find_target()
	lock = target
	var racks = _racks()
	if racks != null:
		racks.key_busy = target != null
	if intent.interact_pressed and target != null:
		_consent(target)
	elif intent.interact_pressed and racks != null and racks.can_buy():
		racks.buy()
	elif intent.interact_pressed and _call_available():
		ctx.build.called_shot.call_shot()
	elif intent.interact_pressed and racks != null and racks.in_reach():
		racks.buy()
	elif intent.interact_pressed and target == null:
		var refused = _find_refused(ball)
		if refused != null:
			ctx.events.verb_failed.emit("interact", refused.refusal_reason(ball), refused.reach_point())
	_step_hold(delta, intent.mount_held)
	var shown: Vector3 = ctx.player.shown_position() if ctx.player.has_method("shown_position") else ball
	var di := 0
	var turn := Engine.get_physics_frames()
	while di < devices.size():
		var device = devices[di]
		if not is_instance_valid(device):
			devices.remove_at(di)
			continue
		di += 1
		if not live(device):
			continue
		if device.roll != null and device.roll.step(_last_ball, ball):
			fire(device)
		device.tick(delta)
		# One hint in two has its turn in each step. The one that E would use now never waits.
		if device == target or (di + turn) & 1 == 0:
			device.refresh_prompt(shown, device == target)
	_last_ball = ball


func _consent(device) -> void:
	match String(Interactables.row(device.family)["consent"]):
		"roll":
			device.roll.arm()
			_armed(device)
		"hold":
			_hold = {"device": device, "seconds": 0.0}
		_:
			_armed(device)
			fire(device)


func _step_hold(delta: float, held: bool) -> void:
	if _hold.is_empty():
		return
	var device = _hold["device"]
	if not is_instance_valid(device) or device != target:
		_hold = {}
		return
	if not held:
		_hold = {}
		if device.get_meta("trade_contract", "") == TradePockets.SALVAGE_AUCTION:
			device.cycle_bid()
		return
	_hold["seconds"] += delta
	if _hold["seconds"] >= Interactables.HOLD_SECONDS:
		_hold = {}
		_armed(device)
		fire(device)


func _armed(device) -> void:
	ctx.events.interact_armed.emit(device.family, device.id, device.reach_point())


# A device that acts at once returns true from fire(); one with a beat before it acts
# (the crate's spin) calls fired() itself when it does.
func fire(device) -> void:
	if device.fire():
		fired(device)


func fired(device) -> void:
	commit_risk(device)
	ctx.events.interact_fired.emit(device.family, device.id, device.reach_point())


func commit_risk(device: Node3D) -> void:
	if device not in _owned or not device.spent or not device.spec.has("risk"):
		return
	var payload: Dictionary = device.spec.risk
	device.spec.erase("risk")
	var at: Vector3 = device.reach_point()
	if payload.kind == "cursed_altar":
		ctx.run.record_blood_shrine_curse(int(payload.tier))
	for i in int(payload.get("cores", 0)):
		ctx.run.add_core(device.id, at)
	var id := FieldTools.for_world(ctx.stages.world_of(ctx.run.stage))
	if FieldTools.fit(ctx.run, id):
		for site in _owned:
			if is_instance_valid(site) and (site == device or site.spec.has("risk")):
				site.dismiss_tool(site == device)
		ctx.events.field_tool.emit(id, "fit", at)


# The one stream of luck a device draws from this stage (a bet, a cache's picks). Its
# seed is the run's seed, the run's id, the stage and the device (luck_seed). A stage
# restart replays the same luck, so restarting never re-rolls a result; another run
# (another run_id; game.gd's SEED is one constant) rolls differently; the run log keeps
# run_id, so a replay that restores it matches. Only the id's drawn half is hashed, not its
# clock second, so a seeded run repeats whenever it runs. ctx.rng is never touched, so a
# draw cannot shift the gates' rolls.
func luck(device_id: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = luck_seed(ctx.rng.seed, ctx.run.run_id, ctx.run.stage, device_id)
	return rng


static func luck_seed(run_seed: int, run_id: String, stage: int, device_id: String) -> int:
	return hash([run_seed, run_id.get_slice("-", run_id.get_slice_count("-") - 1), stage, device_id])
