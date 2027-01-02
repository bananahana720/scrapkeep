extends SceneTree
# Each shot of a title opening starts with the camera on its way and lands it, well before the middle and without a jump.
# guards: src/presentation/title_intro_player.gd lead_in
# guards: src/presentation/title_intro_player.gd led
# guards: src/presentation/title_intro_player.gd leap

const Player := preload("res://src/presentation/title_intro_player.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const T := preload("res://tests/support/t.gd")

const STEP_S := 1.0 / 240.0

var _t := T.new("title_lead_in_test")


func _initialize() -> void:
	for shot: Dictionary in TitleIntros.shots(TitleIntros.FIRST):
		if String(shot["kind"]) != "slam":
			_shot(String(shot["kind"]), float(shot["bars"]) * TitleIntros.BAR)
	_ground()
	_leap()
	quit(_t.verdict())


func _shot(kind: String, seconds: float) -> void:
	var start := Player.lead_in(kind, 0.0)
	var early := Player.lead_in(kind, STEP_S)
	var past := 0.0
	for i in int(seconds / STEP_S):
		past = minf(past, Player.lead_in(kind, i * STEP_S).dot(start) / maxf(start.length_squared(), 0.000001))
	var half := Player.lead_in(kind, seconds * 0.5)
	_check(kind + " opens off its place", absf(start.x) > 0.02)
	_check(kind + " opens on its way home", early.length() < start.length())
	_check(kind + " is home by the middle", absf(half.x) < absf(start.x) * 0.05)
	_check("%s swings past its place a little at most (%.3f)" % [kind, past], past > -0.12)


# The ground shows from above only, so a camera that passes through it makes a whole field vanish.
func _ground() -> void:
	for kind: String in Player.LEAD_IN:
		var share := Player.lead_in(kind, 0.0).x
		var low := Player.led(Vector3(-4.0, -1.0, 26.0), Vector3(3.0, 16.0, -36.0), share)
		var near := Player.led(Vector3(2.0, 0.3, 9.0), Vector3(0.0, 3.7, 2.0), share)
		_check(kind + " keeps the camera on its side of the ground", is_equal_approx(low.y, -1.0) and is_equal_approx(near.y, 0.3))


func _leap() -> void:
	var was := Player.leap(0.0)
	var most := 0.0
	var gap := 0.0
	for i in range(1, 1001):
		var now := Player.leap(i / 1000.0)
		gap = maxf(gap, maxf(absf(now.x - was.x), absf(now.y - was.y)))
		most = maxf(most, now.x)
		was = now
	_check("the camera looks up before the craft leaves", Player.leap(Player.LEAP_FROM * 0.9).y > 0.8 and is_zero_approx(Player.leap(Player.LEAP_FROM * 0.9).x))
	_check("the leap has no jump in it", gap < 0.03)
	_check("the leap keeps its height and ends on the ground", absf(most - Player.LEAP_M) < 0.01 and absf(was.x) < 0.001)


func _check(label: String, ok: bool) -> void:
	var _passed := _t.check(label, ok)
