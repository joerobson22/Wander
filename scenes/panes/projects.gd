extends Pane
## Projects, to the right of the focus screen. Its title row has a green +
## in the top right to start a new project (the same popup as choosing a
## focus). Under three headline rings (how many there are, or for all of
## them the share done; the focus time they took; the biggest by focus
## time), "Filter by" (ongoing, completed or all) and "Sort by" sit side by
## side, and everything follows them: each project in a list of its own
## that scrolls, in the order picked.
## Each project shows just its header (status, name, focus time, and its
## category and deadline, or a completed one's grade) until tapped, when it
## opens out downwards; tap its header to fold it again. Every header puts
## the name and time in the same place. Opened out, its bottom has a red
## bin to delete it (with a few seconds to undo) and a green Complete (it
## flashes green under confetti, then fades), or a grey Reopen for one
## that's done. Once it has faded the list closes up; showing them all, it
## comes back where it now belongs, fading in as it rises into place. (You
## swipe this screen to move between screens, so projects aren't swiped.)
## Tap the circled "?" in a completed project's top right to give it a
## grade (GCSE, A-Level or university); its badge then shows there instead,
## and tapping that changes it.

static func sorts() -> Array:
	return [
		["last_focus", Text.t("sort.last_focus")], ["created", Text.t("sort.date_created")], ["focus", Text.t("sort.focus_time")],
		["gifts", Text.t("sort.most_gifts")], ["grade", Text.t("sort.grade")], ["name", Text.t("sort.a_to_z")],
	]


static func filters() -> Array:
	return [
		["ongoing", Text.t("projects.ongoing")], ["completed", Text.t("projects.completed")], ["all", Text.t("projects.all")],
	]
const SORT_KEY := "completed_sort"
const FILTER_KEY := "projects_filter"
## The least height the list gets: about one project panel.
const LIST_MIN := 170.0

## Which grading scale the picker opens on; remembered while the app runs.
var _scale := ""
var _list: VBoxContainer
## A project mid-swipe-action: the screen waits for it before rebuilding.
var _busy := false
## The projects opened out, by id; kept while the app runs.
var _open := {}


func build() -> void:
	_list = null
	var col := frame(720)
	var head := title_row(Text.t("projects.title"))
	var add := UI.round_button("plus", Text.t("projects.new_project"), _new_project, UI.ACCENT, UI.ON_ACCENT, 44)
	head.add_child(add)
	col.add_child(head)
	var listed := shown_projects()
	var stats: Control = null
	if not listed.is_empty():
		stats = _stats(listed)
		col.add_child(stats)

	# "Filter by" and "Sort by", side by side on the left, each named in
	# small muted words above it.
	var list_head := UI.hbox(12)
	var filter := Dropdown.new(filters(), _filter(), false, "", false)
	filter.accessibility_name = Text.t("projects.filter_by")
	filter.chosen.connect(func(option, _r):
		App.set_setting(FILTER_KEY, option))
	list_head.add_child(_named(Text.t("projects.filter_by"), filter))
	var sort := Dropdown.for_setting(sorts(), SORT_KEY, sort_by(), true)
	sort.prefix = ""
	sort.select(sort_by())
	sort.accessibility_name = Text.t("common.sort_by")
	sort.chosen.connect(func(_by, _reversed):
		_fill_list()
		if scroll:
			scroll.scroll_vertical = 0)
	list_head.add_child(_named(Text.t("common.sort_by"), sort))
	col.add_child(list_head)

	if listed.is_empty():
		var empty := UI.card(UI.SURFACE, 24)
		var v := UI.vbox(6)
		v.add_child(UI.label(Text.t({"ongoing": "projects.empty_title_ongoing", "completed": "projects.empty_title_completed", "all": "projects.empty_title_all"}[_filter()]), 20, UI.INK, true, 600))
		v.add_child(UI.para(Text.t({"ongoing": "projects.empty_body_ongoing", "completed": "projects.empty_body_completed", "all": "projects.empty_body_all"}[_filter()])))
		empty.add_child(v)
		col.add_child(empty)
		return

	_list = UI.vbox(14)
	var inner := UI.vbox(14)
	inner.add_child(_list)
	var holder := UI.shadow_scroll(inner)
	# Pane keeps this list's place when the screen rebuilds (e.g. on grading).
	scroll = holder.get_child(0)
	col.add_child(holder)
	_fill_list()
	_make_room(holder, stats, list_head, inner)


