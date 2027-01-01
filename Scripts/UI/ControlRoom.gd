extends PanelContainer

var hud
var game
var page := ""
var previous_speed := 1
var stack := VBoxContainer.new()
var title: Label
var close_button: Button
var mode_button: Button
var timetable_speed: Button
var incident_button: Button
var scroll := ScrollContainer.new()
var notice: Label
var backdrop: StyleBoxFlat
var lesson_targets := {}
var tutorial_space := Control.new()
var content := VBoxContainer.new()
var _sliders: Array[HSlider] = []
var _touch_index := -1
var _active_slider: HSlider = null
var _touch_scrolling := false

func setup(ui, manager) -> void:
	hud = ui
	game = manager
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = TSWTheme.box(TSWTheme.BG_MODAL, TSWTheme.BORDER_BRIGHT, 5, 1, 0, Color.TRANSPARENT, 2)
	backdrop.border_color = TSWTheme.BORDER_BRIGHT
	backdrop.shadow_color = Color(0.02, 0.04, 0.07, 0.62)
	backdrop.shadow_size = 10
	backdrop.shadow_offset = Vector2(0, 4)
	backdrop.content_margin_left = 18
	backdrop.content_margin_right = 18
	backdrop.content_margin_top = 12
	backdrop.content_margin_bottom = 12
	add_theme_stylebox_override("panel", backdrop)

	# Reserve a separate column for the tutorial overlay. Its buttons stay
	# above the input mask, while the diagram lays out beside it.
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	add_child(layout)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	layout.add_child(content)
	tutorial_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_space.hide()
	layout.add_child(tutorial_space)
	layout.resized.connect(_size_tutorial_space.bind(layout))
	_size_tutorial_space(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	title = hud._text(header, "", TSWTheme.TEXT, 20, TSWTheme.ui_bold())
	hud._stretch(title)
	incident_button = hud.make_incident_button(header)
	mode_button = hud._button(header, "CLASSIC", _cycle_mode)
	TSWTheme.apply_font(mode_button, TSWTheme.mono_bold(), 11)
	mode_button.tooltip_text = "New routes only • Classic uses the original controls • Manual requires both signals • Assisted clears safe routes"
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

func _size_tutorial_space(layout: Control) -> void:
	tutorial_space.custom_minimum_size.x = clampf(floorf(layout.size.x * 0.31), 270.0, 370.0)

func open(name_of_page: String) -> void:
	if not visible:
		previous_speed = game.speed
	if name_of_page != "Interlocking":
		game.set_speed(0)
	var cam = game.get_node_or_null("CameraControl")
	if cam:
		cam.cancel()
	hud.column.hide()
	page = name_of_page
	tutorial_space.visible = game.training and page == "Interlocking"
	content.add_theme_constant_override("separation", 4 if tutorial_space.visible else 8)
	_touch_index = -1
	_active_slider = null
	_touch_scrolling = false
	show()
	refresh()
	scroll.scroll_vertical = 0
	modulate.a = 0.65
	create_tween().tween_property(self, "modulate:a", 1.0, 0.14)

func _cycle_mode() -> void:
	var planner = game.rail.planner
	planner.mode = planner.MODES[(planner.MODES.find(planner.mode)+1)%planner.MODES.size()]
	mode_button.text = planner.mode
	game.rail.notice.emit("New routes • " + planner.mode)

func _toggle_clock() -> void:
	if page not in ["Timetable","Interlocking"]:
		return
	game.set_speed(1 if game.speed == 0 else 0)
	previous_speed = game.speed
	timetable_speed.text = "PAUSE" if game.speed else "RUN 1×"

func close() -> void:
	if not game.started:
		game.save()
		open("Welcome")
		return
	var vp := get_viewport()
	if vp:
		var focused := vp.gui_get_focus_owner()
		if is_instance_valid(focused):
			focused.release_focus()
	hide()
	_touch_index = -1
	_active_slider = null
	_touch_scrolling = false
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

func _button(row: Control, text: String, callback: Callable, enabled := true, bg := Color("24313f"), border := TSWTheme.BORDER) -> Button:
	var b: Button = hud._button(row, text, callback)
	b.disabled = not enabled
	b.mouse_filter = Control.MOUSE_FILTER_PASS if (row == stack or row.get_parent() == stack) else Control.MOUSE_FILTER_STOP
	b.custom_minimum_size = Vector2(54, 34)
	TSWTheme.apply_font(b, TSWTheme.mono_bold(), 11)
	b.add_theme_stylebox_override("normal", TSWTheme.box(bg, border, 3, 1))
	b.add_theme_stylebox_override("hover", TSWTheme.box(bg.lightened(0.12), TSWTheme.CYAN_SOFT, 3, 1))
	return b

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			for s in _sliders:
				if is_instance_valid(s) and s.is_visible_in_tree():
					var rect := s.get_global_rect().grow_individual(8.0, 10.0, 8.0, 10.0)
					if rect.has_point(touch.position):
						_touch_index = touch.index
						_active_slider = s
						_touch_scrolling = false
						_set_slider_at(s, touch.position.x)
						get_viewport().set_input_as_handled()
						return
			if scroll.get_global_rect().has_point(touch.position):
				_touch_index = touch.index
				_active_slider = null
				_touch_scrolling = true
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1
			_active_slider = null
			_touch_scrolling = false
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != _touch_index:
			return
		if is_instance_valid(_active_slider):
			_set_slider_at(_active_slider, drag.position.x)
			get_viewport().set_input_as_handled()
		elif _touch_scrolling:
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - roundi(drag.relative.y))
			get_viewport().set_input_as_handled()

