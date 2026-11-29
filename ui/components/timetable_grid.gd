class_name TimetableGrid
extends Control
## The timetable itself: days as columns, scrolling sideways from the week
## you made your account to a year ahead, and categories as bands down the
## side. Each category's name runs up its strong-coloured tab on the left,
## which stays put while the days scroll; its band is a muted wash of the
## colour. Above the bands, each day's name and date (today ringed in
## green, a special day's name in its colour), then any deadlines as
## banners in their project's colour. Days are grouped into weeks by an
## outline; days gone by are greyed out; a special day has an outline in its
## colour, and a run of them (Christmas, Easter) shares one wide outline
## with its name once; a deadline washes its day in its project's colour.
## Everything scrolling is cut to the card's rounded inside, even while the
## timetable turns on its side (a plain clip only cuts square to the screen).
## A category is as tall as its busiest day from today on needs (past days
## never count), up to half the room, taking it from quieter categories;
## past that its band scrolls up and down. Under the bands, "Add category".
## Chips are only made for the days near what's on show, and remade as it
## scrolls, so a year of days stays quick.

signal chip_tapped(chip: ActivityChip)
signal category_tapped(category_id: String)
signal add_category
signal deadline_tapped(project_id: String)

const LABEL_W := 34.0
const HEAD_H := 48.0
const LANE_ROW := 26.0
const CHIP_GAP := 6.0
## Columns at least this wide get one-line chips (names fit across).
const WIDE_COLUMN := 104.0
const BAND_PAD := 6.0
const BAND_GAP := 4.0
const WEEK_GAP := 10.0
const ADD_H := 34.0
const CELL_PAD := 4.0
## Chips are made this many days either side of what's on show.
const BUFFER := 7

## How many days fill the width (animates between 4 and 7 on phones).
var visible_days := 7.0:
	set(v):
		var keep := first_shown()
		visible_days = v
		_relayout(keep)

var _state: GameState
var _today := 0
var _now := 0
var _bias := 0
var _first := 0
var _last := 0
var _col := 80.0
var _chip_h := float(ActivityChip.HEIGHT)
var _pitch := _chip_h + CHIP_GAP
var _pad := BAND_PAD
## The day at the left edge, kept as a day (not pixels) so it stays put
## when the columns change width.
var _anchor := -1
var _laying_out := false
## The gap between chips (tighter when room is short).
var _gap := CHIP_GAP
## False hides "Add category" (on its side, where height is short).
var show_add := true:
	set(v):
		show_add = v
		if _built:
			_add.visible = v and _state.timetable.categories.size() < TimetableData.MAX_CATEGORIES
			_relayout(first_shown())
## Per category (in order): its band's ScrollContainer, its body, and how
## many rows its fullest day (any day) has.
var _bands: Array[ScrollContainer] = []
var _bodies: Array[Control] = []
var _rows_all: Array[int] = []
var _rows_ahead: Array[int] = []
var _band_y: Array[float] = []
var _band_h: Array[float] = []
var _tabs: Array[Control] = []
var _lane_rows := 0
var _scroll: ScrollContainer
var _strip: Control
var _overlay: Control
var _lane: Control
var _corner: Control
var _add: Button
var _window := Vector2i(1, 0)
var _chips: Array[ActivityChip] = []
var _special := {}
## Runs of days in a row that are the same special day, in order
## (Timetable.special_runs).
var _runs: Array[Dictionary] = []
var _deadline_days := {}
var _built := false
## The day to show first once the grid has a size (show_day() before then).
var _pending := -1
## How round the card's inside corners are, so what scrolls is cut to match.
var corner_radius := 12.0:
	set(v):
		if v != corner_radius:
			corner_radius = v
			if _built:
				_scroll.queue_redraw()


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS


