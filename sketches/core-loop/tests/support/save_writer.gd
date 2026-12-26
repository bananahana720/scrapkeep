extends SceneTree

# Saves a run and a profile without pause until somebody kills it. It adds a byte to "done" after each pair of saves
# that has finished. save_fuzz_test starts it with --writer=folder; run_doc.json there holds the run to save.

const RunStore := preload("res://src/core/run_store.gd")
const Profile := preload("res://src/core/profile.gd")


func _initialize() -> void:
	var dir := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--writer="):
			dir = word.trim_prefix("--writer=")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "run_doc.json"))
	var store := RunStore.new(dir + "run.json")
	store.load()
	var profile := Profile.new(dir + "profile.json")
	profile.load_profile()
	var done := FileAccess.open(dir + "done", FileAccess.WRITE)
	for n in range(1, 20000):
		doc["scrap"] = n
		doc["kills"] = n
		profile.camp_set("skee_best", n)
		if (store.replace(doc) if n == 1 else store.save(doc)) != "" or not profile.save():
			break
		done.store_8(1)
		done.flush()
	quit(1)
