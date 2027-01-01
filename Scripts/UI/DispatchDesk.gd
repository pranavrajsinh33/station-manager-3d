extends PanelContainer

const S := TrainController.State
const KIND_LABELS := {
	"local": "MEMU",
	"memu_annd": "MEMU",
	"memu_vg": "MEMU",
	"memu_gnc": "MEMU",
	"memu_cross": "MEMU",
	"express": "TEJAS",
	"gatimaan": "GATIMAAN",
	"superfast": "SUPERFAST",
	"rajdhani": "RAJDHANI",
	"duronto": "DURONTO",
	"intercity": "INTERCITY",
	"vande": "VANDE",
	"goods": "FREIGHT",
	"sleeper": "SLEEPER",
	"shatabdi": "SHATABDI",
	"charter": "TEJAS"
}

var rail: TimetableManager
var current: TrainController
var track_board := preload("res://Scripts/UI/TrackBoard.gd").new()
var actions: GridContainer
var train_number: Label
var title: Label
var tag_badge: Label
var view_button: Button
var timing: Label
var route: Label
var fold: Button
var controls: VBoxContainer
var accent: StyleBoxFlat
var muted: StyleBoxFlat
var ready_style: StyleBoxFlat
var selected_style: StyleBoxFlat
var busy_style: StyleBoxFlat
var danger_style: StyleBoxFlat
var warn_style: StyleBoxFlat
var reserved_style: StyleBoxFlat
var best_style: StyleBoxFlat
var row_normal_style: StyleBoxFlat
var row_selected_style: StyleBoxFlat
var row_urgent_style: StyleBoxFlat
var row_ready_style: StyleBoxFlat
var status: Label
var progress: ProgressBar
var progress_fill: StyleBoxFlat
var badge_gold_style: StyleBoxFlat
var badge_coral_style: StyleBoxFlat
var badge_cyan_style: StyleBoxFlat
var platform_buttons := {}
var entry_button: Button
var cycle_button: Button
var exit_button: Button
var queue_summary: Label
var upcoming_hint: Label
var queue_scroll: ScrollContainer
var queue_list: VBoxContainer
var empty_queue_label: Label
var hud
var last_day := 0
var _keep_scored_uid := 0
var _displayed_trains: Array[TrainController] = []
var _row_pool: Array[Dictionary] = []

