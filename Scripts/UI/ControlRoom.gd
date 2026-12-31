extends PanelContainer

var hud
var game
var page := ""
var previous_speed := 1
var stack := VBoxContainer.new()
var title: Label
var close_button: Button
var timetable_speed: Button
var scroll := ScrollContainer.new()
var notice: Label
var backdrop: StyleBoxFlat

func setup(ui, manager) -> void:
	hud = ui
	game = manager
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = TSWTheme.box(TSWTheme.BG_MODAL, TSWTheme.CYAN, 2, 1, 0, Color.TRANSPARENT, 3)
	backdrop.content_margin_left = 18
	backdrop.content_margin_right = 18
	backdrop.content_margin_top = 12
	backdrop.content_margin_bottom = 12
	add_theme_stylebox_override("panel", backdrop)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	title = hud._text(header, "", TSWTheme.TEXT, 20, TSWTheme.ui_bold())
	hud._stretch(title)
	timetable_speed = hud._button(header, "RUN 1×", _toggle_clock)
	TSWTheme.apply_font(timetable_speed, TSWTheme.mono_bold(), 11)
	close_button = hud._button(header, "BACK", close)
	TSWTheme.apply_font(close_button, TSWTheme.mono_bold(), 11)

	var sep := ColorRect.new()
	sep.color = TSWTheme.BORDER
	sep.custom_minimum_size.y = 1
	content.add_child(sep)

	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(scroll)

	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 8)
	scroll.add_child(stack)

	var foot_sep := ColorRect.new()
	foot_sep.color = TSWTheme.BORDER
	foot_sep.custom_minimum_size.y = 1
	content.add_child(foot_sep)

	notice = hud._mono(content, "", hud.MUTED, 11, false)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hide()

func open(name_of_page: String) -> void:
	if not visible:
		previous_speed = game.speed
	game.set_speed(0)
	var cam = game.get_node_or_null("CameraControl")
	if cam:
		cam.cancel()
	hud.column.hide()
	page = name_of_page
	show()
	refresh()
	scroll.scroll_vertical = 0
	modulate.a = 0.65
	create_tween().tween_property(self, "modulate:a", 1.0, 0.14)

func _toggle_clock() -> void:
	if page != "Timetable" or game.cycle.minute == DayCycleManager.CLOSE:
		return
	game.set_speed(1 if game.speed == 0 else 0)
	timetable_speed.text = "PAUSE" if game.speed else "RUN 1×"

func close() -> void:
	if not game.started:
		game.save()
		open("Welcome")
		return
	if game.cycle.minute == DayCycleManager.CLOSE:
		open("Report")
		return
	var vp := get_viewport()
	if vp:
		var focused := vp.gui_get_focus_owner()
		if is_instance_valid(focused):
			focused.release_focus()
	hide()
	hud.column.show()
	game.set_speed(previous_speed)
	game.save()

func _line(text: String, color := TSWTheme.TEXT_MUTED, font_size := 14, font: Font = null) -> Label:
	var item: Label = hud._text(stack, text, color, font_size, font if font != null else TSWTheme.ui_regular())
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return item

func _row(text: String, color := TSWTheme.TEXT, font: Font = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	stack.add_child(row)
	var caption: Label = hud._text(row, text, color, 13, font if font != null else TSWTheme.ui_medium())
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row

func _card_row(text: String, color := TSWTheme.TEXT, accent: Color = TSWTheme.BORDER) -> HBoxContainer:
	var card := PanelContainer.new()
	var style := TSWTheme.box(TSWTheme.BG_CARD, accent, 2, 1, 3, accent)
	style.content_margin_left = 10
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", style)
	stack.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)
	var caption: Label = hud._text(row, text, color, 13, TSWTheme.ui_medium())
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return row

func _button(row: Control, text: String, callback: Callable, enabled := true, bg := Color("18222e"), border := TSWTheme.BORDER) -> Button:
	var b: Button = hud._button(row, text, callback)
	b.disabled = not enabled
	b.mouse_filter = Control.MOUSE_FILTER_PASS if (row == stack or row.get_parent() == stack) else Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(54, 34)
	TSWTheme.apply_font(b, TSWTheme.mono_bold(), 11)
	b.add_theme_stylebox_override("normal", TSWTheme.box(bg, border, 2, 1))
	b.add_theme_stylebox_override("hover", TSWTheme.box(bg.lightened(0.12), TSWTheme.CYAN, 2, 1))
	return b

