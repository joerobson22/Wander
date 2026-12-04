extends Pane
## The timetable, in the corner between projects (to its left) and stats
## (above it). Its title row has the + to add an activity on the right, with
## "Add category" just before it. On phones a switch on the same row as the
## app's map, just to its left, turns the timetable on its side (it stays in
## that spot either way round): only the timetable
## turns (the app stays as it is), so its bottom sits along the screen's
## right edge and it shows 7 days instead of 4, sliding round and spreading
## out as it goes (docs/adr/0002). Popups opened from it turn with it.
## Under the title the grid (TimetableGrid) opens on today, with days gone
## by just off to the left. Tap a chip to edit its activity, a category's
## tab to edit the category, a deadline to move it. Each visit, the bars of
## activities you've focused on since you last looked fill up, and any that
## reached their target turn green with confetti.

const SIDEWAYS_KEY := "timetable_sideways"
const DAYS_UPRIGHT := 4.0
const DAYS_SIDEWAYS := 7.0
const DAYS_WIDE := 7.0
const TURN_TIME := 0.55
const CARD_RADIUS := 22

var _turn: Control
var _grid: TimetableGrid
var _toggle: Button
var _add: Button
var _add_category: Button
var _head: HBoxContainer
var _head_fold: Fold
var _card: PanelContainer
## On its side: the same two buttons (+ and Add category) on the map's row,
## left of the turn button, upright on the screen like it (the title row
## folds away).
var _tools: HBoxContainer
## Its gap from the map's left edge.
const TOGGLE_GAP := 12.0
## The buttons on the map's row are a little smaller than the title row's.
const TOOL_SIZE := 40
## 0 upright to 1 on its side (animates).
var _t := 0.0
var _day_seen := 0
## Where the grid was scrolled to, kept while the app runs.
var _first_shown := -1
## Activities just ticked off in their popup ({key: how full the bar was}),
## waiting for their chips to play it.
var _completing: Dictionary = {}


func _ready() -> void:
	super()
	var timer := Timer.new()
	timer.wait_time = 30.0
	timer.autostart = true
	# Past midnight, today moves on.
	timer.timeout.connect(func():
		if shown and App.today() != _day_seen:
			rebuild())
	add_child(timer)


func build() -> void:
	App.set_up_timetable()
	_day_seen = App.today()
	_t = 1.0 if _sideways() else 0.0
	_turn = Control.new()
	_turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_turn)
	var col := UI.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn.add_child(col)
	var head := title_row(Text.t("timetable.title"))
	_head = head
	var room_for_more := App.state.timetable.categories.size() < TimetableData.MAX_CATEGORIES
	if room_for_more:
		_add_category = UI.round_button("category_add", Text.t("timetable.add_category"), func(): TimetableForms.edit_category(null), UI.SURFACE, UI.INK, 44)
		head.add_child(_add_category)
	_add = UI.round_button("plus", Text.t("timetable.add_activity"), func(): _new_activity(), UI.ACCENT, UI.ON_ACCENT, 44)
	head.add_child(_add)
	# The title row folds away on its side (the buttons move beside it).
	var head_room := MarginContainer.new()
	head_room.add_theme_constant_override("margin_bottom", 14)
	head_room.add_child(head)
	_head_fold = Fold.new(head_room, 1.0)
	col.add_child(_head_fold)
	if App.phone_layout():
		_tools = UI.hbox(int(TOGGLE_GAP))
		# In the same order as the title row: Add category, then the +.
		if room_for_more:
			_tools.add_child(UI.round_button("category_add", Text.t("timetable.add_category"), func(): TimetableForms.edit_category(null), UI.SURFACE, UI.INK, TOOL_SIZE))
		_tools.add_child(UI.round_button("plus", Text.t("timetable.add_activity"), func(): _new_activity(), UI.ACCENT, UI.ON_ACCENT, TOOL_SIZE))
		add_child(_tools)
		# The turn button doesn't turn: it waits beside the map either way.
		_toggle = _toggle_button(TOOL_SIZE)
		add_child(_toggle)
		_place_toggle()
	var card := UI.card(UI.SURFACE, 10, CARD_RADIUS)
	_card = card
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(card)
	_grid = TimetableGrid.new()
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(_grid)
	_grid.chip_tapped.connect(_on_chip)
	_grid.chips_made.connect(_play_completes)
	_grid.category_tapped.connect(func(id: String): TimetableForms.edit_category(App.state.timetable.category(id)))
	_grid.deadline_tapped.connect(DeadlineButton.edit)
	_place(_t)
	_grid.fill(App.state, App.today(), App.now(), App.tz_bias())
	_grid.visible_days = _days(_t)
	_grid.show_day(_first_shown if _first_shown >= 0 else App.today())


