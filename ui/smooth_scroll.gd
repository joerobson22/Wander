class_name SmoothScroll
extends Node
## Every scroll area moves the same way, down or sideways (the timetable
## both), wherever it's made: the app shell adds one of these and it takes
## on every ScrollContainer as it appears.
##
## - The wheel glides: a turn eases the list to where it's going instead of
##   jumping there, and turns in a row add up.
## - A trackpad moves it directly (a Mac's own momentum carries it on after
##   the fingers lift), each way to whichever list can go that way.
## - A finger or the mouse can drag it anywhere on it (on its cards and
##   buttons as well as between them). Let go with a flick and it carries
##   on like an iPhone list: its speed falls away smoothly over a second or
##   two. Flicking again while it moves adds to the speed; a press while it
##   moves stops it (and doesn't tap what's under it).
## - Past its ends it stretches, harder the further it goes, and springs
##   back on letting go; a flick that hits an end bounces a little. (Not a
##   list that's asked not to: no_stretch().)
##
## A drag that starts on something that can't scroll that way is left alone
## (the app shell may make it a swipe between screens), and so is one
## something else has claimed (Gestures). The scrollbar still moves a list
## directly, and takes over from any glide that's under way.

## How far one notch of the wheel goes, as a share of what's on show.
const NOTCH := 0.16
## How quickly a wheel glide catches up: the higher, the snappier.
const CATCH_UP := 16.0

## A drag becomes a scroll once it moves this far (more than a tap's slop,
## so a gift being picked up claims the drag first).
const DRAG_START := 16.0
## How quickly a flick slows: its speed falls to e^-DECAY each second
## (Apple's usual 0.998 a millisecond), so it carries on half its speed.
const DECAY := 2.0
## A flick slower than this (pixels a second) has stopped.
const STOP_SPEED := 14.0
## A flick this slow is a gentle let-go, not a flick: it doesn't carry on.
const MIN_FLICK := 90.0
## The fastest a flick goes.
const MAX_SPEED := 8000.0
## The speed is measured over the pointer's last moves within this long.
const SAMPLE_TIME := 0.1
## How stiff the spring that pulls a stretched list back is (critically
## damped, so it settles without a wobble, in about half a second).
const SPRING := 13.0
## How hard a list stretches past its end: what it gives for a pull of p,
## out of a most of its own size d, is (1 - 1 / (p * STRETCH / d + 1)) * d.
const STRETCH := 0.55
## The most speed a flick carries into its bounce at an end.
const BOUNCE_SPEED := 1300.0

## Each wheel-gliding ScrollBar, to where it's going.
var _target: Dictionary = {}
## Each moving ScrollBar (gliding or flung), where it is, in fractions of
## a pixel (the bar itself only takes whole ones).
var _pos: Dictionary = {}
## Each moving ScrollBar's value as the glide last left it, so anything
## else moving it is noticed (and wins).
var _left: Dictionary = {}
## Each flung ScrollBar's speed, pixels a second, the way the bar goes.
var _speed: Dictionary = {}
## How far each stretched ScrollBar's list is past its end (less than zero
## before its start), and how fast that's springing back.
var _over: Dictionary = {}
var _over_speed: Dictionary = {}
## How far each list's content is moved for its stretch just now.
var _shift: Dictionary = {}

## The press being watched, and the drag once it's scrolling: the bar it
## moves, the bar's value at the press, the axis (0 across, 1 down).
var _pressed := false
var _press_at := Vector2.ZERO
var _drag_bar: ScrollBar
var _drag_from := 0.0
var _drag_axis := 1
## Turns the pointer's movement into the dragged list's own directions, for
## a list that's turned (the timetable on its side).
var _drag_turn := Transform2D.IDENTITY
## The drag's recent [time (seconds), where the list is (with any stretch)].
var _samples: Array = []
## A press that stopped a moving list: which, and how fast it was going (a
## flick the same way adds to it). The press itself is kept from what's
## under it, as it was only to stop the list.
var _caught_bar: ScrollBar
var _caught_speed := 0.0
var _synthetic := false


func _ready() -> void:
	set_process(false)
	get_tree().node_added.connect(_on_added)
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		_on_added(n)