func _set_slider_at(slider: HSlider, screen_x: float) -> void:
	var rect := slider.get_global_rect()
	var ratio := clampf((screen_x - rect.position.x) / maxf(1.0, rect.size.x), 0.0, 1.0)
	var target: float = lerpf(slider.min_value, slider.max_value, ratio)
	slider.value = snappedf(target, slider.step) if slider.step > 0.0 else target

func refresh() -> void:
	lesson_targets.clear()
	_sliders.clear()
	_active_slider = null
	for item in stack.get_children():
		stack.remove_child(item)
		item.queue_free()
	title.text = "%s  /  %s" % [game.station.code, page.to_upper()]
	incident_button.hide()
	mode_button.visible = not game.training and page in ["Timetable","Interlocking"]
	mode_button.text = game.rail.planner.mode
	timetable_speed.visible = page in ["Timetable","Interlocking"]
	timetable_speed.text = "PAUSE" if game.speed else "RUN 1×"
	close_button.visible = page != "Welcome"
	backdrop.bg_color = TSWTheme.BG_WELCOME if page == "Welcome" else TSWTheme.BG_MODAL
	var cash_val: int = int(game.economy.funds) if game.economy != null else 0
	var stars_val: float = float(game.rating.stars) if game.rating != null else 3.0
	notice.text = "DAY %d   •   Rs %d   •   ★ %.1f   •   %d WAITING   •   %d ON TIME" % [game.cycle.day, cash_val, stars_val, game.rail.outer_backlog, game.rail.punctual]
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
			_line("On the main desk, choose a platform for non-stop passenger trains. In Interlocking, clear Exit then Entry for through trains. For stops, clear Entry and then Exit after boarding.", TSWTheme.TEXT_MUTED, 15, TSWTheme.ui_regular())
			var unlocked: bool = game.tutorial_complete()
			if unlocked and not game.training:
				_line("LV %d  •  %s  •  %d XP" % [game.progression.rank()+1,game.progression.title(),game.progression.xp],TSWTheme.GOLD,13,TSWTheme.mono_bold())
			var summary := "DAY %d  •  %d WAITING  •  %d RUNNING LINES" % [game.cycle.day, game.rail.outer_backlog, game.rail.tracks.size()]
			var row := _card_row(summary if unlocked else "FIRST VISIT  •  Complete the tutorial to unlock operations", TSWTheme.TEXT, TSWTheme.CYAN)
			if unlocked:
				var start_btn := _button(row, "CONTINUE" if game.career.data.stations.has(game.station.key) else "START OPERATIONS", _play, true, TSWTheme.CYAN, TSWTheme.CYAN_SOFT)
				start_btn.add_theme_color_override("font_color", TSWTheme.INK)
			var tutorial_btn := _button(row, "TUTORIAL", game.launch_tutorial, true, TSWTheme.BG_CARD if unlocked else TSWTheme.GOLD, TSWTheme.GOLD)
			tutorial_btn.add_theme_color_override("font_color", TSWTheme.GOLD if unlocked else TSWTheme.INK)
			_button(row, "SETTINGS", open.bind("Settings"))
			_quality_picker()
			if game.cycle.day == 1 and game.tutorial_complete() and not game.training:
				_guide_switch()
			_line("TOUCH: Drag pan · Pinch zoom · Two-finger twist/tilt\nDESKTOP: Left-drag/WASD pan · Right-drag/Q-E orbit · Wheel zoom · R/F height · 1–8 platforms · V presets · 0 reset", TSWTheme.TEXT_DIM, 12, TSWTheme.mono_regular())
		"Interlocking":
			var diagram := preload("res://Scripts/UI/Interlocking.gd").new()
			stack.add_child(diagram)
			diagram.setup(self)
			lesson_targets.diagram = diagram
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
				elif not rail.incidents.closed_reason(id).is_empty():
					state = "CLOSED • " + rail.incidents.closed_reason(id)
					row_color = TSWTheme.RED
					accent = TSWTheme.RED
				elif not reserved.is_empty():
					state = "RESERVED %s IN %ds" % [String(reserved.id), ceili(float(reserved.eta))]
					row_color = TSWTheme.AMBER
					accent = TSWTheme.AMBER
				var accepts_list: Array = info.get("accepts", [])
				var accepts_tag := "ALL" if accepts_list.size() >= 4 else "LOCAL/FRT"
				var line := _card_row("PF %02d  •  %dm (%s)   /   %s" % [id, int(info.length_m), accepts_tag, state], row_color, accent)
				if id == 1:
					lesson_targets.platform_one = line
				if train:
					_signals(line, train)
					_button(line, "SELECT", _select_train.bind(train))
					_button(line, "FOLLOW", _follow_train.bind(train), true, Color("17283b"), TSWTheme.CYAN)
				elif selected:
					var btn_label := "MOVE" if selected.platform > 0 else "ROUTE"
					_button(line, btn_label, _route.bind(selected, id), rail.available(selected, id), TSWTheme.GREEN_DARK, TSWTheme.GREEN)
				_button(line, "CAM", _focus_line.bind(id), true, Color("141a22"))
		"Phone":
			_phone()
		"Radio":
			_radio()
		"Career":
			var view := preload("res://Scripts/UI/CareerView.gd").new()
			stack.add_child(view)
			view.setup(self)
			notice.text = "Continuous operations   •   One optional challenge at a time   •   Your rank is permanent"
		"Manage":
			if not game.training:
				var progress = game.progression
				var status: String = progress.summary(game.rail)
				var rank_text := "LV %d   •   %s   •   %d XP" % [progress.rank()+1,progress.title(),progress.xp]
				var career_row := _card_row(rank_text+("\n"+status if status != "" else ""),TSWTheme.TEXT,TSWTheme.GOLD)
				_button(career_row,"CAREER & CHALLENGES",open.bind("Career"),true,TSWTheme.BG_MODAL,TSWTheme.GOLD)
			_line("STATION PERFORMANCE & ECONOMY", TSWTheme.CYAN_SOFT, 12, TSWTheme.mono_bold())
			var net_today: int = int(game.economy.funds) - int(game.economy.opening_balance)
			var net_sign := "+" if net_today >= 0 else ""
			_card_row("CASH: Rs %d   •   NET TODAY: %sRs %d   •   RATING: ★ %.2f (%d%%)" % [game.economy.funds, net_sign, net_today, game.rating.stars, roundi(game.rating.satisfaction)], TSWTheme.TEXT, TSWTheme.CYAN)
			_card_row("PUNCTUALITY: %d%%   •   STREAK: %d (BEST %d)   •   OVERTAKES: %d" % [roundi(float(game.rating.scores.get("punctuality", 75.0))), game.rail.streak, game.rail.best_streak, game.rail.overtakes], TSWTheme.GREEN if game.rail.streak >= 3 else TSWTheme.TEXT, TSWTheme.GREEN if game.rail.streak >= 3 else TSWTheme.BORDER)
			var offer: Dictionary = game.contracts.offer
			if not offer.is_empty():
				_line("DAILY CONTRACT", TSWTheme.CYAN_SOFT, 12, TSWTheme.mono_bold())
				var c_status := "PENDING"
				if game.contracts.decision == 1:
					c_status = "ACTIVE • %d/%d SERVED • %d ON TIME" % [game.contracts.served, int(offer.minimum), game.contracts.punctual]
				elif game.contracts.decision == -1:
					c_status = "DECLINED"
				var c_row := _card_row("%s (%s) • %d+ trains, %d%% on time • Reward Rs %d\n%s" % [String(offer.title), String(offer.kind).to_upper(), int(offer.minimum), int(offer.percent), int(offer.reward), c_status], TSWTheme.AMBER if game.contracts.decision == 1 else TSWTheme.TEXT, TSWTheme.AMBER)
				if game.contracts.decision == 0:
					_button(c_row, "ACCEPT", _accept_contract, true, TSWTheme.GREEN_DARK, TSWTheme.GREEN)
					_button(c_row, "SKIP", _decline_contract, true, Color("281315"), TSWTheme.RED)
			_line("STATION UPGRADES", TSWTheme.CYAN_SOFT, 12, TSWTheme.mono_bold())
			for key in game.upgrade_catalog:
				var info: Array = game.upgrade_catalog[key]
				var owned: bool = game.has_upgrade(String(key))
				var cost := int(info[1])
				var can_buy: bool = not owned and game.economy.funds >= cost and not game.training
				var u_row := _card_row("%s — %s" % [String(info[0]), String(info[2])], TSWTheme.GREEN if owned else TSWTheme.TEXT, TSWTheme.GREEN if owned else TSWTheme.BORDER)
				if owned:
					_button(u_row, "OWNED", func(): pass, false, TSWTheme.GREEN_DARK, TSWTheme.GREEN)
				else:
					_button(u_row, "Rs %d" % cost, _buy_upgrade.bind(String(key)), can_buy, TSWTheme.GREEN_DARK if can_buy else Color("161d26"), TSWTheme.GREEN if can_buy else TSWTheme.BORDER)
		"Log":
			lesson_targets.results = _line("%d services   •   %d on time   •   Streak %d (Best %d)   •   Passes %d   •   Peak %d   •   Rs %d   •   ★ %.1f" % [game.rail.total,game.rail.punctual,game.rail.streak,game.rail.best_streak,game.rail.overtakes,game.rail.max_concurrent_seen,game.economy.funds,game.rating.stars],TSWTheme.CYAN_SOFT,13)
			for message in game.rail.history:
				_line(message, TSWTheme.TEXT_MUTED, 12, TSWTheme.mono_regular())
		"Timetable":
			var timetable := preload("res://Scripts/UI/TimetableView.gd").new()
			stack.add_child(timetable)
			timetable.setup(self)
			lesson_targets.timetable = timetable.active_list
		"Settings":
			_line("AUDIO MIX", TSWTheme.CYAN_SOFT, 11, TSWTheme.mono_bold())
			for key in ["Master", "Music", "SFX", "Ambience"]:
				var row := _card_row(key.to_upper(), TSWTheme.TEXT, TSWTheme.BORDER)
				lesson_targets[key] = row
				var slider := HSlider.new()
				slider.custom_minimum_size = Vector2(260, 42)
				slider.mouse_filter = Control.MOUSE_FILTER_STOP
				slider.max_value = 1
				slider.step = 0.01
				slider.value = game.settings[key]
				slider.value_changed.connect(_volume.bind(key))
				row.add_child(slider)
				_sliders.append(slider)
			_line("GRAPHICS", TSWTheme.CYAN_SOFT, 11, TSWTheme.mono_bold())
			_quality_picker()
			if not game.training:
				_weather_picker()
			var toggles := {"train_labels": "FLOATING TRAIN NAMES", "shadows": "SUN SHADOWS", "battery": "BATTERY SAVER • 30 FPS", "haptics": "HAPTICS"}
			for key in toggles:
				var row := _card_row(toggles[key], TSWTheme.TEXT, TSWTheme.BORDER)
				lesson_targets[key] = row
				var on: bool = bool(game.settings[key])
				var tbtn := _button(row, "ON" if on else "OFF", _toggle.bind(key), true, TSWTheme.GREEN_DARK if on else Color("161d26"), TSWTheme.GREEN if on else TSWTheme.BORDER)
				tbtn.add_theme_color_override("font_color", TSWTheme.GREEN if on else TSWTheme.TEXT_MUTED)
			if game.cycle.day == 1 and game.tutorial_complete() and not game.training:
				_guide_switch()
			_line("CONTROLS: Drag/WASD pan · Wheel/Pinch/+/- zoom · Right-drag/Q-E orbit · Z-X tilt · R/F height · 1–8 PF · V presets · 0/Home reset · Esc unfollow", TSWTheme.TEXT_DIM, 11, TSWTheme.mono_regular())

