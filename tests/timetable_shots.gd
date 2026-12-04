extends "res://tests/smoke.gd"
## Pictures of the timetable and deadlines to look over, and checks that
## they draw without script errors:
##   godot --path . -s tests/timetable_shots.gd -- --shots=<dir>


func _run() -> void:
	await process_frame
	await process_frame
	_fill_sample_data()
	_fill_timetable()
	var main := _main()
	var app := _app()
	app.state.settings["location"] = "off"
	app.set_setting("debug_hour", 12.0)
	app.set_setting("debug_theme", "light")
	await _wait(30)
	_class("res://ui/modal.gd").close_all()
	await _wait(20)
	for phone in [true, false]:
		app.set_setting("debug_phone_view", phone)
		await _wait(40)
		var tag := "phone" if phone else "desktop"
		app.go("timetable")
		await _wait(90)
		await _shot("%s_timetable" % tag)
		var pane: Node = main._panes[Vector2i(1, 1)]
		check(pane.visible and pane.shown, "the timetable shows (%s)" % tag)
		check(pane._grid.first_shown() == app.today(), "the timetable opens on today (%s)" % tag)
		# Christmas (three days) and Easter (over a weekend) as one outline.
		for holiday in ["christmas", "easter"]:
			var day := _next_day(holiday)
			if day < 0:
				continue
			pane._grid.show_day(day - 1)
			await _wait(20)
			await _shot("%s_%s" % [tag, holiday])
			# Part scrolled off: the name stays on show.
			pane._grid._scroll.scroll_horizontal += int(pane._grid._col * 1.6)
			await _wait(20)
			await _shot("%s_%s_scrolled" % [tag, holiday])
		pane._grid.show_day(app.today())
		await _wait(20)
		app.go("projects")
		await _wait(50)
		await _shot("%s_projects" % tag)
		app.go("timetable")
		await _wait(60)
		var forms := _class("res://scenes/panes/timetable_forms.gd")
		forms.edit_activity(null, app.today(), Callable())
		await _wait(40)
		await _shot("%s_new_activity" % tag)
		_close_modal()
		await _wait(20)
		var weekly: Object = app.state.timetable.activity("a_gym")
		forms.edit_activity(app.state.timetable.activity("a_stats"), app.today(), func(_a, _d, _f): pass)
		await _wait(40)
		await _shot("%s_edit_activity" % tag)
		var menus: Array = _all(_class("res://ui/modal.gd").top(), func(n): return _is(n, "dropdown.gd"))
		check(menus.size() == 6, "project, category, target hours and minutes, how often and ends are menus (%d)" % menus.size())
		if menus.size() >= 2:
			menus[0]._open()
			await _wait(30)
			await _shot("%s_project_menu" % tag)
			menus[0]._close()
			await _wait(20)
		_close_modal()
		await _wait(20)
		forms.edit_activity(weekly, weekly.next_on(app.today()), Callable())
		await _wait(40)
		await _shot("%s_edit_repeating" % tag)
		_close_modal()
		await _wait(20)
		forms.edit_category(app.state.timetable.categories[1])
		await _wait(40)
		await _shot("%s_category" % tag)
		_close_modal()
		await _wait(20)
		_class("res://ui/components/date_picker.gd").pick_moment("Deadline for Statistics", app.now() + 5 * 86400, app.now(), true)
		await _wait(40)
		await _shot("%s_date_picker" % tag)
		_close_modal()
		await _wait(20)
		if phone:
			pane._flip()
			await _wait(25)
			await _shot("phone_turning")
			await _wait(40)
			await _shot("phone_sideways")
			var xmas := _next_day("christmas")
			if xmas >= 0:
				pane._grid.show_day(xmas - 1)
				await _wait(20)
				await _shot("phone_sideways_christmas")
				pane._grid.show_day(app.today())
				await _wait(20)
			forms.edit_activity(app.state.timetable.activity("a_stats"), app.today(), Callable())
			await _wait(40)
			await _shot("phone_sideways_popup")
			var side_menus: Array = _all(_class("res://ui/modal.gd").top(), func(n): return _is(n, "dropdown.gd"))
			if side_menus.size() >= 2:
				side_menus[2]._open()
				await _wait(30)
				await _shot("phone_sideways_menu")
				side_menus[2]._close()
				await _wait(20)
			_close_modal()
			await _wait(20)
			pane._flip()
			await _wait(60)
	await _more_popups()
	await _done_activities()
	await _scroll_days()
	app.set_setting("debug_phone_view", false)
	app.set_setting("debug_theme", "dark")
	await _wait(30)
	app.go("timetable")
	await _wait(60)
	await _shot("dark_timetable")
	app.set_setting("debug_theme", "auto")
	app.set_setting("debug_hour", -1.0)
	print("TIMETABLE SHOTS FAIL" if _failed else "TIMETABLE SHOTS OK")
	quit(1 if _failed else 0)


