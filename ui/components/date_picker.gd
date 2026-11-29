class_name DatePicker
extends RefCounted
## The app's one date picker, a popup: the month's name between arrows to
## step through months, the days of the week, then the month's days in a
## grid (today ringed, the picked day filled in green, days before the
## earliest allowed faded and not pressable). The grid is always six weeks
## tall, so the popup never changes height between months: the days either
## side of the month fill it, faded (tapping one goes to its month). With a
## time, an hour and a minute (in 5-minute steps) to nudge up and down sit
## above Done; with `deletable`, a red bin sits left of Done (closing with
## DELETE). The cross closes it without a change. Used for deadlines, an
## activity's day and when a repeat ends.

const CELL := 40
## Weeks in the grid, whatever the month (the most a month can touch).
const WEEKS := 6
## What the popup closes with when the bin is pressed.
const DELETE := -1
const MINUTE_STEP := 5


## Picks a local day (Stats.local_day). Closes with the day, or null.
## Days before `earliest` (-1 for none) can't be picked.
static func pick_day(title: String, day: int, earliest: int = -1) -> Modal:
	var m := Modal.open(400)
	var state := {"day": day, "month": Stats.month_start(day)}
	_build(m, title, state, earliest, false, false)
	return m


## Picks a moment, a date and a time (unix). Closes with it, or null, or
## DELETE when `deletable` and the bin is pressed.
## Moments before `earliest_unix` can't be picked (0 for none).
static func pick_moment(title: String, unix: int, earliest_unix: int = 0, deletable: bool = false) -> Modal:
	var m := Modal.open(400)
	var bias := App.tz_bias()
	var local := Time.get_datetime_dict_from_unix_time(unix + bias * 60)
	var day := Stats.local_day(unix, bias)
	var minutes := int(local["hour"]) * 60 + int(local["minute"])
	minutes = mini(roundi(minutes / float(MINUTE_STEP)) * MINUTE_STEP, 24 * 60 - MINUTE_STEP)
	var state := {"day": day, "month": Stats.month_start(day), "minutes": minutes, "earliest_unix": earliest_unix}
	var earliest := Stats.local_day(earliest_unix, bias) if earliest_unix > 0 else -1
	_build(m, title, state, earliest, true, deletable)
	return m


## The unix time of `minutes` past midnight on local `day`.
static func moment(day: int, minutes: int) -> int:
	return day * Stats.SECONDS_PER_DAY + minutes * 60 - App.tz_bias() * 60


