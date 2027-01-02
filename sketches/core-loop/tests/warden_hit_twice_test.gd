extends SceneTree
# A Warden that is hit again in the middle of an answer answers again from its start; how he stands and works goes on without a jump.
# guards: src/presentation/hero_assets.gd start_body_clip
# guards: src/presentation/pose_ease.gd _lead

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
	var hero: HeroAssets = HeroAssets.previewing()
	root.add_child(hero)
	for kind: String in BODIES:
		var scene: PackedScene = BODIES[kind][0]
		var answer: String = BODIES[kind][1]
		var body := scene.instantiate()
		root.add_child(body)
		var player: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var rec := {"body_kind": kind, "players": [player]}
		for clip: String in [answer, "idle", "active"]:
			hero.start_body_clip(rec, clip)
			player.advance(0.2)
			hero.start_body_clip(rec, clip)
			player.advance(0.0)
			var at := player.current_animation_position
			var want := 0.0 if clip == answer else 0.2
			var _ok := _t.check("%s: %s %s" % [kind, clip, "starts again" if clip == answer else "goes on"], absf(at - want) < 0.01, "%.2f s" % at)
		_no_cut(hero, kind, body, player, answer)
		body.free()
	hero.free()
	quit(_t.verdict())


# Hit again while it swings, it goes on from where it is: it moves hardly faster than in an answer that nobody interrupts.
func _no_cut(hero: HeroAssets, kind: String, body: Node, player: AnimationPlayer, answer: String) -> void:
	for hz: int in [60, 90, 120]:
		var once := _fastest(hero, kind, body, player, answer, hz, false)
		var twice := _fastest(hero, kind, body, player, answer, hz, true)
		var _ok := _t.check("%s: no cut when hit again at %d Hz" % [kind, hz], once > 0.5 and twice < once * 1.4, "%.1f m/s, %.1f without the second hit" % [twice, once])


func _fastest(hero: HeroAssets, kind: String, body: Node, player: AnimationPlayer, answer: String, hz: int, again: bool) -> float:
	var rec := {"body_kind": kind, "players": [player]}
	player.stop()
	hero.start_body_clip(rec, "idle")
	player.advance(0.5)
	hero.start_body_clip(rec, answer)
	var most := 0.0
	var last := _places(body)
	for tick in roundi(0.55 * hz):
		if again and tick == roundi(0.2 * hz):
			hero.start_body_clip(rec, answer)
		player.advance(1.0 / hz)
		var now := _places(body)
		most = maxf(most, _furthest(last, now) * hz)
		last = now
	return most


func _places(body: Node) -> PackedVector3Array:
	var out := PackedVector3Array()
	for rig: Skeleton3D in body.find_children("*", "Skeleton3D", true, false):
		for bone in rig.get_bone_count():
			var _bone := out.append(rig.get_bone_global_pose(bone) * Vector3(0.0, 0.5, 0.0))
	for part: Node3D in body.find_children("*", "MeshInstance3D", true, false):
		var _part := out.append(part.global_transform * Vector3(0.0, 0.5, 0.0))
	return out


func _furthest(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var most := 0.0
	for i in a.size():
		most = maxf(most, a[i].distance_to(b[i]))
	return most