func refresh() -> void:
	for item in stack.get_children():
		stack.remove_child(item)
		item.queue_free()
	title.text = "%s  /  %s" % [game.station.code, page.to_upper()]
	timetable_speed.visible = page == "Timetable"
	timetable_speed.text = "PAUSE" if game.speed else "RUN 1×"
	close_button.visible = page not in ["Welcome", "Report"]
	backdrop.bg_color = TSWTheme.BG_WELCOME if page == "Welcome" else TSWTheme.BG_MODAL
	notice.text = "DAY %d   •   %d WAITING   •   %d ON TIME" % [game.cycle.day, game.rail.outer_backlog, game.rail.punctual]
	match page:
		"Welcome":
			title.text = "INDIAN RAILWAYS  •  DISPATCH SIMULATOR"
			_line("STATION MANAGER 3D", TSWTheme.CYAN_SOFT, 12, TSWTheme.mono_bold())
			_line(game.station.name.to_upper(), TSWTheme.TEXT, 36, TSWTheme.ui_bold())
			var accent_rule := ColorRect.new()
			accent_rule.color = TSWTheme.AMBER
			accent_rule.custom_minimum_size = Vector2(180, 3)
			accent_rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			stack.add_child(accent_rule)
			_line("Reserve a platform, clear Entry, then clear Exit once boarding completes. For non-stop through services, clear Exit first.", TSWTheme.TEXT_MUTED, 15, TSWTheme.ui_regular())
			var row := _card_row("DAY %d  •  %s  •  %d RUNNING LINES" % [game.cycle.day, game.cycle.clock_text(), game.rail.tracks.size()], TSWTheme.TEXT, TSWTheme.CYAN)
			var start_btn := _button(row, "CONTINUE" if game.career.data.stations.has(game.station.key) else "START SHIFT", _play, true, TSWTheme.CYAN, TSWTheme.CYAN_SOFT)
			start_btn.add_theme_color_override("font_color", TSWTheme.INK)
			_button(row, "SETTINGS", open.bind("Settings"))
			_quality_picker()
			if game.cycle.day == 1:
				_guide_switch()
			_line("TOUCH: Drag pan · Pinch zoom · Two-finger twist/tilt\nDESKTOP: Left-drag/WASD pan · Right-drag/Q-E orbit · Wheel zoom · R/F height · 1–8 platforms · V presets · 0 reset", TSWTheme.TEXT_DIM, 12, TSWTheme.mono_regular())
		"Lines":
			var rail: TimetableManager = game.rail
			_line("AHMEDABAD  •  EIGHT RUNNING LINES", TSWTheme.CYAN_SOFT, 12, TSWTheme.mono_bold())
			var selected: TrainController = hud.desk.current
			if selected:
				_line("SELECTED: %s  ›  %s (%dm • %s)" % [selected.id, selected.destination.to_upper(), selected.length_m, TrainController.NAMES[selected.state].to_upper()], TSWTheme.GREEN, 12, TSWTheme.mono_bold())
			else:
				_line("Select a train in Timetable or Active Queue to route it.", hud.MUTED, 13)
			var track_ids := rail.tracks.keys()
			track_ids.sort()
			for raw_id in track_ids:
				var id := int(raw_id)
				var info := rail.platform_status(id)
				var train: TrainController = info.get("occupant")
				var reserved: Dictionary = info.get("reserved_by", {})
				var state := "CLEAR"
				var row_color: Color = TSWTheme.TEXT
				var accent: Color = TSWTheme.BORDER
				if train:
					var rem := ceili(train.time_remaining())
					var t_str := "%ds" % rem if rem >= 0 else "%ds LATE" % -rem
					state = "%s › %s • %s (%s)" % [train.id, train.destination.to_upper(), TrainController.NAMES[train.state].to_upper(), t_str]
					if train.is_delayed() or train.blocked:
						row_color = TSWTheme.RED
						accent = TSWTheme.RED
					elif train.can_dispatch():
						row_color = TSWTheme.GREEN
						accent = TSWTheme.GREEN
					else:
						accent = TSWTheme.CYAN
				elif not reserved.is_empty():
					state = "RESERVED %s IN %ds" % [String(reserved.id), ceili(float(reserved.eta))]
					row_color = TSWTheme.AMBER
					accent = TSWTheme.AMBER
				var accepts_list: Array = info.get("accepts", [])
				var accepts_tag := "ALL" if accepts_list.size() >= 4 else "LOCAL/FRT"
				var line := _card_row("PF %02d  •  %dm (%s)   /   %s" % [id, int(info.length_m), accepts_tag, state], row_color, accent)
				if train:
					_signals(line, train)
					_button(line, "SELECT", _select_train.bind(train))
					_button(line, "FOLLOW", _follow_train.bind(train), true, Color("17283b"), TSWTheme.CYAN)
				elif selected:
					var btn_label := "MOVE" if selected.platform > 0 else "ROUTE"
					_button(line, btn_label, _route.bind(selected, id), rail.available(selected, id), TSWTheme.GREEN_DARK, TSWTheme.GREEN)
				_button(line, "CAM", _focus_line.bind(id), true, Color("141a22"))
		"Log":
			for message in game.rail.history:
				_line(message, TSWTheme.TEXT_MUTED, 12, TSWTheme.mono_regular())
		"Timetable":
			var timetable := preload("res://Scripts/UI/TimetableView.gd").new()
			stack.add_child(timetable)
			timetable.setup(self)
		"Settings":
			_line("AUDIO MIX", TSWTheme.CYAN_SOFT, 11, TSWTheme.mono_bold())
			for key in ["Master", "Music", "SFX", "Ambience"]:
				var row := _card_row(key.to_upper(), TSWTheme.TEXT, TSWTheme.BORDER)
				var slider := HSlider.new()
				slider.custom_minimum_size = Vector2(300, 32)
				slider.max_value = 1
				slider.step = 0.01
				slider.value = game.settings[key]
				slider.value_changed.connect(_volume.bind(key))
				row.add_child(slider)
			_line("GRAPHICS", TSWTheme.CYAN_SOFT, 11, TSWTheme.mono_bold())
			_quality_picker()
			var toggles := {"rain": "RAIN & WET SURFACES", "shadows": "SUN SHADOWS", "battery": "BATTERY SAVER • 30 FPS", "haptics": "HAPTICS"}
			for key in toggles:
				var row := _card_row(toggles[key], TSWTheme.TEXT, TSWTheme.BORDER)
				var on: bool = bool(game.settings[key])
				var tbtn := _button(row, "ON" if on else "OFF", _toggle.bind(key), true, TSWTheme.GREEN_DARK if on else Color("161d26"), TSWTheme.GREEN if on else TSWTheme.BORDER)
				tbtn.add_theme_color_override("font_color", TSWTheme.GREEN if on else TSWTheme.TEXT_MUTED)
			if game.cycle.day == 1:
				_guide_switch()
			_line("CONTROLS: Drag/WASD pan · Wheel/Pinch/+/- zoom · Right-drag/Q-E orbit · Z-X tilt · R/F height · 1–8 PF · V presets · 0/Home reset · Esc unfollow", TSWTheme.TEXT_DIM, 11, TSWTheme.mono_regular())
			if game.started:
				_button(stack, "RESTART THIS SHIFT…", open.bind("Restart"), true, TSWTheme.RED_DARK, TSWTheme.RED)
		"Restart":
			_line("Reset this shift and return all signals to red?", TSWTheme.TEXT, 16, TSWTheme.ui_medium())
			_button(stack, "CONFIRM RESTART", game.restart_shift, true, TSWTheme.RED_DARK, TSWTheme.RED)
		"Report":
			_report()

