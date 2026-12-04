class_name TimetableForms
extends RefCounted
## The timetable's popups: adding or editing an activity, and adding or
## editing a category. Fields that only matter once another is set drop
## down from it (Fold), as in iOS Settings: a project's target appears once
## a project is picked (its hours and minutes once it's switched on), how
## often once Repeat is switched on, the days of the week for "Custom", and
## the end date once it ends "On a date".

## A target's hours go up to this; its minutes go in steps of this.
const MAX_TARGET_HOURS := 12
const MINUTE_STEP := 5
## How often a repeat starts out, when it's switched on.
const DEFAULT_REPEAT := "weekly"
const DROP := 0.28
## The gap between a form's fields.
const GAP := 16


# --- Activities --------------------------------------------------------------------

## Opens the activity popup: a new one on `day` when `a` is null, else `a`
## as it is on `day`. `on_start_walk(activity, day, from)` heads off on a
## walk for its project (shown for an ongoing project's activity today).
## `on_done(activity, day)` is told when Done ticks it off for that day (the
## popup has closed by then), so the timetable can play its chip going green.
static func edit_activity(a: ActivityData, day: int, on_start_walk: Callable, on_done: Callable = Callable()) -> void:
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
		var status := _status(a, day, m, on_start_walk, on_done)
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

	# The project, then the category: both menus, each option with its
	# colour.
	var projects := [["", Text.t("timetable.no_project")]]
	for p in App.state.active_projects():
		projects.append([p.id, p.name, UI.series_colour(p.id)])
	var old_project := App.state.project(draft.project_id)
	if old_project and old_project.is_complete():
		projects.append([old_project.id, old_project.name, UI.series_colour(old_project.id)])
	var project_menu := Dropdown.new(projects, draft.project_id, false, "", false).as_field()
	_put(form, _row(Text.t("timetable.project"), project_menu))
	var cat_options := t.categories.map(func(c): return [c.id, c.name, c.colour])
	var cat_menu := Dropdown.new(cat_options, draft.category_id, false, "", false).as_field()
	cat_menu.chosen.connect(func(id: String, _r): draft.category_id = id)
	_put(form, _row(Text.t("timetable.category"), cat_menu))

	# A project's target (only with a project): switched on, its hours and
	# minutes drop down under it.
	var target_box := UI.vbox(0)
	var target_switch := Switch.new(draft.target_minutes > 0)
	target_switch.accessibility_name = Text.t("timetable.target")
	_put(target_box, _row(Text.t("timetable.target"), target_switch))
	var hour_options := []
	for h in MAX_TARGET_HOURS + 1:
		hour_options.append([str(h), Text.t("timetable.hours", {"n": h})])
	var minute_options := []
	for mins in range(0, 60, MINUTE_STEP):
		minute_options.append([str(mins), Text.t("timetable.minutes", {"n": mins})])
	@warning_ignore("integer_division")
	var hours_menu := Dropdown.new(hour_options, str(draft.target_minutes / 60), false, "", false).as_field()
	hours_menu.accessibility_name = Text.t("timetable.target_hours")
	var minutes_menu := Dropdown.new(minute_options, str(snappedi(draft.target_minutes % 60, MINUTE_STEP) % 60), false, "", false).as_field()
	minutes_menu.accessibility_name = Text.t("timetable.target_minutes")
	var time_row := UI.hbox(10)
	for menu in [hours_menu, minutes_menu]:
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		time_row.add_child(menu)
	var read_target := func():
		draft.target_minutes = int(hours_menu.current) * 60 + int(minutes_menu.current)
	hours_menu.chosen.connect(func(_id, _r): read_target.call())
	minutes_menu.chosen.connect(func(_id, _r): read_target.call())
	var time_fold := Fold.new(_padded(time_row, 10), 1.0 if draft.target_minutes > 0 else 0.0)
	target_box.add_child(time_fold)
	target_switch.toggled.connect(func(on: bool):
		if on:
			if hours_menu.current == "0" and minutes_menu.current == "0":
				hours_menu.select("1")
			read_target.call()
		else:
			draft.target_minutes = 0
		time_fold.slide_to(1.0 if on else 0.0, DROP))
	var target_fold := Fold.new(_padded(target_box, GAP), 1.0 if draft.project_id != "" else 0.0)
	form.add_child(target_fold)
	project_menu.chosen.connect(func(id: String, _r):
		draft.project_id = id
		target_fold.slide_to(1.0 if id != "" else 0.0, DROP)
		# A project with a home category takes its activity there.
		var home := t.category_for_project(id)
		if home:
			draft.category_id = home.id
			cat_menu.select(home.id))

	# Repeat: switched on, how often drops down, with the days of the week
	# for "Custom" and when it ends.
	var repeat_switch := Switch.new(draft.repeats())
	repeat_switch.accessibility_name = Text.t("timetable.repeats")
	_put(form, _row(Text.t("timetable.repeats"), repeat_switch))
	var repeat_box := UI.vbox(0)
	var how_options := []
	for r in ActivityData.REPEATS:
		if r != "never":
			how_options.append([r, Text.t("timetable.repeat." + r)])
	var how_menu := Dropdown.new(how_options, draft.repeat if draft.repeats() else DEFAULT_REPEAT, false, "", false).as_field()
	_put(repeat_box, _row(Text.t("timetable.how_often"), how_menu), 10)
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
	var week_fold := Fold.new(_padded(week_pills, 10), 1.0 if draft.repeat == "custom" else 0.0)
	repeat_box.add_child(week_fold)
	var end_menu := Dropdown.new([["never", Text.t("timetable.ends_never")], ["on", Text.t("timetable.ends_on")]],
		"on" if draft.until_day > 0 else "never", false, "", false).as_field()
	_put(repeat_box, _row(Text.t("timetable.ends"), end_menu), 10)
	var end_button := _field_button("calendar", "", func(): pass)
	var show_end := func():
		end_button.text = _day_text(maxi(draft.until_day, draft.day))
	end_button.pressed.connect(func():
		var got = await DatePicker.pick_day(Text.t("timetable.pick_end"), maxi(draft.until_day, draft.day), draft.day).closed
		if got != null:
			draft.until_day = int(got)
			show_end.call())
	show_end.call()
	var end_fold := Fold.new(_padded(_row(Text.t("timetable.until"), end_button), 10), 1.0 if draft.until_day > 0 else 0.0)
	repeat_box.add_child(end_fold)
	end_menu.chosen.connect(func(id: String, _r):
		if id == "on":
			if draft.until_day <= 0:
				draft.until_day = draft.day + 27
			show_end.call()
			end_fold.slide_to(1.0, DROP)
		else:
			draft.until_day = 0
			end_fold.slide_to(0.0, DROP))
	var repeat_fold := Fold.new(repeat_box, 1.0 if draft.repeats() else 0.0)
	form.add_child(repeat_fold)
	how_menu.chosen.connect(func(id: String, _r):
		draft.repeat = id
		week_fold.slide_to(1.0 if id == "custom" else 0.0, DROP))
	repeat_switch.toggled.connect(func(on: bool):
		draft.repeat = how_menu.current if on else "never"
		repeat_fold.slide_to(1.0 if on else 0.0, DROP))

	# Along the bottom: delete (editing) and save. No Cancel: the × in the
	# corner (or a tap outside) closes it without saving.
	var buttons := UI.hbox(10)
	if editing:
		var bin := UI.round_button("bin", Text.t("timetable.delete_activity"), func():
			_delete(a, day, m), UI.DANGER, UI.ON_COLOUR, 50)
		buttons.add_child(bin)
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
		elif target_switch.button_pressed and draft.target_minutes <= 0:
			Motion.shake(time_row, 8.0)
			return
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
## ongoing project's activity on today, and Done. Done is a long green
## button that ticks off just this day straight away: the popup closes
## (unsaved edits go, as with the ×) and the chip goes green under confetti.
## Once ticked, the button takes it back off instead; once a target is met
## by walks there's nothing to tick, so it says so.
static func _status(a: ActivityData, day: int, m: Modal, on_start_walk: Callable, on_done: Callable) -> Control:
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
			# White, so Done (below, green) is the one thing that stands out.
			var walk := UI.icon_text_button("walk", Text.t("timetable.start_walk"), "white")
			walk.pressed.connect(func():
				var from := walk.get_global_rect().get_center()
				m.close(null)
				on_start_walk.call(a, day, from))
			col.add_child(walk)
	var ticked: bool = p["ticked"]
	var met: bool = p["done"] and not ticked
	if met:
		var row := UI.hbox(10)
		var words := UI.label(Text.t("timetable.done"), 16, UI.INK, false, 800)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(words)
		row.add_child(UI.tag(Text.t("timetable.target_met"), UI.SUCCESS, UI.ON_COLOUR, 12))
		col.add_child(row)
	elif ticked:
		var undo := UI.icon_text_button("undo", Text.t("timetable.not_done"), "quiet")
		undo.pressed.connect(func():
			m.close(true)
			App.set_activity_done(a.id, day, false))
		col.add_child(undo)
	else:
		var done := UI.icon_text_button("check", Text.t("timetable.done"), "success")
		done.pressed.connect(func():
			m.close(true)
			if on_done.is_valid():
				on_done.call(a, day)
			else:
				App.set_activity_done(a.id, day, true))
		col.add_child(done)
	# Nothing to say about how it's going (no project): just the button,
	# not a box round it.
	if project == null and col.get_child_count() == 1:
		var only := col.get_child(0)
		col.remove_child(only)
		box.free()
		return only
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

	# The colour: a button that is just the colour, opening the picker.
	var swatch := Button.new()
	swatch.accessibility_name = Text.t("timetable.change_colour")
	swatch.custom_minimum_size = Vector2(72, 44)
	swatch.focus_mode = Control.FOCUS_ALL
	var show_colour := func():
		UI.style_button(swatch, draft.colour, UI.ON_COLOUR, 16)
	swatch.pressed.connect(func():
		var got = await Modal.colour(Text.t("timetable.colour"), draft.colour, func(col: Color):
			draft.colour = col
			show_colour.call()).closed
		if got is Color:
			draft.colour = got
		show_colour.call())
	show_colour.call()
	_put(form, _row(Text.t("timetable.colour"), swatch))

	# The projects that go here: chips (tap one to take it off), and a +
	# by the heading to add one of the rest.
	draft.projects.assign(draft.projects.filter(func(id): return App.state.project(id) != null))
	var head := UI.hbox(8)
	var caption := UI.caption(Text.t("timetable.default_projects"))
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(caption)
	var add := UI.ghost_button("plus", Text.t("timetable.add_project"), Callable(), UI.INK_SOFT, 32, 18)
	head.add_child(add)
	var section := UI.vbox(8)
	section.add_child(head)
	var chip_room := UI.vbox(0)
	section.add_child(chip_room)
	_put(form, section)
	var parts := {}
	var others := func() -> Array:
		return App.state.active_projects().filter(func(p): return not p.id in draft.projects)
	var show_chips := func():
		for child in chip_room.get_children():
			child.queue_free()
		add.disabled = others.call().is_empty()
		add.modulate.a = 0.35 if add.disabled else 1.0
		if draft.projects.is_empty():
			return
		var options := draft.projects.map(func(id): return [id, App.state.project(id).name, UI.series_colour(id)])
		var chips := ChoicePills.new(options, draft.projects.duplicate(), true)
		chips.chosen.connect(func(id: String):
			draft.projects.erase(id)
			parts["show"].call())
		chip_room.add_child(chips)
	parts["show"] = show_chips
	add.pressed.connect(func():
		var got = await _pick_project(others.call(), draft.id).closed
		if got is String:
			draft.projects.append(got)
			show_chips.call())
	show_chips.call()

	var buttons := UI.hbox(10)
	if editing:
		buttons.add_child(UI.round_button("bin", Text.t("timetable.delete_category"), func():
			_delete_category(c, m), UI.DANGER, UI.ON_COLOUR, 50))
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


## A popup listing `projects` to add to a category (`category_id`), each
## with its colour, and which category it's in now if another. Closes with
## the picked project's id, or null.
static func _pick_project(projects: Array, category_id: String) -> Modal:
	var m := Modal.open(360)
	m.header.add_child(m.heading_row(Text.t("timetable.add_project")))
	var list := UI.vbox(8)
	for p in projects:
		var label: String = p.name
		var home := App.state.timetable.category_for_project(p.id)
		if home and home.id != category_id:
			label = Text.t("timetable.project_in", {"project": p.name, "category": home.name})
		var b := UI.button(label, m.close.bind(p.id), "quiet")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 46
		b.add_theme_font_size_override("font_size", 15)
		b.icon = Icons.texture("dot", 12, Color.WHITE)
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, UI.series_colour(p.id))
		list.add_child(b)
	m.body.add_child(list)
	return m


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
