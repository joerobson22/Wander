class_name ActivityChip
extends Control
## One activity on one day of the timetable: its name on a rounded chip.
## One that's for a project is washed in the project's colour, with a
## stripe of it down the left edge; with a
## target its bar along the bottom fills in that colour as you focus on the
## project that day, and once the target's met (or it's ticked off by hand)
## the whole chip turns green with a tick on its corner. One for a project
## with no target shows the day's focus on the project instead ("45m").
## One that isn't for a project is plain paper. Names wrap onto a second
## line when the chip is tall enough. Tap it to edit it.
## fill_to() animates the bar to where it now is (see the timetable's
## visits), going green with confetti when it gets there; complete() plays
## the same for one just ticked off by hand.

signal tapped

## Tall enough for two lines (narrow columns), or one (wide columns).
const HEIGHT := 44
const SHORT := 32
const RADIUS := 10
const BAR := 4

var activity: ActivityData
var day := 0
## 0..1 of the bar shown (animates).
var shown := 0.0
var _colour := Color.TRANSPARENT
var _done := false
var _target := 0
var _seconds := 0
## 0..1 how green it has gone (animates on reaching the target).
var _green := 0.0
var _hover := 0.0


func _init(a: ActivityData, on_day: int, progress: Dictionary, colour: Color) -> void:
	activity = a
	day = on_day
	_colour = colour
	_target = int(progress["target"])
	_seconds = int(progress["seconds"])
	_done = bool(progress["done"])
	shown = float(progress["fraction"])
	_green = 1.0 if _done else 0.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	accessibility_name = a.name
	var press := Press.attach(self)
	press.tapped.connect(func(): tapped.emit())
	mouse_entered.connect(func(): Motion.method(self, "hover", _set_hover, _hover, 1.0, Motion.FAST))
	mouse_exited.connect(func(): Motion.method(self, "hover", _set_hover, _hover, 0.0, Motion.FAST))


## Whether it has a bar to fill (a project, with a target).
func has_bar() -> bool:
	return activity.project_id != "" and _target > 0


## Animates the bar from `from` to where it is now; reaching the target
## turns it green under a burst of confetti. Returns the tween, or null if
## there's nothing to show.
func fill_to(from: float, delay: float = 0.0) -> Tween:
	var to := shown
	if not has_bar() or to <= from + 0.001:
		return null
	var was_done := _done
	shown = from
	_green = 1.0 if from >= 0.999 else 0.0
	queue_redraw()
	var t := Motion.tween(self, "fill")
	t.tween_interval(maxf(delay, 0.0))
	t.tween_method(_set_shown, from, to, Motion.time(0.7 + 0.5 * (to - from))).set_ease(Tween.EASE_IN_OUT)
	if was_done and from < 0.999:
		t.tween_callback(_burst)
		t.tween_method(_set_green, 0.0, 1.0, Motion.time(0.3))
	return t


## Plays it being ticked off by hand (Done in its popup), as reaching a
## target does but quicker: its bar (if it has one) runs up from `from` to
## full, then it goes green under a burst of confetti.
func complete(from: float) -> Tween:
	_done = true
	_green = 0.0
	var t := Motion.tween(self, "fill")
	if has_bar() and from < 0.999:
		shown = from
		t.tween_method(_set_shown, from, 1.0, Motion.time(0.3)).set_ease(Tween.EASE_OUT)
	queue_redraw()
	t.tween_callback(_burst)
	t.tween_method(_set_green, 0.0, 1.0, Motion.time(0.3))
	return t


func _burst() -> void:
	Audio.play("project_complete")
	Confetti.burst(self, get_global_transform() * Vector2(size.x * 0.5, size.y * 0.5), size.x * 1.6, 26)
	Motion.pop(self, 0.08)


func _set_shown(v: float) -> void:
	shown = v
	queue_redraw()


func _set_green(v: float) -> void:
	_green = v
	queue_redraw()


