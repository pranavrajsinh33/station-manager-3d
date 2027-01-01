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
var future_rows := {}
var editing := ""
var draft := 0
var line := 1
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
	panel.mode_button.pressed.connect(update_rows)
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
	hud._mono(header, "#%d %s" % [t.priority, t.service_no()], card_accent, 14, true)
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
	var strategy := HBoxContainer.new()
	body.add_child(strategy)
	var wait_label: Label = hud._mono(strategy,"",TSWTheme.AMBER,11)
	var choices := HBoxContainer.new()
	strategy.add_child(choices)
	var release: Button = panel._button(strategy,"RELEASE",rail.toggle_hold.bind(t))
	var take_over: Button = panel._button(strategy,"TAKE CONTROL",_take_over.bind(t))
	var outer: Button = panel._button(strategy,"HOLD OUTSIDE",rail.hold_outside.bind(t))
	var drop: Button = panel._button(strategy,"DROP PLAN",rail.planner.order.bind(rail,t.id,0,0))
	var reverse: Button = panel._button(strategy,"TURN BACK",rail.turn_back.bind(t))
	reverse.tooltip_text = "Change cabs and depart back towards the arrival side. Requires manual exit clearance."
	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size.y = 3
	progress.add_theme_stylebox_override("background", TSWTheme.bar_bg())
	progress.add_theme_stylebox_override("fill", TSWTheme.bar_fill(TSWTheme.GREEN))
	body.add_child(progress)
	return {"name_label":name_label,"outer":outer,"drop":drop,"reverse":reverse,"strategy":strategy,"label":wait_label,"choices":choices,"release":release,"take":take_over,"options":[], "card": card, "timer": timer, "state": state, "lanes": lanes, "entry": entry,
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
	hud.update_incident_button(panel.incident_button)
	panel.notice.text = "%s   /   %d ACTIVE   •   %d DELAYED   •   %d ON TIME" % [panel.game.cycle.clock_text(), rail.active.size(), rail.delayed_count, rail.punctual]
	if panel.game.progression.active != "":
		panel.notice.text += "   /   "+String(panel.game.progression.compact(rail))
	for t in rows.keys():
		if t not in rail.active:
			rows[t].card.queue_free()
			rows.erase(t)
	empty.visible = rail.active.is_empty()
	for t in rail.active:
		if not rows.has(t):
			rows[t] = _add_service(t)
		var row: Dictionary = rows[t]
		_strategy(t,row)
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
		for lane in range(1, RailLayout.COUNT + 1):
			var key: Button = row.lanes.get_child(lane - 1)
			var closure := rail.incidents.closed_reason(lane)
			var warning := rail.preview(t,lane) if rail.available(t,lane) else ""
			key.tooltip_text = closure if closure != "" else (warning if warning != "" else "Reserve P%d" % lane)
			key.add_theme_color_override("font_color",TSWTheme.AMBER if warning != "" else TSWTheme.TEXT)
		if not t.platform:
			row.state.text = rail.conflict_reason(t) if rail.has_conflict(t) else (t.inbound_label() + (" • Non-stop • Select platform" if t.auto_pass() else (" • Freight" if t.required else "")))
			if rail.planner.plans.has(t.id):
				row.state.text = "Waiting for planned P%d" % rail.planner.target(t.id)
			if t.held_outside:
				row.state.text = "Held outside • Red"
			elif rail.incidents.service == t.id:
				row.state.text = "Medical stop • Assign a full-length platform"
			elif t.arrival_variance != 0:
				row.state.text += " • Arrived %ds %s" % [absi(t.arrival_variance), "late" if t.arrival_variance > 0 else "early"]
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
		if t.festival and t.state in [S.APPROACH,S.UNLOAD,S.BOARD]:
			detail += " • Festival +4s"
		if t.held_for_pass:
			detail = "Waiting for "+String(rail.planner.waits[t.id].id) if rail.planner.waits.has(t.id) else "Held for pass • Interlocking"
		elif not t.exit_blocker.is_empty():
			detail = "Exit blocked by "+t.exit_blocker
		if not t.crossing_train.is_empty():
			detail = "Waiting for %s" % t.crossing_train
		if rail.planner.assisted.has(t.id) and not t.held_for_pass and t.crossing_train == "" and t.exit_blocker == "" and t.state in [S.READY,S.OUTER]:
			detail = "Assisted dispatch"
		elif t.auto_pass() and t.state == S.OUTER:
			detail = "Waiting for automatic clearance"
		row.state.text = "%s  /  %s" % [location,detail]
	_update_calls()

func _take_over(t: TrainController) -> void:
	rail.planner.assisted.erase(t.id)
	t.manual_signals = true
	update_rows()

func _strategy(t: TrainController, row: Dictionary) -> void:
	var auto: bool = rail.planner.assisted.has(t.id) and not t.green
	var held := t.held_for_pass
	var can_wait := rail.can_hold(t) and not t.required and not held
	var options: Array = rail.planner.options(rail,t).slice(0,3) if can_wait else []
	row.outer.visible = t.kind == "goods" and not t.platform and t.state == S.OUTER
	row.outer.text = "RELEASE OUTER" if t.held_outside else "HOLD OUTSIDE"
	row.drop.visible = rail.planner.plans.has(t.id)
	row.reverse.visible = rail.can_turn_back(t)
	if t.turned_back:
		row.name_label.text = "%s • %s • %dm" % [t.destination.to_upper(),t.spec.name,t.length_m]
	row.strategy.visible = not panel.game.training and (auto or held or not options.is_empty() or row.outer.visible or row.drop.visible or row.reverse.visible)
	row.take.visible = auto
	row.release.visible = held
	row.label.text = "AUTO  " if auto else ""
	if held:
		var rule: Dictionary = rail.planner.waits.get(t.id,{})
		row.label.text += "Held" if rule.is_empty() else "%s %s • %ds max" % [rule.action,rule.id,ceili(rule.until-rail.elapsed)]
	elif not options.is_empty():
		row.label.text += "WAIT FOR"
	if options != row.options:
		row.options = options
		for child in row.choices.get_children():
			child.queue_free()
		for choice in options:
			panel._button(row.choices,"%s %s" % [choice.action,choice.id],rail.planner.wait_for.bind(rail,t,choice))

func _edit(id: String) -> void:
	editing = "" if editing == id else id
	draft = rail.planner.target(id)
	line = int(rail.planner.plans[id].line) if draft else 1
	update_rows()

func _choose(lane: int, exit_only: bool) -> void:
	if exit_only:
		line = lane
	else:
		draft = lane
		line = lane if lane%2 else lane-1
	update_rows()

func _save(id: String, clear: bool) -> void:
	if not clear and (id != editing or not draft):
		return
	editing = ""
	rail.planner.order(rail,id,0 if clear else draft,line)

func _add_call(item: Dictionary) -> void:
	var body := VBoxContainer.new()
	upcoming.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var label: Label = hud._mono(header,"",TSWTheme.PRIORITY[int(item.priority)],12,false)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud._stretch(label)
	var edit: Button = panel._button(header,"PLAN",_edit.bind(item.id))
	var status: Label = hud._mono(body,"",TSWTheme.AMBER,11)
	future_rows[item.id] = {"label":label,"edit":edit,"status":status,"body":body}

func _editor(item: Dictionary, row: Dictionary) -> void:
	var editor := VBoxContainer.new()
	row.body.add_child(editor)
	row.editor = editor
	var platforms := HBoxContainer.new()
	editor.add_child(platforms)
	row.platforms = platforms
	for lane in range(1,9):
		panel._button(platforms,"P%d" % lane,_choose.bind(lane,false),rail.fits(item.kind,item.length_m,item.required != 0,lane))
	var exits := HBoxContainer.new()
	editor.add_child(exits)
	row.exits = exits
	for lane in [1,3,5,7]:
		panel._button(exits,"Exit %d" % lane,_choose.bind(lane,true))
	row.save = panel._button(exits,"SAVE",_save.bind(item.id,false))
	row.clear_button = panel._button(exits,"CLEAR",_save.bind(item.id,true))

func _update_calls() -> void:
	var calls := rail.get_upcoming(0)
	if next_cursor != rail.cursor or calls.size() != future_rows.size() or (not calls.is_empty() and not future_rows.has(calls[0].id)):
		next_cursor = rail.cursor
		future_rows.clear()
		for child in upcoming.get_children():
			child.queue_free()
		for call in calls:
			_add_call(call)
	for item in calls:
		var row: Dictionary = future_rows[item.id]
		var open: bool = editing == item.id
		var planned := rail.planner.target(item.id)
		var heading := "Southbound" if int(item.direction)==1 else "Northbound"
		var note := " • Non-stop" if item.required else ""
		if item.variance != 0:
			note += " • %ds %s" % [absi(int(item.variance)), "late" if item.variance > 0 else "early"]
		row.label.text = "D%d %s  %s  #%d %s (%dm) › %s%s" % [item.day,item.clock,heading,item.priority,item.name,item.length_m,item.destination,note]
		row.edit.visible = not panel.game.training
		row.edit.text = "CLOSE" if open else ("P%d → E%d" % [planned,rail.planner.plans[item.id].line] if planned else "PLAN")
		if open and not row.has("editor"):
			_editor(item,row)
		if row.has("editor"):
			row.editor.visible = open
		if open:
			for lane in range(1,9):
				row.platforms.get_child(lane-1).text = ("● " if draft == lane else "")+"P%d" % lane
			for i in 4:
				var lane := 2*i+1
				row.exits.get_child(i).text = ("● " if line == lane else "")+"Exit %d" % lane
			row.save.disabled = not draft
			row.save.text = "SAVE • "+rail.planner.mode
			row.clear_button.visible = planned > 0
		var pf := draft if open else planned
		row.status.visible = open or planned > 0
		if pf:
			var plan: Dictionary = rail.planner.plans.get(item.id,{})
			var outbound := line if open else int(plan.line)
			var conflict := rail.planner.forecast(rail,item,pf,outbound,calls)
			row.status.text = "%s • %ds • %s" % [rail.planner.mode if open else plan.mode,ceili(item.eta),conflict+" • May wait" if conflict != "" else "No overlap forecast"]
			row.status.add_theme_color_override("font_color",TSWTheme.AMBER if conflict != "" else TSWTheme.CYAN_SOFT)
		elif open:
			row.status.text = "Choose a platform and exit. Live signals always take precedence."
