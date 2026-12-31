extends VBoxContainer

# Keep each service in the same row while the clock runs, including during taps.
const S := TrainController.State
var panel
var hud
var rail: TimetableManager
var rows := {}
var active_list := VBoxContainer.new()
var upcoming := VBoxContainer.new()
var empty: Label
var next_cursor := -1
var red: StyleBoxFlat
var green: StyleBoxFlat

func setup(owner_panel) -> void:
	panel = owner_panel
	hud = panel.hud
	rail = panel.game.rail
	red = TSWTheme.box(TSWTheme.RED_DARK, TSWTheme.RED, 2, 1)
	green = TSWTheme.box(TSWTheme.GREEN_DARK, TSWTheme.GREEN, 2, 1)
	add_theme_constant_override("separation", 8)
	hud._mono(self, "ACTIVE SERVICES", TSWTheme.CYAN_SOFT, 11, true)
	empty = hud._mono(self, "Lines clear. Waiting for the next arrival.", TSWTheme.TEXT_DIM, 12, false)
	add_child(active_list)
	active_list.add_theme_constant_override("separation", 6)
	hud._mono(self, "UPCOMING  /  STATION TIME", TSWTheme.CYAN_SOFT, 11, true)
	add_child(upcoming)
	rail.changed.connect(update_rows)
	update_rows()

func _add_service(t: TrainController) -> Dictionary:
	var card := PanelContainer.new()
	var card_accent: Color = TSWTheme.PRIORITY[t.priority]
	var card_style := TSWTheme.box(TSWTheme.BG_CARD, card_accent, 2, 1, 3, card_accent)
	card_style.content_margin_left = 10
	card_style.content_margin_right = 8
	card_style.content_margin_top = 6
	card_style.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", card_style)
	active_list.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	card.add_child(body)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	body.add_child(header)
	hud._mono(header, "#%d %s" % [t.priority, t.id], card_accent, 14, true)
	var name_label: Label = hud._text(header, "%s  •  %s  •  %s  •  %dm" % [t.destination.to_upper(), t.direction_label(), t.spec.name, t.length_m], TSWTheme.TEXT, 13, TSWTheme.ui_medium())
	hud._stretch(name_label)
	var timer: Label = hud._mono(header, "", hud.MUTED, 13, true)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 4)
	body.add_child(controls)
	var state: Label = hud._text(controls, "", TSWTheme.TEXT_MUTED, 12, TSWTheme.ui_regular())
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lanes := HBoxContainer.new()
	lanes.add_theme_constant_override("separation", 3)
	controls.add_child(lanes)
	for lane in range(1, RailLayout.COUNT + 1):
		var b: Button = panel._button(lanes, "P%d" % lane, rail.assign.bind(t, lane))
		b.custom_minimum_size = Vector2(36, 30)
		b.tooltip_text = "Reserve platform %d • %d m" % [lane, int(rail.tracks[lane].length_m)]
	var entry: Button = panel._button(controls, "ENTRY", rail.set_signal.bind(t, false))
	var departure: Button = panel._button(controls, "EXIT", rail.set_signal.bind(t, true))
	panel._button(controls, "SELECT", panel._select_train.bind(t), true, Color("17283b"), TSWTheme.CYAN)
	var follow: Button = panel._button(controls, "FOLLOW", panel._follow_train.bind(t), true, Color("17283b"), TSWTheme.CYAN)
	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size.y = 3
	progress.add_theme_stylebox_override("background", TSWTheme.bar_bg())
	progress.add_theme_stylebox_override("fill", TSWTheme.bar_fill(TSWTheme.GREEN))
	body.add_child(progress)
	return {"card": card, "timer": timer, "state": state, "lanes": lanes, "entry": entry,
		"departure": departure, "progress": progress, "follow": follow}

func _lamp(b: Button, label: String, clear: bool, enabled: bool) -> void:
	b.disabled = not enabled
	b.text = label + (" ●" if clear else " ○")
	b.add_theme_color_override("font_color", TSWTheme.GREEN if clear else TSWTheme.TEXT)
	b.add_theme_color_override("font_disabled_color", TSWTheme.GREEN if clear else TSWTheme.TEXT_MUTED)
	for key in ["normal", "hover", "disabled"]:
		b.add_theme_stylebox_override(key, green if clear else red)

