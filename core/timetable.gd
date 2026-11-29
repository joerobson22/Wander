class_name Timetable
extends RefCounted
## What the timetable shows, worked out from the saved state: which chips
## are on a day, how far along each is, how tall each category needs to be,
## the deadlines on a day and the special days. Everything takes the state
## (and today) as arguments, so it can be tested.

## How far ahead the timetable reaches, in days.
const AHEAD := 365
## Deadline badges: more than this many days left is green...
const CALM_DAYS := 7
## ...more than this many amber, and fewer red.
const CLOSE_DAYS := 2


## The activities on `day` in a category ("" for every category), in a
## steady order: oldest first.
static func on_day(t: TimetableData, day: int, category_id: String = "") -> Array[ActivityData]:
	var out: Array[ActivityData] = []
	for a in t.activities:
		if (category_id == "" or a.category_id == category_id) and a.occurs_on(day):
			out.append(a)
	out.sort_custom(func(x, y): return [x.created_unix, x.id] < [y.created_unix, y.id])
	return out


## How an activity's `day` is going:
## {"seconds": focus counted towards it, "target": seconds aimed for (0 for
## none), "fraction": 0..1 of the target, "done": met or ticked off,
## "ticked": ticked off by hand}.
## Walks for its project that day count. Two activities for one project on
## one day share them: the first (in category order, then oldest first)
## fills to its target, then the next. One with no target counts the day's
## whole focus on its project.
static func progress(state: GameState, a: ActivityData, day: int) -> Dictionary:
	var t := state.timetable
	var ticked := t.done.has(TimetableData.key(a.id, day))
	var target := a.target_minutes * 60 if a.project_id != "" else 0
	var out := {"seconds": 0, "target": target, "fraction": 1.0 if ticked else 0.0, "done": ticked, "ticked": ticked}
	if a.project_id == "":
		return out
	var left := int(state.days.get(day, {}).get("projects", {}).get(a.project_id, 0))
	if target == 0:
		out["seconds"] = left
		return out
	for other in sharing(t, a.project_id, day):
		if other == a:
			break
		if other.target_minutes > 0:
			left -= mini(left, other.target_minutes * 60)
	out["seconds"] = mini(left, target)
	if not ticked:
		out["fraction"] = clampf(float(out["seconds"]) / float(target), 0.0, 1.0)
		out["done"] = out["seconds"] >= target
	return out


## The activities for `project_id` on `day`, in the order they share its
## focus: top category first, then oldest first.
static func sharing(t: TimetableData, project_id: String, day: int) -> Array[ActivityData]:
	var out: Array[ActivityData] = []
	for c in t.categories:
		for a in on_day(t, day, c.id):
			if a.project_id == project_id:
				out.append(a)
	return out


## The most chips a category has on any day from `today` to AHEAD days on:
## how many rows it wants. Past days never count, so history can't stretch it.
static func rows_wanted(t: TimetableData, category_id: String, today: int) -> int:
	var counts := {}
	var most := 0
	for a in t.activities:
		if a.category_id != category_id:
			continue
		if not a.repeats():
			if a.day >= today and a.day <= today + AHEAD and not a.day in a.skipped:
				counts[a.day] = int(counts.get(a.day, 0)) + 1
				most = maxi(most, counts[a.day])
			continue
		var from := maxi(today, a.day)
		var to := today + AHEAD if a.until_day == 0 else mini(a.until_day, today + AHEAD)
		for d in range(from, to + 1):
			if a.occurs_on(d):
				counts[d] = int(counts.get(d, 0)) + 1
				most = maxi(most, counts[d])
	return most


## How tall each category gets, given `room` to share out: each wants
## `want` (in the same units, already at least its least height `least`).
## Everyone gets their least height first; what's left goes to those that
## want more, evenly, but none past `cap`. Room still left over is shared
## out evenly so the bands fill the space. Returns one height per wish.
static func share_heights(wants: Array, room: float, least: float, cap: float) -> Array[float]:
	var n := wants.size()
	var out: Array[float] = []
	if n == 0:
		return out
	for i in n:
		out.append(least)
	var left := room - least * n
	if left <= 0.0:
		# Not even room for the least: everyone shrinks alike.
		for i in n:
			out[i] = maxf(0.0, room / n)
		return out
	# Water-fill the wishes, capped.
	var wanting: Array[int] = []
	for i in n:
		if minf(float(wants[i]), cap) > out[i] + 0.01:
			wanting.append(i)
	while left > 0.01 and not wanting.is_empty():
		var each := left / wanting.size()
		var still: Array[int] = []
		for i in wanting:
			var goal := minf(float(wants[i]), cap)
			var give := minf(each, goal - out[i])
			out[i] += give
			left -= give
			if out[i] < goal - 0.01:
				still.append(i)
		wanting = still
	# Whatever's left fills the bands evenly.
	if left > 0.01:
		for i in n:
			out[i] += left / n
	return out


