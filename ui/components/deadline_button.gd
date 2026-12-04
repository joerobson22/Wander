class_name DeadlineButton
extends Button
## An ongoing project's deadline corner, where a completed one has its
## grade: a flag in a circle until it has a deadline, then a badge with the
## time left ("12d", "7h", "45m"), green with over a week to go, amber with
## two days to a week and red under two, and the due date and time muted
## underneath. Either sets the deadline (edit()). Once a deadline passes it
## goes back to the flag, and a new one can be set.

## As tall as the grade corner, so ongoing and completed rows line up.
const SIZE := 42.0
const PILL_HEIGHT := 25
## On the Projects screen it's always one width (wide_width(): the badge
## and the longest date it could show; or just the badge on a phone), so the
## buttons beside it line up from panel to panel; the empty circle sits at
## its right.
const COMPACT_WIDTH := 56.0
static var _wide := 0.0

var project_id := ""
var _shade := 0.0
var _pill: PanelContainer
var _pill_text: Label
var _when: Label
var _due := 0
var _col: VBoxContainer
var _fixed := 0.0
## The empty circle's size: a little smaller on a phone's Projects screen,
## like the category button beside it.
var _circle := SIZE


## `compact` leaves the due date out (just the badge); `fixed` keeps it one
## width (WIDE_WIDTH, or COMPACT_WIDTH when compact).
func _init(p: ProjectData, compact: bool = false, fixed: bool = false) -> void:
	project_id = p.id
	if fixed:
		_fixed = COMPACT_WIDTH if compact else wide_width()
	if compact:
		_circle = CategoryButton.PHONE_SIZE
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Cursor.HOVER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_due = Timetable.deadline(p, App.now())
	if _due == 0:
		custom_minimum_size = Vector2(maxf(SIZE, _fixed), SIZE)
		accessibility_name = Text.t("deadline.add")
	else:
		var col := UI.vbox(2)
		_col = col
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pill = PanelContainer.new()
		_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
		_pill.custom_minimum_size.y = PILL_HEIGHT
		_pill_text = UI.label("", 14, UI.ON_COLOUR, false, 800)
		_pill_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_pill_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var row := UI.hbox(4)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UI.icon_rect("flag", 13, UI.ON_COLOUR))
		row.add_child(_pill_text)
		_pill.add_child(row)
		col.add_child(_pill)
		_when = UI.label(when_text(_due), 11, UI.INK_FAINT, false, 700)
		_when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_when.size_flags_horizontal = Control.SIZE_SHRINK_END
		_when.visible = not compact
		col.add_child(_when)
		add_child(col)
		UI.ignore_mouse(col)
		_refresh()
		# As wide as the date under the badge (a Button sizes to its own
		# text, so the width is set by hand).
		_fit_col()
		col.minimum_size_changed.connect(_fit_col)
		# The time left keeps counting down while it's on screen.
		var timer := Timer.new()
		timer.wait_time = 30.0
		timer.autostart = true
		timer.timeout.connect(_refresh)
		add_child(timer)
	mouse_entered.connect(_shade_to.bind(1.0))
	mouse_exited.connect(_shade_to.bind(0.0))
	pressed.connect(func(): edit(project_id))


func _fit_col() -> void:
	custom_minimum_size = Vector2(maxf(maxf(SIZE, _fixed), _col.get_combined_minimum_size().x), SIZE)


## As wide as the widest due date ("Wed 30 Sep, 23:59" in any weekday and
## month), worked out once.
static func wide_width() -> float:
	if _wide == 0.0:
		var font := UI.font(false, 700)
		var widest := 0.0
		for day in Text.list("dates.days_short"):
			for month in Text.list("dates.months"):
				var t := Text.t("deadline.when", {"weekday": day, "day": 30, "month": month, "time": "00:00"})
				widest = maxf(widest, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
		_wide = ceilf(widest) + 2.0
	return _wide


## The badge's colour for a deadline `seconds_left` away.
static func colour_for(seconds_left: int) -> Color:
	match Timetable.urgency(seconds_left):
		"calm":
			return UI.SUCCESS
		"soon":
			return UI.SERIES[1]
		_:
			return UI.DANGER


## "Tue 5 May, 09:30": when a deadline is due, local time.
static func when_text(unix: int) -> String:
	var bias := App.tz_bias()
	var d := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	var day := Stats.local_day(unix, bias)
	return Text.t("deadline.when", {"weekday": Text.list("dates.days_short")[Stats.weekday(day)], "day": d["day"],
		"month": Text.list("dates.months")[int(d["month"]) - 1], "time": "%02d:%02d" % [d["hour"], d["minute"]]})


## Sets or moves project `id`'s deadline with the date picker (from the
## Projects screen or the timetable, so both work the same). A new one
## starts a week from now at 9am; one already set can be taken away (the
## picker's bin).
static func edit(id: String) -> void:
	var p := App.state.project(id)
	if p == null or p.is_complete():
		return
	var now := App.now()
	var due := Timetable.deadline(p, now)
	var start := due if due > 0 else DatePicker.moment(App.today() + 7, 9 * 60)
	var m := DatePicker.pick_moment(Text.t("deadline.title", {"project": p.name}), start, now, due > 0)
	var got = await m.closed
	if got == null:
		return
	if int(got) == DatePicker.DELETE:
		App.remove_deadline(id)
		Toast.show_text(Text.t("deadline.removed", {"project": p.name}), "flag")
	else:
		App.set_deadline(id, int(got))
		Toast.show_text(Text.t("deadline.set_toast", {"project": p.name, "when": when_text(int(got))}), "flag")


func _refresh() -> void:
	if _pill == null:
		return
	var left := _due - App.now()
	if left <= 0:
		# Passed while showing: the screen redraws without it.
		App.state_changed.emit()
		return
	_pill_text.text = Timetable.left_text(left)
	var sb := UI.box(colour_for(left), Color.TRANSPARENT, 999)
	sb.content_margin_left = 9
	sb.content_margin_right = 10
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	_pill.add_theme_stylebox_override("panel", sb)
	accessibility_name = Text.t("deadline.change", {"left": _pill_text.text, "when": _when.text})


func _shade_to(v: float) -> void:
	Motion.method(self, "shade", func(x: float):
		_shade = x
		queue_redraw()
		if _pill:
			_pill.modulate = Color(1, 1, 1).darkened(0.12 * x), _shade, v, Motion.FAST)


func _draw() -> void:
	if _due > 0:
		return
	var c := Vector2(size.x - _circle * 0.5, size.y * 0.5)
	var r := _circle * 0.5 - 1.5
	draw_circle(c, r, UI.SURFACE_SOFT.lerp(UI.ACCENT_SOFT, _shade), true, -1.0, true)
	draw_arc(c, r, 0, TAU, 40, UI.LINE.lerp(UI.ACCENT, _shade), 2.0, true)
	var px := int(r * 0.95)
	draw_texture(Icons.texture("flag", px, UI.INK_SOFT), c - Vector2(px, px) * 0.5, Color(1, 1, 1, 1.0 - _shade))
	draw_texture(Icons.texture("flag", px, UI.ACCENT), c - Vector2(px, px) * 0.5, Color(1, 1, 1, _shade))