## Fills the grid from `state` as of `now` (unix; `today` its local day).
func fill(state: GameState, today: int, now: int, bias: int) -> void:
	_state = state
	_today = today
	_now = now
	_bias = bias
	var created := Stats.local_day(int(state.profile.get("created_unix", now)), bias)
	if created <= 0 or created > today:
		created = today
	_first = Stats.week_start(created)
	_last = Stats.week_start(today + Timetable.AHEAD) + 6
	_special.clear()
	for d in range(_first, _last + 1):
		var found := Timetable.special_days(d, Content.holidays, str(state.profile.get("dob", "")))
		if not found.is_empty():
			_special[d] = found
	_runs = Timetable.special_runs(_special)
	_deadline_days.clear()
	for p in state.projects:
		for unix in p.deadlines:
			var d := Stats.local_day(unix, bias)
			if not _deadline_days.has(d):
				_deadline_days[d] = []
			_deadline_days[d].append({"project": p, "unix": unix, "past": unix <= now})
	for d in _deadline_days:
		_deadline_days[d].sort_custom(func(x, y): return x["unix"] < y["unix"])
	var ahead := Timetable.deadline_rows(state, today, bias)
	_lane_rows = maxi(ahead, 1 if not _deadline_days.is_empty() else 0)
	_rows_ahead.clear()
	_rows_all.clear()
	for c in state.timetable.categories:
		_rows_ahead.append(maxi(1, Timetable.rows_wanted(state.timetable, c.id, today)))
		_rows_all.append(maxi(1, _most_rows(c.id)))
	_build()
	_built = true
	_relayout(today)


## The day at the left edge of what's on show.
func first_shown() -> int:
	if _pending >= 0:
		return _pending
	if not _built or _anchor < 0:
		return _today
	return _anchor


## Scrolls so `day` is the first whole column, gliding unless `instant`.
func show_day(day: int, instant: bool = true) -> void:
	if not _built or _scroll.size.x <= 0.0:
		_pending = day
		return
	_pending = -1
	_anchor = clampi(day, _first, _last)
	var x := int(maxf(0.0, _x(day) - WEEK_GAP * 0.5))
	if instant:
		_scroll.scroll_horizontal = x
	else:
		Motion.to(_scroll, "scroll_horizontal", x, Motion.SLOW)


## Every chip made just now (the days near what's on show).
func chips() -> Array[ActivityChip]:
	return _chips


## Whether a day's column is (at least partly) on show.
func day_on_show(day: int) -> bool:
	var left := float(_scroll.scroll_horizontal)
	return _x(day) + _col > left and _x(day) < left + _scroll.size.x


func _most_rows(category_id: String) -> int:
	var counts := {}
	var most := 0
	for a in _state.timetable.activities:
		if a.category_id != category_id:
			continue
		var to := _last if a.until_day == 0 else mini(a.until_day, _last)
		if not a.repeats():
			to = a.day
		for d in range(maxi(a.day, _first), to + 1):
			if a.occurs_on(d):
				counts[d] = int(counts.get(d, 0)) + 1
				most = maxi(most, counts[d])
	return most


# --- Building --------------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_bands.clear()
	_bodies.clear()
	_tabs.clear()
	_chips.clear()
	_window = Vector2i(1, 0)

	_corner = Control.new()
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner.draw.connect(_draw_corner)
	add_child(_corner)

	_scroll = UI.scroll_area(true)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	# Its own drawing (the rounded mask) is what its contents show through.
	_scroll.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_scroll.draw.connect(_draw_mask)
	_scroll.get_h_scroll_bar().value_changed.connect(func(_v): _on_scrolled())
	add_child(_scroll)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	_strip.draw.connect(_draw_strip)
	_scroll.add_child(_strip)
	_lane = Control.new()
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_lane)
	var cats := _state.timetable.categories
	for i in cats.size():
		var band := UI.scroll_area()
		band.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		band.size_flags_vertical = 0
		band.mouse_filter = Control.MOUSE_FILTER_PASS
		_strip.add_child(band)
		var body := Control.new()
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		band.add_child(body)
		_bands.append(band)
		_bodies.append(body)
		var tab := _CategoryTab.new(cats[i])
		tab.pressed.connect(func(): category_tapped.emit(cats[i].id))
		add_child(tab)
		_tabs.append(tab)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_strip.add_child(_overlay)

	_add = Button.new()
	_add.text = Text.t("timetable.add_category")
	_add.icon = Icons.texture("plus", 16, Color.WHITE, 2.6)
	_add.accessibility_name = _add.text
	UI.style_button(_add, Color.TRANSPARENT, UI.INK_SOFT, 12)
	for s in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := _add.get_theme_stylebox(s) as StyleBoxFlat
		sb.set_border_width_all(2)
		sb.border_color = UI.LINE
		sb.bg_color = Color(UI.INK, 0.0 if s == "normal" else 0.05)
	# Flat: a raised edge would hang past the card's bottom.
	UI.flat_button(_add)
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var sb := _add.get_theme_stylebox(s) as StyleBoxFlat
		if sb != null:
			sb.content_margin_top = 4
			sb.content_margin_bottom = 4
	_add.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_add.add_theme_font_size_override("font_size", 14)
	_add.visible = show_add and cats.size() < TimetableData.MAX_CATEGORIES
	_add.pressed.connect(func(): add_category.emit())
	add_child(_add)
	resized.connect(func(): _relayout(first_shown()))


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _built:
		queue_redraw()