func _phone() -> void:
	var rail: TimetableManager = game.rail
	var service := rail.incidents
	_line("STATION TELEPHONE   /   ADI",TSWTheme.CYAN_SOFT,13,TSWTheme.mono_bold())
	if service.kind != "":
		var line := _card_row(service.summary(),TSWTheme.TEXT,TSWTheme.AMBER)
		if service.can_respond():
			_button(line,String(service.RESPONSES[service.kind]).to_upper(),_dispatch_team,true,TSWTheme.GREEN_DARK,TSWTheme.GREEN)
		elif service.responded:
			_line("Response team on the way.",TSWTheme.GREEN,14)
		else:
			_button(line,"INTERLOCKING",_work_panel)
	else:
		_card_row("Control • No active incidents. All response teams available.",TSWTheme.GREEN,TSWTheme.GREEN)
	var report := _card_row("Section controller • %d waiting at outer signals, %d ready to depart." % [rail.get_outer_queue().size(),rail.get_ready_trains().size()],TSWTheme.TEXT)
	_button(report,"DRIVER RADIO",open.bind("Radio"))
	var weather_line := _card_row("Weather desk • "+String(game.weather.condition)+" • "+String(game.weather.season),TSWTheme.TEXT)
	_button(weather_line,"TIMETABLE",open.bind("Timetable"))
	_line("INCOMING SERVICES",TSWTheme.CYAN_SOFT,12,TSWTheme.mono_bold())
	for item in rail.get_upcoming(3):
		var timing := "On schedule" if not item.variance else "%ds %s" % [absi(int(item.variance)),"late" if item.variance>0 else "early"]
		_card_row("%s • %s to %s • %s" % [item.clock,item.id,item.destination,timing],TSWTheme.TEXT_MUTED)