# --- Deadlines -----------------------------------------------------------------

## The project's deadline still to come (unix), or 0: one that has passed,
## or a completed project's, no longer counts.
static func deadline(p: ProjectData, now: int) -> int:
	if p == null or p.is_complete() or p.deadlines.is_empty():
		return 0
	var last: int = p.deadlines.back()
	return last if last > now else 0


## Every deadline on local `day`, past or to come, soonest first:
## [{"project": ProjectData, "unix": int, "past": bool}]. Earlier
## deadlines that were moved on stay where they were, as history.
static func deadlines_on(state: GameState, day: int, now: int, bias: int) -> Array:
	var out := []
	for p in state.projects:
		for unix in p.deadlines:
			if Stats.local_day(unix, bias) == day:
				out.append({"project": p, "unix": unix, "past": unix <= now})
	out.sort_custom(func(x, y): return x["unix"] < y["unix"])
	return out


## The most deadlines on any one day from today on.
static func deadline_rows(state: GameState, today: int, bias: int) -> int:
	var counts := {}
	var most := 0
	for p in state.projects:
		for unix in p.deadlines:
			var d := Stats.local_day(unix, bias)
			if d >= today:
				counts[d] = int(counts.get(d, 0)) + 1
				most = maxi(most, counts[d])
	return most


## How close a deadline is, for its badge's colour: "calm" (over a week),
## "soon" (two days to a week) or "close" (under two days).
static func urgency(seconds_left: int) -> String:
	if seconds_left > CALM_DAYS * Stats.SECONDS_PER_DAY:
		return "calm"
	if seconds_left > CLOSE_DAYS * Stats.SECONDS_PER_DAY:
		return "soon"
	return "close"


## The time left as its biggest whole unit: "12d", "7h" or "45m".
static func left_text(seconds_left: int) -> String:
	@warning_ignore("integer_division")
	var days := seconds_left / Stats.SECONDS_PER_DAY
	if days >= 1:
		return Text.t("dates.long.days", {"n": days})
	@warning_ignore("integer_division")
	var hours := seconds_left / 3600
	if hours >= 1:
		return Text.t("dates.long.hours", {"n": hours})
	@warning_ignore("integer_division")
	return Text.t("dates.long.minutes", {"n": maxi(1, seconds_left / 60)})


# --- Special days --------------------------------------------------------------

## The days the app celebrates that fall on local `day` (your birthday
## first): [{"id", "name", "colour"}].
static func special_days(day: int, list: Array, dob: String) -> Array:
	var out := []
	var date := Stats.day_date(day)
	for h in list:
		if not h.has("colour"):
			continue
		# A holiday on for any part of the day counts (New Year is minutes long).
		for minute in [0, 12 * 60, 24 * 60 - 1]:
			var t := {"year": date["year"], "month": date["month"], "day": date["day"], "hour": floori(minute / 60.0), "minute": minute % 60}
			if Holidays.is_on(h, t, dob):
				out.append({"id": str(h["id"]), "name": str(h.get("name", "")), "colour": Color(str(h["colour"]))})
				break
	return out


## Groups special days ({day: special_days()}) into runs of days in a row
## whose first special day is the same one, so a holiday of several days
## (Christmas, Easter) is drawn as one: [{"id", "from", "to", "name",
## "colour"}, ...] in order.
static func special_runs(special: Dictionary) -> Array[Dictionary]:
	var days := special.keys()
	days.sort()
	var out: Array[Dictionary] = []
	for d in days:
		var s: Dictionary = special[d][0]
		if not out.is_empty() and out[-1]["to"] == d - 1 and out[-1]["id"] == s["id"]:
			out[-1]["to"] = d
		else:
			out.append({"id": s["id"], "from": d, "to": d, "name": s["name"], "colour": s["colour"]})
	return out