func _on_shown() -> void:
	Modal.turned = _t > 0.5
	if not is_instance_valid(_grid):
		return
	# A fresh visit opens on today.
	_first_shown = -1
	_grid.show_day(App.today())
	_celebrate.call_deferred()


func _on_hidden() -> void:
	Modal.turned = false
	if is_instance_valid(_grid):
		_first_shown = _grid.first_shown()


func rebuild() -> void:
	if is_instance_valid(_grid):
		_first_shown = _grid.first_shown()
	super()


func _on_resized() -> void:
	if is_instance_valid(_turn):
		_place(_t)
	_place_toggle()
	super()


## The turn button sits on the map's row, just left of it, centred on it.
func _place_toggle() -> void:
	if not is_instance_valid(_toggle) or Minimap.main_map == null:
		return
	var map := Minimap.main_map.rest_rect()
	if map.size == Vector2.ZERO:
		_place_toggle.call_deferred()
		return
	_toggle.size = Vector2(TOOL_SIZE, TOOL_SIZE)
	_toggle.position = Vector2(map.position.x - TOGGLE_GAP - TOOL_SIZE, map.get_center().y - TOOL_SIZE * 0.5)
	if is_instance_valid(_tools):
		_tools.size = _tools.get_combined_minimum_size()
		_tools.position = _toggle.position - Vector2(TOGGLE_GAP + _tools.size.x, 0.0)


func _sideways() -> bool:
	return App.phone_layout() and bool(App.state.settings.get(SIDEWAYS_KEY, false))


func _days(t: float) -> float:
	if not App.phone_layout():
		return DAYS_WIDE
	return lerpf(DAYS_UPRIGHT, DAYS_SIDEWAYS, t)


## Turns the timetable on its side or back, sliding round as it goes.
func _flip() -> void:
	var on := not _sideways()
	# Saved quietly: nothing else changes, so nothing rebuilds.
	App.state.settings[SIDEWAYS_KEY] = on
	App.save()
	Modal.turned = on
	_style_toggle()
	var keep := _grid.first_shown()
	var tw := Motion.method(self, "turn", func(v: float):
		_t = v
		_place(v)
		_grid.visible_days = _days(v), _t, 1.0 if on else 0.0, TURN_TIME)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	if is_instance_valid(_grid):
		_grid.show_day(keep)


func _toggle_button(across: int = 44) -> Button:
	var b := UI.round_button("rotate", Text.t("timetable.turn"), _flip, UI.SURFACE, UI.INK, across)
	b.add_to_group("timetable_turn")
	_style_toggle(b)
	return b


## The turn buttons are lit (soft green) while the timetable is on its side.
func _style_toggle(only: Button = null) -> void:
	var on := _sideways()
	var buttons: Array = [only] if only else get_tree().get_nodes_in_group("timetable_turn")
	for b in buttons:
		if not is_instance_valid(b):
			continue
		UI.style_button(b, UI.ACCENT_SOFT if on else UI.SURFACE, UI.ACCENT if on else UI.INK, 999)
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			(b.get_theme_stylebox(s) as StyleBoxFlat).set_content_margin_all(0)
		b.accessibility_name = Text.t("timetable.turn_back" if on else "timetable.turn")


## Puts the timetable `t` of the way round onto its side: upright it fills
## the screen clear of the notch and the map; on its side its own left edge
## (where the category tabs are) keeps clear of the map at the bottom, and
## its right edge clear of the notch.
func _place(t: float) -> void:
	var upright := _upright_rect()
	var turned := _turned_rect()
	var r := Rect2(upright.position.lerp(turned.position, t), upright.size.lerp(turned.size, t))
	var s := upright.size.lerp(Vector2(turned.size.y, turned.size.x), t)
	_turn.size = s
	_turn.pivot_offset = s * 0.5
	_turn.position = r.get_center() - s * 0.5
	_turn.rotation = -PI * 0.5 * t
	_compact(t)


