class_name TimetableForms
extends RefCounted
## The timetable's popups: adding or editing an activity, and adding or
## editing a category. Fields that only matter once another is set drop
## down from it (Fold), as in iOS Settings: a project's target appears once
## a project is picked, the days of the week once the repeat is "Custom",
## and when it ends once it repeats at all.

## Targets offered, in minutes.
const TARGETS := [30, 60, 120, 180]
const TARGET_STEP := 15
const DROP := 0.28
## The gap between a form's fields.
const GAP := 16


# --- Activities --------------------------------------------------------------------

## Opens the activity popup: a new one on `day` when `a` is null, else `a`
## as it is on `day`. `on_start_walk(activity, day, from)` heads off on a
## walk for its project (shown for an ongoing project's activity today).
static func edit_activity(a: ActivityData, day: int, on_start_walk: Callable) -> void:
	var t := App.state.timetable
	if t.categories.is_empty():
		Toast.show_text(Text.t("timetable.need_category"), "plus")
		return
	var editing := a != null
	var draft: ActivityData = a.copy() if editing else ActivityData.new()
	if not editing:
		draft.day = day
		draft.category_id = t.categories[0].id
	else:
		# A repeating one's popup is about the day it was tapped on.
		draft.day = day
	var m := Modal.open(460)
	m.header.add_child(m.heading_row(Text.t("timetable.edit_activity" if editing else "timetable.new_activity")))
	var form := UI.vbox(0)
	m.body.add_child(form)

	if editing:
		var status := _status(a, day, m, on_start_walk)
		if status:
			_put(form, status)

	var name := LineEdit.new()
	name.text = draft.name
	name.placeholder_text = Text.t("timetable.name_placeholder")
	name.max_length = 40
	name.custom_minimum_size.y = 50
	_put(form, name)

	# The day.
	var day_button := _field_button("calendar", "", func(): pass)
	var show_day := func():
		day_button.text = _day_text(draft.day)
	day_button.pressed.connect(func():
		var got = await DatePicker.pick_day(Text.t("timetable.pick_day"), draft.day).closed
		if got != null:
			draft.day = int(got)
			if draft.until_day > 0 and draft.until_day < draft.day:
				draft.until_day = draft.day
			show_day.call())
	show_day.call()
	_put(form, _row(Text.t("timetable.day"), day_button))

	# The category.
	var cat_options := t.categories.map(func(c): return [c.id, c.name, c.colour])
	var cats := ChoicePills.new(cat_options, draft.category_id)
	cats.chosen.connect(func(id): draft.category_id = id)
	_put(form, _labelled(Text.t("timetable.category"), cats))

	# The project, and its target under it.
	var projects := [["", Text.t("timetable.no_project"), null]]
	for p in App.state.active_projects():
		projects.append([p.id, p.name, UI.series_colour(p.id)])
	var old_project := App.state.project(draft.project_id)
	if old_project and old_project.is_complete():
		projects.append([old_project.id, old_project.name, UI.series_colour(old_project.id)])
	var project_pills := ChoicePills.new(projects, draft.project_id)
	_put(form, _labelled(Text.t("timetable.project"), project_pills))
	var target_box := UI.vbox(0)
	var target_options := [["0", Text.t("timetable.no_target")]]
	for mins in TARGETS:
		target_options.append([str(mins), Stats.format_short(mins * 60)])
	target_options.append(["custom", Text.t("timetable.custom")])
	var custom_target: bool = draft.target_minutes > 0 and not draft.target_minutes in TARGETS
	var target_pills := ChoicePills.new(target_options, "custom" if custom_target else str(draft.target_minutes))
	_put(target_box, _labelled(Text.t("timetable.target"), target_pills))
	var custom_box := UI.hbox(10)
	var custom_label := UI.label("", 18, UI.INK, true, 600)
	custom_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var show_custom := func():
		custom_label.text = Stats.format_duration(draft.target_minutes * 60)
	custom_box.add_child(custom_label)
	custom_box.add_child(UI.round_button("sort_down", Text.t("timetable.less_time"), func():
		draft.target_minutes = maxi(TARGET_STEP, draft.target_minutes - TARGET_STEP)
		show_custom.call(), UI.SURFACE_SOFT, UI.INK, 40))
	custom_box.add_child(UI.round_button("sort_up", Text.t("timetable.more_time"), func():
		draft.target_minutes = mini(12 * 60, draft.target_minutes + TARGET_STEP)
		show_custom.call(), UI.SURFACE_SOFT, UI.INK, 40))
	var custom_fold := Fold.new(_padded(custom_box, 10), 1.0 if custom_target else 0.0)
	target_box.add_child(custom_fold)
	var target_fold := Fold.new(_padded(target_box, GAP), 1.0 if draft.project_id != "" else 0.0)
	form.add_child(target_fold)
	target_pills.chosen.connect(func(id: String):
		if id == "custom":
			if draft.target_minutes <= 0:
				draft.target_minutes = 90
			show_custom.call()
			custom_fold.slide_to(1.0, DROP)
		else:
			draft.target_minutes = int(id)
			custom_fold.slide_to(0.0, DROP))
	show_custom.call()
	project_pills.chosen.connect(func(id: String):
		draft.project_id = id
		target_fold.slide_to(1.0 if id != "" else 0.0, DROP)
		# A project with a home category takes its activity there.
		var home := t.category_for_project(id)
		if home:
			draft.category_id = home.id
			cats.select(home.id))

	# How it repeats, and the parts that hang off that.
	var repeats := []
	for r in ActivityData.REPEATS:
		repeats.append([r, Text.t("timetable.repeat." + r)])
	var repeat_pills := ChoicePills.new(repeats, draft.repeat)
	_put(form, _labelled(Text.t("timetable.repeats"), repeat_pills))
	var week_options := []
	var short: Array = Text.list("dates.days_short")
	for i in 7:
		week_options.append([str(i), short[i]])
	if draft.weekdays.is_empty():
		draft.weekdays.append(Stats.weekday(draft.day))
	var week_pills := ChoicePills.new(week_options, draft.weekdays.map(func(w): return str(w)), true)
	week_pills.chosen.connect(func(_id):
		draft.weekdays.assign(week_pills.picked.map(func(x): return int(x)))
		draft.weekdays.sort())
	var week_fold := Fold.new(_padded(_labelled(Text.t("timetable.on_days"), week_pills), GAP), 1.0 if draft.repeat == "custom" else 0.0)
	form.add_child(week_fold)
	var end_box := UI.vbox(0)
	var end_pills := ChoicePills.new([["never", Text.t("timetable.ends_never")], ["on", Text.t("timetable.ends_on")]],
		"on" if draft.until_day > 0 else "never")
	_put(end_box, _labelled(Text.t("timetable.ends"), end_pills))
	var end_button := _field_button("calendar", "", func(): pass)
	var show_end := func():
		end_button.text = _day_text(maxi(draft.until_day, draft.day))
	end_button.pressed.connect(func():
		var got = await DatePicker.pick_day(Text.t("timetable.pick_end"), maxi(draft.until_day, draft.day), draft.day).closed
		if got != null:
			draft.until_day = int(got)
			show_end.call())
	show_end.call()
	var end_fold := Fold.new(_padded(end_button, 10), 1.0 if draft.until_day > 0 else 0.0)
	end_box.add_child(end_fold)
	end_pills.chosen.connect(func(id: String):
		if id == "on":
			if draft.until_day <= 0:
				draft.until_day = draft.day + 27
			show_end.call()
			end_fold.slide_to(1.0, DROP)
		else:
			draft.until_day = 0
			end_fold.slide_to(0.0, DROP))
	var ends_fold := Fold.new(_padded(end_box, GAP), 1.0 if draft.repeats() else 0.0)
	form.add_child(ends_fold)
	repeat_pills.chosen.connect(func(id: String):
		draft.repeat = id
		week_fold.slide_to(1.0 if id == "custom" else 0.0, DROP)
		ends_fold.slide_to(1.0 if id != "never" else 0.0, DROP))

	# Along the bottom: delete (editing), cancel and save.
	var buttons := UI.hbox(10)
	if editing:
		var bin := UI.round_button("bin", Text.t("timetable.delete_activity"), func():
			_delete(a, day, m), UI.DANGER, UI.ON_COLOUR, 50)
		buttons.add_child(bin)
	var cancel := UI.button(Text.t("common.cancel"), m.close.bind(null), "quiet")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(cancel)
	var save := UI.button(Text.t("common.save") if editing else Text.t("timetable.add"), Callable(), "accent")
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(func():
		draft.name = name.text.strip_edges()
		if draft.name == "":
			Motion.shake(name, 8.0)
			name.grab_focus()
			return
		if draft.repeat == "custom" and draft.weekdays.is_empty():
			Motion.shake(week_pills, 8.0)
			return
		if draft.project_id == "":
			draft.target_minutes = 0
		if not draft.repeats():
			draft.until_day = 0
		if draft.repeat != "custom":
			draft.weekdays.clear()
		if not editing:
			App.add_activity(draft)
			m.close(true)
			Toast.show_text(Text.t("timetable.added", {"name": draft.name}), "calendar")
			return
		if a.repeats():
			var scope = await _ask_scope(false)
			if scope == null:
				return
			App.update_activity(a.id, day, draft, scope)
		else:
			App.update_activity(a.id, day, draft, "all")
		m.close(true))
	buttons.add_child(save)
	m.footer.add_child(buttons)
	if not editing:
		name.grab_focus.call_deferred()


