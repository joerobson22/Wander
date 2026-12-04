extends "res://tests/smoke.gd"
## Pictures of the animals whose art used to be cut off, mid-step and at the
## top of a hop, as portraits, bubbles and on a real walk:
##   godot --path . -s tests/sprite_shots.gd -- --shots=<dir>

const IDS := ["giraffe", "hyrax", "easter_egg", "cat1", "crab", "fish", "fox", "frog", "monkey",
	"parakeet", "pterodactyl", "rabbit", "red_panda", "snake", "t_rex", "tortoise"]


func _run() -> void:
	await process_frame
	await process_frame
	_fill_sample_data()
	var main := _main()
	var app := _app()
	app.state.settings["location"] = "off"
	app.set_setting("debug_hour", 12.0)
	app.set_setting("debug_theme", "light")
	await _wait(30)
	_class("res://ui/modal.gd").close_all()
	for phone in [false, true]:
		app.set_setting("debug_phone_view", phone)
		await _wait(40)
		var tag := "phone" if phone else "desktop"
		var cast := ColorRect.new()
		cast.color = Color("#f4ecdf")
		cast.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		main.add_child(cast)
		var cols := 4 if phone else 8
		var cell := Vector2(main.size.x / cols, main.size.y / ceil(IDS.size() / float(cols)))
		var views := []
		for i in IDS.size():
			var spot := Vector2((i % cols + 0.5) * cell.x, (i / cols + 0.85) * cell.y)
			var pet: Node2D = _class("res://ui/components/animal_view.gd").new()
			pet.animal_id = IDS[i]
			pet.walking = true
			cast.add_child(pet)
			var r: Rect2 = pet.extent(IDS[i])
			var s := minf(cell.x * 0.8 / r.size.x, cell.y * 0.7 / r.size.y)
			pet.scale = Vector2(s, s)
			pet.position = spot
			views.append(pet)
		await _wait(10)
		for at in [0.25, 0.45, 0.65]:
			for v in views:
				if v._player:
					v._player.seek(at, true)
			await process_frame
			await _shot("%s_cast_walk_frame%d" % [tag, int(at / 0.2)])
		cast.queue_free()
		# Portraits (pet cards) and bubbles (medals), still.
		var board := ColorRect.new()
		board.color = Color("#f4ecdf")
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		main.add_child(board)
		var grid := GridContainer.new()
		grid.columns = cols
		grid.position = Vector2(12, 12)
		board.add_child(grid)
		var ui := _class("res://ui/ui.gd")
		for id in IDS:
			var pair := VBoxContainer.new()
			pair.add_child(ui.animal_portrait(id, _content().animal_default_colours(id), Vector2(84, 70)))
			var bubble := Panel.new()
			bubble.custom_minimum_size = Vector2(56, 56)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("#d9e8f5")
			sb.set_corner_radius_all(28)
			bubble.add_theme_stylebox_override("panel", sb)
			var v: Node2D = _class("res://ui/components/animal_view.gd").new()
			v.animal_id = id
			bubble.add_child(v)
			_class("res://ui/components/animal_view.gd").fit(v, Vector2(56, 56), 0.84, true)
			pair.add_child(bubble)
			grid.add_child(pair)
		await _wait(10)
		await _shot("%s_portraits_bubbles" % tag)
		board.queue_free()
		# Real walks, at the top of a step.
		for id in ["giraffe", "hyrax", "easter_egg"]:
			app.state.pets[0].animal_id = id
			app.start_walk(app.state.projects[0].id, app.state.pets[0].id, "safari" if id == "giraffe" else "forest")
			app.go("walk", {"from": main.size * 0.5})
			await _wait(90)
			var walk: Node = main._flows.back().get_child(0)
			var view: Node = walk._animal
			for at in [0.25, 0.45]:
				if view._player:
					view._player.seek(at, true)
				await process_frame
				await _shot("%s_walk_%s_frame%d" % [tag, id, int(at / 0.2)])
			app.cancel_walk()
			app.go("home")
			await _wait(60)
	app.set_setting("debug_phone_view", false)
	quit(1 if _failed else 0)