func _report() -> void:
	var rail: TimetableManager = game.rail
	var late := 0
	var unfinished := 0
	var through := 0
	var worst := 0
	var worst_id := ""
	for result in rail.results:
		if not result.served:
			unfinished += 1
		else:
			if result.through:
				through += 1
			if int(result.late) > 0:
				late += 1
			if int(result.late) > worst:
				worst = int(result.late)
				worst_id = result.id
	var rate := roundi(100.0 * rail.punctual / maxi(1, rail.total))
	var heading := _card_row("AHMEDABAD  /  DAY %d  •  %d%% ON TIME" % [game.cycle.day, rate], TSWTheme.TEXT, TSWTheme.AMBER)
	var next_btn := _button(heading, "NEXT SHIFT", _next_day, true, TSWTheme.AMBER, TSWTheme.GOLD)
	next_btn.add_theme_color_override("font_color", TSWTheme.INK)
	notice.text = "%d SCHEDULED  •  PEAK %d ACTIVE" % [rail.data.schedule.size(), rail.max_concurrent_seen]
	if rail.results.size() != rail.total:
		_line(rail.summary, TSWTheme.TEXT, 14)
		_line("Service details are available only for the part of this shift played after the update.", hud.MUTED, 12)
	else:
		var metrics := HBoxContainer.new()
		metrics.add_theme_constant_override("separation", 6)
		stack.add_child(metrics)
		_metric(metrics, "ON TIME", rail.punctual, TSWTheme.GREEN)
		_metric(metrics, "LATE", late, TSWTheme.AMBER)
		_metric(metrics, "UNFINISHED", unfinished, TSWTheme.RED)
		_metric(metrics, "THROUGH", through, TSWTheme.CYAN_SOFT)
		if worst > 0:
			_line("LONGEST DELAY  •  %s finished %ds late" % [worst_id, worst], TSWTheme.AMBER, 12, TSWTheme.mono_bold())
	_line("SERVICE RECORD  /  STATION TIME", TSWTheme.CYAN_SOFT, 11, TSWTheme.mono_bold())
	for result in rail.results:
		var lane := "PF %02d" % int(result.platform) if result.platform else "OUTER"
		var outcome := String(result.outcome).to_upper()
		if not result.served:
			outcome += " • " + String(result.state).to_upper()
		var color: Color = TSWTheme.RED if not result.served else (TSWTheme.AMBER if result.late else TSWTheme.GREEN)
		var line := _card_row("%s   %s   %s  ›  %s" % [result.clock, result.id, lane, result.destination.to_upper()], TSWTheme.TEXT, color)
		hud._mono(line, outcome, color, 11, true)