func setup(ui, manager: TimetableManager) -> void:
	hud = ui
	rail = manager
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	custom_minimum_size.x = 396
	add_theme_stylebox_override("panel", TSWTheme.panel(TSWTheme.CYAN, 2, 9, 6))

	accent = _box(Color("11232e"), TSWTheme.CYAN, 2, 1)
	muted = _box(Color("13181f"), TSWTheme.BORDER, 1, 1)
	selected_style = _box(Color("3b2908"), TSWTheme.AMBER, 2, 1)
	busy_style = _box(Color("172436"), Color("3b6a9a"), 2, 1)
	ready_style = _box(TSWTheme.GREEN_DARK, TSWTheme.GREEN, 3, 1)
	danger_style = _box(TSWTheme.RED_DARK, TSWTheme.RED, 3, 1)
	warn_style = _box(Color("3b2908"), TSWTheme.AMBER, 3, 1)
	reserved_style = _box(Color("14242f"), TSWTheme.AMBER, 2, 1)
	best_style = _box(Color("0b2e26"), TSWTheme.GREEN, 2, 1)
	row_normal_style = _box(Color("11161d"), TSWTheme.BORDER, 2, 1)
	row_selected_style = _box(Color("182433"), TSWTheme.CYAN, 3, 1)
	row_urgent_style = _box(Color("281315"), TSWTheme.RED, 3, 1)
	row_ready_style = _box(Color("0c291b"), TSWTheme.GREEN, 3, 1)
	badge_gold_style = TSWTheme.chip(TSWTheme.AMBER, TSWTheme.AMBER, 6, 2)
	badge_coral_style = TSWTheme.chip(TSWTheme.RED, TSWTheme.RED, 6, 2)
	badge_cyan_style = TSWTheme.chip(TSWTheme.CYAN, TSWTheme.CYAN, 6, 2)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	add_child(body)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 5)
	body.add_child(heading)

	train_number = hud._mono(heading, "—", TSWTheme.INK, 12, true)
	train_number.custom_minimum_size = Vector2(54, 24)
	train_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	train_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	train_number.add_theme_stylebox_override("normal", badge_gold_style)

	title = hud._text(heading, "", hud.WHITE, 12, TSWTheme.ui_medium())
	hud._stretch(title)

	tag_badge = hud._mono(heading, "", TSWTheme.INK, 10, true)
	tag_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_badge.add_theme_stylebox_override("normal", badge_gold_style)
	tag_badge.hide()

	view_button = hud._button(heading, "CAM", _view)
	view_button.custom_minimum_size = Vector2(48, 24)
	TSWTheme.apply_font(view_button, TSWTheme.mono_bold(), 10)
	view_button.tooltip_text = "Focus or follow selected train"

	fold = hud._button(heading, "−", _fold)
	fold.custom_minimum_size = Vector2(26, 24)
	TSWTheme.apply_font(fold, TSWTheme.mono_bold(), 13)
	fold.tooltip_text = "Collapse or expand platform controls"

	controls = VBoxContainer.new()
	controls.add_theme_constant_override("separation", 4)
	body.add_child(controls)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	controls.add_child(line)
	route = hud._text(line, "", TSWTheme.TEXT, 18, TSWTheme.ui_bold())
	hud._stretch(route)
	timing = hud._mono(line, "", TSWTheme.AMBER, 15, true)

	status = hud._text(controls, "", hud.MUTED, 11, TSWTheme.ui_regular())
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	controls.add_child(track_board)

	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 3
	progress.show_percentage = false
	progress_fill = TSWTheme.bar_fill(TSWTheme.CYAN)
	progress.add_theme_stylebox_override("fill", progress_fill)
	progress.add_theme_stylebox_override("background", TSWTheme.bar_bg())
	controls.add_child(progress)

	actions = GridContainer.new()
	actions.columns = 4
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 4)
	controls.add_child(actions)

	var track_ids := rail.tracks.keys()
	track_ids.sort()
	for raw_id in track_ids:
		var id := int(raw_id)
		var b: Button = hud._button(actions, "P%d" % id, _route.bind(id))
		b.custom_minimum_size = Vector2(0, 27)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TSWTheme.apply_font(b, TSWTheme.mono_bold(), 10)
		b.clip_text = true
		platform_buttons[id] = b

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 4)
	controls.add_child(footer)
	entry_button = hud._button(footer, "ENTRY", _signal_press.bind(false))
	exit_button = hud._button(footer, "EXIT", _signal_press.bind(true))
	for button in [entry_button, exit_button]:
		button.custom_minimum_size = Vector2(88, 34)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TSWTheme.apply_font(button, TSWTheme.mono_bold(), 11)
	cycle_button = hud._button(footer, "NEXT", _cycle)
	cycle_button.custom_minimum_size = Vector2(68, 34)
	TSWTheme.apply_font(cycle_button, TSWTheme.mono_bold(), 10)

	var queue_box := VBoxContainer.new()
	queue_box.add_theme_constant_override("separation", 3)
	body.add_child(queue_box)
	var sep := ColorRect.new()
	sep.color = TSWTheme.BORDER
	sep.custom_minimum_size.y = 1
	queue_box.add_child(sep)

	var queue_header := HBoxContainer.new()
	queue_header.add_theme_constant_override("separation", 6)
	queue_box.add_child(queue_header)
	queue_summary = hud._mono(queue_header, "ACT 0", TSWTheme.CYAN_SOFT, 10, true)
	hud._stretch(queue_summary)
	upcoming_hint = hud._mono(queue_header, "", hud.MUTED, 10, false)

	queue_scroll = ScrollContainer.new()
	queue_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	queue_scroll.custom_minimum_size.y = 94
	queue_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	queue_box.add_child(queue_scroll)

	queue_list = VBoxContainer.new()
	queue_list.mouse_filter = Control.MOUSE_FILTER_PASS
	queue_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_list.add_theme_constant_override("separation", 3)
	queue_scroll.add_child(queue_list)

	empty_queue_label = hud._mono(queue_list, "LINES CLEAR — AWAITING ARRIVAL", TSWTheme.TEXT_DIM, 10, false)
	empty_queue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty_queue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	rail.changed.connect(refresh)
	rail.notice.connect(_notice)
	rail.train_state_changed.connect(_on_train_state_changed)
	var cam = _camera()
	if cam and cam.has_signal("follow_changed"):
		cam.follow_changed.connect(_on_follow_changed)
	refresh()

