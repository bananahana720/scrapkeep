# smoke: solo timeout=300s
extends SceneTree

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const T := preload("res://tests/support/t.gd")

# Same crowd and opening charge as the horde film, through the first cluster of hits.
const FIGHT := "tune interp on; calm on; seed 7; run 1; wait 90; pick 1; wait 110; kit auto on; god on; warp ahead 116; wait 15; hud off; " + \
	"spawn chaser 36; spawn swarm_remnant 5; spawn lobber 7; wait 18; mark horde; press fire; press forward 0.4; wait 20; " + \
	"release forward; press right 0.45; wait 13; release right; press back 0.53; press look_down 0.77; wait 18; " + \
	"release look_down; release back; press haul; wait 12; release haul; press forward 0.74; wait 29; release all; assert finite; quit"

var _ticks := PackedInt64Array()
var _particles: Array[Node]
var _title_focus := false
var _radio_ready := false
var _stall := false
var _hit := false
var _stalled_pin := false
var _peak := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--dev-run="):
			continue
		_stall = "--stall" in OS.get_cmdline_user_args()
		var boot := load("res://src/boot/boot.tscn").instantiate() as Node
		boot.handed_off.connect(func(game):
			# Camp navigation depends on Play handing keyboard focus to the title.
			if game.presentation.title_stage.intro_hold:
				game.screens.button_for("start").focus_entered.connect(func(): _title_focus = true, CONNECT_ONE_SHOT)
			_radio_ready = game.audio().sound_ready
			_particles = game.presentation.vfx.root.find_children("*", "CPUParticles3D", false, false)
			# Stall between repeated pin hits inside the damage number cooldown.
			game.events.enemy_struck.connect(func(_enemy, kind, _force):
				if _stall and kind == "pin" and not _stalled_pin:
					_stalled_pin = true
					ChildRuns.elapse_wall(160))
			physics_frame.connect(_sample.bind(game)))
		root.add_child(boot)
		current_scene = boot
		return
	quit(1)
	var t := T.new("crowd_replay_test")
	var base := OS.get_user_data_dir().path_join("crowd-%d" % OS.get_process_id())
	var jobs := []
	for arm in 2:
		var home := base.path_join(str(arm))
		var args := ["--dev", "--dev-replay", "--no-intro", "--route-seed=7", "--dev-out=" + home, "--dev-run=" + FIGHT]
		if arm == 1:
			args.append("--stall")
		jobs.append({"script": get_script().resource_path, "fps": 30, "home": home, "args": args})
	var results := ChildRuns.run(jobs, 180.0, 2)
	var runs := []
	for arm in 2:
		var home := base.path_join(str(arm))
		var result: Dictionary = results[arm]
		var code: int = result["code"]
		var text := String(result["log"])
		var file := home.path_join("ticks.json")
		var trace = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
		var complete: bool = code == 0 and not result["timed_out"] and not text.contains("SCRIPT ERROR:") and trace is Dictionary \
			and trace.hit and trace.peak >= 50 and trace.ticks.size() >= 900
		if not t.check("take %d ran a crowded fight with hit-stop" % arm, complete, "" if complete else "exit %d, %s" % [code, text.right(400)]):
			break
		t.check("take %d passed focus from the card to the title" % arm, trace.title_focus)
		t.check("take %d started the radio by the hand-off" % arm, trace.radio_ready)
		runs.append(trace.ticks)
	if runs.size() == 2:
		var first := 0
		while first < mini(runs[0].size(), runs[1].size()) and runs[0][first] == runs[1][first]:
			first += 1
		t.check("a stall and extra random draws leave every crowded fight tick unchanged", runs[0] == runs[1], "%d matching ticks" % first)
	ChildRuns.remove_tree(base)
	quit(t.verdict())


func _sample(game) -> void:
	var state := [game.player.shown_position(), game.player.state.velocity, game.camera.yaw, game.camera.pitch,
		game.run.hp, game.run.scrap, game.ctx.rng.state, game.is_hit_stopped(),
		game.hud.damage_numbers.shown(), game.presentation.vfx.spawned, game.audio().engine.clock]
	# Idle pool slots have arbitrary seeds until their first burst.
	for p in _particles:
		if p.emitting:
			state.append(p.seed)
	# Scenery arriving a frame late can change the order of transparent draws.
	for layer in [game.ctx.destructibles, game.presentation.park_props, game.presentation.set_dressing]:
		state.append(layer.get_child_count() if is_instance_valid(layer) else 0)
	var enemies := get_nodes_in_group("enemy")
	_peak = maxi(_peak, enemies.size())
	for e in enemies:
		state.append([e.lod_slot_id(), e.kind, e.global_position, e.velocity, e.hp, e.is_hitstop_frozen()])
	_ticks.append(hash(state))
	# The route also seeds Godot's global RNG. Vary its consumption like unrelated render work.
	if _stall:
		randi()
	# Leave the simulation still while real time passes between closely spaced strikes.
	if not _hit and game.is_hit_stopped():
		_hit = true
		if _stall:
			ChildRuns.elapse_wall(320)


func _finalize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dev-out="):
			var file := FileAccess.open(arg.trim_prefix("--dev-out=").path_join("ticks.json"), FileAccess.WRITE)
			file.store_string(JSON.stringify({"title_focus": _title_focus, "radio_ready": _radio_ready,
				"hit": _hit, "peak": _peak, "ticks": _ticks}))