func _metric(parent: Control, caption: String, value: int, tint: Color) -> void:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := TSWTheme.box(TSWTheme.BG_CARD, tint, 2, 1, 0, tint, 3)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	tile.add_theme_stylebox_override("panel", style)
	parent.add_child(tile)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	tile.add_child(col)
	hud._mono(col, caption, hud.MUTED, 10, true)
	hud._mono(col, str(value), tint, 26, true)

func _signals(row: Control, t: TrainController) -> void:
	for outbound in [false, true]:
		var green := t.green if outbound else t.entry_green
		var enabled := t.can_clear_exit() if outbound else t.can_clear_entry()
		var caption := ("EXIT" if outbound else "ENTRY %d" % t.approach_lane) + (" ●" if green else " ○")
		var b := _button(row, caption, _signal_press.bind(t, outbound), enabled)
		var style: StyleBoxFlat = TSWTheme.box(TSWTheme.GREEN_DARK if green else TSWTheme.RED_DARK, TSWTheme.GREEN if green else TSWTheme.RED, 2, 1)
		for state in ["disabled", "normal", "hover"]:
			b.add_theme_stylebox_override(state, style)
		b.add_theme_color_override("font_color", TSWTheme.GREEN if green else TSWTheme.TEXT)
		b.add_theme_color_override("font_disabled_color", TSWTheme.GREEN if green else TSWTheme.TEXT_MUTED)

func _signal_press(t: TrainController, outbound: bool) -> void:
	game.rail.set_signal(t, outbound)
	refresh()

func _play() -> void:
	hide()
	hud.column.show()
	game.start()

func _select_train(t: TrainController) -> void:
	hud.desk.select_train(t, true)
	close()

func _route(t: TrainController, lane: int) -> void:
	game.rail.assign(t, lane)
	_select_train(t)

func _follow_train(t: TrainController) -> void:
	hud.desk.select_train(t, false)
	if hud.desk.controls.visible:
		hud.desk._fold()
	close()
	var cam = game.get_node_or_null("CameraControl")
	if cam:
		cam.focus_train(t)

func _focus_line(lane: int) -> void:
	close()
	var cam = game.get_node_or_null("CameraControl")
	if cam:
		cam.focus_line(lane)
	if hud.desk.controls.visible:
		hud.desk._fold()

func _volume(value: float, key: String) -> void:
	game.settings[key] = value
	game.audio.apply()

func _quality_picker() -> void:
	var graphics := _card_row("QUALITY PRESET", TSWTheme.TEXT, TSWTheme.CYAN)
	for i in 3:
		var active: bool = int(game.settings.quality) == i
		var qbtn := _button(graphics, ["LOW", "MED", "HIGH"][i], _quality.bind(i), not active, TSWTheme.CYAN if active else Color("161d26"), TSWTheme.CYAN if active else TSWTheme.BORDER)
		if active:
			qbtn.add_theme_color_override("font_disabled_color", TSWTheme.INK)

func _guide_switch() -> void:
	var row := _card_row("FIRST SHIFT  •  DISPATCH GUIDE", TSWTheme.TEXT, TSWTheme.AMBER)
	var enabled: bool = game.settings.dispatch_guide
	_button(row, "ON" if enabled else "OFF", _toggle_guide, true, TSWTheme.GREEN_DARK if enabled else TSWTheme.BG_MODAL, TSWTheme.GREEN if enabled else TSWTheme.BORDER)

func _toggle_guide() -> void:
	game.settings.dispatch_guide = not game.settings.dispatch_guide
	hud.desk.refresh()
	game.save()
	refresh()

func _quality(value: int) -> void:
	game.settings.quality = value
	game.apply_graphics()
	if page == "Welcome":
		game.save()
	refresh()

func _toggle(key: String) -> void:
	game.settings[key] = not game.settings[key]
	game.apply_graphics()
	refresh()

func _next_day() -> void:
	hide()
	hud.column.show()
	game.next_shift()