## The first day of the next run of a special day, or -1 past a year.
func _next_day(id: String) -> int:
	var today: int = _app().today()
	var list: Array = root.get_node("Content").holidays
	for d in range(today, today + 366):
		for found in _class("res://core/timetable.gd").special_days(d, list, ""):
			if found["id"] == id:
				return d
	return -1


## The rest of the popups, on a phone: the repeat question, deleting a
## category, picking a day, a category's colour, and "Add category" beside
## the timetable on its side.
func _more_popups() -> void:
	var app := _app()
	app.set_setting("debug_phone_view", true)
	await _wait(40)
	app.go("timetable")
	await _wait(60)
	var forms := _class("res://scenes/panes/timetable_forms.gd")
	var modal := _class("res://ui/modal.gd")
	forms._ask_scope(false)
	await _wait(40)
	await _shot("phone_repeat_question")
	_close_modal()
	await _wait(20)
	var words := _class("res://core/text.gd")
	modal.confirm(words.t("timetable.delete_category_title", {"name": "Events"}),
		words.count("timetable.delete_category_body", 2), words.t("common.delete"))
	await _wait(40)
	await _shot("phone_delete_category")
	_close_modal()
	await _wait(20)
	_class("res://ui/components/date_picker.gd").pick_day("Which day?", app.today() + 3, -1)
	await _wait(40)
	await _shot("phone_pick_day")
	_close_modal()
	await _wait(20)
	forms.edit_category(null)
	await _wait(40)
	await _shot("phone_new_category")
	forms._pick_project(app.state.active_projects(), "")
	await _wait(40)
	await _shot("phone_add_project")
	_close_modal()
	await _wait(20)
	_close_modal()
	await _wait(20)
	var pane: Node = _main()._panes[Vector2i(1, 1)]
	var map_rect: Rect2 = _class("res://ui/components/minimap.gd").main_map.rest_rect()
	for way in ["upright", "sideways"]:
		var turn: Rect2 = pane._toggle.get_global_rect()
		check(turn.end.x <= map_rect.position.x and absf(turn.get_center().y - map_rect.get_center().y) < 1.5, "%s, the turn button sits left of the map" % way)
		var adds: Array = _all(pane, func(n): return n is Button and n.is_visible_in_tree() and n.accessibility_name == "Add category")
		var pluses: Array = _all(pane, func(n): return n is Button and n.is_visible_in_tree() and n.accessibility_name == "Add an activity")
		check(adds.size() == 1 and pluses.size() == 1 and adds[0].get_global_rect().end.x <= pluses[0].get_global_rect().position.x
			and absf(adds[0].get_global_rect().get_center().y - pluses[0].get_global_rect().get_center().y) < 1.5, "%s, Add category is beside the + (%d)" % [way, adds.size()])
		if way == "upright":
			pane._flip()
			await _wait(70)
	await _shot("phone_sideways_tools")
	pane._flip()
	await _wait(70)