func _on_added(n: Node) -> void:
	if n is ScrollContainer and not n.has_meta("smooth_scroll"):
		var sc := n as ScrollContainer
		sc.set_meta("smooth_scroll", true)
		sc.gui_input.connect(_on_input.bind(sc))
		# Laying out puts the content back where the bars say: put its
		# stretch back on top.
		sc.sort_children.connect(_on_sorted.bind(sc))
		# Dragging is done here, the same everywhere, so the container's
		# own touch dragging (touch screens only) never starts.
		sc.scroll_deadzone = 1000000


## Whether `sc` can scroll along `axis` (0 across, 1 down) at all: it's
## allowed to (even with its bar hidden) and there's more than fits.
static func can_scroll(sc: ScrollContainer, axis: int) -> bool:
	var mode := sc.horizontal_scroll_mode if axis == 0 else sc.vertical_scroll_mode
	var bar: ScrollBar = sc.get_h_scroll_bar() if axis == 0 else sc.get_v_scroll_bar()
	return mode != ScrollContainer.SCROLL_MODE_DISABLED and bar.max_value - bar.page > bar.min_value


## Keeps `sc` from stretching past its ends: it stops at them instead. For
## a list that draws past its content's edges itself, where a stretch would
## show the seams (the timetable's days).
static func no_stretch(sc: ScrollContainer) -> void:
	sc.set_meta("no_stretch", true)


static func _stretches(bar: ScrollBar) -> bool:
	var sc := bar.get_parent() as ScrollContainer
	return sc != null and not sc.get_meta("no_stretch", false)


static func _most(bar: ScrollBar) -> float:
	return maxf(bar.min_value, bar.max_value - bar.page)


# --- Dragging ----------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if _synthetic:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			# Before the press reaches what's under it, which may set it.
			Gestures.lifts = false
			_drag_bar = null
			_caught_bar = null
			var hovered := get_viewport().gui_get_hovered_control()
			_pressed = not _drags_itself(hovered)
			_press_at = e.position
			if _pressed and _catch(e.position):
				# It only stopped the list: nothing under it is pressed.
				get_viewport().set_input_as_handled()
		elif _drag_bar:
			# The release is the list's, so whatever would clear the claim
			# (the app shell) never sees it: clear it here.
			get_viewport().set_input_as_handled()
			Gestures.claimed = false
			_let_go()
		else:
			if _caught_bar:
				get_viewport().set_input_as_handled()
			_pressed = false
			_caught_bar = null
	elif e is InputEventMouseMotion and _pressed:
		if _drag_bar:
			get_viewport().set_input_as_handled()
			_drag_to(e.position)
		elif not Gestures.claimed and not Gestures.lifts and e.position.distance_to(_press_at) > DRAG_START:
			_try_drag(e.position)


## True for things a drag works on directly (scrollbars, sliders, colour
## pickers, text), which mustn't scroll the list they're in instead.
static func _drags_itself(c: Control) -> bool:
	while c != null:
		if c is ScrollBar or c is Slider or c is ColorPicker or c is LineEdit or c is TextEdit:
			return true
		if c is ScrollContainer:
			return false
		c = c.get_parent() as Control
	return false


## A press on a list that's still carrying on from a flick stops it there,
## as on a phone. True if it caught one going at speed (the press is then
## only for that); a list that's all but stopped just stops.
func _catch(pos: Vector2) -> bool:
	var caught := false
	for bar in _speed.keys():
		if not is_instance_valid(bar):
			continue
		var sc := bar.get_parent() as ScrollContainer
		if sc == null or Gestures.local_drag(sc, pos, Vector2.ZERO).is_empty():
			continue
		var v: float = _speed[bar]
		_stop(bar)
		if absf(v) > MIN_FLICK * 2.0:
			_caught_bar = bar
			_caught_speed = v
			caught = true
	if caught:
		# The app shell doesn't see this press, so it can't clear these.
		Gestures.claimed = false
		Gestures.sideways = false
	return caught