func _dispatch_team() -> void:
	game.rail.incidents.respond(game.rail)
	game.save()
	refresh()

func _work_panel(train: TrainController = null) -> void:
	if train:
		hud.desk.select_train(train,true)
	game.set_speed(previous_speed)
	open("Interlocking")

func _radio() -> void:
	_line("DRIVER RADIO   /   AHMEDABAD CONTROL",TSWTheme.CYAN_SOFT,13,TSWTheme.mono_bold())
	_line("Choose a request to work the route in Interlocking. Signals remain under the current dispatch rules.",TSWTheme.TEXT_MUTED,13)
	var requests := 0
	for t in game.rail.get_sorted_active():
		if t.scored or t.state not in [TrainController.State.OUTER,TrainController.State.READY]:
			continue
		requests += 1
		var words := ""
		if t.state == TrainController.State.READY:
			words = "Boarding complete at P%d. Request departure." % t.platform
			if t.kind == "goods":
				words = "Freight ready on P%d. Request departure." % t.platform
			if t.held_for_pass:
				words = "Holding at P%d for your release." % t.platform
			elif t.exit_blocker != "":
				words = "Standing at P%d. Exit blocked by %s." % [t.platform,t.exit_blocker]
		elif t.held_outside:
			words = "Holding freight outside as instructed."
		elif not t.approach_lane:
			words = "Waiting for a free approach line."
		elif not t.platform:
			words = "%s. Request platform allocation." % t.inbound_label()
		elif t.crossing_train != "":
			words = "Holding for %s to clear the junction." % t.crossing_train
		elif t.required and not t.green:
			words = "Request through clearance via P%d. Exit first." % t.platform
		else:
			words = "Request entry to P%d." % t.platform
		var call := _card_row("#%d  %s   /   %s\n%s" % [t.priority,t.service_no(),t.direction_label(),words],TSWTheme.TEXT,TSWTheme.PRIORITY[t.priority])
		_button(call,"ROUTE",_work_panel.bind(t),t.approach_lane>0)
		if t.platform:
			_button(call,"CCTV",_view_platform.bind(t.platform))
	if not requests:
		_line("Radio quiet. No pending calls.",TSWTheme.GREEN,14)

