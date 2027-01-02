extends SceneTree
# A Warden that is hit again in the middle of an answer answers again from its start; what loops goes on without a jump.
# guards: src/presentation/hero_assets.gd _start_body_clip

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const T := preload("res://tests/support/t.gd")

const BODIES := {
	"swarm": [preload("res://assets/models/warden_swarm.glb"), "chunk_shed"],
	"reactor": [preload("res://assets/models/warden_reactor.glb"), "shrug"],
	"mind": [preload("res://assets/models/warden_mind.glb"), "shrug"],
}

var _t := T.new("warden_hit_twice_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hero := HeroAssets.previewing()
	root.add_child(hero)
	for kind: String in BODIES:
		var scene: PackedScene = BODIES[kind][0]
		var answer: String = BODIES[kind][1]
		var body := scene.instantiate()
		root.add_child(body)
		var player: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var rec := {"body_kind": kind, "players": [player]}
		player.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
		for clip: String in [answer, "idle"]:
			hero.call("_start_body_clip", rec, clip)
			player.advance(0.2)
			hero.call("_start_body_clip", rec, clip)
			player.advance(0.0)
			var at := player.current_animation_position
			var want := 0.2 if clip == "idle" else 0.0
			var _ok := _t.check("%s: %s %s" % [kind, clip, "goes on" if clip == "idle" else "starts again"], absf(at - want) < 0.01, "%.2f s" % at)
		body.free()
	hero.free()
	quit(_t.verdict())
