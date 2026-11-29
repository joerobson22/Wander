extends TestCase
## The timetable's rules: repeats, shared progress, category heights,
## deadlines and special days, and that it all survives a save.

const MON := 20570  # 2026-04-27, a Monday


func _activity(id: String, day: int, repeat: String = "never", project: String = "", target: int = 0) -> ActivityData:
	var a := ActivityData.new()
	a.id = id
	a.name = id
	a.category_id = "c1"
	a.day = day
	a.repeat = repeat
	a.project_id = project
	a.target_minutes = target
	a.created_unix = 100
	return a


func test_monday_is_monday() -> void:
	eq(Stats.weekday(MON), 0, "MON constant")


func test_repeats() -> void:
	var daily := _activity("d", MON, "daily")
	daily.until_day = MON + 9
	check(daily.occurs_on(MON) and daily.occurs_on(MON + 9), "daily runs to its end")
	check(not daily.occurs_on(MON - 1) and not daily.occurs_on(MON + 10), "daily not outside its run")
	var weekdays := _activity("w", MON, "weekdays")
	check(weekdays.occurs_on(MON + 4) and not weekdays.occurs_on(MON + 5), "weekdays skip Saturday")
	var weekly := _activity("k", MON + 2, "weekly")
	check(weekly.occurs_on(MON + 9) and not weekly.occurs_on(MON + 10), "weekly on its weekday")
	var custom := _activity("c", MON, "custom")
	custom.weekdays.assign([1, 3])
	check(custom.occurs_on(MON + 1) and custom.occurs_on(MON + 3) and not custom.occurs_on(MON + 2), "custom days")
	custom.skipped.append(MON + 8)
	check(not custom.occurs_on(MON + 8), "skipped day")
	eq(custom.next_on(MON + 4), MON + 10, "next after a skip")
	var once := _activity("o", MON)
	check(once.occurs_on(MON) and not once.occurs_on(MON + 7), "one-off")


func test_shared_progress() -> void:
	var s := GameState.new()
	var c := CategoryData.new()
	c.id = "c1"
	s.timetable.categories.append(c)
	var first := _activity("a1", MON, "never", "p", 60)
	var second := _activity("a2", MON, "never", "p", 60)
	second.created_unix = 200
	var open := _activity("a3", MON, "never", "p", 0)
	open.created_unix = 300
	s.timetable.activities.append_array([second, first, open])
	s.log_focus(MON, "p", "pet", "lake", 90 * 60)
	var p1 := Timetable.progress(s, first, MON)
	var p2 := Timetable.progress(s, second, MON)
	eq(p1["seconds"], 3600, "first fills first")
	check(p1["done"], "first done")
	eq(p2["seconds"], 1800, "second takes the rest")
	eq(p2["fraction"], 0.5, "second half full")
	eq(Timetable.progress(s, open, MON)["seconds"], 90 * 60, "no target counts the whole day")
	s.timetable.done[TimetableData.key("a2", MON)] = true
	check(Timetable.progress(s, second, MON)["done"], "ticked off by hand")


func test_rows_wanted_ignores_the_past() -> void:
	var t := TimetableData.new()
	for i in 3:
		t.activities.append(_activity("past%d" % i, MON - 3))
	t.activities.append(_activity("today", MON))
	var daily := _activity("daily", MON - 10, "daily")
	t.activities.append(daily)
	eq(Timetable.rows_wanted(t, "c1", MON), 2, "today has two")
	eq(Timetable.rows_wanted(t, "c1", MON + 1), 1, "tomorrow just the daily one")


func test_share_heights() -> void:
	var h := Timetable.share_heights([40.0, 200.0, 40.0], 300.0, 40.0, 150.0)
	eq(h.size(), 3)
	check(is_equal_approx(h[0] + h[1] + h[2], 300.0), "fills the room")
	check(h[1] <= 150.0 + 300.0 / 3.0 and h[1] > h[0], "busy band grows, capped")
	var tight := Timetable.share_heights([400.0, 400.0], 200.0, 40.0, 120.0)
	eq(tight[0], 100.0, "shares a squeeze")