func _view_platform(lane: int) -> void:
	close()
	game.get_node("CameraControl").cctv(lane)

func _signals(row: Control, t: TrainController) -> void:
	for outbound in [false, true]:
		var green := t.green if outbound else t.entry_aspect()
		var enabled := t.can_clear_exit() if outbound else t.can_clear_entry()
		var caption := ("EXIT" if outbound else "ENTRY • " + TrainController.outer_label(t.approach_lane, true)) + (" ●" if green else " ○")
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
	if not game.tutorial_complete() or game.training:
		return
	hide()
	_touch_index = -1
	_active_slider = null
	_touch_scrolling = false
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

func _weather_picker() -> void:
	var row := _card_row("WEATHER",TSWTheme.TEXT,TSWTheme.CYAN)
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(172,36)
	row.add_child(picker)
	for option in game.weather.MODES:
		picker.add_item(option)
	picker.select(game.weather.MODES.find(game.settings.weather))
	var flash: Button = _button(row,"LIGHTNING ON" if game.settings.lightning else "LIGHTNING OFF",_toggle_lightning)
	flash.tooltip_text = "Optional brief flashes during storms"
	var report: Label = hud._text(stack,"",TSWTheme.CYAN_SOFT,12)
	report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weather_report(report)
	picker.item_selected.connect(_choose_weather.bind(report))

