extends "res://src/movement/tuning_sheet.gd"

# How quickly the ball answers a key, and what a boost, the brake and the ground do to it. The values stand in
# data/tuning/movement.tres.

const SHIPPED := "res://data/tuning/movement.tres"

static var _live: Resource = null

@export_group("How long a press waits")
## Seconds after the ball left the ground in which a jump still counts as made there.
@export_range(0.0, 0.4, 0.01) var coyote_time := 0.0
## Seconds a jump waits for the ground.
@export_range(0.0, 0.4, 0.01) var jump_buffer := 0.0
## Seconds a boost waits until it is ready.
@export_range(0.0, 0.4, 0.01) var boost_buffer := 0.0
## Seconds every other tool, and the wall plant, waits.
@export_range(0.0, 0.4, 0.01) var action_buffer_s := 0.0
## Seconds a slam waits while something still holds the ball.
@export_range(0.0, 0.4, 0.01) var slam_buffer_s := 0.0
## A hook thrown at nothing is out and home again in this time. While its key stays down it takes what comes into
## reach on its way.
@export_range(0.1, 2.0, 0.05) var empty_throw_s := 0.0
## Let go sooner than this, the hook was meant as an empty throw.
@export_range(0.0, 0.5, 0.01) var hook_tap_s := 0.0

@export_group("Boost")
## The speed a boost adds.
@export_range(0.0, 40.0, 0.5) var boost_impulse := 0.0
## Seconds until the next one.
@export_range(0.15, 5.0, 0.05) var boost_cooldown := 0.0
## 1: a boost pressed while the keys hold against the roll goes where the keys hold. 0: it always goes on along the roll.
@export_range(0.0, 1.0, 1.0) var boost_by_key := 0.0

@export_group("Brake and turn")
## How hard the brake slows the ball.
@export_range(0.0, 20.0, 0.1) var brake_resistance := 0.0
## How much sharper it turns meanwhile.
@export_range(1.0, 6.0, 0.1) var brake_turn_boost := 0.0
## From cruise up to this many times cruise, a hand on W+D gets its turn back.
@export_range(1.01, 3.0, 0.01) var steer_full_at := 0.0
## How hard W+D then pushes across, against its plain share of the push (0.71 of D alone).
@export_range(0.71, 3.0, 0.01) var steer_gain := 0.0
## How fast the turn follows a sprint's higher cruise, per second: a sprint's 0.25 takes half a second.
@export_range(0.05, 5.0, 0.05) var steer_follow := 0.0

@export_group("Ground and air")
## How hard the ball holds on to the ground over a crest.
@export_range(0.0, 80.0, 0.5) var stick_accel := 0.0
## The speed up to which it holds on fully.
@export_range(0.0, 60.0, 0.5) var stick_speed := 0.0
## How hard the air slows a ball that is faster than it can drive itself.
@export_range(0.0, 0.05, 0.0005) var quad_drag := 0.0


# The one copy that the game reads.
static func live() -> Resource:
	if _live == null:
		_live = load(SHIPPED).duplicate()
	return _live


static func reset_for_tests() -> void:
	_live = null