## Activities met and ticked: focus on today's projects, one ticked by hand,
## then a visit that fills the bars (mid-way, with confetti, and after).
func _done_activities() -> void:
	var app := _app()
	var t: Object = app.state.timetable
	var today: int = app.today()
	var projects: Array = app.state.projects
	app.go("projects")
	await _wait(50)
	# Chapter 2 edits (30m) met, Spanish vocab (1h) part way, the dinner ticked.
	for id in ["a_diss", "a_span", "a_stats"]:
		t.seen[t.key(id, today)] = 0.0
	app.state.log_focus(today, projects[0].id, app.state.pets[0].id if not app.state.pets.is_empty() else "", "forest", 1800)
	app.state.log_focus(today, projects[1].id, app.state.pets[0].id if not app.state.pets.is_empty() else "", "forest", 2400)
	t.done[t.key("a_bday", today + 1)] = true
	app.state_changed.emit()
	await _wait(20)
	app.go("timetable")
	await _wait(70)
	await _shot("phone_filling")
	for i in 6:
		await _wait(6)
		await _shot("phone_confetti_%d" % i)
	await _wait(90)
	await _shot("phone_done")
	var stats: Object = t.activity("a_diss")
	var forms := _class("res://scenes/panes/timetable_forms.gd")
	forms.edit_activity(stats, today, func(_a, _d, _f): pass)
	await _wait(40)
	await _shot("phone_edit_done")
	_close_modal()
	await _wait(20)
	# Done in the popup: no Cancel; a long green Done that ticks off just
	# that day, closes the popup and plays the chip going green. Spanish
	# vocab (part way) fills its bar first; the gym (repeating, no project)
	# just goes green, and only that day.
	var modal := _class("res://ui/modal.gd")
	var pane: Node = _main()._panes[Vector2i(1, 1)]
	for id in ["a_span", "a_gym"]:
		var a: Object = t.activity(id)
		var day: int = today if a.occurs_on(today) else a.next_on(today)
		pane._grid.show_day(maxi(today, day - 1))
		await _wait(20)
		var chip: Object = null
		for c in pane._grid.chips():
			if c.activity.id == id and c.day == day:
				chip = c
		check(chip != null, "%s has a chip" % id)
		if chip == null:
			continue
		pane._on_chip(chip)
		await _wait(40)
		var top: Node = modal.top()
		check(_find(top, func(n): return n is Button and n.text == "Cancel") == null, "the activity popup has no Cancel")
		var done: Button = _find(top, func(n): return n is Button and n.is_visible_in_tree() and n.accessibility_name == "Done")
		check(done != null, "%s's popup has Done" % id)
		if done == null:
			_close_modal()
			continue
		var width: float = done.get_global_rect().size.x
		check(width > top.body.get_global_rect().size.x * 0.75, "Done is long (%.0f)" % width)
		await _shot("phone_popup_done_%s" % id)
		var at := done.get_global_rect().get_center()
		await _drag(at, at, 1)
		await _wait(4)
		check(t.done.has(t.key(id, day)) and not modal.is_open(), "Done ticks it off and closes the popup")
		if id == "a_gym":
			check(not t.done.has(t.key(id, a.next_on(day + 1))), "just that day")
		for i in 5:
			await _shot("phone_completing_%s_%d" % [id, i])
			await _wait(7)
		await _wait(40)
		var now_chip: Object = null
		for c in pane._grid.chips():
			if c.activity.id == id and c.day == day:
				now_chip = c
		check(now_chip != null and now_chip._green == 1.0, "and its chip ends up green")
		await _shot("phone_completed_%s" % id)
		# Ticked: its popup offers to take it back off.
		pane._on_chip(now_chip)
		await _wait(40)
		check(_find(modal.top(), func(n): return n is Button and n.is_visible_in_tree() and n.accessibility_name == "Not done yet") != null, "a ticked one can be unticked")
		if id == "a_gym":
			await _shot("phone_popup_ticked")
		_close_modal()
		await _wait(20)
	pane._grid.show_day(today)
	await _wait(20)


