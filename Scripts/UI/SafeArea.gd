extends MarginContainer

const GOLD := TSWTheme.AMBER
const WHITE := TSWTheme.TEXT
const MUTED := TSWTheme.TEXT_MUTED
const CORAL := TSWTheme.RED
const MINT := TSWTheme.GREEN
const CYAN := TSWTheme.CYAN

var game
var clock: Label
var period: Label
var traffic_label: Label
var score: Label
var detail: Label
var incident_button: Button
var sign_button
var console := preload("res://Scripts/UI/ControlRoom.gd").new()
var speeds := {}
var navigation := {}
var column := VBoxContainer.new()
var desk := preload("res://Scripts/UI/DispatchDesk.gd").new()

var cam_preset_btn: Button
var cam_zoom_out_btn: Button
var cam_zoom_in_btn: Button
var cam_reset_btn: Button
var labels_btn: Button
var follow_row: HBoxContainer
var follow_label: Label
var unfollow_btn: Button
var wave_label: Label
var peak_label: Label
var conflict_btn: Button
var upcoming_btns: Array[Button] = []
var watch_panel: PanelContainer
var cam_panel: PanelContainer
var station_controls: VBoxContainer
var office_tools := HBoxContainer.new()
var lobby: Button
var channel_button: Button
var previous_camera: Button
var next_camera: Button
var office_back: Button
var _conflict_coral_style: StyleBoxFlat
var _conflict_gold_style: StyleBoxFlat
var _conflict_flash := 0.0
var _last_conflict_msg := ""