## Starts scrolling the innermost list under the press that can move the
## way the pointer went; with none, leaves the drag to whatever wants it.
func _try_drag(pos: Vector2) -> void:
	var d := pos - _press_at
	var found := _bar_under(_press_at, d)
	if found.is_empty():
		_pressed = false
		return
	var bar: ScrollBar = found["bar"]
	_drag_bar = bar
	_drag_axis = found["axis"]
	_drag_turn = found["turn"]
	# Carry on from where it is (stretched, perhaps, mid-bounce), and from
	# here, so the list doesn't jump by the slop.
	var at := bar.value + float(_over.get(bar, 0.0))
	_stop(bar, true)
	_drag_from = at + float(found["along"])
	_samples.clear()
	# The list has the pointer now: nothing else (a swipe between screens)
	# takes the drag, not even the cancelling move pushed far off below.
	Gestures.claimed = true
	_cancel_press()
	get_viewport().set_input_as_handled()
	_drag_to(pos)


func _drag_to(pos: Vector2) -> void:
	if not is_instance_valid(_drag_bar):
		_drag_bar = null
		return
	var bar := _drag_bar
	var raw := _drag_from - _drag_turn.basis_xform(pos - _press_at)[_drag_axis]
	var edge := clampf(raw, bar.min_value, _most(bar))
	bar.value = edge
	_set_over(bar, _stretch(raw - edge, _room(bar)) if _stretches(bar) else 0.0)
	var now := Time.get_ticks_usec() / 1000000.0
	_samples.append([now, bar.value + float(_over.get(bar, 0.0))])
	while _samples.size() > 2 and now - float(_samples[0][0]) > SAMPLE_TIME:
		_samples.pop_front()


## How far a list stretches for a pull of `p` past its end, out of `room`.
static func _stretch(p: float, room: float) -> float:
	if p == 0.0 or room <= 0.0:
		return 0.0
	return signf(p) * (1.0 - 1.0 / (absf(p) * STRETCH / room + 1.0)) * room


## The size of a bar's list along the bar.
static func _room(bar: ScrollBar) -> float:
	return maxf(bar.page, 1.0)


## Let go: stretched, it springs back; flicked, it carries on and slows.
func _let_go() -> void:
	var bar := _drag_bar
	_drag_bar = null
	_pressed = false
	if not is_instance_valid(bar):
		return
	if _over.has(bar):
		_over_speed[bar] = 0.0
		_keep_moving(bar)
		return
	var v := _flick_speed()
	if bar == _caught_bar and signf(v) == signf(_caught_speed) and absf(v) >= MIN_FLICK:
		v += _caught_speed
	_caught_bar = null
	if absf(v) < MIN_FLICK:
		return
	_speed[bar] = clampf(v, -MAX_SPEED, MAX_SPEED)
	_keep_moving(bar)


## The pointer's speed over its last moves, the way the list went; none if
## it was held still before letting go.
func _flick_speed() -> float:
	if _samples.size() < 2:
		return 0.0
	var now := Time.get_ticks_usec() / 1000000.0
	var last: Array = _samples.back()
	if now - float(last[0]) > 0.08:
		return 0.0
	var first: Array = _samples.front()
	var dt := float(last[0]) - float(first[0])
	if dt < 0.008:
		return 0.0
	return (float(last[1]) - float(first[1])) / dt


## The innermost visible list at `pos` that can still scroll the way a
## drag of `d` pushes it, as {"bar", "axis" (0 across, 1 down, in the list's
## own directions), "along" (the drag along that axis), "turn" (screen to
## list)}, or {} for none. A list that's turned (rotated) is dragged along
## its own axes. One still stretched or bouncing at that end takes it too.
func _bar_under(pos: Vector2, d: Vector2) -> Dictionary:
	var found := {}
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var sc := n as ScrollContainer
		if sc == null or not sc.is_visible_in_tree():
			continue
		var hit := Gestures.local_drag(sc, pos, d)
		if hit.is_empty():
			continue
		var axis: int = hit["axis"]
		var along: float = hit["along"]
		if not can_scroll(sc, axis):
			continue
		var bar: ScrollBar = [sc.get_h_scroll_bar(), sc.get_v_scroll_bar()][axis]
		var most := _most(bar)
		# Dragging up or left shows more further on. A few pixels' slack, as
		# the app shell gives swipes, so a list only just at its end lets go.
		var room_on := (along < 0.0 and bar.value < most - 8.0) or (along > 0.0 and bar.value > bar.min_value + 8.0)
		if room_on or _over.has(bar):
			if found.is_empty() or (found["bar"] as ScrollBar).get_parent().is_ancestor_of(sc):
				found = {"bar": bar, "axis": axis, "along": along, "turn": hit["turn"]}
	return found


