extends SceneTree

# The powerhouse speed table: three lanes by four speeds for every live wall, the same entry with different hands, and
# whole runs from the canyon lip. Prints one line per drive. Split it across processes with --part=K --parts=N, and name
# the groups to run with --groups=lanes,slow,hands,lip,boiler,roof,crawl. --only=wide,boost keeps the cases that hold every word;
# --trace=9 adds the ball's place every ninth tick. --stop=55 ends a drive once it is that far west.
# --enemies lists who stands in the hall after each drive, --wild leaves the game free to send them.
#
#   godot --headless --fixed-fps 90 --audio-driver Dummy --path sketches/core-loop -s res://tools/qa/hall_table.gd

const HallDrive := preload("res://tools/support/hall_drive.gd")

const LANES := [131.0, 133.5, 136.0]
const SPEEDS := [22.0, 28.0, 32.0, 40.0, 46.0]
const HANDS := ["forward", "climb", "late climb", "follow", "inside", "brake", "jump", "boost"]
const LIPS := [120.0, 127.0, 135.0]
const AIMS := [132.0, 134.0, 136.0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {"part": "0", "parts": "1", "groups": "lanes,hands,lip", "trace": "", "only": "", "stop": ""}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=")
		opts[pair[0]] = pair[1] if pair.size() > 1 else "1"
	var drive := HallDrive.new()
	await drive.boot(self)
	if opts.has("wild"):
		drive.game.ctx.calm = false
	var cases := []
	for wall in ["wide", "narrow"]:
		if "lanes" in opts.groups:
			for x in LANES:
				for v in SPEEDS:
					cases.append(["door", wall, x, v, "forward"])
		if "slow" in opts.groups:
			for v in [22.0, 28.0]:
				for hands in ["follow", "climb", "late climb", "boost"]:
					cases.append(["door", wall, 134.0, v, hands])
		if "hands" in opts.groups:
			for hands in HANDS:
				cases.append(["door", wall, 134.0, 40.0, hands])
		if "lip" in opts.groups:
			for i in LIPS.size():
				for hands in ["forward", "late climb", "follow"]:
					cases.append(["lip", wall, LIPS[i], 14.0, hands, AIMS[i]])
			cases.append(["lip", wall, LIPS[-1], 14.0, "forward", INF])
	if "boiler" in opts.groups:
		for x in [105.0, 106.5]:
			for v in [22.0, 28.0, 34.0, 40.0, 46.0]:
				cases.append(["door", "wide", x, v, "forward"])
	if "roof" in opts.groups:
		for x in [115.0, 117.0, 119.0, 122.0, 125.0]:
			for v in [37.0, 42.0, 47.0]:
				for hands in ["forward", "follow"]:
					cases.append(["roof", "wide", x, v, hands])
		for v in [37.0, 47.0]:
			for hands in ["climb", "boost"]:
				cases.append(["roof", "wide", 118.0, v, hands])
			for hands in ["follow", "climb", "boost"]:
				cases.append(["roof", "narrow", 118.0, v, hands])
	if "crawl" in opts.groups:
		for x in [130.0, 132.0, 134.0, 136.0, 137.5]:
			for v in [12.0, 18.0, 24.0]:
				for hands in ["forward", "forward, still view"]:
					cases.append(["door", "wide", x, v, hands])
	cases = cases.filter(func(c): return Array(opts.only.split(",", false)).all(func(word): return word in str(c)))
	for i in cases.size():
		if i % int(opts.parts) != int(opts.part):
			continue
		var c: Array = cases[i]
		await drive.fresh(self, c[1])
		var o := {"aim_x": c[5] if c.size() > 5 else INF, "limit_s": {"lip": 18.0, "roof": 12.0}.get(c[0], 7.0)}
		if c[4].ends_with("still view"):
			o["still_view"] = true
		if "crawl" in opts.groups:
			o["limit_s"] = 25.0
		if opts.trace != "":
			o["trace"] = int(opts.trace)
		if opts.stop != "":
			o["stop_x"] = float(opts.stop)
		var r: Dictionary
		if c[0] == "lip":
			r = await drive.from_lip(self, c[2], c[4], o)
		elif c[0] == "roof":
			r = await drive.from_stair(self, c[2], c[3], c[4], o)
		else:
			r = await drive.from_door(self, c[2], c[3], c[4], o)
		print("HALL %-4s %-6s x%5.1f%s v%2d %-10s in %2.0f turn %2.0f mouth %2.0f at %4.1f m | x60 %2.0f | centre %2.0f z%3.0f | %4.1f s ride %4.1f m top %2.0f slowest %2.0f arm %3.1f end %s broke %s %s" % [
			c[0], c[1], c[2], ">%3.0f" % c[5] if c.size() > 5 and is_finite(c[5]) else "    ", c[3], c[4], r["in"], r.turn, r.mouth, r.mouth_m, r.way_out, r.centre, r.centre_z, r.seconds, r.ride_m,
			r.top_mps, r.slowest, r.arm_m, (r.end as Vector3).round(), drive.game.ctx.destructibles.break_order(), " ".join(r.track)])
		if opts.has("enemies"):
			print("  ENEMIES ", drive.enemies_near(self, Vector3(120.0, 5.0, 500.0), 80.0))
		for hit: String in r.hits:
			print("  HIT ", hit)
	quit(0)