func test_deadlines() -> void:
	var p := ProjectData.new()
	p.deadlines.assign([1000, 5000])
	eq(Timetable.deadline(p, 2000), 5000, "the one to come")
	eq(Timetable.deadline(p, 6000), 0, "passed: gone")
	p.completed_unix = 10
	eq(Timetable.deadline(p, 2000), 0, "completed: none")
	eq(Timetable.urgency(8 * 86400), "calm")
	eq(Timetable.urgency(3 * 86400), "soon")
	eq(Timetable.urgency(3600), "close")


func test_special_days() -> void:
	var list: Array = load_json("res://data/holidays.json")["holidays"]
	var christmas := Stats.date_day(2026, 12, 25)
	var found := Timetable.special_days(christmas, list, "")
	eq(found.size(), 1, "Christmas found")
	var new_year := Timetable.special_days(Stats.date_day(2027, 1, 1), list, "2000-01-01")
	eq(new_year.map(func(x): return x["id"]), ["birthday", "new_year"], "birthday first, New Year counts")
	eq(Timetable.special_days(Stats.date_day(2026, 6, 3), list, "").size(), 0, "ordinary day")


func test_special_runs() -> void:
	var list: Array = load_json("res://data/holidays.json")["holidays"]
	var dob := "2000-12-25"
	var special := {}
	for d in range(Stats.date_day(2026, 12, 20), Stats.date_day(2027, 1, 3)):
		var found := Timetable.special_days(d, list, "")
		if not found.is_empty():
			special[d] = found
	var runs := Timetable.special_runs(special)
	eq(runs.size(), 2, "Christmas is one run, New Year another")
	eq([runs[0]["id"], runs[0]["from"], runs[0]["to"]], ["christmas", Stats.date_day(2026, 12, 24), Stats.date_day(2026, 12, 26)], "Christmas runs 24th to 26th")
	eq(runs[1]["id"], "new_year", "New Year after")
	# A birthday on Christmas Day splits it: the first special day wins.
	special.clear()
	for d in range(Stats.date_day(2026, 12, 23), Stats.date_day(2026, 12, 28)):
		var found := Timetable.special_days(d, list, dob)
		if not found.is_empty():
			special[d] = found
	eq(Timetable.special_runs(special).map(func(r): return r["id"]), ["christmas", "birthday", "christmas"], "birthday splits Christmas")
	eq(Timetable.special_runs({}).size(), 0, "no special days, no runs")


func test_saves_and_loads() -> void:
	var s := GameState.new()
	var c := CategoryData.new()
	c.id = "c1"
	c.name = "Revision"
	c.colour = Color("#7c62c9")
	c.projects.assign(["p"])
	s.timetable.categories.append(c)
	var a := _activity("a", MON, "custom", "p", 90)
	a.weekdays.assign([0, 2])
	a.until_day = MON + 30
	a.skipped.assign([MON + 2])
	s.timetable.activities.append(a)
	s.timetable.done["a@%d" % MON] = true
	s.timetable.set_up = true
	var p := ProjectData.new()
	p.id = "p"
	p.deadlines.assign([123456])
	s.projects.append(p)
	var back := SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(s))))
	var b := back.timetable.activity("a")
	eq(b.to_dict(), a.to_dict(), "activity round trip")
	eq(back.timetable.categories[0].to_dict(), c.to_dict(), "category round trip")
	check(back.timetable.done.has("a@%d" % MON) and back.timetable.set_up, "marks round trip")
	eq(back.projects[0].deadlines, [123456] as Array[int], "deadlines round trip")


func test_old_save_has_empty_timetable() -> void:
	var d := SaveSystem.to_dict(GameState.new())
	d.erase("timetable")
	var back := SaveSystem.from_dict(d)
	check(back != null and back.timetable.activities.is_empty() and not back.timetable.set_up, "loads without one")