## Tells whatever the pointer pressed that the press is over (by moving the
## pointer far away and letting go there), so a drag never also taps.
func _cancel_press() -> void:
	_synthetic = true
	var far := Vector2(-100000, -100000)
	var mm := InputEventMouseMotion.new()
	mm.position = far
	mm.global_position = far
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(mm, true)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = false
	mb.position = far
	mb.global_position = far
	get_viewport().push_input(mb, true)
	_synthetic = false


# --- The wheel and trackpad --------------------------------------------------


## Takes a wheel turn or trackpad swipe before the ScrollContainer does.
func _on_input(e: InputEvent, sc: ScrollContainer) -> void:
	var pan := e as InputEventPanGesture
	if pan:
		_on_pan(pan, sc)
		return
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	var way := 0.0
	var sideways := false
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			way = -1.0
		MOUSE_BUTTON_WHEEL_DOWN:
			way = 1.0
		MOUSE_BUTTON_WHEEL_LEFT:
			way = -1.0
			sideways = true
		MOUSE_BUTTON_WHEEL_RIGHT:
			way = 1.0
			sideways = true
		_:
			return
	# Like the ScrollContainer, the wheel goes sideways with Shift held, or
	# when there's no scrolling down (the timetable's days); and a list
	# resting at its end lets the turn through to whatever it's inside.
	var can_down := can_scroll(sc, 1)
	var can_across := can_scroll(sc, 0)
	if not sideways and ((can_across and mb.shift_pressed) or not can_down):
		sideways = true
	if (sideways and not can_across) or (not sideways and not can_down):
		return
	var bar: ScrollBar = sc.get_h_scroll_bar() if sideways else sc.get_v_scroll_bar()
	var factor: float = mb.factor if mb.factor > 0.0 else 1.0
	var from: float = _target.get(bar, bar.value)
	var to := clampf(from + way * bar.page * NOTCH * factor, bar.min_value, _most(bar))
	var gliding := _target.has(bar)
	# A turn while it's still gliding to its end is kept here, or the
	# ScrollContainer would jump the rest of the way.
	if is_equal_approx(to, from) and not gliding:
		return
	sc.accept_event()
	if not gliding:
		_stop(bar)
		_pos[bar] = bar.value
		_left[bar] = bar.value
	_target[bar] = to
	set_process(true)


## A trackpad swipe moves each way's innermost list that can still go that
## way (so across the timetable's days and down a category at once), as
## far as the ScrollContainer itself would. It's the trackpad's own glide
## after the fingers lift (a Mac's), so nothing is added here.
func _on_pan(pan: InputEventPanGesture, sc: ScrollContainer) -> void:
	var moved := false
	# In the list's own directions, for a turned one (the timetable on its
	# side, its lists all turned together).
	var inv := sc.get_global_transform().affine_inverse()
	var local := Transform2D(inv.x, inv.y, Vector2.ZERO).orthonormalized().basis_xform(pan.delta)
	for axis in 2:
		var d: float = local[axis]
		if d == 0.0:
			continue
		var up: Node = sc
		while up:
			var at := up as ScrollContainer
			if at and at.is_visible_in_tree() and can_scroll(at, axis):
				var bar: ScrollBar = at.get_h_scroll_bar() if axis == 0 else at.get_v_scroll_bar()
				var to := clampf(bar.value + bar.page * d / 8.0, bar.min_value, _most(bar))
				if not is_equal_approx(to, bar.value):
					_stop(bar)
					bar.value = to
					moved = true
					break
			up = up.get_parent()
	if moved:
		sc.accept_event()


# --- Moving ------------------------------------------------------------------

## Starts a bar moving from where it is (a flick, or a spring back).
func _keep_moving(bar: ScrollBar) -> void:
	_pos[bar] = bar.value
	_left[bar] = bar.value
	set_process(true)


