# smoke: bots timeout=1800s (five real-tick played game children from the title to the win at Brindle)
extends SceneTree

const T := preload("res://tests/support/t.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Profile := preload("res://src/core/profile.gd")

# The sitting launch, --profile=sitting-earned (loops on: heat, overtime, marked hull),
# with the called shot switched on beside it, played by the self-play bot with real ticks to the win at Brindle
# (final world 1). The run log's "loops" block (src/core/loop_tally.gd, the redline's counts for heat)
# must show each loop fired at least once (but see RIDDEN), and the profile the run saved in its own scratch folder must
# hold what it earned and load again. The bot saves to user://self-play-<name> (src/game.gd takes that
# branch before the sitting-earned one), so the real user://sitting-earned and profile are never touched.
# The bot makes the choices in tools/bot_loops.gd that the skipper would otherwise skip. The
# controls are the same run three more times, each with one loop off: heat by its launch flag, the called
# shot and overtime by switching their hands off. Without the called_shot hand the bot skips aiming
# and pressing Interact for the shot. Each must read that loop as not fired and every other loop as the
# full run read it (but see RIDDEN), so a hand that does nothing, or a count that is always on, cannot pass.
# Evidence limit: two seeds, skipper policy, headless; a loop the bot never plays reads as not fired.

const LOOPS := ["heat", "overtime", "called_shot", "marked_hull"]
# Loops the bot cannot fire yet, so the run does not assert them. A loop here is not asserted as fired, and the
# test fails the day it does fire, so the list cannot go stale.
const OPEN := []
# The seed the run is played on: one where a keeper's trade stands near the stage's start, which the
# marked hull needs (trade_pockets.gd draws one by seed and stage). Few seeds have
# all four loops in one run: now seed 4 has, and seed 5 has all but the heat. A change of play can turn it red: then
# count the loops on several seeds first.
const SEED := 5
# A second full ride, for the RIDDEN loops alone. The heat builds and the bell rings on it, so their controls ride
# it too. A control proves something only on a seed whose full ride fires its loop: when a loop moves, move its control.
const SPARE_SEED := 4
# Loops that hang on how the ride goes: heat takes near misses close together (redline.gd), and the bell rings only once the
# yard's crew is beaten (stage_locks.gd). Another loop switched off sends the ball another way, so the other controls do
# not say whether these fired, and any change of play can move them from one seed to another. So one of the two full
# rides must fire each of them, and the other controls must still show the heat on and fed, and the robot in the yard's
# fight. Everything else is asked of the ride on SEED, which must be won.
const RIDDEN := ["heat", "overtime"]
# One control per row: the loop it shows as not fired, and the flag that switches it off.
const CONTROLS := [
	{"off": "heat", "flag": "--heat=off", "seed": SPARE_SEED},
	{"off": "called_shot", "flag": "--self-play-hand-off=called_shot"},
	{"off": "overtime", "flag": "--self-play-hand-off=overtime", "seed": SPARE_SEED},
]


# The runs are independent children, started together so the test costs one run's wall time.
var _t := T.new("sitting_played_run_test")
var _runs := {}
var _done := false


func _initialize() -> void:
	var pid := OS.get_process_id()
	_runs["full"] = _start("sitrun-%d" % pid, [])
	_runs["spare"] = _start("sitrun-spare-%d" % pid, [], SPARE_SEED)
	for control: Dictionary in CONTROLS:
		var ride_seed: int = control.get("seed", SEED)
		_runs[control["off"]] = _start("sitrun-%s-%d" % [control["off"], pid], [control["flag"]], ride_seed)


func _process(_delta: float) -> bool:
	if _done:
		return false
	var waiting := false
	for key in _runs:
		var child: Dictionary = _runs[key]
		if not child.has("ended"):
			if FileAccess.get_file_as_string(child["out"] + ".code") == "":
				waiting = true
			else:
				child["ended"] = true
	if waiting:
		return false
	_done = true
	var full := _finish(_runs["full"])
	var controls := {}
	for control in CONTROLS:
		controls[control["off"]] = _finish(_runs[control["off"]])
	_judge(_t, full, _finish(_runs["spare"]), controls)
	quit(_t.verdict())
	return true


func _judge(t, full: Dictionary, spare: Dictionary, controls: Dictionary) -> void:
	t.eq("the sitting run reaches the win and quits 0", full["code"], 0)
	t.check("the bot says the run was won", full["text"].contains("self-play: run won at "), _tail(full["text"]))
	var last: Dictionary = full["last"]
	t.check("the run log has a closing line", not last.is_empty(), str(full["lines"]) + " lines")
	t.eq("the run was won", last.get("outcome", ""), "won")
	var first_fired := _fired(last)
	var fired := first_fired.duplicate()
	var spare_last: Dictionary = spare["last"]
	var spare_text: String = spare["text"]
	_holds(t, "the spare ride wrote a closing line", not spare_last.is_empty(), _tail(spare_text))
	var spare_fired := _fired(spare_last)
	for loop: String in RIDDEN:
		fired[loop] = fired[loop] or spare_fired[loop]
	var expected := ["called_shot"]
	for flag: String in Tuning.SITTING_SET:
		t.eq("%s is enabled in the sitting launch" % flag, Tuning.SITTING_SET[flag], "on")
		expected.append(flag.replace("-", "_"))
	expected.sort()
	var checked := []
	var fired_count := 0
	for loop in LOOPS:
		checked.append(loop)
		var detail := "count %s, spare ride %s" % [_counts(last).get(loop, 0), _counts(spare_last).get(loop, 0)]
		if loop in OPEN:
			t.check("%s has no hand yet and did not fire (when it fires, take it off OPEN)" % loop, not fired.get(loop, false), detail)
		else:
			t.check("%s fired in the played run" % loop, fired.get(loop, false), detail)
			fired_count += 1 if fired.get(loop, false) else 0
	checked.sort()
	t.eq("every sitting launch loop was checked exactly once", checked, expected)
	var heat_ride: Dictionary = last if first_fired["heat"] else spare_last
	var heat: Dictionary = heat_ride.get("redline", {})
	print("redline: ", heat)
	_holds(t, "the robot spent a full shell, so a cook-off alone does not pass", int(heat.get("detonations", 0)) > 0, str(heat))
	t.eq("every loop that has a hand fired", fired_count, LOOPS.size() - OPEN.size())
	_check_profile(t, full)
	print("RECEIPT %s" % JSON.stringify({"seconds": snappedf(full["seconds"], 1.0), "loops": _counts(last), "spare": _counts(spare_last), "fired": fired}))
	for control: Dictionary in CONTROLS:
		var off: String = control["off"]
		var ran: Dictionary = controls[off]
		var text: String = ran["text"]
		var ran_last: Dictionary = ran["last"]
		var cfired := _fired(ran_last)
		t.check("the %s control wrote a closing line" % off, not ran_last.is_empty(), _tail(text))
		t.check("the %s control reads it as not fired" % off, not cfired.get(off, true) and cfired.has(off), str(_counts(ran_last)))
		var same_seed: Dictionary = spare_fired if control.get("seed", SEED) == SPARE_SEED else first_fired
		var fires: bool = same_seed.get(off, false)
		_holds(t, "the %s control switches a loop off that fires on its seed" % off, fires, str(same_seed))
		for loop in expected:
			if loop != off and loop not in RIDDEN:
				t.eq("the %s control preserves %s" % [off, loop], cfired.get(loop), same_seed.get(loop))
		if off != "heat":
			var fed: Dictionary = ran_last.get("redline", {})
			_holds(t, "the %s control keeps the heat on and fed by near misses" % off, fed.get("mode", "") == "on" and int(fed.get("skims", 0)) > 0, str(fed))
		if off != "overtime":
			_holds(t, "the %s control calls the yard's crew and fights for its bell" % off, text.contains("hand yard: stopping for its crew") and text.contains("hand yard: fighting"), _tail(text))
		print("CONTROL %s" % JSON.stringify({"off": off, "seconds": snappedf(ran["seconds"], 1.0), "fired": cfired}))


func _holds(t: T, what: String, ok: bool, detail: String) -> void:
	var _ok := t.check(what, ok, detail)


func _counts(line: Dictionary) -> Dictionary:
	return line.get("loops", {})


# Loop name to whether the run log shows it fired: a count of one or more.
func _fired(line: Dictionary) -> Dictionary:
	var counts := _counts(line)
	var out := {}
	for loop in LOOPS:
		out[loop] = int(counts.get(loop, 0)) > 0
	return out


# What the run earned stays: the profile file is in the bot's own folder, is a real save, and a
# fresh load reads back the same rows. Routing Brindle is what opens Tarn and earns brindle_routed,
# so those two are the named proof; the rest is compared as a whole.
func _check_profile(t, played: Dictionary) -> void:
	var path: String = played["folder"].path_join("profile.json")
	t.check("the run saved a profile in its own folder", FileAccess.file_exists(path), path.get_file())
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path))
	t.check("the saved profile is a document", typeof(doc) == TYPE_DICTIONARY, path.get_file())
	if typeof(doc) != TYPE_DICTIONARY:
		return
	var profile := Profile.new(path)
	t.check("the saved profile loads", profile.load_profile(), profile.last_error)
	t.check("the profile kept the Brindle win it earned", doc["achievements"].has("brindle_routed") and profile.earned("brindle_routed"), str(doc["achievements"].keys().size()) + " earned")
	t.check("and the pilot that win opens", doc["pilots"].has("tarn") and profile.has_pilot("tarn"), str(doc["pilots"]))
	var kept := 0
	for id in doc["achievements"].keys():
		kept += 1 if profile.earned(id) else 0
	t.check("a fresh load holds every earned row", kept == doc["achievements"].size() and kept > 0, "%d of %d" % [kept, doc["achievements"].size()])
	var paints := 0
	for id in doc["cosmetics"]:
		paints += 1 if profile.has_cosmetic(id) else 0
	t.check("and every cosmetic it paid", paints == doc["cosmetics"].size() and paints > 0, "%d of %d" % [paints, doc["cosmetics"].size()])
	# The child's own user folder: the bot's folder is the only save place it used, so neither the
	# sitting-earned folder nor a profile at the root (the player's) exists there.
	var root: String = played["folder"].get_base_dir()
	t.check("the run never used the sitting-earned folder or a profile at the root", not DirAccess.dir_exists_absolute(root.path_join("sitting-earned")) and not FileAccess.file_exists(root.path_join("profile.json")), str(DirAccess.get_directories_at(root)))