## Lays everything out for the current size and `visible_days`, keeping
## `keep` as the first day on show.
func _relayout(keep: int) -> void:
	_laying_out = true
	_lay_out(keep)
	_laying_out = false


func _lay_out(keep: int) -> void:
	if not _built or size.x <= 0.0 or size.y <= 0.0:
		_pending = keep
		return
	var add_h := ADD_H + 6.0 if _add.visible else 0.0
	var grid_h := size.y - add_h
	var view_w := size.x - LABEL_W - 4.0
	# Room for a half gap before the first day and a week's gap within.
	_col = maxf(40.0, (view_w - WEEK_GAP * 1.5) / maxf(visible_days, 1.0))
	var lane_h := _lane_rows * LANE_ROW + (4.0 if _lane_rows > 0 else 0.0)
	var top := HEAD_H + lane_h
	var room := grid_h - top - BAND_GAP * maxf(0.0, _bands.size() - 1.0)
	# Two-line chips while the columns are narrow and every category's
	# rows of them fit; else one line (wide columns fit names across, and on
	# its side a phone is short). Roomy padding too when it fits, else tight.
	var each := room / maxf(1.0, _bands.size())
	var tall := _col < WIDE_COLUMN and _height_for(ActivityChip.HEIGHT, 4.0, 3.0) <= room
	_chip_h = float(ActivityChip.HEIGHT if tall else ActivityChip.SHORT)
	var roomy := _height_for(_chip_h, CHIP_GAP, BAND_PAD) <= room and each >= _chip_h + BAND_PAD * 2.0
	_gap = CHIP_GAP if roomy else 4.0
	_pad = BAND_PAD if roomy else 3.0
	_pitch = _chip_h + _gap
	_corner.position = Vector2.ZERO
	_corner.size = Vector2(LABEL_W, top)
	_scroll.position = Vector2(LABEL_W + 4.0, 0.0)
	_scroll.size = Vector2(view_w, grid_h)
	var total_w := _x(_last) + _col + WEEK_GAP * 0.5
	_strip.custom_minimum_size = Vector2(total_w, grid_h)
	_strip.size = _strip.custom_minimum_size
	# The scroll's range now, not when it next sorts, so scrolling to a day
	# straight away isn't cut short.
	var bar := _scroll.get_h_scroll_bar()
	bar.max_value = total_w
	bar.page = view_w
	_lane.position = Vector2(0, HEAD_H)
	_lane.size = Vector2(total_w, lane_h)
	_overlay.position = Vector2.ZERO
	_overlay.size = _strip.size
	# Share the room among the categories.
	var least := _pitch + _pad * 2.0 - _gap
	var wants := []
	for i in _rows_ahead.size():
		# Room for its chips, and for its name up its tab.
		wants.append(maxf(_rows_ahead[i] * _pitch + _pad * 2.0 - _gap, (_tabs[i] as _CategoryTab).name_length() + 14.0))
	_band_h = Timetable.share_heights(wants, room, least, maxf(least, room * 0.5))
	_band_y.clear()
	var y := top
	for i in _bands.size():
		var h: float = floorf(_band_h[i])
		_band_y.append(y)
		_bands[i].position = Vector2(0, y)
		_bands[i].size = Vector2(total_w, h)
		var body_h := maxf(h, _rows_all[i] * _pitch + _pad * 2.0 - _gap)
		_bodies[i].custom_minimum_size = Vector2(total_w, body_h)
		_bodies[i].size = _bodies[i].custom_minimum_size
		_tabs[i].position = Vector2(0, y)
		_tabs[i].size = Vector2(LABEL_W, h)
		y += h + BAND_GAP
	_add.position = Vector2(0, grid_h + 6.0)
	_add.size = Vector2(size.x, ADD_H)
	_window = Vector2i(1, 0)
	show_day(keep)
	_on_scrolled()
	_place_chips()
	queue_redraw()
	_scroll.queue_redraw()
	_strip.queue_redraw()
	_overlay.queue_redraw()
	_corner.queue_redraw()