func _process(delta: float) -> void:
	var rate := CATCH_UP * (2.0 if Motion.reduced() else 1.0)
	var step := 1.0 - exp(-rate * delta)
	for bar in _pos.keys():
		# Gone, hidden, or moved by something else: that wins. (Its list
		# being hidden, that is: a bar can be hidden itself, like the
		# timetable's, and still move its list.)
		if not is_instance_valid(bar) or not (bar.get_parent() as Control).is_visible_in_tree() or absf(bar.value - _left[bar]) > 0.5:
			_stop(bar)
			continue
		if _target.has(bar):
			_glide(bar, step)
		elif _speed.has(bar):
			_fly(bar, delta)
		elif _over.has(bar):
			_spring(bar, delta)
		else:
			_stop(bar)
	if _pos.is_empty():
		set_process(false)


## A wheel glide: eases on towards where it's going.
func _glide(bar: ScrollBar, step: float) -> void:
	var to: float = _target[bar]
	var at := lerpf(float(_pos[bar]), to, step)
	if absf(to - at) < 0.5:
		at = to
	bar.value = at
	_pos[bar] = at
	_left[bar] = bar.value
	if at == to:
		_stop(bar)


## A flick carrying on: it slows smoothly; at an end it bounces.
func _fly(bar: ScrollBar, delta: float) -> void:
	var v: float = _speed[bar]
	var at: float = float(_pos[bar]) + v * delta
	v *= exp(-DECAY * delta)
	var edge := clampf(at, bar.min_value, _most(bar))
	bar.value = edge
	_pos[bar] = edge
	_left[bar] = bar.value
	if edge != at:
		_speed.erase(bar)
		if Motion.reduced() or not _stretches(bar):
			_stop(bar)
			return
		_set_over(bar, at - edge)
		_over_speed[bar] = clampf(v, -BOUNCE_SPEED, BOUNCE_SPEED)
	elif absf(v) < STOP_SPEED:
		_stop(bar)
	else:
		_speed[bar] = v


## A list past its end springing back (critically damped: no wobble).
func _spring(bar: ScrollBar, delta: float) -> void:
	var x: float = _over[bar]
	var v: float = _over_speed[bar]
	var w := SPRING * (2.0 if Motion.reduced() else 1.0)
	var b := v + w * x
	var fade := exp(-w * delta)
	x = (x + b * delta) * fade
	v = (v - w * b * delta) * fade
	if absf(x) < 0.5 and absf(v) < STOP_SPEED * 2.0:
		_stop(bar)
		return
	_set_over(bar, x)
	_over_speed[bar] = v


## Stops a bar's glide, flick and spring. A stretched list goes straight
## back unless `keep_stretch` (a drag or the trackpad carries on from it).
func _stop(bar: ScrollBar, keep_stretch: bool = false) -> void:
	_target.erase(bar)
	_pos.erase(bar)
	_left.erase(bar)
	_speed.erase(bar)
	_over_speed.erase(bar)
	if not keep_stretch and is_instance_valid(bar):
		_set_over(bar, 0.0)
	elif not is_instance_valid(bar):
		_over.erase(bar)


# --- Stretching past the ends ------------------------------------------------

## Sets how far a bar's list is past its end, and moves its content to show it.
func _set_over(bar: ScrollBar, over: float) -> void:
	if absf(over) < 0.01:
		if not _over.has(bar):
			return
		_over.erase(bar)
	else:
		_over[bar] = over
	var sc := bar.get_parent() as ScrollContainer
	if sc:
		_shift_content(sc)


## The list's content (its one child).
static func _content(sc: ScrollContainer) -> Control:
	for c in sc.get_children():
		if c is Control:
			return c
	return null


## Moves a list's content by its stretch, on top of where the bars put it.
func _shift_content(sc: ScrollContainer) -> void:
	var c := _content(sc)
	if c == null:
		return
	var want := -Vector2(float(_over.get(sc.get_h_scroll_bar(), 0.0)), float(_over.get(sc.get_v_scroll_bar(), 0.0))).round()
	var had: Vector2 = _shift.get(c, Vector2.ZERO)
	if want == had:
		return
	c.position += want - had
	if want == Vector2.ZERO:
		_shift.erase(c)
	else:
		_shift[c] = want


func _on_sorted(sc: ScrollContainer) -> void:
	var c := _content(sc)
	if c and _shift.has(c):
		# Laid out afresh, without the stretch.
		_shift[c] = Vector2.ZERO
		_shift_content(sc)
