extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")

const FILE := "ui-profile.json"

var path := ""
var glyph_uses := {}
var callouts_seen: Array = []
var discoveries_seen: Array = []
var last_error := ""
var _save_blocked := false
var _pending_save := false


func _init(storage_dir := "user://") -> void:
	path = storage_dir.path_join(FILE)
	load_saved()


func load_saved() -> void:
	glyph_uses = {}
	callouts_seen = []
	discoveries_seen = []
	var parsed = _read_disk()
	if parsed == null:
		return
	var uses: Dictionary = parsed.get("glyph_uses", {})
	for action in uses:
		glyph_uses[String(action)] = int(uses[action])
	for id in parsed.get("callouts_seen", []):
		callouts_seen.append(String(id))
	for id in parsed.get("discoveries_seen", []):
		discoveries_seen.append(String(id))


func _read_disk() -> Variant:
	var read := SafeStore.load_or_quarantine(path, {"glyph_uses": SafeStore.NUMBERS, "callouts_seen": SafeStore.STRINGS, "discoveries_seen": SafeStore.STRINGS})
	if read.state == "missing":
		return null
	_save_blocked = read.state == "blocked"
	last_error = read.get("why", "")
	return read.get("doc")


func uses(action: String) -> int:
	return int(glyph_uses.get(action, 0))


func add_use(action: String) -> int:
	glyph_uses[action] = uses(action) + 1
	save()
	return glyph_uses[action]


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


func _merge_disk() -> void:
	var parsed = _read_disk()
	if parsed == null:
		return
	for id in parsed.get("callouts_seen", []):
		if not String(id) in callouts_seen:
			callouts_seen.append(String(id))
	for id in parsed.get("discoveries_seen", []):
		if not String(id) in discoveries_seen:
			discoveries_seen.append(String(id))
	var uses: Dictionary = parsed.get("glyph_uses", {})
	for action in uses:
		glyph_uses[String(action)] = maxi(int(uses[action]), int(glyph_uses.get(String(action), 0)))


func save() -> void:
	if _save_blocked:
		return
	_pending_save = true
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null and bool((loop as SceneTree).root.get_meta("horde_active", false)):
		return
	flush_pending()


func flush_pending() -> void:
	if not _pending_save or _save_blocked:
		return
	_merge_disk()
	if _save_blocked:
		return
	var err := SafeStore.write_atomic(path, JSON.stringify({"glyph_uses": glyph_uses, "callouts_seen": callouts_seen, "discoveries_seen": discoveries_seen}, "  "))
	_pending_save = err != OK
	if _pending_save:
		last_error = error_string(err)