func _set_hover(v: float) -> void:
	_hover = v
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_accept"):
		accept_event()
		tapped.emit()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var project := activity.project_id != ""
	var paper := UI.SURFACE
	var fill := paper.lerp(_colour, 0.2) if project else paper
	fill = fill.lerp(UI.SUCCESS, _green)
	if _hover > 0.0:
		fill = fill.darkened(0.05 * _hover) if not UI.dark else fill.lightened(0.06 * _hover)
	var sb := UI.box(fill, Color.TRANSPARENT, RADIUS)
	if not project:
		sb.set_border_width_all(1)
		sb.border_color = UI.LINE
	draw_style_box(sb, r)
	var green := _green > 0.5
	var ink := UI.INK.lerp(UI.ON_COLOUR, _green)
	# A project's colour runs down the chip's left edge.
	if project and _green < 1.0:
		var stripe := UI.box(Color(_colour, 1.0 - _green), Color.TRANSPARENT, RADIUS)
		stripe.corner_radius_top_right = 0
		stripe.corner_radius_bottom_right = 0
		draw_style_box(stripe, Rect2(0.0, 0.0, 4.0, size.y))
	var bar := has_bar() and not green
	var x := 9.0 if project else 8.0
	var right := size.x - 6.0
	var font := UI.font(false, 800)
	var fs := 12
	var line_h := 13.0
	# Right: the time worked with no target.
	var tail := ""
	if project and _target == 0 and _seconds >= 60:
		tail = Stats.format_short(_seconds)
	# Up to two lines when there's height for them.
	var room := size.y - (BAR + 8.0 if bar else 6.0)
	var lines := _wrap(activity.name, font, fs, right - x, 2 if room >= line_h * 2.0 + 2.0 else 1)
	if tail != "" and lines.size() == 1:
		var tw := font.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		if right - tw - x > 30.0:
			lines = _wrap(activity.name, font, fs, right - x - tw - 5.0, 1)
			var tail_y := (room - line_h) * 0.5 + 3.0 + fs * 0.9
			draw_string(font, Vector2(right - tw, tail_y), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(ink, 0.7))
	elif tail != "" and lines.size() > 1:
		lines = [lines[0], tail]
	var top := (room - line_h * lines.size()) * 0.5 + 3.0
	for i in lines.size():
		var faded := tail != "" and i == 1
		draw_string(font, Vector2(x, top + line_h * i + fs * 0.9), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11 if faded else fs, Color(ink, 0.7) if faded else ink)
	# Done: a tick on its top right corner, clear of the name.
	if _green > 0.0:
		var at := Vector2(size.x - 3.0, 3.0)
		var a := clampf(_green * 2.0 - 1.0, 0.0, 1.0)
		draw_circle(at, 8.5, Color(UI.SURFACE, a))
		draw_circle(at, 8.5, Color(UI.SUCCESS, a), false, 1.5, true)
		var tick := Icons.texture("check", 11, Color(UI.SUCCESS, a), 3.2)
		draw_texture(tick, at - Vector2(5.5, 5.5))
	# The bar along the bottom.
	if bar:
		var track := Rect2(x, size.y - BAR - 6.0, size.x - x - 7.0, BAR)
		draw_style_box(UI.box(Color(UI.INK, 0.1), Color.TRANSPARENT, 99), track)
		var w := track.size.x * clampf(shown, 0.0, 1.0)
		if w >= 1.0:
			var bar_colour := _colour.lerp(UI.SUCCESS, clampf((shown - 0.98) * 50.0, 0.0, 1.0))
			draw_style_box(UI.box(bar_colour, Color.TRANSPARENT, 99), Rect2(track.position, Vector2(maxf(w, BAR), BAR)))


## `text` in at most `most` lines of `width`, word by word; whatever
## doesn't fit goes on the last line, cut short with "…".
static func _wrap(text: String, font: Font, fs: int, width: float, most: int) -> Array:
	var lines: Array = []
	var line := ""
	for word in text.split(" ", false):
		var tried := word if line == "" else line + " " + word
		if line == "" or font.get_string_size(tried, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width or lines.size() == most - 1:
			line = tried
		else:
			lines.append(line)
			line = word
	if line != "":
		lines.append(line)
	return lines.map(func(l): return _fit(l, font, fs, width))


## `text` cut short with "…" to fit `width`.
static func _fit(text: String, font: Font, fs: int, width: float) -> String:
	if width <= 8.0:
		return ""
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		cut = cut.left(cut.length() - 1)
	return cut.strip_edges() + "…"
