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
