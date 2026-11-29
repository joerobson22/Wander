class_name NavArrow
extends Control
## A small chunky pill at the edge of the screen with a thick chevron in it,
## pointing to the screen that way (computers only: phones swipe). Narrow
## across the edge and a little longer along it. It is a real app button
## (UI.style_button in the paper colour): it shades under the pointer and
## sinks onto its edge when pressed, chevron and all, like every other
## button. A click goes there. The app shell puts one on each side that
## leads somewhere, and shows them once you've arrived on a screen.

signal pressed(dir: Vector2i)

## The pill: this long along the edge and this deep into the screen.
const PILL := Vector2(52.0, 30.0)
## The chevron inside it: its span along the edge, how far it points, and
## its stroke.
const LONG := 18.0
const DEEP := 8.0
const STROKE := 4.5
## The tappable area: this long along the edge, and this deep into the screen.
const HIT := Vector2(64.0, 48.0)
## Gap between the screen's edge and the pill.
const EDGE := 10.0
## Room a screen keeps clear along an edge that has an arrow.
const ROOM := EDGE + PILL.y + 10.0

var dir := Vector2i.ZERO
## Whether it is showing, or on its way to.
var _shown := false
## The button: the whole tappable area, drawing just the pill inside it.
var _button := Button.new()
## One line with round ends and a round bend, so it stays evenly see-through.
var _line := Line2D.new()


func _init(direction: Vector2i) -> void:
	dir = direction
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	size = HIT if dir.y != 0 else Vector2(HIT.y, HIT.x)
	_button.size = size
	_button.focus_mode = Control.FOCUS_NONE
	_button.mouse_default_cursor_shape = Cursor.HOVER
	_button.accessibility_name = Text.t({Vector2i.LEFT: "nav.left", Vector2i.RIGHT: "nav.right", Vector2i.UP: "nav.up", Vector2i.DOWN: "nav.down"}.get(dir, "nav.left"))
	_button.pressed.connect(func(): pressed.emit(dir))
	add_child(_button)
	_line.width = STROKE
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_line.antialiased = true
	add_child(_line)
	refresh()


## Pins it to its edge of a screen of `area`, `insets` in from the notch etc.
func dock(area: Vector2, insets: Dictionary) -> void:
	match dir:
		Vector2i.LEFT:
			position = Vector2(insets["left"], (area.y - size.y) * 0.5)
		Vector2i.RIGHT:
			position = Vector2(area.x - size.x - insets["right"], (area.y - size.y) * 0.5)
		Vector2i.UP:
			position = Vector2((area.x - size.x) * 0.5, insets["top"])
		Vector2i.DOWN:
			position = Vector2((area.x - size.x) * 0.5, area.y - size.y - insets["bottom"])


## Fades in (or out). Hidden ones can't be clicked.
func appear(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	visible = visible or on
	_button.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


## Fades a step towards showing or not each frame (quicker going), so a
## change of mind halfway carries on from where it is. The chevron sinks
## with the button while it's held down.
func _process(delta: float) -> void:
	var step := delta / maxf(Motion.time(Motion.FAST), 0.001)
	modulate.a = move_toward(modulate.a, 1.0 if _shown else 0.0, step * (1.0 if _shown else 1.6))
	if not _shown and modulate.a <= 0.0:
		visible = false
	_line.position.y = UI.DEPTH if down() else 0.0


## Whether it's held down (sunk onto its edge).
func down() -> bool:
	var mode := _button.get_draw_mode()
	return mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED


## Restyles it in the current colours: the app's paper button, drawn as the
## pill inside the tappable area, with the chevron in its middle.
func refresh() -> void:
	var styles := UI.button_styles(UI.SURFACE, int(minf(PILL.x, PILL.y) * 0.5))
	var pill := _pill_rect()
	for state in styles:
		var sb := styles[state] as StyleBoxFlat
		# Pull each edge in from the tappable area to the pill (keeping the
		# press's DEPTH shift on top and bottom).
		sb.expand_margin_left = -pill.position.x
		sb.expand_margin_right = -(size.x - pill.end.x)
		sb.expand_margin_top += -pill.position.y
		sb.expand_margin_bottom += -(size.y - pill.end.y)
		_button.add_theme_stylebox_override(state, sb)
	var d := Vector2(dir)
	var across := Vector2(-d.y, d.x)
	var tip := pill.get_center() + d * DEEP * 0.5
	var back := tip - d * DEEP
	_line.points = PackedVector2Array([back + across * LONG * 0.5, tip, back - across * LONG * 0.5])
	_line.default_color = UI.INK


## The pill, inside the tappable area: against the screen's edge side.
func _pill_rect() -> Rect2:
	var along_x := dir.y != 0
	var pill_size := PILL if along_x else Vector2(PILL.y, PILL.x)
	var pos := (size - pill_size) * 0.5
	match dir:
		Vector2i.LEFT:
			pos.x = EDGE
		Vector2i.RIGHT:
			pos.x = size.x - pill_size.x - EDGE
		Vector2i.UP:
			pos.y = EDGE
		Vector2i.DOWN:
			pos.y = size.y - pill_size.y - EDGE - UI.DEPTH
	return Rect2(pos, pill_size)