func update_rows() -> void:
	if not is_visible_in_tree() or panel.page != "Timetable":
		return
	panel.notice.text = "%s   /   %d ACTIVE   •   %d DELAYED   •   %d ON TIME" % [panel.game.cycle.clock_text(), rail.active.size(), rail.delayed_count, rail.punctual]
	for t in rows.keys():
		if t not in rail.active:
			rows[t].card.queue_free()
			rows.erase(t)
	empty.visible = rail.active.is_empty()
	for t in rail.active:
		if not rows.has(t):
			rows[t] = _add_service(t)
		var row: Dictionary = rows[t]
		var remaining := t.time_remaining()
		row.timer.text = "CLEARING" if t.scored else ("%ds LATE" % ceili(-remaining) if remaining < 0 else "%ds LEFT" % ceili(remaining))
		row.timer.add_theme_color_override("font_color", TSWTheme.RED if t.is_delayed() else hud.MUTED)
		var can_reroute := t.can_route() and not t.entry_green
		row.lanes.visible = can_reroute
		row.entry.visible = t.platform > 0
		row.departure.visible = t.platform > 0
		row.follow.visible = is_instance_valid(t.model)
		row.progress.visible = t.state in [S.APPROACH, S.UNLOAD, S.BOARD, S.DEPART]
		row.progress.value = t.progress_ratio() * 100
		if not t.platform:
			row.state.text = rail.conflict_reason(t) if rail.has_conflict(t) else (t.inbound_label() + (" • Non-stop • Select platform" if t.auto_pass() else (" • Freight" if t.required else "")))
			for lane in range(1, RailLayout.COUNT + 1):
				var b: Button = row.lanes.get_child(lane - 1)
				b.visible = true
				b.disabled = not rail.available(t, lane)
				var is_rec := t.required == lane
				b.text = "P%d★" % lane if is_rec else "P%d" % lane
				b.add_theme_stylebox_override("normal", TSWTheme.box(Color("3b2908") if is_rec else Color("18222e"), TSWTheme.AMBER if is_rec else TSWTheme.BORDER, 2, 1))
			continue
		if can_reroute:
			for lane in range(1, RailLayout.COUNT + 1):
				var b: Button = row.lanes.get_child(lane - 1)
				b.visible = true
				var is_current := lane == t.platform
				b.disabled = is_current or not rail.available(t, lane)
				b.text = "P%d*" % lane if is_current else ("P%d★" % lane if t.required == lane else "P%d" % lane)
				b.add_theme_stylebox_override("normal", TSWTheme.box(Color("3b2908") if is_current else Color("18222e"), TSWTheme.AMBER if is_current else TSWTheme.BORDER, 2, 1))
		_lamp(row.entry, "ENTRY", t.entry_aspect(), t.can_clear_entry())
		_lamp(row.departure, "EXIT", t.green, t.can_clear_exit())
		var detail := String(TrainController.NAMES[t.state])
		if t.can_clear_exit():
			detail = "Through • Clear Exit first" if t.required else "Ready • Clear Exit"
		elif t.can_clear_entry():
			detail = "Reserved • Clear Entry or switch PF"
		elif t.state in [S.UNLOAD, S.BOARD]:
			detail += " • %ds to ready" % ceili(maxf(0, float(t.spec.dwell) - t.dwell))
		var location := t.inbound_label() if t.state in [S.OUTER,S.APPROACH,S.THROUGH] else "PF %02d" % t.platform
		if t.held_for_pass:
			detail = "Held for pass • Interlocking"
		elif not t.exit_blocker.is_empty():
			detail = "Exit blocked by "+t.exit_blocker
		if not t.crossing_train.is_empty():
			detail = "Waiting for %s" % t.crossing_train
		if t.auto_pass() and t.state == S.OUTER:
			detail = "Waiting for automatic clearance"
		row.state.text = "%s  /  %s" % [location,detail]
	if next_cursor != rail.cursor:
		next_cursor = rail.cursor
		for child in upcoming.get_children():
			child.queue_free()
		for item in rail.get_upcoming(0):
			var req := int(item.required)
			var note := "  •  Non-stop" if req else ""
			var heading := "Southbound" if int(item.direction)==1 else "Northbound"
			var line: Label = hud._mono(upcoming, "D%d  %s   %s   #%d %-5s   %s (%dm)  ›  %s%s" % [item.day,item.clock,heading,item.priority,item.id, item.name, item.length_m, item.destination.to_upper(), note], TSWTheme.PRIORITY[int(item.priority)], 12, false)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