## The days scroll like any list: a flick carries on and slows, and the
## wheel glides them sideways (there's no scrolling down the grid itself).
func _scroll_days() -> void:
	var app := _app()
	app.go("timetable")
	await _wait(40)
	var pane: Node = _main()._panes[Vector2i(1, 1)]
	var days: ScrollContainer = pane._grid._scroll
	pane._grid.show_day(app.today())
	await _wait(20)
	var mid: Vector2 = days.get_global_rect().get_center()
	await _drag(mid + Vector2(50, 0), mid - Vector2(50, 0), 6)
	var let_go := days.scroll_horizontal
	await _wait(8)
	check(days.scroll_horizontal > let_go + 8, "a flick across the days carries on (%d, then %d)" % [let_go, days.scroll_horizontal])
	await _wait(160)
	var settled := days.scroll_horizontal
	await _wheel(mid, MOUSE_BUTTON_WHEEL_DOWN)
	var early := days.scroll_horizontal
	await _wait(30)
	check(early > settled and days.scroll_horizontal > early, "the wheel glides the days sideways (%d, %d, %d)" % [settled, early, days.scroll_horizontal])
	pane._grid.show_day(app.today())
	await _wait(20)


## A timetable like a revision plan: four categories, projects in some,
## one-off and repeating activities, a deadline or two.
func _fill_timetable() -> void:
	var app := _app()
	app.set_up_timetable()
	var t: Object = app.state.timetable
	var today: int = app.today()
	var projects: Array = app.state.projects
	# Coursework: Dissertation and Portfolio; Revision: Statistics and Spanish.
	t.categories[0].projects.assign([projects[0].id, projects[2].id])
	t.categories[1].projects.assign([projects[3].id, projects[1].id])
	var made := [0]
	var add := func(id: String, name: String, cat: int, day: int, project: int = -1, target: int = 0, repeat: String = "never") -> Object:
		var a: Object = _class("res://core/models/activity_data.gd").new()
		a.id = id
		a.name = name
		a.category_id = t.categories[cat].id
		a.day = day
		a.project_id = projects[project].id if project >= 0 else ""
		a.target_minutes = target
		a.repeat = repeat
		made[0] += 1
		a.created_unix = 1000 + made[0]
		t.activities.append(a)
		return a
	add.call("a_diss", "Chapter 2 edits", 0, today, 0, 30)
	add.call("a_stats", "Stats: 2 lectures", 1, today, 3, 120)
	add.call("a_span", "Spanish vocab", 1, today, 1, 60)
	add.call("a_past1", "Lit review", 0, today - 2, 0, 60)
	add.call("a_past2", "Stats past paper", 1, today - 1, 3, 90)
	add.call("a_port", "Portfolio shoot", 0, today + 2, 2, 90)
	add.call("a_quiz", "Pub quiz", 2, today + 3)
	add.call("a_bday", "Dinner with Adam", 2, today + 1)
	var gym: Object = add.call("a_gym", "5k run", 3, today - 6, -1, 0, "custom")
	gym.weekdays.assign([0, 2, 4])
	add.call("a_lec", "Lecture", 0, today + 1, -1, 0, "weekdays")
	add.call("a_more", "Flashcards", 1, today + 1, 1, 30)
	add.call("a_more2", "Past paper", 1, today + 1, 3, 60)
	t.done["a_past1@%d" % (today - 2)] = true
	projects[3].deadlines.assign([app.now() + 4 * 86400 + 3600])
	projects[0].deadlines.assign([app.now() + 12 * 86400])
	projects[1].deadlines.assign([app.now() + 30 * 3600])
	app.state_changed.emit()
