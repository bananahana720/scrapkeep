extends "res://src/movement/tuning_sheet.gd"

# How the camera behind the ball feels. The values stand in data/tuning/camera.tres.
# The angle of the player's aim is none of them.

const SHIPPED := "res://data/tuning/camera.tres"

static var _live: Resource = null

@export_group("The arm: how far the lens stands behind the ball")
## Metres at rest.
@export_range(4.5, 12.0, 0.1) var rest_arm := 0.0
## Metres at full speed on the ground.
@export_range(4.5, 14.0, 0.1) var roll_arm := 0.0
## Metres at full speed in a fight or in the air, and for the line of sight.
@export_range(4.5, 16.0, 0.1) var fast_arm := 0.0
## How far the lens rises while the ball rolls, in radians.
@export_range(0.0, 0.21, 0.01) var roll_lift := 0.0
## How fast the distance and the width of the view follow the speed.
@export_range(0.5, 20.0, 0.1) var zoom_rate := 0.0

@export_group("Following the ball")
## How fast the lens follows a slow ball.
@export_range(1.0, 40.0, 0.5) var follow_slow := 0.0
## How fast it follows a ball at full speed.
@export_range(1.0, 40.0, 0.5) var follow_fast := 0.0
## What rolling on the ground adds to that.
@export_range(0.0, 30.0, 0.5) var roll_follow := 0.0

@export_group("Looking ahead")
## Metres ahead of the ball in the air or in a fight.
@export_range(0.0, 5.0, 0.05) var look_ahead_m := 0.0
## The speed from which it looks ahead.
@export_range(0.0, 30.0, 0.5) var look_ahead_from := 0.0
## The speed at which it looks ahead all the way.
@export_range(1.0, 80.0, 0.5) var look_ahead_full := 0.0
## How fast that follows.
@export_range(0.5, 20.0, 0.1) var look_ahead_rate := 0.0
## Metres ahead of a rolling ball.
@export_range(0.0, 6.0, 0.05) var roll_lead_m := 0.0
## How fast that follows.
@export_range(0.5, 20.0, 0.1) var roll_lead_rate := 0.0
## Metres into a turn.
@export_range(0.0, 5.0, 0.02) var turn_lead_m := 0.0
## Metres toward the open side of a bank ahead.
@export_range(0.0, 6.0, 0.02) var exit_lead_m := 0.0
## Seconds ahead in which such a bank counts.
@export_range(0.1, 3.0, 0.01) var exit_look_s := 0.0
## Seconds to slide toward the open side.
@export_range(0.02, 2.0, 0.01) var exit_approach_s := 0.0
## Seconds to slide back.
@export_range(0.02, 2.0, 0.01) var exit_release_s := 0.0
## Seconds after the player's own look in which it leaves turns alone.
@export_range(0.0, 3.0, 0.05) var look_hold_s := 0.0

@export_group("The width of the view")
## Degrees at rest.
@export_range(50.0, 85.0, 0.5) var fov_rest := 0.0
## Degrees at full speed.
@export_range(55.0, 88.0, 0.5) var fov_fast := 0.0
## Degrees more near full speed.
@export_range(0.0, 10.0, 0.1) var fov_breathe := 0.0
## The most degrees, kicks and all.
@export_range(60.0, 110.0, 0.5) var fov_cap := 0.0
## The most degrees that hits, boosts and dashes add together.
@export_range(0.0, 40.0, 0.5) var fov_punch_most := 0.0
## Degrees for each m/s2 of speeding up.
@export_range(0.0, 0.5, 0.01) var surge_gain := 0.0
## How fast that follows.
@export_range(0.5, 20.0, 0.1) var surge_rate := 0.0

@export_group("Kicks")
## The hardest single blow moves the lens this many metres, and many kicks together move it no farther.
@export_range(0.0, 3.0, 0.02) var kick_most := 0.0
## How fast a sprung kick sets off, for each metre.
@export_range(0.0, 20.0, 0.1) var kick_speed := 0.0

@export_group("Leaning")
## How fast the picture leans into a turn on the ground.
@export_range(0.5, 30.0, 0.5) var roll_rate := 0.0
## How fast it levels in the air.
@export_range(0.5, 30.0, 0.5) var air_roll_rate := 0.0

@export_group("Over the shoulder")
## Metres behind the ball.
@export_range(1.5, 12.0, 0.1) var shoulder_arm := 0.0
## Metres to the right.
@export_range(0.0, 5.0, 0.05) var shoulder_side := 0.0
## Metres up.
@export_range(0.0, 5.0, 0.05) var shoulder_up := 0.0
## How fast it goes there and back, in shares a second.
@export_range(1.0, 60.0, 0.5) var shoulder_rate := 0.0

@export_group("In a fight and while shooting")
## 1: the picture follows the fight. 0: it does not.
@export_range(0.0, 1.0, 1.0) var fight_view := 0.0
## Metres farther back while a fight is on.
@export_range(0.0, 5.0, 0.1) var fight_out_m := 0.0
## How far the lens rises in a fight, in radians.
@export_range(0.0, 0.21, 0.01) var fight_lift := 0.0
## Metres to the right of the ball while the player shoots.
@export_range(0.0, 4.0, 0.05) var shoot_side_m := 0.0
## Metres up while the player shoots.
@export_range(0.0, 3.0, 0.05) var shoot_up_m := 0.0
## Metres from the lens at which a target has the crosshair in the middle of the picture.
@export_range(10.0, 80.0, 1.0) var shoot_meet_m := 30.0


# The one copy that the game reads.
static func live() -> Resource:
	if _live == null:
		_live = load(SHIPPED).duplicate()
	return _live


static func reset_for_tests() -> void:
	_live = null
