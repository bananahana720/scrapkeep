extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")

const FILE := "ui-profile.json"
const SHAPE := {"glyph_uses": SafeStore.NUMBERS, "callouts_seen": SafeStore.STRINGS, "discoveries_seen": SafeStore.STRINGS}

var path := ""
var glyph_uses := {}
var callouts_seen: Array = []
var discoveries_seen: Array = []
var last_error := ""
var _save_blocked := false
var _pending_save := false
var _retry_load := false


func _init(storage_dir := "user://") -> void:
	path = storage_dir.path_join(FILE)
	load_saved()


func load_saved() -> void:
	glyph_uses = {}
	callouts_seen = []
	discoveries_seen = []
	_pending_save = false
	_merge_disk(true)


func uses(action: String) -> int:
	return int(glyph_uses.get(action, 0))


func add_use(action: String) -> int:
	glyph_uses[action] = uses(action) + 1
	save()
	return glyph_uses[action]


func add_uses(actions: Array[String]) -> void:
	var changed := false
	for action: String in actions:
		if action.is_empty():
			continue
		glyph_uses[action] = uses(action) + 1
		changed = true
	if changed:
		save()


func seen(callout_id: String) -> bool:
	return callout_id in callouts_seen


func mark_seen(callout_id: String) -> void:
	if seen(callout_id):
		return
	callouts_seen.append(callout_id)
	save()


func discovered(discovery_id: String) -> bool:
	return discovery_id in discoveries_seen


func mark_discovered(discovery_id: String) -> void:
	if discovered(discovery_id):
		return
	discoveries_seen.append(discovery_id)
	save()


func _merge_disk(loading := false) -> bool:
	var read := SafeStore.load_or_quarantine(path, SHAPE)
	last_error = read.get("why", "")
	var first_read := loading or _retry_load
	_retry_load = first_read and read.get("retryable", false)
	_save_blocked = read.state == "blocked" and not read.get("retryable", false)
	if read.state != "ok":
		return read.state != "blocked"
	for id in read.doc.get("callouts_seen", []):
		if not String(id) in callouts_seen:
			callouts_seen.append(String(id))
	for id in read.doc.get("discoveries_seen", []):
		if not String(id) in discoveries_seen:
			discoveries_seen.append(String(id))
	var uses: Dictionary = read.doc.get("glyph_uses", {})
	for action in uses:
		# Until the first successful read, local counts contain only new uses.
		var local := int(glyph_uses.get(action, 0))
		var saved := int(uses[action])
		glyph_uses[action] = saved + local if first_read else maxi(saved, local)
	return true


func save() -> void:
	if _save_blocked:
		return
	_pending_save = true
	if _retry_load:
		return
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null and bool((loop as SceneTree).root.get_meta("horde_active", false)):
		return
	flush_pending()


func flush_pending() -> void:
	if _save_blocked or not (_pending_save or _retry_load):
		return
	if not _merge_disk() or not _pending_save:
		return
	var err := SafeStore.write_kept(path, JSON.stringify({"glyph_uses": glyph_uses, "callouts_seen": callouts_seen, "discoveries_seen": discoveries_seen}, "  "))
	_pending_save = err != OK
	last_error = error_string(err) if _pending_save else ""