func _weather_report(label: Label) -> void:
	var detail := "Heavy rain incident • Speed restriction active" if game.rail.incidents.kind == "rain" else String(game.weather.condition)
	if game.settings.weather == "Automatic":
		detail = "%s • %s • Tomorrow %s" % [game.weather.season,detail,game.weather.SEASONS[game.cycle.day%3]]
	label.text = detail

func _choose_weather(index: int, report: Label) -> void:
	game.settings.weather = game.weather.MODES[index]
	game.apply_weather()
	_weather_report(report)
	game.save()

func _toggle_lightning() -> void:
	game.settings.lightning = not game.settings.lightning
	game.apply_weather()
	game.save()
	refresh()

func _quality_picker() -> void:
	var graphics := _card_row("QUALITY PRESET", TSWTheme.TEXT, TSWTheme.CYAN)
	lesson_targets.quality = graphics
	for i in 3:
		var active: bool = int(game.settings.quality) == i
		var qbtn := _button(graphics, ["LOW", "MED", "HIGH"][i], _quality.bind(i), not active, TSWTheme.CYAN if active else Color("161d26"), TSWTheme.CYAN if active else TSWTheme.BORDER)
		if active:
			qbtn.add_theme_color_override("font_disabled_color", TSWTheme.INK)

func _guide_switch() -> void:
	pass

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
	if key == "train_labels" and hud and hud.has_method("_sync_labels_button"):
		hud._sync_labels_button()
	refresh()

func _buy_upgrade(key: String) -> void:
	game.buy_upgrade(key)
	refresh()

func _accept_contract() -> void:
	game.accept_contract()
	refresh()

func _decline_contract() -> void:
	game.decline_contract()
	refresh()