## The height every category's upcoming rows of chips take, at least one
## row each, with chips `chip` tall, `gap` apart and `pad` in from the edges.
func _height_for(chip: float, gap: float, pad: float) -> float:
	var need := 0.0
	for r in _rows_ahead:
		need += maxi(r, 1) * (chip + gap) + pad * 2.0 - gap
	return need


## x of a day's column in the strip: weeks have a gap between them.
func _x(day: int) -> float:
	@warning_ignore("integer_division")
	var weeks := (Stats.week_start(day) - _first) / 7
	return (day - _first) * _col + weeks * WEEK_GAP + WEEK_GAP * 0.5


func _day_at(x: float) -> int:
	var guess := _first + floori((x - WEEK_GAP * 0.5) / (_col + WEEK_GAP / 7.0))
	guess = clampi(guess, _first, _last)
	while guess < _last and _x(guess) + _col <= x:
		guess += 1
	while guess > _first and _x(guess) > x:
		guess -= 1
	return guess


func _on_scrolled() -> void:
	if not _built:
		return
	# (Not while laying out: the scroll is still in the old column widths.)
	if not _laying_out:
		_anchor = _day_at(_scroll.scroll_horizontal + _col * 0.5)
	var from := _day_at(_scroll.scroll_horizontal)
	var to := _day_at(_scroll.scroll_horizontal + _scroll.size.x)
	if from - 2 < _window.x or to + 2 > _window.y:
		_window = Vector2i(maxi(_first, from - BUFFER), mini(_last, to + BUFFER))
		_make_chips()
	_overlay.queue_redraw()
	_strip.queue_redraw()
	_corner.queue_redraw()


## (Re)makes the chips and banners for the days in the window.
func _make_chips() -> void:
	for c in _chips:
		c.queue_free()
	_chips.clear()
	for c in _lane.get_children():
		c.queue_free()
	var cats := _state.timetable.categories
	for i in cats.size():
		for d in range(_window.x, _window.y + 1):
			var list := Timetable.on_day(_state.timetable, d, cats[i].id)
			for row in list.size():
				var a: ActivityData = list[row]
				var chip := ActivityChip.new(a, d, Timetable.progress(_state, a, d), _project_colour(a.project_id))
				chip.set_meta("row", row)
				chip.set_meta("band", i)
				chip.tapped.connect(func(): chip_tapped.emit(chip))
				_bodies[i].add_child(chip)
				_chips.append(chip)
	for d in range(_window.x, _window.y + 1):
		var list: Array = _deadline_days.get(d, [])
		for row in mini(list.size(), _lane_rows):
			var b := _Banner.new(list[row], _project_colour(list[row]["project"].id), d < _today)
			b.set_meta("day", d)
			b.set_meta("row", row)
			var pid: String = list[row]["project"].id
			b.pressed.connect(func(): deadline_tapped.emit(pid))
			_lane.add_child(b)
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_chips()


func _place_chips() -> void:
	for c in _chips:
		var x := _x(c.day) + CELL_PAD
		c.position = Vector2(x, _pad + int(c.get_meta("row")) * _pitch)
		c.size = Vector2(_col - CELL_PAD * 2.0, _chip_h)
	for b in _lane.get_children():
		b.position = Vector2(_x(int(b.get_meta("day"))) + CELL_PAD, 2.0 + int(b.get_meta("row")) * LANE_ROW)
		b.size = Vector2(_col - CELL_PAD * 2.0, LANE_ROW - 4.0)


func _project_colour(project_id: String) -> Color:
	if project_id == "" or _state.project(project_id) == null:
		return UI.INK_FAINT
	return UI.series_colour(project_id)


## A category's band colour: a muted wash of its colour.
static func muted(c: Color) -> Color:
	return UI.SURFACE.lerp(c, 0.2 if UI.dark else 0.16)


# --- Drawing -----------------------------------------------------------------------

func _shown_days() -> Vector2i:
	return Vector2i(_day_at(_scroll.scroll_horizontal) - 1, _day_at(_scroll.scroll_horizontal + _scroll.size.x) + 1)


