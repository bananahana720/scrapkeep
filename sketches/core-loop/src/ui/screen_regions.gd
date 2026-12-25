extends RefCounted

const Tuning := preload("res://src/movement/tuning.gd")


const BANDS := {
	"top": Vector2(0.0, 0.14),
	"toasts": Vector2(0.15, 0.29),
	"prompts": Vector2(0.62, 0.84),
	"bottom": Vector2(0.86, 1.0),
}
const ORDER := ["top", "toasts", "prompts", "bottom"]
const SIDE_MARGIN := 0.06
# The gauge, the purse and the friend's lamp stand in the bottom left corner, higher than the bottom band.
const CORNER := Vector2(360.0, 226.0)
# The pipe the tools hang from runs from that corner to the right, a little over the bottom band.
const PIPE_UP := 156.0
const TOAST_ROWS := 1
const MAX_PROMPTS := 3
const PROMPT_WIDTH := 360.0
const PROMPT_GAP := 28.0
const PROMPT_GROUP := "world_prompt"


static func rect(region: String, size: Vector2) -> Rect2:
	var band: Vector2 = BANDS[region]
	var x := 0.0
	var w := size.x
	if region == "prompts":
		x = size.x * SIDE_MARGIN
		w = size.x * (1.0 - 2.0 * SIDE_MARGIN)
	return Rect2(x, size.y * band.x, w, size.y * (band.y - band.x))


static func corner(size: Vector2) -> Rect2:
	return Rect2(0.0, size.y - CORNER.y, CORNER.x, CORNER.y)


# What hangs from the pipe reaches from it to the lower edge.
static func under_pipe(size: Vector2) -> Rect2:
	return Rect2(0.0, size.y - PIPE_UP, size.x, PIPE_UP)


static func clamp_prompt(at: Vector2, prompt_size: Vector2, size: Vector2) -> Vector2:
	var band := rect("prompts", size)
	var x := clampf(at.x - prompt_size.x * 0.5, band.position.x, maxf(band.position.x, band.end.x - prompt_size.x))
	var y := clampf(at.y - prompt_size.y, band.position.y, maxf(band.position.y, band.end.y - prompt_size.y))
	if Rect2(Vector2(x, y), prompt_size).intersects(corner(size)):
		x = CORNER.x
	return Vector2(x, y)


# The box a ball at `at` fills on the screen, empty while it is behind the camera.
static func ball_box(cam: Camera3D, at: Vector3) -> Rect2:
	if cam == null or not at.is_finite() or cam.is_position_behind(at):
		return Rect2()
	var centre := cam.unproject_position(at)
	var half := centre.distance_to(cam.unproject_position(at + cam.global_basis.x * Tuning.RADIUS))
	return Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)
