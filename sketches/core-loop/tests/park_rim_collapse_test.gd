extends SceneTree

# The islands' rim collapse on the running stage: it comes by itself, the solid ground tilts into a ramp that a ball rolls
# up to the shelf it fell from, and nothing is
# left standing in the air over it. A post, prop or lip inside the dropped ground must carry
# `hide_on` for the collapse, so it goes down with it (ghost solid, #183).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Sample := preload("res://tests/support/park_sample.gd")

const EVENT := "fin_rim_collapse"

var t := T.new("park_rim_collapse_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	# The shipped row is off. This stage's copy is switched on, so the collapse stays checked.
	Sample.switch_on(game.ctx.terrain.map_for(5).park, [EVENT])
	game.flow.enter_stage(5, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var rec: Dictionary = game.world.event_families.natural._prepared.get(EVENT, {})
	if not t.check("%s is prepared on the islands stage" % EVENT, not rec.is_empty()):
		quit(t.verdict())
		return
	var park: Dictionary = game.ctx.terrain.map().park
	var row: Dictionary = park.event_rows.filter(func(event): return event.id == EVENT)[0]
	var site: Dictionary = park.park_rows.filter(func(place): return place.id == row.site)[0]
	t.eq("nothing is left hanging over the dropped ground", _hanging(park.park_rows, site), [])
	var post: Dictionary = site.duplicate(true)
	post.merge({"id": "planted_post", "budget": "detail"}, true)
	t.eq("plant: a post on the rim that does not hide is named", _hanging(park.park_rows + [post], site), ["planted_post"])
	post["hide_on"] = EVENT
	t.eq("a post that hides on the collapse may stand there", _hanging(park.park_rows + [post], site), [])

	var before := _solid(row)
	t.check("before the fall there is no ramp to roll up", not _is_ramp(before, before, row), str(before))
	var landed := [false]
	game.events.event_started.connect(func(id): landed[0] = landed[0] or id == EVENT)
	game.player.set_frozen(true)
	Engine.time_scale = 10.0
	for frame in 6000:
		await physics_frame
		if landed[0]:
			break
	Engine.time_scale = 1.0
	t.check("the collapse comes by itself in the running stage", landed[0])
	for i in 30:
		await physics_frame
	var after := _solid(row)
	t.check("the solid ground has tilted into a ramp up to the rim", _is_ramp(before, after, row), "%s, before %s" % [after, before])
	var top: float = await _roll_up(row)
	t.check("and a ball rolls up it onto the rim", top > before[0] + float(row.effect.depth_m) * 0.8, "%.1f m up" % (top - before[0]))
	game.flow.enter_stage(5, Vector3.ZERO, true)
	for i in 90:
		await physics_frame
	var again := _solid(row)
	t.check("a retry finds the ground whole again", again == before, "%s, before %s" % [again, before])
	quit(t.verdict())


# The height of what a ball would touch, from the foot of the face to just short of the old cliff.
func _solid(row: Dictionary) -> Array:
	var face: Dictionary = row.effect.face
	var out := []
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for k in 5:
		var x := float(face.at[0]) + float(face.size[2]) * (-0.4 + 0.17 * k)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, float(face.at[1])), Vector3(x, 20.0, float(face.at[1])), Augments.WORLD_MASK)
		var hit := space.intersect_ray(ray)
		out.append(snappedf(hit.position.y, 0.1) if not hit.is_empty() else -INF)
	return out


# Every step up the face is higher than the one before, and the last one stands most of the depth above the old ground.
func _is_ramp(before: Array, after: Array, row: Dictionary) -> bool:
	for k in range(1, after.size()):
		if after[k] < after[k - 1] + 0.5:
			return false
	return after[-1] - before[-1] >= float(row.effect.depth_m) * 0.7


func _roll_up(row: Dictionary) -> float:
	var face: Dictionary = row.effect.face
	var from := Vector2(float(face.at[0]) - float(face.size[2]) * 0.5 - 6.0, float(face.at[1]))
	game.player.set_frozen(false)
	game.player.reset_to(Vector3(from.x, game.ctx.terrain.height(from.x, from.y) + 1.1, from.y), Vector3(26.0, 0.0, 0.0))
	var top := -INF
	for i in 240:
		await physics_frame
		if game.player.state.grounded:
			top = maxf(top, game.player.ball_position().y - 1.0)
	return top


func _hanging(rows: Array, site: Dictionary) -> Array:
	var out := []
	var at := Vector2(float(site.at[0]), float(site.at[1]))
	var along := deg_to_rad(float(site.yaw_deg))
	for row: Dictionary in rows:
		if row.budget == "landform" or String(row.get("hide_on", "")) == EVENT:
			continue
		var off := (Vector2(float(row.at[0]), float(row.at[1])) - at).rotated(along)
		if absf(off.x) <= float(site.size[2]) * 0.5 and absf(off.y) <= float(site.size[0]) * 0.5:
			out.append(row.id)
	return out
