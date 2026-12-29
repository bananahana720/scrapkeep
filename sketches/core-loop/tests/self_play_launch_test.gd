# smoke: bots timeout=900s (thirteen real-tick played game children: ten boot-only quits, two planted stalls, one planted-limit run, one from the title through stage 1 into stage 2; about 250 s for the last on the loaded cloud box, 2026-10-18)
extends SceneTree

const T := preload("res://tests/support/t.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")

# --self-play (src/game.gd, tools/self_play.gd): the launched main scene is played by a bot with
# real ticks (a played game, not test_mode or SimClock) and quits by code: 0 the goal was reached,
# 1 the run ended first or there was nothing to continue, 2 a bad flag or a missing script
# (--self-play-script= stands in for a pack without tools/; a film asked for with no display; eyes
# without keys),
# 3 a stall (planted: --self-play-plant-stall for the exit detector, --self-play-plant-after-exit
# for an exit that opens no next stage, --self-play-plant-limit for the driver's limit). Evidence limit: one seed, skipper, headless; the gates trigger of the detector
# is not exercised, only its timing, line and exit code.

func _initialize() -> void:
	var t := T.new("self_play_launch_test")
	var base := OS.get_user_data_dir().path_join("sp-%d" % OS.get_process_id())
	var film_dir := base.path_join("sp-film")
	# Longest run first (--self-play-hold=1 plays through stage 1 into stage 2) so the 13 shorter
	# children drain alongside it inside the same four-wide pool.
	var jobs := [
		{"name": "hold", "args": ["--self-play", "--self-play-hold=1"]},
		{"name": "limited", "args": ["--self-play", "--self-play-plant-limit=4"]},
		{"name": "after", "args": ["--self-play", "--self-play-plant-after-exit", "--self-play-stall=2"]},
		{"name": "planted", "args": ["--self-play", "--self-play-plant-stall", "--self-play-stall=2"]},
		{"name": "ended", "args": ["--self-play", "--self-play-plant-end"]},
		{"name": "no_save", "args": ["--self-play", "--self-play-continue=1"]},
		{"name": "bad_policy", "args": ["--self-play", "--self-play-policy=nope"]},
		{"name": "bad_until", "args": ["--self-play", "--self-play-until=soon"]},
		{"name": "missing", "args": ["--self-play", "--self-play-script=res://tools/not_there.gd"]},
		{"name": "bad_save", "args": ["--self-play", "--self-play-save=../elsewhere"]},
		{"name": "keys_from", "args": ["--self-play", "--self-play-keys=1", "--self-play-from=2"]},
		{"name": "eyes_alone", "args": ["--self-play", "--self-play-eyes=1"]},
		{"name": "blind_film", "args": ["--self-play", "--self-play-film=" + film_dir]},
		{"name": "bad_hide", "args": ["--self-play", "--self-play-plant-hide=sky"]},
	]
	var results := ChildRuns.run_launched(jobs, base, 720.0, 4, 840.0)
	var by_name := {}
	for i in jobs.size():
		by_name[jobs[i]["name"]] = results[i]
	var bad_policy: Dictionary = by_name["bad_policy"]
	t.eq("an unknown policy quits 2", bad_policy["code"], 2)
	var bad_until: Dictionary = by_name["bad_until"]
	t.eq("an unreadable --self-play-until quits 2", bad_until["code"], 2)
	var missing: Dictionary = by_name["missing"]
	t.eq("a pack without the self-play script quits 2", missing["code"], 2)
	var bad_save: Dictionary = by_name["bad_save"]
	t.eq("a save folder name that is not one plain name quits 2", bad_save["code"], 2)
	var keys_from: Dictionary = by_name["keys_from"]
	t.eq("keys with a later starting stage quit 2", keys_from["code"], 2)
	var eyes_alone: Dictionary = by_name["eyes_alone"]
	t.eq("eyes without keys quit 2", eyes_alone["code"], 2)
	var blind_film: Dictionary = by_name["blind_film"]
	t.eq("a film with no picture to take (--headless) quits 2", blind_film["code"], 2)
	t.check("and says why", blind_film["text"].contains("eye-film: no picture under --headless"))
	var bad_hide: Dictionary = by_name["bad_hide"]
	t.eq("a plant that hides something unknown quits 2", bad_hide["code"], 2)
	var no_save: Dictionary = by_name["no_save"]
	t.eq("told to continue with nothing saved, the bot quits 1", no_save["code"], 1)
	t.check("and starts no run", no_save["text"].contains("self-play: no Continue offered at ") and _line(no_save["text"], "self-play: stage ") == "", _line(no_save["text"], "self-play: no Continue offered at "))
	var ended: Dictionary = by_name["ended"]
	t.eq("a run that ends before the goal quits 1", ended["code"], 1)
	t.check("the ended line names the outcome", ended["text"].contains("self-play: run ended 'planted_end'"))
	var planted: Dictionary = by_name["planted"]
	t.eq("a planted stall quits 3", planted["code"], 3)
	var stall_line := _line(planted["text"], "self-play: stalled at stage ")
	t.check("the stall line names stage 1, the exit and a position", stall_line.contains("stage 1 exit at ") and stall_line.contains(" pos "))
	var after: Dictionary = by_name["after"]
	t.eq("an exit taken that opens no next stage quits 3", after["code"], 3)
	t.check("that stall line names stage 1, after the exit, and a position", _line(after["text"], "self-play: stalled at stage ").contains("stage 1 after-exit at ") and _line(after["text"], "self-play: stalled at stage ").contains(" pos "),
		_line(after["text"], "self-play: stalled at stage "))
	var limited: Dictionary = by_name["limited"]
	t.eq("the driver's own stage limit quits 3", limited["code"], 3)
	t.check("the driver-limit stall line has a position", _line(limited["text"], "self-play: stalled at stage 1 ").contains(" pos "))
	var run: Dictionary = by_name["hold"]
	t.eq("a skipper reaches stage 2 and quits 0", run["code"], 0)
	var text: String = run["text"]
	t.check("stage 1 is announced", text.contains("self-play: stage 1 entered at "))
	t.check("stage 1's exit is announced", text.contains("self-play: stage 1 exit taken at "))
	t.check("stage 2 is announced with seconds since launch", text.contains("self-play: stage 2 entered at "))
	t.check("the run finishes with done", text.contains("self-play: done at "))
	# Saves: the child's own profile holds a self-play-<pid> folder, and nothing of the run sits at
	# the profile's root (run.json, profile.json), where a player's saves live.
	var userdata := _find_userdata(run["data"])
	t.check("the child has an app_userdata folder", userdata != "")
	var root_files := DirAccess.get_files_at(userdata)
	t.check("no run or profile save at the profile root", not root_files.has("run.json") and not root_files.has("profile.json"))
	var own := false
	for dir in DirAccess.get_directories_at(userdata):
		own = own or (dir.begins_with("self-play-") and DirAccess.get_files_at(userdata.path_join(dir)).has("run.json"))
	t.check("the run saved into its own self-play folder", own)
	ChildRuns.remove_tree(base)
	quit(t.verdict())


func _line(text: String, prefix: String) -> String:
	for line in text.split("\n"):
		if line.begins_with(prefix):
			return line
	return ""


func _find_userdata(data: String) -> String:
	var apps := ChildRuns.userdata_root(data)
	for dir in DirAccess.get_directories_at(apps):
		return apps.path_join(dir)
	return ""