## Editing an activity: how it's going today, with Start walk for an
## ongoing project's activity on today, and the Done switch. null when
## there's nothing to show.
static func _status(a: ActivityData, day: int, m: Modal, on_start_walk: Callable) -> Control:
	var p := Timetable.progress(App.state, a, day)
	var box := UI.panel(UI.SURFACE_SOFT, 18, 14)
	var col := UI.vbox(10)
	box.add_child(col)
	var project := App.state.project(a.project_id)
	if project:
		var line := UI.hbox(8)
		var words := Text.t("timetable.progress", {"done": Stats.format_duration(p["seconds"]), "target": Stats.format_duration(p["target"])}) \
			if int(p["target"]) > 0 else Text.t("timetable.focused", {"done": Stats.format_duration(p["seconds"])})
		var l := UI.label(words, 15, UI.INK, false, 800)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
		col.add_child(line)
		if int(p["target"]) > 0:
			col.add_child(UI.progress_line(p["fraction"], UI.SUCCESS if p["done"] else UI.series_colour(project.id), 6))
		if not project.is_complete() and day == App.today() and on_start_walk.is_valid():
			var walk := UI.button(Text.t("timetable.start_walk"), Callable(), "accent")
			walk.icon = Icons.texture("walk", 20, Color.WHITE, 2.6)
			# Sized to its words, so the walker sits beside them.
			walk.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			walk.pressed.connect(func():
				var from := walk.get_global_rect().get_center()
				m.close(null)
				on_start_walk.call(a, day, from))
			col.add_child(walk)
	# Done by hand.
	var row := UI.hbox(10)
	var words := UI.label(Text.t("timetable.done"), 16, UI.INK, false, 800)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(words)
	var ticked: bool = p["ticked"]
	var met: bool = p["done"] and not ticked
	if met:
		row.add_child(UI.tag(Text.t("timetable.target_met"), UI.SUCCESS, UI.ON_COLOUR, 12))
	else:
		var sw := Switch.new(ticked)
		sw.accessibility_name = Text.t("timetable.done")
		sw.toggled.connect(func(on: bool): App.set_activity_done(a.id, day, on))
		row.add_child(sw)
	col.add_child(row)
	return box