## Under the bands: each band's wash, the lines between its days, and the
## day names along the top.
func _draw_strip() -> void:
	var shown := _shown_days()
	var cats := _state.timetable.categories
	var line := Color(UI.INK, 0.07)
	for i in _bands.size():
		var r := Rect2(_scroll.scroll_horizontal - 20.0, _band_y[i], _scroll.size.x + 40.0, floorf(_band_h[i]))
		_strip.draw_style_box(UI.box(muted(cats[i].colour), Color.TRANSPARENT, 10), r)
		for d in range(shown.x, shown.y + 1):
			if Stats.weekday(d) != 0:
				var x := _x(d) - 0.5
				_strip.draw_line(Vector2(x, r.position.y + 6.0), Vector2(x, r.end.y - 6.0), line, 1.0)
	# A deadline's day: its column takes its project's colour in every
	# band (a clean tint, not a wash over the category's), under the chips.
	for d in range(maxi(shown.x, _first), mini(shown.y, _last) + 1):
		if not _deadline_days.has(d):
			continue
		var tint := UI.SURFACE.lerp(_project_colour(_deadline_days[d][0]["project"].id), 0.16 if UI.dark else 0.2)
		for i in _bands.size():
			_strip.draw_style_box(UI.box(tint, Color.TRANSPARENT, 8), Rect2(_x(d) + 1.0, _band_y[i] + 1.0, _col - 2.0, floorf(_band_h[i]) - 2.0))
	var font := UI.font(false, 800)
	var display := UI.font(true, 600)
	var days_short := Text.list("dates.days_short")
	var months := Text.list("dates.months")
	for d in range(maxi(shown.x, _first), mini(shown.y, _last) + 1):
		var cx := _x(d) + _col * 0.5
		var today := d == _today
		var past := d < _today
		var ink := UI.ACCENT if today else (UI.INK_FAINT if past else UI.INK_SOFT)
		_centred(font, days_short[Stats.weekday(d)].to_upper(), cx, 13.0, 11, ink)
		var num := str(int(Stats.day_date(d)["day"]))
		if today:
			_strip.draw_circle(Vector2(cx, 26.5), 12.5, UI.ACCENT, true, -1.0, true)
		_centred(display, num, cx, 32.5, 17, UI.ON_ACCENT if today else (UI.INK_FAINT if past else UI.INK))
		# Third line: the month on its 1st (a special day's name goes
		# across its whole run, below).
		if not _special.has(d) and int(Stats.day_date(d)["day"]) == 1:
			_centred(font, months[int(Stats.day_date(d)["month"]) - 1].to_upper(), cx, 45.0, 10, UI.INK_SOFT)
	# A special day's name, once for its run: over the part of it most on
	# show (a run over a weekend is split by the gap between weeks, which
	# the name shouldn't straddle), kept in view as it scrolls but never
	# past the run's outline.
	var left := float(_scroll.scroll_horizontal)
	var right := left + _scroll.size.x
	for run in _runs:
		if run["to"] < shown.x or run["from"] > shown.y:
			continue
		var best := Vector2.ZERO
		var best_seen := -INF
		for part in _run_parts(run):
			var seen := minf(part.y, right) - maxf(part.x, left)
			if seen > best_seen + 0.5:
				best = part
				best_seen = seen
		var text := ActivityChip._fit(run["name"], font, 10, best.y - best.x - 10.0)
		var half := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x * 0.5 + 5.0
		var cx := (maxf(best.x, left) + minf(best.y, right)) * 0.5
		cx = clampf(cx, best.x + half, maxf(best.x + half, best.y - half))
		_centred(font, text, cx, 45.0, 10, run["colour"])