## A menu with its name in small muted words above it.
static func _named(caption: String, menu: Control) -> Control:
	var v := UI.vbox(4)
	v.size_flags_vertical = Control.SIZE_SHRINK_END
	var l := UI.label(caption, 12, UI.INK_FAINT, false, 700)
	v.add_child(l)
	v.add_child(menu)
	return v


## The saved sort, or Last focus (also for an order this screen no longer has).
static func sort_by() -> String:
	var by := str(App.state.settings.get(SORT_KEY, ""))
	for o in sorts():
		if o[0] == by:
			return by
	return sorts()[0][0]


## The + in the top right: the new project popup (the one choosing a focus
## uses). The new project opens out in the list, rising into place; when
## the list shows only completed ones, it switches to ongoing to show it.
func _new_project() -> void:
	var m := Modal.open(420)
	ChooseFocus.fill_new_project(m, func(p: ProjectData):
		_open[p.id] = true
		if _filter() == "completed":
			App.set_setting(FILTER_KEY, "ongoing")
		else:
			rebuild()
		if _list == null:
			return
		for r in _list.get_children():
			if r.get_meta("project_id", "") == p.id:
				(r as SwipeRow).arrive()
				if scroll:
					scroll.ensure_control_visible(r))


func _filter() -> String:
	var f := str(App.state.settings.get(FILTER_KEY, "ongoing"))
	return f if f in ["ongoing", "completed", "all"] else "ongoing"


## The projects the menu in the top right asks for.
func shown_projects() -> Array[ProjectData]:
	match _filter():
		"completed":
			return App.state.completed_projects()
		"all":
			return App.state.projects.duplicate()
		_:
			return App.state.active_projects()


## A rebuild mid-swipe would cut its animation short: it waits for the end.
func _on_state_changed() -> void:
	if _busy:
		mark_dirty()
		return
	super()


## On a screen too short for the stats and a whole project under them, the
## stats and the list's heading (Filter by and Sort by) go to the top
## of the list, in that order, and scroll away with it, so there's always
## room for the list itself.
func _make_room(holder: Control, stats: Control, list_head: Control, inner: VBoxContainer) -> void:
	await get_tree().process_frame
	if not is_instance_valid(holder) or holder.size.y >= LIST_MIN:
		return
	for c in [stats, list_head]:
		c.get_parent().remove_child(c)
		inner.add_child(c)
	inner.move_child(stats, 0)
	inner.move_child(list_head, 1)


## The three headline numbers for the projects shown, each in a ring the
## size of the Gifts screen's, so the two panels match: how many (or for all
## of them, the share done), their focus time and the biggest. Times show
## just their biggest unit ("1.5h", Stats.format_short) to fit in a ring.
func _stats(listed: Array[ProjectData]) -> StatPanel:
	var panel := StatPanel.new(3)
	var d := StatPanel.ring_size(size)
	var total := 0
	var graded := 0
	var done := 0
	var biggest: ProjectData = null
	var biggest_s := -1
	for p in listed:
		var s := App.state.project_seconds(p.id)
		total += s
		if p.is_complete():
			done += 1
			if p.grade != "":
				graded += 1
		if s > biggest_s:
			biggest = p
			biggest_s = s
	match _filter():
		"all":
			panel.add(StatPanel.icon_value("check", "%d%%" % floori(100.0 * done / maxi(listed.size(), 1)), UI.SUCCESS, d),
				Text.t("projects.complete"), Text.t("projects.x_of_y", {"x": done, "y": listed.size()}))
		"completed":
			panel.add(StatPanel.icon_value("check", str(listed.size()), UI.SUCCESS, d), Text.t("projects.completed"),
				Text.t("projects.graded", {"n": graded}))
		_:
			panel.add(StatPanel.icon_value("hourglass", str(listed.size()), UI.SERIES[1], d), Text.t("projects.ongoing"))
	panel.add(StatPanel.icon_value("clock", Stats.format_short(total), Content.rarity_colour("rare"), d), Text.t("projects.focus_time"),
		Text.t("projects.focus_time_note"))
	panel.add(StatPanel.icon_value("trophy", Stats.format_short(biggest_s), Content.rarity_colour("epic"), d), Text.t("projects.biggest"),
		biggest.name)
	return panel


## The pictures behind the numbers fade in each time you come to the
## screen, as the rings fill on Gifts.
func _on_shown() -> void:
	for c in find_children("*", "StatPanel", true, false):
		(c as StatPanel).sweep()