static func _delete(a: ActivityData, day: int, m: Modal) -> void:
	var scope := "all"
	if a.repeats():
		var got = await _ask_scope(true)
		if got == null:
			return
		scope = got
	var snapshot := App.timetable_snapshot()
	App.delete_activity(a.id, day, scope)
	m.close(true)
	Toast.show_action(Text.t("timetable.deleted", {"name": a.name}), "bin", Text.t("common.undo"), func():
		App.restore_timetable(snapshot), "danger")


## For a repeating activity: change (or delete) just this day, or this day
## and every one after? Closes with "day", "future" or null.
static func _ask_scope(deleting: bool) -> Variant:
	var m := Modal.open(400)
	m.header.add_child(m.heading_row(Text.t("timetable.scope_title")))
	m.body.add_child(UI.para(Text.t("timetable.scope_delete" if deleting else "timetable.scope_edit"), 16))
	var col := UI.vbox(10)
	col.add_child(UI.button(Text.t("timetable.scope_day"), m.close.bind("day"), "quiet"))
	col.add_child(UI.button(Text.t("timetable.scope_future"), m.close.bind("future"), "danger" if deleting else "accent"))
	m.body.add_child(col)
	return await m.closed


# --- Categories ----------------------------------------------------------------------

## Opens the category popup: a new one when `c` is null. Its name, its
## colour, and the projects whose activities go in it by default.
static func edit_category(c: CategoryData) -> void:
	var t := App.state.timetable
	var editing := c != null
	if not editing and t.categories.size() >= TimetableData.MAX_CATEGORIES:
		return
	var draft := CategoryData.new()
	if editing:
		draft = CategoryData.from_dict(c.to_dict())
	else:
		draft.colour = UI.SERIES[t.categories.size() % UI.SERIES.size()]
	var m := Modal.open(440)
	m.header.add_child(m.heading_row(Text.t("timetable.edit_category_title" if editing else "timetable.new_category")))
	var form := UI.vbox(0)
	m.body.add_child(form)
	var name := LineEdit.new()
	name.text = draft.name
	name.placeholder_text = Text.t("timetable.category_placeholder")
	name.max_length = 24
	name.custom_minimum_size.y = 50
	_put(form, name)

	var swatch := _field_button("", Text.t("timetable.change_colour"), func(): pass)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		swatch.add_theme_color_override(k, Color.WHITE)
	var show_colour := func():
		swatch.icon = Icons.texture("dot", 22, draft.colour)
	swatch.pressed.connect(func():
		var got = await Modal.colour(Text.t("timetable.colour"), draft.colour, func(col: Color):
			draft.colour = col
			show_colour.call()).closed
		if got is Color:
			draft.colour = got
		show_colour.call())
	show_colour.call()
	_put(form, _row(Text.t("timetable.colour"), swatch))

	var options := []
	for p in App.state.active_projects():
		var label := p.name
		var home := t.category_for_project(p.id)
		if home and home.id != draft.id:
			label = Text.t("timetable.project_in", {"project": p.name, "category": home.name})
		options.append([p.id, label, UI.series_colour(p.id)])
	if options.is_empty():
		_put(form, _labelled(Text.t("timetable.default_projects"), UI.para(Text.t("timetable.no_projects_yet"), 14, UI.INK_FAINT)))
	else:
		var pills := ChoicePills.new(options, draft.projects.filter(func(id): return App.state.project(id) != null), true)
		pills.chosen.connect(func(_id): draft.projects.assign(pills.picked))
		var lines := UI.vbox(6)
		lines.add_child(pills)
		lines.add_child(UI.para(Text.t("timetable.default_projects_hint"), 13, UI.INK_FAINT))
		_put(form, _labelled(Text.t("timetable.default_projects"), lines))

	var buttons := UI.hbox(10)
	if editing:
		buttons.add_child(UI.round_button("bin", Text.t("timetable.delete_category"), func():
			_delete_category(c, m), UI.DANGER, UI.ON_COLOUR, 50))
	var cancel := UI.button(Text.t("common.cancel"), m.close.bind(null), "quiet")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(cancel)
	var save := UI.button(Text.t("common.save") if editing else Text.t("timetable.add"), Callable(), "accent")
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(func():
		draft.name = name.text.strip_edges()
		if draft.name == "":
			Motion.shake(name, 8.0)
			name.grab_focus()
			return
		if editing:
			c.name = draft.name
			c.colour = draft.colour
			c.projects = draft.projects
			App.update_category(c)
		else:
			App.add_category(draft)
		m.close(true))
	buttons.add_child(save)
	m.footer.add_child(buttons)
	if not editing:
		name.grab_focus.call_deferred()