func apply_insets() -> void:
	var screen := Vector2(DisplayServer.window_get_size())
	if screen.x <= 0 or screen.y <= 0:
		return
	var rect := Rect2(Vector2.ZERO, screen)
	if OS.has_feature("android"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area():
			rect = rect.intersection(safe)
	var ratio := get_viewport().get_visible_rect().size / screen
	var start := rect.position * ratio
	var end := (screen - rect.end) * ratio
	add_theme_constant_override("margin_left", ceili(start.x) + 12)
	add_theme_constant_override("margin_right", ceili(end.x) + 12)
	add_theme_constant_override("margin_top", ceili(start.y) + 8)
	add_theme_constant_override("margin_bottom", ceili(end.y) + 8)

func _style(color: Color, border := TSWTheme.BORDER) -> StyleBoxFlat:
	return TSWTheme.box(color, border, 2, 1)

func _bar(parent: Control = null, accent: Color = TSWTheme.BORDER_BRIGHT, top_w := 1) -> HBoxContainer:
	if parent == null:
		parent = column
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", TSWTheme.panel(accent, top_w, 8, 5))
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	return row

func _text(row: Control, value: String, color: Color, size: int, font: Font = null) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", color)
	TSWTheme.apply_font(label, font if font != null else TSWTheme.ui_medium(), size)
	row.add_child(label)
	return label

func _mono(row: Control, value: String, color: Color, size: int, bold := true) -> Label:
	return _text(row, value, color, size, TSWTheme.mono_bold() if bold else TSWTheme.mono_regular())

func _button(row: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	TSWTheme.apply_font(button, TSWTheme.ui_bold(), 12)
	button.add_theme_color_override("font_color", WHITE)
	button.add_theme_color_override("font_hover_color", WHITE)
	button.add_theme_color_override("font_pressed_color", TSWTheme.INK)
	button.add_theme_color_override("font_disabled_color", TSWTheme.TEXT_DIM)
	button.add_theme_stylebox_override("disabled", _style(Color("161f29"), Color("2f3f4e")))
	button.custom_minimum_size = Vector2(46, 36)
	button.add_theme_stylebox_override("normal", _style(Color("24313f"), TSWTheme.BORDER))
	button.add_theme_stylebox_override("hover", _style(Color("2f4254"), TSWTheme.CYAN_SOFT))
	button.add_theme_stylebox_override("pressed", _style(TSWTheme.CYAN, TSWTheme.CYAN_SOFT))
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_feedback)
	button.pressed.connect(action)
	row.add_child(button)
	return button

func _stretch(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if control is Label:
		control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func bind(manager) -> void:
	game = manager
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	# Top telemetry bar (TSW dark obsidian strip with cyan top accent).
	var top := _bar(column, TSWTheme.CYAN, 2)
	sign_button = preload("res://Scripts/UI/StationSign.gd").new()
	sign_button.station_name = game.station.name
	sign_button.code = game.station.code
	sign_button.pressed.connect(_feedback)
	sign_button.pressed.connect(console.open.bind("Lines"))
	top.add_child(sign_button)

	var time_group := VBoxContainer.new()
	time_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_group.add_theme_constant_override("separation", 0)
	time_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(time_group)
	_stretch(time_group)
	clock = _mono(time_group, "", TSWTheme.TEXT, 18, true)
	period = _mono(time_group, "", TSWTheme.CYAN_SOFT, 10, true)
	_stretch(period)

	var traffic_chip := PanelContainer.new()
	traffic_chip.add_theme_stylebox_override("panel", TSWTheme.chip(Color("161f28"), TSWTheme.BORDER, 8, 4))
	traffic_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(traffic_chip)
	traffic_label = _mono(traffic_chip, "", MINT, 12, true)

	var score_chip := PanelContainer.new()
	score_chip.add_theme_stylebox_override("panel", TSWTheme.chip(Color("161f28"), TSWTheme.BORDER, 8, 4))
	score_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(score_chip)
	score = _mono(score_chip, "", WHITE, 12, true)

	var speed_group := HBoxContainer.new()
	speed_group.add_theme_constant_override("separation", 2)
	speed_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(speed_group)
	for value in [0, 1, 2]:
		speeds[value] = _button(speed_group, ["PAUSE", "1×", "2×"][value], game.set_speed.bind(value))
		speeds[value].custom_minimum_size = Vector2(58 if value == 0 else 44, 34)
		TSWTheme.apply_font(speeds[value], TSWTheme.mono_bold(), 11)

	var middle_row := HBoxContainer.new()
	middle_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle_row.add_theme_constant_override("separation", 8)
	column.add_child(middle_row)

	middle_row.add_child(desk)

	var center_gap := Control.new()
	center_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle_row.add_child(center_gap)

	var right_col := VBoxContainer.new()
	station_controls = right_col
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.size_flags_horizontal = Control.SIZE_SHRINK_END
	right_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_col.custom_minimum_size.x = 248
	right_col.add_theme_constant_override("separation", 6)
	middle_row.add_child(right_col)

	_build_camera_panel(right_col)
	_build_watch_panel(right_col)

	# Status ticker strip.
	var ticker := _bar(column, TSWTheme.BORDER, 1)
	var badge_btn := _button(ticker, "CONTROL", console.open.bind("Log"))
	badge_btn.custom_minimum_size = Vector2(68, 22)
	badge_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TSWTheme.apply_font(badge_btn, TSWTheme.mono_bold(), 10)
	badge_btn.add_theme_color_override("font_color", TSWTheme.INK)
	badge_btn.add_theme_stylebox_override("normal", TSWTheme.chip(TSWTheme.CYAN, TSWTheme.CYAN, 6, 2))
	badge_btn.add_theme_stylebox_override("hover", TSWTheme.chip(TSWTheme.CYAN_SOFT, TSWTheme.CYAN_SOFT, 6, 2))
	badge_btn.tooltip_text = "Open notification centre (Log)"

	incident_button = make_incident_button(ticker)
	detail = _text(ticker, "", WHITE, 13, TSWTheme.ui_regular())
	_stretch(detail)
	# Bottom navigation bar.
	var bottom := _bar(column, TSWTheme.BORDER, 1)
	if not game.training:
		bottom.add_child(office_tools)
		office_tools.hide()
		office_tools.add_theme_constant_override("separation",4)
		office_back = _office_button("YARD","Yard")
		previous_camera = _office_button("◀","Previous")
		channel_button = _office_button("CCTV","CCTV")
		next_camera = _office_button("▶","Next")
		_office_button("PHONE","Phone")
		_office_button("RADIO","Radio")
		_camera().office_changed.connect(_office_changed)
	for section in ["Interlocking", "Lines", "Timetable", "Manage", "Log", "Settings"]:
		var btn := _button(bottom, section.to_upper(), console.open.bind(section))
		navigation[section] = btn
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(56, 32)
		TSWTheme.apply_font(btn, TSWTheme.ui_bold(), 11)
		btn.add_theme_stylebox_override("normal", _style(Color("222e3b"), TSWTheme.BORDER))
		btn.add_theme_stylebox_override("hover", _style(Color("2f4254"), TSWTheme.CYAN_SOFT))

	desk.setup(self, game.rail)
	add_child(console)
	console.setup(self, game)

	game.rail.changed.connect(_rail_status)
	game.rail.conflict_alert.connect(_on_conflict_alert)
	game.cycle.minute_changed.connect(_time)
	game.speed_changed.connect(_speed)
	game.selected.connect(_inspect)

	var cam = _camera()
	if cam:
		if cam.has_signal("follow_changed"):
			cam.follow_changed.connect(_on_camera_follow_changed)
		if cam.has_signal("preset_changed"):
			cam.preset_changed.connect(_on_camera_preset_changed)

	_time(game.cycle.minute)
	_speed(game.speed)
	_rail_status()
	_sync_camera_bar()
	apply_insets()

func _build_camera_panel(parent: Control) -> void:
	cam_panel = PanelContainer.new()
	cam_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	cam_panel.add_theme_stylebox_override("panel", TSWTheme.panel(TSWTheme.CYAN, 2, 8, 6))
	parent.add_child(cam_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	cam_panel.add_child(vbox)

	var heading := HBoxContainer.new()
	vbox.add_child(heading)
	var cam_body := VBoxContainer.new()
	cam_body.add_theme_constant_override("separation", 4)
	var collapse_btn := _button(heading, "▾", func(): pass)
	collapse_btn.custom_minimum_size = Vector2(24, 24)
	TSWTheme.apply_font(collapse_btn, TSWTheme.mono_bold(), 11)
	collapse_btn.tooltip_text = "Show or hide camera controls"
	collapse_btn.pressed.connect(func():
		cam_body.visible = not cam_body.visible
		collapse_btn.text = "▾" if cam_body.visible else "▸"
	)
	var header := _mono(heading, "CAMERA", TSWTheme.CYAN_SOFT, 10, true)
	_stretch(header)
	if not game.training:
		lobby = _button(heading,"OFFICE",_camera().toggle_office)
		lobby.custom_minimum_size = Vector2(76,24)
		TSWTheme.apply_font(lobby,TSWTheme.mono_bold(),11)
		lobby.add_theme_color_override("font_color",GOLD)
		lobby.tooltip_text = "Station master’s office (O)"
	header.add_theme_color_override("font_color", TSWTheme.CYAN_SOFT)

	vbox.add_child(cam_body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	cam_body.add_child(row)

	cam_preset_btn = _button(row, "OVERVIEW", _cycle_camera_preset)
	cam_preset_btn.custom_minimum_size = Vector2(96, 26)
	cam_preset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TSWTheme.apply_font(cam_preset_btn, TSWTheme.mono_bold(), 10)
	cam_preset_btn.tooltip_text = "Cycle camera presets (V)"

	cam_zoom_out_btn = _button(row, "−", _zoom_camera.bind(1.16))
	cam_zoom_out_btn.custom_minimum_size = Vector2(26, 26)
	TSWTheme.apply_font(cam_zoom_out_btn, TSWTheme.mono_bold(), 13)
	cam_zoom_out_btn.tooltip_text = "Zoom out (-)"

	cam_zoom_in_btn = _button(row, "+", _zoom_camera.bind(0.86))
	cam_zoom_in_btn.custom_minimum_size = Vector2(26, 26)
	TSWTheme.apply_font(cam_zoom_in_btn, TSWTheme.mono_bold(), 13)
	cam_zoom_in_btn.tooltip_text = "Zoom in (+)"

	cam_reset_btn = _button(row, "RST", _reset_camera)
	cam_reset_btn.custom_minimum_size = Vector2(40, 26)
	TSWTheme.apply_font(cam_reset_btn, TSWTheme.mono_bold(), 10)
	cam_reset_btn.tooltip_text = "Reset camera view (0 / Home)"

	var altitude := HBoxContainer.new()
	altitude.add_theme_constant_override("separation", 3)
	cam_body.add_child(altitude)
	var cam = _camera()
	var readout := _mono(altitude, "%d m" % roundi(cam.view.position.y), GOLD, 12, true)
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stretch(readout)
	cam.height_changed.connect(func(metres: int): readout.text = "%d m" % metres)
	for direction in [1, -1]:
		var lift_button := Button.new()
		altitude.add_child(lift_button)
		lift_button.text = "▲ UP" if direction == 1 else "▼ DN"
		lift_button.custom_minimum_size = Vector2(68, 28)
		lift_button.focus_mode = Control.FOCUS_NONE
		TSWTheme.apply_font(lift_button, TSWTheme.mono_bold(), 10)
		lift_button.add_theme_color_override("font_color", WHITE)
		lift_button.add_theme_stylebox_override("normal", _style(Color("24313f"), TSWTheme.BORDER))
		lift_button.add_theme_stylebox_override("hover", _style(Color("2f4254"), TSWTheme.CYAN_SOFT))
		lift_button.add_theme_stylebox_override("pressed", _style(TSWTheme.CYAN, TSWTheme.CYAN_SOFT))
		lift_button.button_down.connect(cam.lift.bind(direction))
		lift_button.button_up.connect(cam.lift.bind(0))
		lift_button.tooltip_text = "Hold to raise camera (R)" if direction == 1 else "Hold to lower camera (F)"

	follow_row = HBoxContainer.new()
	follow_row.add_theme_constant_override("separation", 4)
	follow_row.hide()
	cam_body.add_child(follow_row)

	follow_label = _mono(follow_row, "FOLLOWING", GOLD, 10, true)
	_stretch(follow_label)
	unfollow_btn = _button(follow_row, "FREE", _unfollow_camera)
	unfollow_btn.custom_minimum_size = Vector2(52, 22)
	TSWTheme.apply_font(unfollow_btn, TSWTheme.mono_bold(), 10)
	unfollow_btn.add_theme_stylebox_override("normal", _style(Color("452e09"), GOLD))
	unfollow_btn.add_theme_color_override("font_color", GOLD)
	unfollow_btn.tooltip_text = "Stop following train (Esc)"

	labels_btn = _button(cam_body, "", _toggle_train_labels)
	labels_btn.custom_minimum_size = Vector2(0, 24)
	labels_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TSWTheme.apply_font(labels_btn, TSWTheme.mono_bold(), 10)
	labels_btn.tooltip_text = "Show or hide floating train names"
	_sync_labels_button()

func _office_button(words: String, action: String) -> Button:
	var button := _button(office_tools,words,office_action.bind(action))
	button.custom_minimum_size = Vector2(38,32)
	TSWTheme.apply_font(button,TSWTheme.mono_bold(),11)
	return button

func _office_changed(inside: bool, lane: int) -> void:
	desk.visible = not inside
	station_controls.visible = not inside
	office_tools.visible = inside
	for section in ["Lines","Log"]:
		navigation[section].visible = not inside
	if inside:
		office_back.text = "YARD"
		office_back.add_theme_color_override("font_color",GOLD)
		channel_button.add_theme_color_override("font_color",CYAN)
		channel_button.text = "P%d • DESK" % lane if lane else "CCTV"
		previous_camera.visible = lane > 0
		next_camera.visible = lane > 0
		detail.text = "CCTV • Platform %d • Use arrows or 1–8 • Tap to return" % lane if lane else "Station master’s office • Drag to look around • Tap desk equipment • O to leave"
	else:
		detail.text = "Back in the yard"
		desk.refresh()
		_sync_camera_bar()

func office_action(action: String) -> void:
	var cam = _camera()
	if not cam.in_office() or console.visible:
		return
	match action:
		"Yard": cam.leave_office()
		"Desk": cam.office_desk()
		"CCTV":
			if cam.office.expanded:
				cam.office_desk()
			else:
				cam.cctv(cam.office.channel)
		"Previous": cam.cctv(cam.office.channel-1)
		"Next": cam.cctv(cam.office.channel+1)
		"Panel","Interlocking": console.open("Interlocking")
		"Timetable","Radio","Phone": console.open(action)

func _build_watch_panel(parent: Control) -> void:
	watch_panel = PanelContainer.new()
	watch_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	watch_panel.add_theme_stylebox_override("panel", TSWTheme.panel(TSWTheme.AMBER, 2, 8, 6))
	parent.add_child(watch_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	watch_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	vbox.add_child(header)
	wave_label = _mono(header, "CALM", GOLD, 10, true)
	_stretch(wave_label)
	peak_label = _mono(header, "PEAK 0", MUTED, 10, true)

	_conflict_coral_style = _style(TSWTheme.RED_DARK, CORAL)
	_conflict_gold_style = _style(Color("3b2908"), GOLD)
	conflict_btn = _button(vbox, "", _jump_to_conflict)
	conflict_btn.custom_minimum_size = Vector2(0, 26)
	conflict_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conflict_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	conflict_btn.clip_text = true
	TSWTheme.apply_font(conflict_btn, TSWTheme.mono_bold(), 10)
	conflict_btn.add_theme_stylebox_override("normal", _conflict_coral_style)
	conflict_btn.add_theme_stylebox_override("hover", _style(Color("5c1e20"), CORAL))
	conflict_btn.hide()

	_mono(vbox, "NEXT ARRIVALS", TSWTheme.TEXT_DIM, 9, true)
	for i in 2:
		var btn := _button(vbox, "—", _focus_upcoming.bind(i))
		btn.custom_minimum_size = Vector2(0, 24)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		TSWTheme.apply_font(btn, TSWTheme.mono_regular(), 11)
		btn.add_theme_stylebox_override("normal", _style(Color("18222c"), TSWTheme.BORDER))
		upcoming_btns.append(btn)

func _camera():
	return game.get_node_or_null("CameraControl")

func _cycle_camera_preset() -> void:
	var cam = _camera()
	if cam:
		var chosen: String = cam.cycle_preset()
		detail.text = "Camera preset: %s" % chosen.capitalize()
		_sync_camera_bar()

func _zoom_camera(factor: float) -> void:
	var cam = _camera()
	if cam:
		cam.zoom_by(factor)

func _reset_camera() -> void:
	var cam = _camera()
	if cam:
		cam.reset(false)
		detail.text = "Camera reset to station overview"
		_sync_camera_bar()

func _toggle_train_labels() -> void:
	game.toggle_train_labels()
	_sync_labels_button()
	var on := bool(game.settings.get("train_labels", true))
	detail.text = "Train labels: %s" % ("ON" if on else "OFF")

func _sync_labels_button() -> void:
	if not labels_btn or not game:
		return
	var on := bool(game.settings.get("train_labels", true))
	labels_btn.text = "LABELS: ON" if on else "LABELS: OFF"
	labels_btn.add_theme_color_override("font_color", MINT if on else MUTED)
	labels_btn.add_theme_stylebox_override("normal", _style(TSWTheme.GREEN_DARK if on else Color("24313f"), MINT if on else TSWTheme.BORDER))

func _unfollow_camera() -> void:
	var cam = _camera()
	if cam:
		cam.unfollow(false)
		_sync_camera_bar()

func _on_camera_follow_changed(_active: bool, _target: Node3D) -> void:
	_sync_camera_bar()

func _on_camera_preset_changed(_preset_name: String) -> void:
	_sync_camera_bar()

func _sync_camera_bar() -> void:
	var cam = _camera()
	if not cam or not cam_preset_btn:
		return
	var preset := String(cam.get_preset()).to_upper()
	cam_preset_btn.text = preset
	if cam.is_following():
		follow_row.show()
		var target = cam.get("tracking")
		var tid := str(target.get_meta("train_id", "")) if (is_instance_valid(target)) else ""
		follow_label.text = "FOLLOW • %s" % (tid if tid != "" else "TRAIN")
	else:
		follow_row.hide()

func _process(delta: float) -> void:
	if _conflict_flash > 0.0:
		_conflict_flash = maxf(0.0, _conflict_flash - delta)
		if _conflict_flash <= 0.0:
			_rail_status()

func _on_conflict_alert(msg: String) -> void:
	_last_conflict_msg = msg
	_conflict_flash = 5.0
	detail.text = msg
	if game and game.audio:
		game.audio.cue_conflict()
	_rail_status()

func _jump_to_conflict() -> void:
	var sorted: Array[TrainController] = game.rail.get_sorted_active()
	var target_train: TrainController = null
	for t in sorted:
		if game.rail.has_conflict(t) or t.is_delayed() or t.blocked:
			target_train = t
			break
	if not target_train and not sorted.is_empty():
		target_train = sorted.front()
	if target_train:
		desk.select_train(target_train, true)
		var cam = _camera()
		if cam:
			cam.focus_train(target_train)
	else:
		var cam = _camera()
		if cam:
			cam.set_preset("approach")

func _focus_upcoming(idx: int) -> void:
	var upcoming: Array = game.rail.get_upcoming(2)
	if idx < 0 or idx >= upcoming.size():
		return
	var row: Dictionary = upcoming[idx]
	var req := int(row.get("required", 0))
	var cam = _camera()
	if req > 0:
		if cam:
			cam.focus_line(req)
		detail.text = "%s (%dm) suggested PF %d in %ds" % [String(row.id), int(row.length_m), req, ceili(float(row.eta))]
	else:
		if cam:
			cam.set_preset("approach" if int(row.direction)==1 else "south")
		detail.text = "%s (%dm) arriving in %ds" % [String(row.id), int(row.length_m), ceili(float(row.eta))]

func _time(minute: int) -> void:
	clock.text = "D%02d  %s" % [game.cycle.day, game.cycle.clock_text()]
	period.text = game.cycle.period.to_upper()

func _speed(speed: int) -> void:
	for value in speeds:
		var active: bool = speed == value
		var col: Color = TSWTheme.AMBER if value == 0 else TSWTheme.CYAN
		speeds[value].add_theme_color_override("font_color", TSWTheme.INK if active else WHITE)
		speeds[value].add_theme_stylebox_override("normal", _style(col if active else Color("24313f"), col if active else TSWTheme.BORDER))
		speeds[value].add_theme_stylebox_override("hover", _style(col.lightened(0.14) if active else Color("2f4254"), col))
		speeds[value].add_theme_color_override("font_hover_color", TSWTheme.INK if active else WHITE)

func _inspect(target: Object) -> void:
	detail.text = str(target.get_meta("description", "Station")) if target else "Tap a platform or train to inspect"
	desk.inspect(target)

func _feedback() -> void:
	game.audio.cue("click")
	if game.settings.haptics and OS.has_feature("android"):
		Input.vibrate_handheld(18)

func make_incident_button(parent: Control) -> Button:
	var b := _button(parent, "", _respond_to_incident)
	b.custom_minimum_size = Vector2(0, 30)
	b.add_theme_stylebox_override("normal", TSWTheme.box(Color("402f16"), GOLD, 4, 1))
	b.add_theme_stylebox_override("disabled", TSWTheme.box(Color("32291d"), GOLD, 4, 1))
	b.add_theme_color_override("font_disabled_color", GOLD)
	b.add_theme_color_override("font_color", Color("ffe2a3"))
	b.hide()
	return b

func update_incident_button(b: Button) -> void:
	var rail: TimetableManager = game.rail
	b.visible = not rail.incidents.kind.is_empty()
	if b.visible:
		b.text = rail.incidents.summary()
		b.disabled = not rail.incidents.can_respond()
		b.tooltip_text = b.text

func _respond_to_incident() -> void:
	var rail: TimetableManager = game.rail
	rail.incidents.respond(rail)

func _rail_status() -> void:
	if not game or not game.rail:
		return
	var r: TimetableManager = game.rail
	var active_count := r.active.size()
	var outer_count := r.outer_backlog
	var delayed := r.delayed_count
	var conflicts := r.conflict_count
	if delayed > 0:
		traffic_label.text = "%d ACT • %d LATE" % [active_count, delayed]
		traffic_label.add_theme_color_override("font_color", CORAL)
	elif conflicts > 0 or outer_count >= TimetableManager.OUTER_HARD_LIMIT:
		traffic_label.text = "%d ACT • %d WAIT" % [active_count, outer_count]
		traffic_label.add_theme_color_override("font_color", CORAL)
	elif outer_count >= TimetableManager.OUTER_SOFT_LIMIT or r.get_ready_trains().size() > 0:
		traffic_label.text = "%d ACT • %d WAIT" % [active_count, outer_count]
		traffic_label.add_theme_color_override("font_color", GOLD)
	else:
		traffic_label.text = "%d ACT • %d WAIT" % [active_count, outer_count]
		traffic_label.add_theme_color_override("font_color", MINT)

	var occ := 0
	for id in r.tracks:
		if r.occupant(int(id)) != null:
			occ += 1
	update_incident_button(incident_button)
	var closed := r.incidents.closed_count()
	if not game.training:
		var manage: Button = navigation["Manage"]
		manage.text = "MANAGE" if game.progression.active == "" else "MANAGE "+String(game.progression.counter())
		manage.tooltip_text = game.progression.title()+" • "+game.progression.summary(r)
	sign_button.set_status(occ, r.tracks.size(), closed)
	var cash_text := "Rs %d" % game.economy.funds if game.economy != null else ""
	var stars_text := "★%.1f" % game.rating.stars if game.rating != null else ""
	var streak_text := " • %d×" % r.streak if r.streak >= 2 else ""
	score.text = "%d/%d%s • %s %s" % [r.punctual, r.total, streak_text, cash_text, stars_text]
	wave_label.text = "%d CLEAR" % (r.tracks.size() - occ - closed)
	peak_label.text = "PEAK %d" % r.max_concurrent_seen

	if conflicts > 0 or delayed > 0 or outer_count >= TimetableManager.OUTER_SOFT_LIMIT or _conflict_flash > 0.0:
		conflict_btn.show()
		if conflicts > 0 or delayed > 0:
			conflict_btn.text = "! %d CONFL / %d LATE" % [conflicts, delayed]
			conflict_btn.add_theme_stylebox_override("normal", _conflict_coral_style)
		elif outer_count >= TimetableManager.OUTER_SOFT_LIMIT:
			conflict_btn.text = "! OUTER %d/%d • ROUTE" % [outer_count, TimetableManager.OUTER_HARD_LIMIT]
			conflict_btn.add_theme_stylebox_override("normal", _conflict_gold_style)
		else:
			conflict_btn.text = "! %s" % _last_conflict_msg
			conflict_btn.add_theme_stylebox_override("normal", _conflict_coral_style)
	else:
		conflict_btn.hide()

	var upcoming := r.get_upcoming(2)
	for i in upcoming_btns.size():
		var btn: Button = upcoming_btns[i]
		if i >= upcoming.size():
			btn.text = "No further arrivals" if i == 0 else ""
			btn.visible = i == 0
			btn.disabled = true
			continue
		btn.show()
		btn.disabled = false
		var row: Dictionary = upcoming[i]
		var req := int(row.get("required", 0))
		var length_m := int(row.get("length_m", 0))
		var eta := ceili(float(row.get("eta", 0.0)))
		var note := "VIA P%d" % req if req > 0 else ("%dm!" % length_m if length_m > 144 else "%dm" % length_m)
		if req > 0 and row.kind != "goods":
			note = "NON-STOP"
		btn.text = "%s  #%d %s  %s  %ds" % ["Southbound" if int(row.direction)==1 else "Northbound",row.priority,String(row.id),note,eta]
		if row.variance != 0:
			btn.text = "%s  %ds  •  %ds %s" % [row.id, eta, absi(int(row.variance)), "late" if row.variance > 0 else "early"]
		var col: Color = TSWTheme.PRIORITY[int(row.priority)]
		btn.add_theme_color_override("font_color", col)
		btn.tooltip_text = "%s (%s, %dm) → %s • Tap to focus camera" % [String(row.id), String(row.name), length_m, String(row.destination)]