## Refills the list in the saved order, without rebuilding the rest.
func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var by := sort_by()
	var reversed := bool(App.state.settings.get(SORT_KEY + "_reversed", false))
	for p in sort_projects(shown_projects(), by, reversed):
		var panel := ProjectPanel.new(p, true, false, Callable(), true, _open.has(p.id))
		panel.grade_pressed.connect(_pick_grade)
		panel.toggled.connect(func(open: bool):
			if open:
				_open[p.id] = true
			else:
				_open.erase(p.id))
		var row := ProjectSwipes.row(panel, p)
		row.swipeable = false
		row.set_meta("project_id", p.id)
		panel.acted.connect(_on_swiped.bind(row, p.id))
		_list.add_child(row)


func _on_swiped(direction: int, row: SwipeRow, id: String) -> void:
	var p := App.state.project(id)
	if p == null or _busy:
		row.spring_back()
		return
	_busy = true
	await ProjectSwipes.act(direction, row, id)
	_busy = false
	if shown:
		rebuild()
		# Still listed (showing them all): it rejoins where it now belongs.
		for r in _list.get_children() if _list else []:
			if r.get_meta("project_id", "") == id:
				r.arrive()


## Last focus puts the project walked for most recently first (those not
## walked yet last); date created the newest; focus time and most gifts the
## most; grade the best (Content.grade_rank) with ungraded last; A–Z is by
## name. Ties go newest first. `reversed` flips the whole order.
static func sort_projects(projects: Array, by: String, reversed: bool) -> Array:
	var key := func(p: ProjectData) -> Array:
		var first: Array
		match by:
			"last_focus":
				first = [-p.last_walked_unix]
			"created":
				first = [-p.created_unix]
			"focus":
				first = [-App.state.project_seconds(p.id)]
			"gifts":
				var n := 0
				for count in App.state.project_gifts(p.id).values():
					n += int(count)
				first = [-n]
			"grade":
				first = Content.grade_rank(p.grade if p.is_complete() else "")
			_:
				first = [p.name.to_lower()]
		return first + [-maxi(p.completed_unix, p.created_unix), p.name.to_lower()]
	var keys := {}
	for p in projects:
		keys[p] = key.call(p)
	var out := projects.duplicate()
	out.sort_custom(func(a, b): return keys[a] < keys[b])
	if reversed:
		out.reverse()
	return out


func _pick_grade(project_id: String) -> void:
	var p := App.state.project(project_id)
	if p == null:
		return
	var current := Content.grade(p.grade)
	if _scale == "":
		_scale = current.get("scale", Content.grade_scales[0]["id"])
	var m := Modal.open(440)
	m.body.add_child(m.heading_row(Text.t("projects.grade_title", {"project": p.name})))
	var tabs := UI.hbox(6)
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var fill := func(scale_id: String):
		_scale = scale_id
		for c in tabs.get_children() + grid.get_children():
			c.get_parent().remove_child(c)
			c.queue_free()
		for s in Content.grade_scales:
			var tab := UI.pill_button(s["name"], s["id"] == scale_id, Callable())
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.set_meta("scale", s["id"])
			tabs.add_child(tab)
		for s in Content.grade_scales:
			if s["id"] != scale_id:
				continue
			for g in s["grades"]:
				grid.add_child(_grade_choice("%s/%s" % [s["id"], g["id"]], p, m))
	m.body.add_child(tabs)
	m.body.add_child(grid)
	# The tabs are remade on each switch, so they're wired up as they arrive.
	tabs.child_entered_tree.connect(func(tab: Node):
		if tab is Button:
			tab.pressed.connect(func(): fill.call(tab.get_meta("scale"))))
	fill.call(_scale)
	if p.grade != "":
		m.body.add_child(UI.button(Text.t("projects.remove_grade"), func():
			App.set_grade(p.id, "")
			m.close(), "quiet"))


func _grade_choice(ref: String, p: ProjectData, m: Modal) -> Control:
	var g := Content.grade(ref)
	var b := Button.new()
	b.custom_minimum_size = Vector2(66, 72)
	b.accessibility_name = g.get("name", "")
	var on := p.grade == ref
	UI.style_button(b, UI.ACCENT_SOFT if on else UI.SURFACE_SOFT, UI.INK, 18)
	if on:
		for state in ["normal", "hover"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(state)
			sb.set_border_width_all(2)
			sb.border_color = UI.ACCENT
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(UI.grade_badge(ref, 46))
	UI.ignore_mouse(centre)
	b.add_child(centre)
	b.pressed.connect(func():
		App.set_grade(p.id, ref)
		m.close()
		Toast.show_text(Text.t("projects.graded_toast", {"project": p.name, "grade": g.get("label", "")}), "star"))
	return b