static func _delete_category(c: CategoryData, m: Modal) -> void:
	var n := App.state.timetable.activities.filter(func(a): return a.category_id == c.id).size()
	var ask := Modal.confirm(Text.t("timetable.delete_category_title", {"name": c.name}),
		Text.count("timetable.delete_category_body", n), Text.t("common.delete"))
	if await ask.closed != true:
		return
	var snapshot := App.timetable_snapshot()
	App.delete_category(c.id)
	m.close(true)
	Toast.show_action(Text.t("timetable.category_deleted", {"name": c.name}), "bin", Text.t("common.undo"), func():
		App.restore_timetable(snapshot), "danger")


# --- Bits ----------------------------------------------------------------------------

## "Sun 29 Nov"
static func _day_text(day: int) -> String:
	return "%s %s" % [Text.list("dates.days_short")[Stats.weekday(day)], Stats.format_day(day)]


## A field's name on the left, what you tap on the right.
static func _row(label: String, control: Control) -> HBoxContainer:
	var row := UI.hbox(10)
	var l := UI.label(label, 16, UI.INK, false, 800)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	row.add_child(control)
	return row


## A small caption over a field.
static func _labelled(label: String, control: Control) -> VBoxContainer:
	var col := UI.vbox(8)
	col.add_child(UI.caption(label))
	col.add_child(control)
	return col


## Room above a dropped-down field, inside its Fold, so the gap folds
## away with it and nothing jumps.
static func _padded(control: Control, gap: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", gap)
	m.add_child(control)
	return m


## Adds `control` to a form's column, `gap` under what's above it (none
## for the first). Columns are gapless so a folded field takes no room.
static func _put(column: VBoxContainer, control: Control, gap: int = GAP) -> void:
	column.add_child(_padded(control, gap if column.get_child_count() > 0 else 0))


## A soft button holding a value to change, like the day.
static func _field_button(icon: String, text: String, on_press: Callable) -> Button:
	var b := UI.button(text, on_press, "quiet")
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 15)
	if icon != "":
		b.icon = Icons.texture(icon, 18, Color.WHITE, 2.4)
	return b