static func _build(m: Modal, title: String, state: Dictionary, earliest: int, with_time: bool, deletable: bool) -> void:
	m.header.add_child(m.heading_row(title))
	# Month name between its arrows.
	var nav := UI.hbox(6)
	var back := UI.ghost_button("back", Text.t("date_picker.earlier"), Callable(), UI.INK, 40, 20)
	var month_name := UI.label("", 19, UI.INK, true, 600)
	month_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	month_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var on := UI.ghost_button("forward", Text.t("date_picker.later"), Callable(), UI.INK, 40, 20)
	nav.add_child(back)
	nav.add_child(month_name)
	nav.add_child(on)
	m.body.add_child(nav)
	var heads := GridContainer.new()
	heads.columns = 7
	heads.add_theme_constant_override("h_separation", 4)
	for name in Text.list("dates.days_short"):
		var l := UI.label(name.left(1), 12, UI.INK_FAINT, false, 800)
		l.custom_minimum_size = Vector2(CELL, 18)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heads.add_child(l)
	m.body.add_child(heads)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	m.body.add_child(grid)

	# (Lambdas keep what a variable held when they were made, so the parts
	# made further down are reached through `state`.)
	var refresh := func() -> void:
		var first: int = state["month"]
		var d := Stats.day_date(first)
		month_name.text = "%s %d" % [Text.list("dates.months_long")[int(d["month"]) - 1], int(d["year"])]
		back.disabled = earliest >= 0 and first <= Stats.month_start(earliest)
		for c in grid.get_children():
			grid.remove_child(c)
			c.queue_free()
		var next_month := Stats.date_day(int(d["year"]), int(d["month"]) + 1, 1)
		var start := first - Stats.weekday(first)
		for day in range(start, start + WEEKS * 7):
			grid.add_child(_day_button(day, state, earliest, day < first or day >= next_month))
		if with_time and state.has("done"):
			var mins: int = state["minutes"]
			state["hour_label"].text = "%02d" % floori(mins / 60.0)
			state["minute_label"].text = "%02d" % (mins % 60)
			var when := moment(state["day"], mins)
			var too_soon := int(state["earliest_unix"]) > 0 and when <= int(state["earliest_unix"])
			state["done"].disabled = too_soon
			state["time_label"].add_theme_color_override("font_color", UI.DANGER if too_soon else UI.INK_SOFT)
			state["time_label"].text = Text.t("date_picker.too_soon") if too_soon else Text.t("date_picker.time")
	state["refresh"] = refresh
	back.pressed.connect(func():
		state["month"] = Stats.period_before(state["month"], "month")
		refresh.call())
	on.pressed.connect(func():
		state["month"] = Stats.period_next(state["month"], "month")
		refresh.call())

	# Along the bottom (never scrolled away): the time, then the bin and Done.
	if with_time:
		var row := UI.hbox(8)
		var time_label := UI.label(Text.t("date_picker.time"), 16, UI.INK_SOFT, false, 800)
		state["time_label"] = time_label
		time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(time_label)
		var hours := _stepper(func(step: int):
			state["minutes"] = posmod(int(state["minutes"]) + step * 60, 24 * 60)
			refresh.call(), Text.t("date_picker.hour"))
		state["hour_label"] = hours.get_meta("value")
		row.add_child(hours)
		var colon := UI.label(":", 22, UI.INK, true, 600)
		colon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(colon)
		var mins := _stepper(func(step: int):
			state["minutes"] = posmod(int(state["minutes"]) + step * MINUTE_STEP, 24 * 60)
			refresh.call(), Text.t("date_picker.minute"))
		state["minute_label"] = mins.get_meta("value")
		row.add_child(mins)
		m.footer.add_child(UI.divider())
		m.footer.add_child(row)
	var buttons := UI.hbox(10)
	if deletable:
		buttons.add_child(UI.round_button("bin", Text.t("date_picker.delete"), m.close.bind(DELETE), UI.DANGER, UI.ON_COLOUR, 50))
	var done := UI.button(Text.t("common.done"), func():
		m.close(moment(state["day"], state["minutes"]) if with_time else state["day"]), "accent")
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state["done"] = done
	buttons.add_child(done)
	m.footer.add_child(buttons)
	refresh.call()


## One day in the grid: a circle with its number (faded when `outside`
## the month on show; tapping it goes to its month).
static func _day_button(day: int, state: Dictionary, earliest: int, outside: bool = false) -> Button:
	var b := Button.new()
	b.text = str(int(Stats.day_date(day)["day"]))
	b.custom_minimum_size = Vector2(CELL, CELL)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	var picked: bool = day == int(state["day"])
	var today := day == App.today()
	UI.style_button(b, UI.ACCENT if picked else Color.TRANSPARENT, UI.ON_ACCENT if picked else (UI.INK_FAINT if outside else UI.INK), 999)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := b.get_theme_stylebox(s) as StyleBoxFlat
		sb.set_content_margin_all(0)
		if not picked and s != "normal" and s != "disabled":
			sb.bg_color = UI.ACCENT_SOFT
		if today and not picked:
			sb.set_border_width_all(2)
			sb.border_color = UI.ACCENT
	b.add_theme_font_size_override("font_size", 15)
	b.disabled = earliest >= 0 and day < earliest
	b.add_theme_color_override("font_disabled_color", Color(UI.INK_FAINT, 0.45))
	b.accessibility_name = Stats.format_day(day)
	b.pressed.connect(func():
		state["day"] = day
		if outside:
			state["month"] = Stats.month_start(day)
		state["refresh"].call())
	return b


## A number with a small arrow above it and below it, to nudge it.
static func _stepper(step: Callable, what: String) -> VBoxContainer:
	var col := UI.vbox(0)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var up := UI.ghost_button("sort_up", Text.t("date_picker.more", {"what": what}), step.bind(1), UI.INK_SOFT, 36, 18)
	var value := UI.label("00", 24, UI.INK, true, 600)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var down := UI.ghost_button("sort_down", Text.t("date_picker.less", {"what": what}), step.bind(-1), UI.INK_SOFT, 36, 18)
	col.add_child(up)
	col.add_child(value)
	col.add_child(down)
	col.set_meta("value", value)
	return col
