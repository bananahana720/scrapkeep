extends Control

# The row of pilot cards. The chosen card's column widens so its words fit, and the others give up the same room
# between them, so the row never changes width. The cards glide there: nothing snaps on a key press.

const OPEN_WIDTH := 300.0
const RATE := 18.0
const SETTLED := 0.002

var _closed := 0.0
var _open := 0.0
var _gap := 0.0
var _shares := PackedFloat32Array()
var _chosen: Control
var _fresh := true


# `base` is what every column gets when the row is even. A row with cards already wide enough never moves.
func configure(columns: int, base: float, gap: float) -> void:
	_gap = gap
	_open = maxf(base, OPEN_WIDTH) if columns > 1 else base
	_closed = base if columns <= 1 else (base * columns - _open) / (columns - 1)
	_shares.resize(columns)
	_shares.fill(0.0)
	_shares[0] = 1.0
	_chosen = null
	_fresh = true


func closed_width() -> float:
	return _closed


func open_width() -> float:
	return _open


# The next card to take focus is where the row stands, with no glide.
func rest() -> void:
	_fresh = true


# After the cards agreed on a picture height.
func settle() -> void:
	_lay_out()


func seat(card: Control) -> void:
	add_child(card)
	if not card.focus_entered.is_connected(_choose):
		card.focus_entered.connect(_choose.bind(card))
	_lay_out()


func _choose(card: Control) -> void:
	if _chosen != null and is_instance_valid(_chosen) and _chosen != card:
		_chosen.set_wide(false, _fresh)
	_chosen = card
	card.set_wide(true, _fresh)
	if _fresh:
		for column in _shares.size():
			_shares[column] = float(column == card.column)
		_fresh = false
		_lay_out()


func _process(delta: float) -> void:
	if _chosen == null or not is_instance_valid(_chosen) or not is_visible_in_tree():
		return
	# Every share closes the same fraction of its gap, so they always add up to one open card.
	var step := 1.0 if _chosen.still() else 1.0 - exp(-RATE * delta)
	var moved := false
	for column in _shares.size():
		var target := float(column == _chosen.column)
		if _shares[column] == target:
			continue
		var next := lerpf(_shares[column], target, step)
		_shares[column] = target if absf(target - next) < SETTLED else next
		moved = true
	if moved:
		_lay_out()


func _lay_out() -> void:
	var left := PackedFloat32Array([0.0])
	for share in _shares:
		left.append(left[-1] + lerpf(_closed, _open, share) + _gap)
	for card in get_children():
		var x := roundf(left[card.column])
		card.position.x = x
		var _placed: Variant = card.call("set_room", roundf(left[card.column + 1] - _gap) - x, _shares[card.column])