func _tail(text: String) -> String:
	var lines := text.strip_edges().split("\n")
	return " | ".join(lines.slice(maxi(0, lines.size() - 3)))


# One played child, started and left running: a fresh XDG tree, so its own app_userdata holds only
# this run. sh keeps its output and, last, its exit code, so the test can poll without blocking.
func _start(save: String, extra: Array, ride_seed := SEED) -> Dictionary:
	var base := ProjectSettings.globalize_path("user://").path_join("sitrun-%d-%s" % [OS.get_process_id(), save])
	for dir in ["data", "config", "cache"]:
		DirAccess.make_dir_recursive_absolute(base.path_join(dir))
	var out := base.path_join("out.txt")
	var args: Array = ["-c", "out=$1; shift; \"$@\" > \"$out\" 2>&1; echo $? > \"$out.code\"", "sh", out, "env"]
	args += ChildRuns.home_env(base) + [OS.get_executable_path(),
		"--headless", "--fixed-fps", "90", "--path", ProjectSettings.globalize_path("res://"), "--",
		"--self-play", "--self-play-until=win", "--self-play-hold=1", "--self-play-save=" + save, "--self-play-seed=%d" % ride_seed, "--profile=sitting-earned", "--called-shot=on", "--final-world=1"]
	args.append_array(extra)
	var pid := OS.create_process("sh", args)
	return {"base": base, "out": out, "save": save, "pid": pid}


func _finish(child: Dictionary) -> Dictionary:
	var code := int(FileAccess.get_file_as_string(child["out"] + ".code").strip_edges())
	var folder := ""
	var apps: String = ChildRuns.userdata_root(child["base"].path_join("data"))
	for dir in DirAccess.get_directories_at(apps):
		folder = apps.path_join(dir).path_join("self-play-" + child["save"])
	var last := {}
	var lines := 0
	var log_path := folder.path_join("runs.ndjson")
	if folder != "" and FileAccess.file_exists(log_path):
		for line in FileAccess.get_file_as_string(log_path).split("\n"):
			if line.strip_edges() != "":
				lines += 1
				last = JSON.parse_string(line)
	# Seconds since the child's launch, as its own win line says them (the lint bans wall-clock reads).
	var text: String = FileAccess.get_file_as_string(child["out"])
	var won := RegEx.create_from_string("self-play: run won at ([0-9.]+) s").search(text)
	var seconds := float(won.get_string(1)) if won != null else 0.0
	return {"code": code, "text": text, "folder": folder, "last": last, "lines": lines, "seconds": seconds}