func _box(bg: Color, border := TSWTheme.BORDER, left_w := 1, all_w := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(all_w)
	if left_w > all_w:
		s.border_width_left = left_w
	s.set_corner_radius_all(2)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s

func _camera():
	if rail and rail.game:
		return rail.game.get_node_or_null("CameraControl")
	return null

func _on_follow_changed(_active: bool, _target: Node3D) -> void:
	refresh()

func _on_train_state_changed(t: TrainController, _old_state: int, _new_state: int) -> void:
	if t == current and t.scored and t.uid != _keep_scored_uid and rail.active.any(_pending):
		current = null

func select_train(t: TrainController, unfold := false) -> void:
	if not t or t not in rail.active:
		return
	current = t
	_keep_scored_uid = t.uid if t.scored else 0
	if unfold and not controls.visible:
		controls.show()
		fold.text = "−"
	refresh()

func focus_train_camera(t: TrainController) -> void:
	if not t:
		return
	var cam = _camera()
	if not cam:
		return
	var tracking_node = cam.get("tracking")
	if cam.is_following() and is_instance_valid(t.model) and tracking_node == t.model:
		cam.unfollow(false)
	else:
		cam.focus_train(t)
	refresh()

func _fold() -> void:
	controls.visible = not controls.visible
	fold.text = "−" if controls.visible else "+"
	queue_scroll.custom_minimum_size.y = 94 if controls.visible else 170
	refresh()

func _view() -> void:
	if not current:
		return
	var cam = _camera()
	if not cam:
		return
	var tracking_node = cam.get("tracking")
	var was_following: bool = cam.is_following() and is_instance_valid(current.model) and tracking_node == current.model
	focus_train_camera(current)
	if not was_following and controls.visible:
		_fold()

func _notice(text: String) -> void:
	hud.detail.text = text

func _explain_unavailable(t: TrainController, id: int) -> void:
	if not t or not rail.tracks.has(id):
		return
	if not rail.incidents.closed_reason(id).is_empty():
		hud.detail.text = "P%d closed • %s" % [id, rail.incidents.closed_reason(id)]
	elif not t.can_route() or t.green:
		hud.detail.text = "Route locked after signal clearance"
	elif t.required == 0 and t.kind != "goods" and t.length_m > int(rail.tracks[id].length_m):
		hud.detail.text = "PF %d (%dm) too short for %s (%dm)" % [id, rail.tracks[id].length_m, t.id, t.length_m]
	else:
		hud.detail.text = "%s cannot use PF %d" % [t.id, id]

func _route(id: int) -> void:
	var occupied := rail.occupant(id)
	if occupied:
		if current == occupied:
			focus_train_camera(occupied)
		else:
			select_train(occupied, false)
	elif current and rail.available(current, id):
		rail.assign(current, id)
	else:
		var cam = _camera()
		if cam:
			cam.focus_line(id)
		if current:
			_explain_unavailable(current, id)
		else:
			hud.detail.text = "Focused PF %d (%dm)" % [id, int(rail.tracks[id].length_m)]

func _signal_press(outbound: bool) -> void:
	rail.set_signal(current, outbound)

func _display_signal(button: Button, outbound: bool) -> void:
	var green: bool = current != null and (current.green if outbound else current.entry_aspect())
	var enabled: bool = current != null and (current.can_clear_exit() if outbound else current.can_clear_entry())
	button.disabled = not enabled
	button.text = ("EXIT" if outbound else "ENTRY") + ("  ● GREEN" if green else "  ● RED")
	var paint := ready_style if green else danger_style
	for key in ["normal", "disabled", "hover"]:
		button.add_theme_stylebox_override(key, paint if enabled or green else muted)
	button.add_theme_color_override("font_color", TSWTheme.GREEN if green else TSWTheme.TEXT)
	button.add_theme_color_override("font_disabled_color", TSWTheme.GREEN if green else TSWTheme.TEXT_MUTED)

func _cycle() -> void:
	var list := rail.get_sorted_active()
	if list.is_empty():
		return
	var idx := list.find(current)
	var picked := list[(idx + 1) % list.size()]
	select_train(picked, false)

func inspect(target: Object) -> void:
	if not target:
		return
	var tid := str(target.get_meta("train_id", ""))
	if tid != "":
		var t := rail.get_train(tid)
		if t:
			if current == t:
				focus_train_camera(t)
			else:
				select_train(t, false)
			return
	if target.has_meta("platform_id"):
		var pid := int(target.get_meta("platform_id"))
		var occ := rail.occupant(pid)
		if occ:
			if current == occ:
				focus_train_camera(occ)
			else:
				select_train(occ, false)
			return
		if current and rail.available(current, pid):
			rail.assign(current, pid)
			return
		var cam = _camera()
		if cam:
			cam.focus_line(pid)
		if current:
			_explain_unavailable(current, pid)

func _pending(t: TrainController) -> bool:
	return not t.scored

func _ensure_row_pool(needed: int) -> void:
	while _row_pool.size() < needed:
		var idx := _row_pool.size()
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.add_theme_stylebox_override("panel", row_normal_style)
		queue_list.add_child(panel)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		hbox.add_theme_constant_override("separation", 4)
		panel.add_child(hbox)

		var sel := Button.new()
		sel.flat = true
		sel.mouse_filter = Control.MOUSE_FILTER_PASS
		sel.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel.clip_text = true
		sel.focus_mode = Control.FOCUS_NONE
		sel.custom_minimum_size = Vector2(0, 24)
		sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TSWTheme.apply_font(sel, TSWTheme.mono_regular(), 10)
		sel.pressed.connect(hud._feedback)
		sel.pressed.connect(_on_row_select.bind(idx))
		hbox.add_child(sel)

		var act: Button = hud._button(hbox, "GO", _on_row_action.bind(idx))
		act.mouse_filter = Control.MOUSE_FILTER_PASS
		act.custom_minimum_size = Vector2(46, 24)
		TSWTheme.apply_font(act, TSWTheme.mono_bold(), 10)

		var alt1: Button = hud._button(hbox, "", _on_row_pick_lane.bind(idx, 0))
		alt1.mouse_filter = Control.MOUSE_FILTER_PASS
		alt1.custom_minimum_size = Vector2(30, 24)
		TSWTheme.apply_font(alt1, TSWTheme.mono_bold(), 10)
		alt1.hide()

		var alt2: Button = hud._button(hbox, "", _on_row_pick_lane.bind(idx, 1))
		alt2.mouse_filter = Control.MOUSE_FILTER_PASS
		alt2.custom_minimum_size = Vector2(30, 24)
		TSWTheme.apply_font(alt2, TSWTheme.mono_bold(), 10)
		alt2.hide()

		var cam_btn: Button = hud._button(hbox, "CAM", _on_row_cam.bind(idx))
		cam_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		cam_btn.custom_minimum_size = Vector2(36, 24)
		TSWTheme.apply_font(cam_btn, TSWTheme.mono_bold(), 10)

		_row_pool.append({
			"panel": panel,
			"select": sel,
			"action": act,
			"alt1": alt1,
			"alt2": alt2,
			"cam": cam_btn,
			"lanes": []
		})

func _on_row_select(idx: int) -> void:
	if idx < 0 or idx >= _displayed_trains.size():
		return
	var t := _displayed_trains[idx]
	if t not in rail.active:
		return
	if current == t and not controls.visible:
		select_train(t, true)
	else:
		select_train(t, false)

func _on_row_action(idx: int) -> void:
	if idx < 0 or idx >= _displayed_trains.size():
		return
	var t := _displayed_trains[idx]
	if t not in rail.active:
		return
	if t.can_clear_exit():
		rail.set_signal(t, true)
	elif t.can_clear_entry():
		rail.set_signal(t, false)
	elif t.platform == 0 and t.can_route() and rail.best_route_for(t) != 0:
		var lane := rail.quick_route(t)
		if lane != 0:
			select_train(t, false)
	elif rail.has_conflict(t):
		select_train(t, true)
		hud.detail.text = "%s: %s" % [t.id, rail.conflict_reason(t)]
		focus_train_camera(t)

func _on_row_pick_lane(idx: int, slot: int) -> void:
	if idx < 0 or idx >= _displayed_trains.size() or idx >= _row_pool.size():
		return
	var t := _displayed_trains[idx]
	if t not in rail.active:
		return
	var lanes: Array = _row_pool[idx].get("lanes", [])
	if slot < 0 or slot >= lanes.size():
		return
	var lane := int(lanes[slot])
	if rail.available(t, lane):
		rail.assign(t, lane)
		select_train(t, true)

func _on_row_cam(idx: int) -> void:
	if idx < 0 or idx >= _displayed_trains.size():
		return
	var t := _displayed_trains[idx]
	if t not in rail.active:
		return
	select_train(t, false)
	focus_train_camera(t)

func _format_timer(t: TrainController) -> String:
	if t.scored:
		return "CLR"
	var rem := t.time_remaining()
	return "%ds" % ceili(rem) if rem >= 0.0 else "+%ds" % ceili(-rem)

# Derive the lesson from live dispatch state so changing platforms, using
# another panel or loading a save never leaves a stale instruction behind.
func _guide_active(_t: TrainController) -> bool:
	return false

func _guide_step(t: TrainController, lane: int) -> void:
	var next_button: Button
	var instruction := ""
	var pf := "P%d" % t.platform
	if t.platform == 0 and lane > 0:
		next_button = platform_buttons[lane]
		if rail.planner.mode == "ASSISTED":
			instruction = "Choose a platform • Signals clear automatically when safe"
		elif t.auto_pass() and rail.planner.mode != "MANUAL":
			instruction = "Non-stop • Tap any available platform to send through"
		elif t.required:
			instruction = "1/3   Non-stop • Tap P%d or another free line" % lane
		elif t.id == "EX12":
			instruction = "1/3   Express • Choose a %dm berth, e.g. P%d" % [t.length_m, lane]
		else:
			instruction = "1/3   Tap P%d to reserve a platform for %s" % [lane, t.id]
	elif t.can_clear_exit():
		next_button = exit_button
		instruction = "2/3   %s • Non-stop • Clear Exit first" % pf if t.required else "3/3   %s • Tap Exit to close doors and depart" % pf
	elif t.can_clear_entry():
		next_button = entry_button
		instruction = "3/3   %s • Tap Entry to pass through" % pf if t.required else "2/3   %s • Tap Entry to admit the train" % pf
	elif t.state == S.APPROACH:
		instruction = "%s • Entry green • Wait for the train to stop" % pf
	elif t.state in [S.UNLOAD, S.BOARD]:
		var seconds := ceili(maxf(0.0, float(t.spec.dwell) - t.dwell))
		instruction = "%s • %s • Exit unlocks in %ds" % [pf, TrainController.NAMES[t.state], seconds]
	elif t.state in [S.PA, S.THROUGH]:
		instruction = "%s • Keep the line clear until the last car passes" % pf
	if not instruction.is_empty():
		status.text = instruction
		status.add_theme_color_override("font_color", TSWTheme.CYAN_SOFT)
	if next_button:
		# Keep the actual red or green signal aspect visible.
		next_button.text = "› " + next_button.text
		if t.platform == 0:
			next_button.add_theme_stylebox_override("normal", best_style)
			next_button.add_theme_stylebox_override("hover", best_style)

func refresh() -> void:
	if last_day != rail.game.cycle.day:
		last_day = rail.game.cycle.day
		actions.show()
		track_board.show()

	var sorted := rail.get_sorted_active()
	if current not in rail.active:
		current = null
		_keep_scored_uid = 0
	elif current and current.scored and current.uid != _keep_scored_uid and rail.active.any(_pending):
		current = null
	if not current and not sorted.is_empty():
		for t in sorted:
			if not t.scored:
				current = t
				break
		if not current:
			current = sorted.front()

	var cam = _camera()
	var is_cam_following: bool = cam != null and cam.is_following()
	var tracking_node = cam.get("tracking") if cam != null else null

	cycle_button.text = "%d/%d ›" % [maxi(1, sorted.find(current) + 1), sorted.size()] if sorted.size() > 1 else "NEXT"
	cycle_button.disabled = sorted.size() < 2
	track_board.update_route(current, rail.game.station.code)

	train_number.text = "#%d %s" % [current.priority, current.service_no()] if current else "—"
	title.text = "LINE CLEAR"
	route.text = "STAND BY"
	timing.text = ""
	timing.add_theme_color_override("font_color", TSWTheme.TEXT)
	tag_badge.hide()
	view_button.disabled = current == null
	view_button.text = "UNF" if (current and is_cam_following and is_instance_valid(current.model) and tracking_node == current.model) else "CAM"
	view_button.add_theme_stylebox_override("normal", selected_style if view_button.text == "UNF" else muted)

	_display_signal(entry_button, false)
	_display_signal(exit_button, true)
	status.text = "Awaiting next service"
	status.add_theme_color_override("font_color", hud.MUTED)
	progress.value = 0.0
	progress_fill.bg_color = TSWTheme.CYAN
	train_number.add_theme_stylebox_override("normal", badge_cyan_style)

	var best_lane := 0
	var guiding := current != null and _guide_active(current) and not rail.has_conflict(current)
	if current:
		var t := current
		var kind_tag := String(KIND_LABELS.get(t.kind, t.kind.to_upper()))
		title.text = "%s • %s • %dm" % [t.direction_label(),t.spec.name,t.length_m]
		var remaining := ceili(t.time_remaining())
		var time_str := "%ds" % remaining if remaining >= 0 else "%ds LATE" % -remaining
		var delayed := t.is_delayed()
		var conflict := rail.has_conflict(t)

		route.text = t.destination.to_upper()
		timing.text = "CLEARING" if t.scored else time_str
		timing.add_theme_color_override("font_color", TSWTheme.RED if (delayed or (remaining < 7 and not t.scored)) else (TSWTheme.GREEN if t.can_dispatch() else TSWTheme.AMBER))

		if conflict:
			status.text = "CONFLICT: %s" % rail.conflict_reason(t)
			status.add_theme_color_override("font_color", TSWTheme.RED)
		else:
			var berth := "PF %d" % t.platform if t.platform else ("Non-stop" if t.required else "Assign a berth")
			status.text = "%s  •  %s" % [TrainController.NAMES[t.state], berth]
			status.add_theme_color_override("font_color", TSWTheme.GREEN if t.can_dispatch() else hud.MUTED)

		if not controls.visible:
			title.text = "%s • %s" % [TrainController.NAMES[t.state], timing.text]

		if delayed:
			tag_badge.text = "LATE"
			tag_badge.add_theme_stylebox_override("normal", badge_coral_style)
			tag_badge.show()
		elif t.required > 0:
			tag_badge.text = "FREIGHT" if t.kind == "goods" else "NON-STOP"
			tag_badge.add_theme_stylebox_override("normal", badge_gold_style)
			tag_badge.show()
		elif t.priority <= 3:
			tag_badge.text = kind_tag
			tag_badge.add_theme_stylebox_override("normal", badge_gold_style)
			tag_badge.show()

		var tint: Color = TSWTheme.PRIORITY[t.priority]
		train_number.add_theme_stylebox_override("normal", TSWTheme.chip(tint, tint, 6, 2))
		train_number.tooltip_text = "Priority %d • %s" % [t.priority, TrainController.PRIORITY_NAMES[t.priority]]
		progress.value = 100.0 * t.progress_ratio()
		if delayed or conflict:
			progress_fill.bg_color = TSWTheme.RED
		elif t.can_dispatch():
			progress_fill.bg_color = TSWTheme.GREEN

		if t.platform == 0:
			best_lane = rail.best_route_for(t)
			if guiding and t.required == 0:
				var preferred := 1 if t.id == "L101" else 2
				if rail.available(t, preferred) and rail.reserved_for(preferred).is_empty():
					best_lane = preferred
		elif t.state in [S.UNLOAD, S.BOARD]:
			var remaining_dwell := ceili(maxf(0.0, float(t.spec.dwell) - t.dwell))
			var phase := "Alighting" if t.state == S.UNLOAD else "Boarding"
			status.text = "PF %d  •  %s  •  Exit in %ds" % [t.platform, phase, remaining_dwell]
		elif t.can_clear_exit():
			status.text = "PF %d  •  Clear Exit for %s" % [t.platform, "through route" if t.required else "departure"]
		elif t.can_clear_entry():
			status.text = "PF %d reserved  •  Tap another P1–P%d to switch, or Entry" % [t.platform, RailLayout.COUNT]

	for raw_id in platform_buttons:
		var id := int(raw_id)
		var b: Button = platform_buttons[id]
		var info := rail.platform_status(id)
		var train: TrainController = info.get("occupant")
		var reserved: Dictionary = info.get("reserved_by", {})
		var length_m := int(info.get("length_m", 0))
		var is_avail := current != null and rail.available(current, id)

		var label_text := "P%d %dm" % [id, length_m]
		var paint := accent
		var font_col: Color = hud.WHITE
		if train:
			label_text = "P%d %s%s" % [id, train.id, " ✓" if train.can_dispatch() else ""]
			if train == current:
				paint = selected_style
			elif train.is_delayed():
				paint = danger_style
			elif train.can_dispatch():
				paint = ready_style
			else:
				paint = busy_style
		elif current and current.required == id:
			label_text = "P%d VIA" % id
			paint = selected_style if is_avail else danger_style
		elif not reserved.is_empty():
			label_text = "P%d >%s" % [id, String(reserved.get("id", ""))]
			paint = reserved_style if is_avail else muted
		elif id == best_lane and is_avail:
			label_text = "P%d ★%d" % [id, length_m]
			paint = best_style
		elif not is_avail:
			paint = muted

		var closure := rail.incidents.closed_reason(id)
		if not closure.is_empty():
			label_text = "P%d CLOSED" % id
			paint = danger_style
		b.text = label_text
		b.disabled = not closure.is_empty()
		b.add_theme_stylebox_override("disabled", danger_style)
		b.add_theme_color_override("font_disabled_color", TSWTheme.RED)
		b.add_theme_stylebox_override("normal", paint)
		b.add_theme_stylebox_override("hover", paint)
		b.add_theme_color_override("font_color", font_col if (train or is_avail or current == null) else TSWTheme.TEXT_DIM)

		var tip := "PF %d • %dm" % [id, length_m]
		if train:
			tip += "\nOccupied: %s → %s (%s)" % [train.id, train.destination, TrainController.NAMES[train.state]]
		if not reserved.is_empty():
			tip += "\nReserved for %s in %ds" % [String(reserved.get("id", "")), ceili(float(reserved.get("eta", 0.0)))]
		b.tooltip_text = tip if closure.is_empty() else closure

	if guiding:
		_guide_step(current, best_lane)
	if current and current.approach_lane and current.state in [S.OUTER,S.APPROACH,S.THROUGH]:
		if current.platform == 0:
			if not guiding and not rail.has_conflict(current):
				status.text = current.inbound_label() + " • Choose a platform"
			else:
				status.text = "%s • %s" % [current.inbound_label(true),status.text]
		elif current.can_clear_entry():
			status.text = "%s • Clear Entry or reroute" % current.inbound_label()
		elif current.entry_green:
			status.text = "%s • %s" % [current.inbound_label(),TrainController.NAMES[current.state]]
	if current and not current.crossing_train.is_empty():
		status.text = "Entry held • Waiting for %s to clear switches" % current.crossing_train
		status.add_theme_color_override("font_color", TSWTheme.AMBER)
	if current and current.state==S.READY and current.held_for_pass:
		status.text = "Held for pass • Release in Interlocking"
		status.add_theme_color_override("font_color",TSWTheme.AMBER)
	elif current and current.exit_blocker!="" and (current.state==S.READY or current.required):
		status.text = "Exit blocked by %s • Change line in Interlocking" % current.exit_blocker
		status.add_theme_color_override("font_color",TSWTheme.AMBER)
	if current and current.auto_pass() and current.state == S.OUTER and current.approach_lane:
		if not current.platform and best_lane > 0:
			status.text = "%s • Non-stop • Choose a platform" % current.inbound_label()
		elif current.platform:
			var blocker := current.crossing_train if current.crossing_train != "" else current.exit_blocker
			status.text = "P%d • Auto pass after %s clears" % [current.platform, blocker]
	if current and rail.incidents.service == current.id:
		status.text = "Medical stop • Assign a platform and clear Entry" if current.state == S.OUTER else "Exit held • " + rail.incidents.summary()
		status.add_theme_color_override("font_color", TSWTheme.AMBER)
	elif current and current.arrival_variance > 0 and current.state == S.OUTER and not current.platform:
		status.text = "%s • Arrived %ds late • %s" % [current.inbound_label(true), current.arrival_variance, "Prioritize" if current.priority == 1 else "Choose platform"]
	if current:
		if current.held_outside:
			status.text = "Freight held outside • Release in Interlocking"
		elif rail.planner.waits.has(current.id):
			status.text = "Waiting for %s • Release in Timetable" % rail.planner.waits[current.id].id
		elif rail.planner.plans.has(current.id):
			status.text = "Waiting for P%d • Change platform or drop plan in Timetable" % rail.planner.target(current.id)
		elif rail.planner.assisted.has(current.id) and current.state == S.OUTER and current.crossing_train == "" and current.exit_blocker == "":
			status.text = "Assisted • P%d • Automatic signals" % current.platform
	_displayed_trains = sorted
	_ensure_row_pool(sorted.size())
	empty_queue_label.visible = sorted.is_empty()
	for idx in _row_pool.size():
		var row: Dictionary = _row_pool[idx]
		var panel: PanelContainer = row.panel
		if idx >= sorted.size():
			panel.hide()
			continue
		panel.show()
		var t := sorted[idx]
		var sel: Button = row.select
		var act: Button = row.action
		var alt1: Button = row.alt1
		var alt2: Button = row.alt2
		var cam_btn: Button = row.cam
		var lane_opts: Array[int] = []
		alt1.hide()
		alt2.hide()

		var delayed := t.is_delayed()
		var conflict := rail.has_conflict(t)
		var ready := t.can_dispatch()
		var is_sel := t == current

		if is_sel:
			panel.add_theme_stylebox_override("panel", row_selected_style)
		elif ready:
			panel.add_theme_stylebox_override("panel", row_ready_style)
		elif delayed or conflict:
			panel.add_theme_stylebox_override("panel", row_urgent_style)
		else:
			panel.add_theme_stylebox_override("panel", row_normal_style)

		var berth_str := "P%d" % t.platform
		if t.state in [S.OUTER, S.HELD]:
			berth_str = t.inbound_label(true)
		var state_str: String = "READY" if ready else ("LATE" if delayed else ("HELD" if t.state == S.HELD else String(TrainController.NAMES[t.state]).to_upper()))
		if t.auto_pass() and t.state == S.OUTER:
			state_str = "WAIT" if t.platform else "NON-STOP"
		if t.held_for_pass or t.held_outside:
			state_str = "HOLD"
		if rail.incidents.service == t.id:
			state_str = "MEDICAL" if rail.incidents.kind == "medical" else "RESCUE"
		var prefix := "! " if (conflict or delayed) else ("✓ " if ready else "")
		sel.text = "%s#%d %s  %s • %s • %s" % [prefix, t.priority, t.service_no(), berth_str, state_str, _format_timer(t)]
		var text_col: Color = TSWTheme.PRIORITY[t.priority]
		sel.add_theme_color_override("font_color", text_col)
		sel.add_theme_color_override("font_hover_color", text_col)
		sel.tooltip_text = "%s (%dm) → %s" % [t.spec.name, t.length_m, t.destination]

		if t.can_clear_entry() or t.can_clear_exit():
			act.show()
			act.text = "EXIT" if t.can_clear_exit() else "ENTRY"
			act.add_theme_stylebox_override("normal", danger_style)
			act.tooltip_text = "Clear signal for " + t.id
			if t.can_clear_entry() and t.can_route():
				lane_opts = rail.get_route_options(t, 2)
				if lane_opts.size() >= 1:
					alt1.show()
					alt1.text = "P%d" % lane_opts[0]
					alt1.add_theme_stylebox_override("normal", accent)
					alt1.tooltip_text = "Switch %s to PF %d" % [t.id, lane_opts[0]]
				if lane_opts.size() >= 2:
					alt2.show()
					alt2.text = "P%d" % lane_opts[1]
					alt2.add_theme_stylebox_override("normal", accent)
					alt2.tooltip_text = "Switch %s to PF %d" % [t.id, lane_opts[1]]
		elif t.platform == 0 and t.can_route():
			lane_opts = rail.get_route_options(t, 3)
			if not lane_opts.is_empty():
				act.show()
				act.text = "P%d" % lane_opts[0]
				act.add_theme_stylebox_override("normal", selected_style if t.required == lane_opts[0] else accent)
				act.tooltip_text = "Route %s to PF %d" % [t.id, lane_opts[0]]
				if lane_opts.size() >= 2:
					alt1.show()
					alt1.text = "P%d" % lane_opts[1]
					alt1.add_theme_stylebox_override("normal", accent)
					alt1.tooltip_text = "Route %s to PF %d" % [t.id, lane_opts[1]]
				if lane_opts.size() >= 3:
					alt2.show()
					alt2.text = "P%d" % lane_opts[2]
					alt2.add_theme_stylebox_override("normal", accent)
					alt2.tooltip_text = "Route %s to PF %d" % [t.id, lane_opts[2]]
				if lane_opts.size() > 1:
					lane_opts = lane_opts.slice(1)
				else:
					lane_opts = []
			elif conflict:
				act.show()
				act.text = "!"
				act.add_theme_stylebox_override("normal", danger_style)
				act.tooltip_text = rail.conflict_reason(t)
			else:
				act.hide()
		elif conflict:
			act.show()
			act.text = "!"
			act.add_theme_stylebox_override("normal", danger_style)
			act.tooltip_text = rail.conflict_reason(t)
		else:
			act.hide()
		row.lanes = lane_opts

		var following_this: bool = is_cam_following and is_instance_valid(t.model) and tracking_node == t.model
		cam_btn.text = "UNF" if following_this else "CAM"
		cam_btn.add_theme_stylebox_override("normal", selected_style if following_this else muted)
		cam_btn.tooltip_text = "Stop following" if following_this else "Focus / Follow %s" % t.id

	var ready_count := rail.get_ready_trains().size()
	queue_summary.text = "ACT %d • OUT %d/%d • RDY %d" % [sorted.size(), rail.outer_backlog, TimetableManager.OUTER_HARD_LIMIT, ready_count]
	if rail.delayed_count > 0 or rail.conflict_count > 0 or rail.outer_backlog >= TimetableManager.OUTER_HARD_LIMIT:
		queue_summary.add_theme_color_override("font_color", TSWTheme.RED)
	elif rail.outer_backlog >= TimetableManager.OUTER_SOFT_LIMIT or ready_count > 0:
		queue_summary.add_theme_color_override("font_color", TSWTheme.AMBER)
	else:
		queue_summary.add_theme_color_override("font_color", TSWTheme.GREEN)

	var next_list := rail.get_upcoming(1)
	if next_list.is_empty():
		upcoming_hint.text = "FINAL SERVICES"
		upcoming_hint.add_theme_color_override("font_color", hud.MUTED)
	else:
		var nxt: Dictionary = next_list[0]
		var req_tag := " • NON-STOP" if int(nxt.required) > 0 and nxt.kind != "goods" else ""
		var nxt_no := String(nxt.get("name", nxt.id)).get_slice(" ", 0)
		upcoming_hint.text = "NEXT #%d %s %ds%s" % [nxt.priority, nxt_no, ceili(float(nxt.eta)), req_tag]
		upcoming_hint.add_theme_color_override("font_color", TSWTheme.PRIORITY[int(nxt.priority)])
