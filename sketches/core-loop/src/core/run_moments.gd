extends Node


signal page_ready(page: Dictionary)

const AppShell := preload("res://src/core/app_shell.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Roster := preload("res://src/combat/roster.gd")
const Parts := preload("res://src/build/parts.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")

const SCHEMA := 1
const DIR := ScrapbookStore.FOLDER
const MIN_PANELS := 4
const MAX_PANELS := 6
const SHOT_WIDTH := 480
const SHOT_GAP := 1.0
const SHOT_CROP := Rect2(0.08, 0.12, 0.84, 0.66)
const BETTER_BY := 1.25
const OPENING_AFTER := 1.5
const NEAR_DEATH := 0.35
const FINALE_RUNUP := 3.0
const SAME_BEAT := 3.0
const SUMMARY_KINDS := ["top_speed", "ledger"]
const KINDS := ["opening", "key_item", "biggest_hit", "set_piece", "near_death", "boss_stagger", "top_speed", "ledger", "finale"]
const PRIORITY := ["boss_stagger", "biggest_hit", "near_death", "key_item", "set_piece", "top_speed", "ledger"]
const SIZES := {"opening": "wide", "finale": "wide", "boss_stagger": "tall"}

const CAPTIONS := {
	"opening": ["Meanwhile, at %s.", "%s. Another shift.", "Our story begins at %s. Again."],
	"key_item": ["%s acquired. It fit. Mostly.", "%s. Nobody read the manual.", "Found: %s. Signed for it."],
	"biggest_hit": ["Impact %s. Paperwork to follow.", "%s units of opinion.", "Hit %s. Somebody felt that."],
	"set_piece": ["%s caught in one go. Show-off.", "%s at once. Nobody counted. We counted."],
	"near_death": ["Hull at %s. This is the tense part.", "%s hull. Moss packed a spare.", "Down to %s. Totally fine."],
	"retried": ["Scrapped. Retried. Nobody mentions it.", "That didn't happen. Next take."],
	"boss_stagger": ["%s, staggered.", "%s wobbled. Write it down.", "%s, briefly reconsidering."],
	"top_speed": ["%s m/s. Over the posted limit.", "Clocked at %s m/s. No ticket issued."],
	"ledger": ["%s machines clocked out early.", "Ledger: %s off shift."],
	"won": ["And that was that. For now.", "Run complete. Somebody make tea.", "The end. Probably."],
	"lost": ["This is the sad part.", "Tragic, right?", "To be continued. Unfortunately."],
}
const SFX := {
	"opening": "", "key_item": "KA-CHUNK", "biggest_hit": "KLANG!", "set_piece": "KRA-KOOM!",
	"near_death": "CREAK", "retried": "clonk", "boss_stagger": "WOBBLE", "top_speed": "FWOOSH",
	"ledger": "", "won": "TA-DA", "lost": "fzzt",
}

var events
var run
var player
var flow
var stages
var storage_dir := "user://"
var stills := not AppShell.has_flag("--no-stills", true)
var shots_taken := 0
var last_page := {}
var last_page_path := ""
var _save_task := -1
var _save_out := {}

var _best := {}
var _staggered := {}
var _pending_death := {}
var _boss_down := {}
var _opening_due := false
var _shot_wait := 0.0
var _grabs_pending := 0
var _capture_epoch := 0
var _crop_jobs: Array[Dictionary] = []
var _top_speed := 0.0


func setup(events_ref, run_ref, player_ref, flow_ref, stages_ref, dir: String) -> void:
	name = "RunMoments"
	events = events_ref
	run = run_ref
	player = player_ref
	flow = flow_ref
	stages = stages_ref
	storage_dir = dir
	events.run_started.connect(func(_class_id: String): _reset())
	events.stage_entered.connect(_on_stage_entered)
	events.enemy_struck.connect(_on_enemy_struck)
	events.ultimate_landed.connect(_on_ultimate_landed)
	events.player_hit.connect(_on_player_hit)
	events.player_died.connect(_on_player_died)
	events.part_gained.connect(func(part_id: String, _source: String): _on_part(part_id, 0))
	events.evolution_fired.connect(func(part_id: String): _on_part(part_id, 1))
	events.posture_changed.connect(_on_posture_changed)
	events.boss_defeated.connect(_on_boss_defeated)
	events.run_ended.connect(_on_run_ended)


func _reset() -> void:
	_capture_epoch += 1
	saved_path()
	_best.clear()
	_staggered.clear()
	_pending_death = {}
	_boss_down = {}
	_opening_due = false
	_shot_wait = 0.0
	_top_speed = 0.0
	last_page = {}
	last_page_path = ""


func _physics_process(delta: float) -> void:
	_reap_crops()
	if _save_task >= 0 and WorkerThreadPool.is_task_completed(_save_task):
		saved_path()
	_shot_wait = maxf(0.0, _shot_wait - delta)
	if run == null or run.over or run.class_def == null:
		return
	if _opening_due and run.stage_time >= OPENING_AFTER:
		_opening_due = false
		_offer("opening", 1.0, {}, true)
	if player != null and player.state != null:
		var v: Vector3 = player.state.velocity
		var planar := Vector2(v.x, v.z).length()
		if planar > _top_speed:
			_top_speed = planar
			_offer("top_speed", planar, {"speed": snappedf(planar, 0.1)})


func still_pending() -> bool:
	return _grabs_pending > 0


func _on_stage_entered(stage: int, retry: bool) -> void:
	if retry and not _pending_death.is_empty():
		_pending_death["caption_kind"] = "retried"
		_keep("near_death", _pending_death)
	_pending_death = {}
	if not _best.has("opening") and stage == _first_stage():
		_opening_due = true


func _on_enemy_struck(_enemy: Node3D, kind: String, force: float) -> void:
	if _best.has("biggest_hit") and force <= float((_best["biggest_hit"] as Dictionary).get("score", -1.0)):
		return
	_offer("biggest_hit", force, {"force": roundi(force), "strike": kind})


func _on_ultimate_landed(ultimate_id: String, _at: Vector3, hits: int, damage: float) -> void:
	if hits >= 2:
		_offer("set_piece", float(hits), {"hits": hits, "damage": roundi(damage), "ultimate": ultimate_id})


func _on_player_hit(_amount: float, _source: String) -> void:
	if run.max_hp <= 0.0 or run.hp <= 0.0:
		return
	var share: float = run.hp / run.max_hp
	if share <= NEAR_DEATH:
		_offer("near_death", 1.0 - share, {"hull": roundi(share * 100.0)})


func _on_player_died() -> void:
	_pending_death = _moment("near_death", 1.0, {"hull": 0})
	_grab_into(_pending_death, true, true)


func _on_part(part_id: String, evolved: int) -> void:
	var d: Resource = Parts.def(part_id)
	var tier: int = d.tier if d != null else 1
	_offer("key_item", float(tier + evolved * 3), {"part": part_id, "name": Parts.display_name(part_id), "tier": tier, "evolved": evolved == 1})


func _on_posture_changed(enemy: Node3D, _posture: float, staggered: bool) -> void:
	if enemy == null:
		return
	var id := enemy.get_instance_id()
	var was: bool = _staggered.get(id, false)
	_staggered[id] = staggered
	if not staggered or was:
		return
	var boss := flow != null and bool(flow.get("in_arena"))
	_offer("boss_stagger", (200.0 if boss else 100.0) + _world_of(int(run.stage)), {"boss": boss, "who": _stagger_name(enemy, boss)}, true)


func _on_boss_defeated() -> void:
	_boss_down = _moment("finale", 1.0, {"boss": _boss_name()})
	_grab_into(_boss_down, true, true)


func _on_run_ended(won: bool) -> void:
	var waited := 0
	while _grabs_pending > _crop_jobs.size() and waited < 8 and is_inside_tree():
		await RenderingServer.frame_post_draw
		waited += 1
	_wait_crops()
	var finale: Dictionary
	if won:
		finale = _boss_down if not _boss_down.is_empty() else _moment("finale", 1.0, {})
	else:
		finale = _pending_death if not _pending_death.is_empty() else _moment("finale", 1.0, {})
	finale = finale.duplicate()
	finale["kind"] = "finale"
	finale["caption_kind"] = "won" if won else "lost"
	if not won and _best.has("near_death") and float(finale["t"]) - float(_best["near_death"]["t"]) < FINALE_RUNUP:
		_best.erase("near_death")
	var ledger := _moment("ledger", 1.0, {"kills": int(run.kills), "scrap": int(run.scrap)})
	ledger["t"] = minf(float(ledger["t"]), float(finale["t"]))
	_keep("ledger", ledger)
	last_page = build_page(won, finale)
	_save_later(last_page)
	page_ready.emit(last_page)


func build_page(won: bool, finale: Dictionary) -> Dictionary:
	var middle: Array = []
	var taken: Array = [float(finale["t"])]
	for kind in PRIORITY:
		if _best.has(kind) and middle.size() < MAX_PANELS - 2:
			var t := float(_best[kind]["t"])
			if kind not in SUMMARY_KINDS and taken.any(func(other: float): return absf(other - t) < SAME_BEAT):
				continue
			taken.append(t)
			middle.append(_best[kind])
	if middle.size() < MIN_PANELS - 2 and not _best.has("top_speed"):
		middle.append(_moment("top_speed", 0.0, {"speed": snappedf(_top_speed, 0.1)}))
	middle.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	var rows: Array = []
	if _best.has("opening"):
		rows.append(_best["opening"])
	else:
		rows.append(_moment("opening", 1.0, {}).merged({"t": 0.0, "stage": _first_stage(), "world": _world_of(_first_stage())}, true))
	if not middle.is_empty() and float(middle[0]["t"]) < float(rows[0]["t"]):
		rows[0] = rows[0].merged({"t": float(middle[0]["t"])}, true)
	rows.append_array(middle)
	rows.append(finale)
	var panels: Array = []
	for row in rows:
		panels.append(_panel(row))
	var world := _world_of(int(run.stage))
	return {
		"schema": SCHEMA,
		"run_id": String(run.run_id),
		"ended_unix": Time.get_unix_time_from_system(),
		"pilot": run.class_id(),
		"pilot_name": _pilot_name(),
		"won": won,
		"outcome": "won" if won else "lost",
		"stage_reached": int(run.stage),
		"world": world,
		"world_name": _world_name(world),
		"title": _title(world, won),
		"panels": panels,
	}


func _panel(row: Dictionary) -> Dictionary:
	var kind := String(row["kind"])
	var said := String(row.get("caption_kind", kind))
	return {
		"kind": kind,
		"t": snappedf(float(row["t"]), 0.01),
		"stage": int(row["stage"]),
		"world": int(row["world"]),
		"world_name": _world_name(int(row["world"])),
		"caption": _caption(said, row),
		"sfx": String(SFX.get(said, "")),
		"size": String(SIZES.get(kind, "square")),
		"facts": row["facts"],
		"shot": row.get("shot"),
	}


func saved_path() -> String:
	if _save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1
		last_page_path = String(_save_out.get("path", ""))
		_save_out = {}
	return last_page_path


static func _save_task_run(copy: Dictionary, store, out: Dictionary) -> void:
	out["path"] = _save_page(copy, store)


func _save_later(page: Dictionary) -> void:
	saved_path()
	var store := ScrapbookStore.new(storage_dir)
	var copy := page.duplicate(true)
	var out := {}
	_save_out = out
	_save_task = WorkerThreadPool.add_task(_save_task_run.bind(copy, store, out), false, "run_moments save")


func _exit_tree() -> void:
	_wait_crops()
	saved_path()


func _reap_crops() -> void:
	if _crop_jobs.is_empty():
		return
	var kept: Array[Dictionary] = []
	for job in _crop_jobs:
		var tid := int(job["task"])
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			var img: Variant = (job["out"] as Dictionary).get("shot")
			var row: Dictionary = job["row"]
			if img != null:
				row["shot"] = img
			row.erase("grabbing")
			_grabs_pending = maxi(0, _grabs_pending - 1)
		else:
			kept.append(job)
	_crop_jobs = kept


func _wait_crops() -> void:
	for job in _crop_jobs:
		WorkerThreadPool.wait_for_task_completion(int(job["task"]))
		var img: Variant = (job["out"] as Dictionary).get("shot")
		var row: Dictionary = job["row"]
		if img != null:
			row["shot"] = img
		row.erase("grabbing")
		_grabs_pending = maxi(0, _grabs_pending - 1)
	_crop_jobs.clear()


static func _crop_bytes_task(w: int, h: int, bytes: PackedByteArray, out: Dictionary, fmt_id: int = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM) -> void:
	if fmt_id == RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM or fmt_id == RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB:
		var x0 := int(float(w) * SHOT_CROP.position.x)
		var y0 := int(float(h) * SHOT_CROP.position.y)
		var cw := maxi(1, int(float(w) * SHOT_CROP.size.x))
		var ch := maxi(1, int(float(h) * SHOT_CROP.size.y))
		var tw := SHOT_WIDTH
		var th := maxi(1, roundi(float(SHOT_WIDTH) * float(ch) / float(cw)))
		var dst := PackedByteArray()
		dst.resize(tw * th * 4)
		var x_src := PackedInt32Array()
		x_src.resize(tw)
		for tx in tw:
			x_src[tx] = mini(w - 1, x0 + floori(float(tx * cw) / tw)) * 4
		for ty in th:
			var sy := mini(h - 1, y0 + floori(float(ty * ch) / th))
			var row_off := sy * w * 4
			var dst_row := ty * tw * 4
			for tx in tw:
				var si := row_off + x_src[tx]
				var di := dst_row + tx * 4
				dst[di] = bytes[si + 2]
				dst[di + 1] = bytes[si + 1]
				dst[di + 2] = bytes[si]
				dst[di + 3] = bytes[si + 3]
		out["shot"] = Image.create_from_data(tw, th, false, Image.FORMAT_RGBA8, dst)
		return
	if fmt_id == RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
		var x0 := int(float(w) * SHOT_CROP.position.x)
		var y0 := int(float(h) * SHOT_CROP.position.y)
		var cw := maxi(1, int(float(w) * SHOT_CROP.size.x))
		var ch := maxi(1, int(float(h) * SHOT_CROP.size.y))
		var tw := SHOT_WIDTH
		var th := maxi(1, roundi(float(SHOT_WIDTH) * float(ch) / float(cw)))
		var dst := PackedByteArray()
		dst.resize(tw * th * 4)
		var x_src := PackedInt32Array()
		x_src.resize(tw)
		for tx in tw:
			x_src[tx] = mini(w - 1, x0 + floori(float(tx * cw) / tw)) * 8
		for ty in th:
			var sy := mini(h - 1, y0 + floori(float(ty * ch) / th))
			var row_off := sy * w * 8
			var dst_row := ty * tw * 4
			for tx in tw:
				var si := row_off + x_src[tx]
				var di := dst_row + tx * 4
				dst[di] = clampi(roundi(bytes.decode_half(si) * 255.0), 0, 255)
				dst[di + 1] = clampi(roundi(bytes.decode_half(si + 2) * 255.0), 0, 255)
				dst[di + 2] = clampi(roundi(bytes.decode_half(si + 4) * 255.0), 0, 255)
				dst[di + 3] = clampi(roundi(bytes.decode_half(si + 6) * 255.0), 0, 255)
		out["shot"] = Image.create_from_data(tw, th, false, Image.FORMAT_RGBA8, dst)
		return
	var raw := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	out["shot"] = _crop_and_resize(raw)


static func _crop_image_task(image: Image, out: Dictionary) -> void:
	out["shot"] = _crop_and_resize(image)


static func _crop_and_resize(image: Image) -> Image:
	if not is_instance_valid(image) or image.is_empty():
		return null
	var size := Vector2(image.get_size())
	var cropped := image.get_region(Rect2i(Vector2i(size * SHOT_CROP.position), Vector2i(size * SHOT_CROP.size)))
	var h := maxi(1, roundi(float(SHOT_WIDTH) * cropped.get_height() / maxf(1.0, cropped.get_width())))
	cropped.resize(SHOT_WIDTH, h, Image.INTERPOLATE_BILINEAR)
	return cropped


static func _save_page(page: Dictionary, writer) -> String:
	var saved := String(writer.save(page))
	if saved == "":
		push_warning("run_moments: scrapbook refused the page: %s" % str(writer.last_error))
	return saved


func save(page: Dictionary, store = null) -> String:
	var writer = store if store != null else ScrapbookStore.new(storage_dir)
	return _save_page(page, writer)


func _offer(kind: String, score: float, facts: Dictionary, rare := false) -> void:
	var held: Dictionary = _best.get(kind, {})
	if not held.is_empty():
		var stilled: bool = held.get("shot") != null or held.get("grabbing", false)
		var need := float(held["score"]) * (BETTER_BY if stilled and not rare else 1.0)
		if score <= need:
			return
	var row := _moment(kind, score, facts)
	_keep(kind, row)
	_grab_into(row, rare)


func _keep(kind: String, row: Dictionary) -> void:
	_best[kind] = row


func _moment(kind: String, score: float, facts: Dictionary) -> Dictionary:
	var stage := int(run.stage)
	return {"kind": kind, "score": score, "t": float(run.run_time), "stage": stage, "world": _world_of(stage),
		"facts": facts, "shot": null}


func _grab_into(row: Dictionary, rare := false, force := false) -> void:
	if not stills or AppShell.headless() or not is_inside_tree():
		return
	if not force and (_grabs_pending > 0 or (_shot_wait > 0.0 and (not rare or shots_taken >= MIN_PANELS))):
		return
	_shot_wait = 3.0 if (not force and shots_taken >= 2) else SHOT_GAP
	_grabs_pending += 1
	row["grabbing"] = true
	var epoch := _capture_epoch
	RenderingServer.frame_post_draw.connect(func():
		# A pick can arrive on the same tick as the moment. Wait through its exit fade.
		var shop := get_parent().get_node_or_null("Workshop") if is_inside_tree() else null
		var deferred := false
		while is_instance_valid(shop) and (shop.pick.is_open() or shop.pick.visible):
			deferred = true
			if run.over or epoch != _capture_epoch or not is_inside_tree():
				break
			await RenderingServer.frame_post_draw
		if not is_inside_tree() or epoch != _capture_epoch or (deferred and run.over):
			_grabs_pending = maxi(0, _grabs_pending - 1)
			row.erase("grabbing")
			return
		var vp_tex := get_viewport().get_texture()
		# Only the thread that draws may ask the card itself. From any other the picture is fetched the slow way.
		var rd := RenderingServer.get_rendering_device() if RenderingServer.is_on_render_thread() else null
		var rd_tex := RenderingServer.texture_get_rd_texture(vp_tex.get_rid()) if (rd != null and vp_tex != null) else RID()
		if rd != null and rd_tex.is_valid():
			var fmt := rd.texture_get_format(rd_tex)
			if fmt != null and (fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM or fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB or fmt.format == RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM or fmt.format == RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB or fmt.format == RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT):
				var w := int(fmt.width)
				var h := int(fmt.height)
				var fmt_id := int(fmt.format)
				var err := rd.texture_get_data_async(rd_tex, 0, func(bytes: PackedByteArray) -> void:
					if not is_instance_valid(self) or bytes.is_empty():
						if is_instance_valid(self):
							_grabs_pending = maxi(0, _grabs_pending - 1)
						row.erase("grabbing")
						return
					shots_taken += 1
					var out := {}
					var tid := WorkerThreadPool.add_task(_crop_bytes_task.bind(w, h, bytes, out, fmt_id), false, "run_moments crop")
					_crop_jobs.append({"task": tid, "row": row, "out": out}))
				if err == OK:
					return
		var image := vp_tex.get_image() if vp_tex != null else null
		shots_taken += 1
		if image == null or image.is_empty():
			_grabs_pending = maxi(0, _grabs_pending - 1)
			row.erase("grabbing")
			return
		var out := {}
		var tid := WorkerThreadPool.add_task(_crop_image_task.bind(image, out), false, "run_moments crop")
		_crop_jobs.append({"task": tid, "row": row, "out": out}), CONNECT_ONE_SHOT)


func _caption(said: String, row: Dictionary) -> String:
	var pool: Array = CAPTIONS.get(said, [""])
	var line: String = pool[absi(hash(String(run.run_id) + said)) % pool.size()]
	if not line.contains("%s"):
		return line
	var facts: Dictionary = row["facts"]
	match said:
		"opening":
			return line % _world_name(int(row["world"]))
		"key_item":
			return line % String(facts.get("name", "A part"))
		"biggest_hit":
			return line % str(facts.get("force", 0))
		"set_piece":
			return line % ("%d machines" % int(facts.get("hits", 0)))
		"near_death":
			return line % ("%d%%" % int(facts.get("hull", 0)))
		"boss_stagger":
			return line % String(facts.get("who", "The Warden"))
		"top_speed":
			return line % str(facts.get("speed", 0))
		"ledger":
			return line % str(facts.get("kills", 0))
	return line.replace("%s", "")


func _title(world: int, won: bool) -> String:
	var place := _world_name(world).to_upper().trim_prefix("THE ")
	var count := 1 + absi(hash(String(run.run_id))) % 99
	return "SCRAPKEEP #%d: %s" % [count, ("THE %s JOB" % place) if won else ("TROUBLE AT %s" % place)]


func _stagger_name(enemy: Node3D, boss: bool) -> String:
	if boss:
		return _boss_name()
	var family = enemy.get("family")
	if family == null or String(family) == "":
		return "The Warden"
	var variant = enemy.get("variant")
	return "The %s" % Roster.warden_name(String(family), String(variant) if variant != null else "")


func _boss_name() -> String:
	var world := _world_of(int(run.stage))
	var row: Dictionary = flow.boss_row(world) if flow != null and flow.has_method("boss_row") else Worlds.boss_of(world)
	return String(row.get("name", "The boss"))


func _pilot_name() -> String:
	var def: Resource = run.class_def
	return String(def.display_name) if def != null and String(def.display_name) != "" else run.class_id().capitalize()


func _first_stage() -> int:
	return int(stages.DEFS[0]["stage"]) if stages != null and not stages.DEFS.is_empty() else 1


func _world_of(stage: int) -> int:
	return int(stages.world_of(stage)) if stages != null else 1


func _world_name(world: int) -> String:
	for row in Worlds.ROWS:
		if int(row["id"]) == world:
			return String(row["name"])
	return "the works"