## On its side there's little height, so the title row folds away (its
## buttons fade in beside the timetable instead) and the card's padding
## slims down.
func _compact(t: float) -> void:
	if not is_instance_valid(_head_fold):
		return
	_head_fold.slide_to(1.0 - t, 0.0)
	if is_instance_valid(_tools):
		_tools.modulate.a = clampf(t * 2.0 - 1.0, 0.0, 1.0)
		_tools.visible = t > 0.5
	var sb := _card.get_theme_stylebox("panel") as StyleBoxFlat
	var pad := roundf(lerpf(10.0, 6.0, t))
	sb.set_content_margin_all(pad)
	# What scrolls in the grid is cut to the card's inside corners.
	if is_instance_valid(_grid):
		_grid.corner_radius = CARD_RADIUS - pad


func _upright_rect() -> Rect2:
	var m := margins(1400.0)
	return Rect2((size.x - m["width"]) * 0.5, m["top"], m["width"], size.y - m["top"] - m["bottom"])


## On its side, on the screen: its own left (the screen's bottom) clear of
## the map, its own right (the screen's top) clear of the notch.
func _turned_rect() -> Rect2:
	var insets := UI.safe_insets(self)
	var own_left := float(BOTTOM_CLEAR) + float(insets["bottom"])
	var own_right := float(EDGE_GAP) + float(insets["top"])
	var own_top := 14.0 + float(insets["right"])
	var own_bottom := 14.0 + float(insets["left"])
	return Rect2(own_bottom, own_right, size.x - own_bottom - own_top, size.y - own_right - own_left)


# --- Activities --------------------------------------------------------------------

func _new_activity(day: int = -1) -> void:
	TimetableForms.edit_activity(null, day if day >= 0 else maxi(App.today(), _grid.first_shown() if is_instance_valid(_grid) else 0), _start_walk)


func _on_chip(chip: ActivityChip) -> void:
	TimetableForms.edit_activity(chip.activity, chip.day, _start_walk, _complete)


## Done in an activity's popup: ticks off just that day, then (once the
## grid has remade its chips) its chip plays going green.
func _complete(a: ActivityData, day: int) -> void:
	var from := float(Timetable.progress(App.state, a, day)["fraction"])
	_completing[TimetableData.key(a.id, day)] = from
	# Seen full now, so the next visit doesn't play it again.
	App.note_seen(a.id, day, 1.0)
	App.set_activity_done(a.id, day, true)
	_play_completes()


## Plays each chip just ticked off, once, as soon as it's made (before
## it's drawn green). It's on show: its popup opened from it, and the grid
## keeps its place when it rebuilds.
func _play_completes() -> void:
	if _completing.is_empty() or not is_instance_valid(_grid):
		return
	for chip in _grid.chips():
		var key := TimetableData.key(chip.activity.id, chip.day)
		if _completing.has(key):
			chip.complete(float(_completing[key]))
			_completing.erase(key)


## Start walk from an activity's popup: the choose focus screen grows from
## the button as it does from the orb at home, set to the activity's
## project. Backing out of it comes back here with the popup open again;
## finishing a walk goes home as ever.
func _start_walk(a: ActivityData, day: int, from: Vector2) -> void:
	App.set_setting("last_project", a.project_id)
	App.go("choose_focus", {"from": from, "back_to": "timetable",
		"on_back": _open_chip_again.bind({"id": a.id, "day": day})})


func _open_chip_again(again: Dictionary) -> void:
	var a := App.state.timetable.activity(str(again["id"]))
	if a and a.occurs_on(int(again["day"])):
		TimetableForms.edit_activity(a, int(again["day"]), _start_walk, _complete)


## Each visit: bars fill from where you last saw them, one after another,
## and any that reach their target go green with confetti.
func _celebrate() -> void:
	await get_tree().process_frame
	if not shown or not is_instance_valid(_grid):
		return
	var delay := 0.25
	for chip in _grid.chips():
		if not chip.has_bar():
			continue
		var key := TimetableData.key(chip.activity.id, chip.day)
		var was := float(App.state.timetable.seen.get(key, 0.0))
		var now := chip.shown
		# Only what's on show: the rest fills when you scroll to it next visit.
		if not _grid.day_on_show(chip.day):
			continue
		if now > was + 0.001:
			chip.fill_to(was, delay)
			delay += 0.18
		if now != was:
			App.note_seen(chip.activity.id, chip.day, now)
	App.save()