func _centred(font: Font, text: String, cx: float, baseline: float, fs: int, ink: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_strip.draw_string(font, Vector2(cx - w * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## Over everything: past days greyed out, weeks outlined, and special days
## outlined in their colour.
func _draw_overlay() -> void:
	var shown := _shown_days()
	var h := _overlay.size.y
	# The past, greyed.
	if _today > _first:
		var end := minf(_x(_today) - WEEK_GAP * 0.5 if Stats.weekday(_today) == 0 else _x(_today) - 1.0, _scroll.scroll_horizontal + _scroll.size.x + 40.0)
		var start := maxf(0.0, _scroll.scroll_horizontal - 40.0)
		if end > start:
			_overlay.draw_rect(Rect2(start, 0.0, end - start, h), Color(UI.BG, 0.55))
	# Weeks.
	var week := Stats.week_start(maxi(shown.x, _first))
	while week <= mini(shown.y, _last):
		var sb := UI.box(Color.TRANSPARENT, Color(UI.INK, 0.22), 14)
		sb.set_border_width_all(2)
		sb.draw_center = false
		var left := _x(week) - WEEK_GAP * 0.5 + 2.0
		var right := _x(week + 6) + _col + WEEK_GAP * 0.5 - 2.0
		_overlay.draw_style_box(sb, Rect2(left, 1.0, right - left, h - 2.0))
		week += 7
	# Special days: one outline round each run, over the weeks' (a run
	# over a weekend spans the gap between them).
	for run in _runs:
		if run["to"] < shown.x or run["from"] > shown.y:
			continue
		var sb := UI.box(Color.TRANSPARENT, run["colour"], 10)
		sb.set_border_width_all(2)
		sb.draw_center = false
		var left := _x(run["from"]) + 2.0
		_overlay.draw_style_box(sb, Rect2(left, 4.0, _x(run["to"]) + _col - 2.0 - left, h - 8.0))


## Where a run of special days' name can go: one span of x per week it's in.
func _run_parts(run: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var d: int = run["from"]
	while d <= run["to"]:
		var end := mini(run["to"], Stats.week_start(d) + 6)
		out.append(Vector2(_x(d) + 2.0, _x(end) + _col - 2.0))
		d = end + 1
	return out


## What scrolls shows only through this: the card's inside, its corners
## on the right rounded to match (the bottom one too when nothing's under).
func _draw_mask() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.anti_aliasing = true
	sb.corner_radius_top_right = int(corner_radius)
	if not _add.visible:
		sb.corner_radius_bottom_right = int(corner_radius)
	_scroll.draw_style_box(sb, Rect2(Vector2.ZERO, _scroll.size))


## The corner above the tabs: the month on show.
func _draw_corner() -> void:
	var d := Stats.day_date(first_shown() + 1)
	var font := UI.font(false, 800)
	var text: String = Text.list("dates.months")[int(d["month"]) - 1].to_upper()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_corner.draw_string(font, Vector2((LABEL_W - w) * 0.5, 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.INK_SOFT)
	var year := str(int(d["year"]) % 100).pad_zeros(2)
	var yw := font.get_string_size("'" + year, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_corner.draw_string(font, Vector2((LABEL_W - yw) * 0.5, 30.0), "'" + year, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.INK_FAINT)


## A category's tab on the left: its strong colour with its name running
## up it. Tap it to edit the category.
class _CategoryTab extends Button:
	var _category: CategoryData

	func _init(c: CategoryData) -> void:
		_category = c
		flat = true
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Cursor.HOVER
		accessibility_name = Text.t("timetable.edit_category", {"name": c.name})
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	## How long its name is up the tab at its smallest size.
	func name_length() -> float:
		return UI.font(false, 800).get_string_size(_category.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x

	func _draw() -> void:
		var fill := _category.colour
		if is_hovered():
			fill = fill.darkened(0.1)
		draw_style_box(UI.box(fill, Color.TRANSPARENT, 10), Rect2(Vector2.ZERO, size))
		var font := UI.font(false, 800)
		var ink := UI.ON_COLOUR if fill.get_luminance() < 0.62 else UI.INK
		# Smaller to fit a short tab, and only then cut short.
		var fs := 13
		while fs > 10 and font.get_string_size(_category.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.y - 12.0:
			fs -= 1
		var text := ActivityChip._fit(_category.name, font, fs, size.y - 12.0)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		# Reading upwards, centred along the tab.
		draw_set_transform(Vector2(size.x * 0.5 + fs * 0.36, size.y * 0.5 + w * 0.5), -PI * 0.5)
		draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		draw_set_transform(Vector2.ZERO)


## A deadline on its day: a banner in its project's colour with a flag and
## the project's name (faded once it's past). Tap it to move the deadline.
class _Banner extends Button:
	var _colour: Color
	var _name := ""
	var _past := false

	func _init(entry: Dictionary, colour: Color, past: bool) -> void:
		_colour = colour
		_name = entry["project"].name
		_past = past or entry["past"]
		flat = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Cursor.HOVER
		accessibility_name = Text.t("timetable.deadline_banner", {"project": _name, "when": DeadlineButton.when_text(entry["unix"])})
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var fill := _colour
		if is_hovered() and not _past:
			fill = fill.darkened(0.1)
		draw_style_box(UI.box(fill, Color.TRANSPARENT, 8), Rect2(Vector2.ZERO, size))
		var ink := UI.ON_COLOUR
		draw_texture(Icons.texture("flag", 13, ink), Vector2(6.0, (size.y - 13.0) * 0.5))
		var font := UI.font(false, 800)
		var text := ActivityChip._fit(_name, font, 12, size.x - 26.0)
		draw_string(font, Vector2(22.0, size.y * 0.5 + 12 * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
