extends VBoxContainer

# The signalling desk has no private simulation. Every control goes through
# the same route checks as the station, active queue and timetable.
const S := TrainController.State
const ROW := 37.0
const MARGIN := 23.0
var panel
var rail: TimetableManager
var selected: TrainController
var board := Control.new()
var traffic := Node2D.new()
var lamps := {}
var legend: Label
var switches := {}
var animation_until := 0
var caption: Label
var ready_button: Button
var priority_key := HBoxContainer.new()
var alerted := {}
var entry: Button
var departure: Button
var hold: Button
var follow: Button
var cancel_button: Button
var endpoints := {}
var berths := {}
var last_message := ""
var message_until := 0

func setup(owner_panel) -> void:
	panel = owner_panel
	rail = panel.game.rail
	selected = panel.hud.desk.current
	add_theme_constant_override("separation",6)
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	caption = panel.hud._mono(toolbar,"",TSWTheme.TEXT,12)
	panel.hud._stretch(caption)
	if panel.game.training:
		caption.add_theme_constant_override("line_spacing", 0)
		TSWTheme.apply_font(caption, TSWTheme.mono_bold(), 11)
	entry = panel.hud._button(toolbar,"ENTRY",_signal.bind(false))
	departure = panel.hud._button(toolbar,"EXIT",_signal.bind(true))
	hold = panel.hud._button(toolbar,"HOLD",_hold)
	cancel_button = panel.hud._button(toolbar,"CANCEL",_cancel)
	follow = panel.hud._button(toolbar,"3D",_follow)
	for button in [entry,departure,hold,follow]:
		button.custom_minimum_size = Vector2(72 if panel.game.training else 86,36)
	follow.custom_minimum_size.x = 46
	# The alert replaces the key without pushing the track diagram around.
	priority_key.custom_minimum_size.y = 32
	priority_key.alignment = BoxContainer.ALIGNMENT_CENTER
	priority_key.add_theme_constant_override("separation", 8 if panel.game.training else 12)
	add_child(priority_key)
	for rank in range(1, 7):
		var name_text := String(TrainController.PRIORITY_NAMES[rank])
		var label: Label = panel.hud._mono(priority_key, "#%d %s" % [rank, name_text], TSWTheme.PRIORITY[rank], 11)
		if panel.game.training:
			# Keep all six ranks inside the board when the lesson is docked.
			# Multi-class ranks share two lines within the ready strip's height.
			label.text = "\n".join(label.text.split(" / ", true, 1))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_constant_override("line_spacing", 0)
			TSWTheme.apply_font(label, TSWTheme.ui_bold(), 11)
		label.tooltip_text = "Priority %d • %s" % [rank, name_text]
	ready_button = panel.hud._button(self, "", _select_ready)
	ready_button.custom_minimum_size.y = 32
	ready_button.clip_text = true
	ready_button.add_theme_stylebox_override("normal", TSWTheme.box(TSWTheme.GREEN_DARK, TSWTheme.GREEN, 3, 1))
	ready_button.hide()
	board.custom_minimum_size.y = MARGIN+8*ROW
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.draw.connect(_draw_plan)
	board.add_child(traffic)
	traffic.draw.connect(_draw_traffic)
	board.resized.connect(_layout)
	for lane in range(1,9):
		for side in [1,-1]:
			endpoints[side*lane] = _key(_end.bind(side,lane))
			if lane % 2 == 0:
				_add_lamp(side, lane, false)
			_add_lamp(side, lane, true)
		berths[lane] = _key(_berth.bind(lane))
	legend = panel.hud._text(self,"Tap signal dots or use Entry / Exit. Non-stop trains need Exit first.   Cyan = planned   •   Green = locked   •   Amber = occupied",TSWTheme.TEXT_MUTED,12)
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# The lesson explains the colours and controls in the side column.
	legend.visible = not panel.game.training
	rail.changed.connect(_update)
	_layout()
	_update()

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or panel == null or panel.page != "Interlocking" :
		return
	if Time.get_ticks_msec() <= animation_until:
		board.queue_redraw()
	if panel.game.speed == 0:
		return
	# The model already samples the fractional simulation tick each frame.
	# Leave the static plan and the toolbar on the slower signalling clock.
	for train in rail.active:
		if train.state in [S.APPROACH, S.THROUGH, S.DEPART]:
			traffic.queue_redraw()
			break

func _add_lamp(side: int, lane: int, outbound: bool) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.size = Vector2(32, 32)
	var signal_name := "Exit from Platform %d" % lane if outbound else TrainController.outer_label(lane)
	button.tooltip_text = signal_name + (" • North side" if side == 1 else " • South side")
	var empty := StyleBoxEmpty.new()
	for style in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(style, empty)
	board.add_child(button)
	var key := Vector3i(side, lane, int(outbound))
	lamps[key] = button
	button.draw.connect(_draw_lamp.bind(key))
	button.pressed.connect(panel.hud._feedback)
	button.pressed.connect(_tap_lamp.bind(side, lane, outbound))

func _draw_lamp(key: Vector3i) -> void:
	var button: Button = lamps[key]
	var offset := 0 if key.x == 1 else 2
	var index := 3 - offset if key.z == 1 else offset
	var center := button.size * 0.5
	button.draw_circle(center, 8, TSWTheme.INK)
	button.draw_circle(center, 5, TSWTheme.GREEN if rail.signals[key.y][index].green else TSWTheme.RED)

func _tap_lamp(side: int, lane: int, outbound: bool) -> void:
	var train := rail.occupant(lane) if outbound else _outer(side, lane)
	if not train:
		_hint("No train on this platform" if outbound else "No train at this outer signal")
		return
	_select(train)
	if outbound and train.direction == side:
		_hint("Use the exit on the " + ("south" if side == 1 else "north") + " side")
		return
	_signal(outbound)

func _key(action: Callable) -> Button:
	var b: Button = panel.hud._button(board,"",action)
	b.clip_text = true
	b.custom_minimum_size = Vector2(0,32)
	TSWTheme.apply_font(b,TSWTheme.mono_bold(),11)
	b.add_theme_constant_override("line_spacing", 0)
	for state in ["hover", "pressed"]:
		var skin := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		skin.content_margin_top = 1
		skin.content_margin_bottom = 1
		b.add_theme_stylebox_override(state, skin)
	return b

func _layout() -> void:
	var w := board.size.x
	for lane in berths:
		var y := MARGIN+(int(lane)-1)*ROW
		berths[lane].position = Vector2(w*.36,y)
		berths[lane].size = Vector2(w*.28,32)
		for side in [1,-1]:
			var b: Button = endpoints[side*lane]
			b.position = Vector2(0 if side==1 else w*.83,y)
			b.size = Vector2(w*.17,32)
	for key in lamps:
		var button: Button = lamps[key]
		var edge := w * (0.36 if key.z == 1 else 0.17)
		var x := edge - 32.0 if key.z == 1 else edge
		button.position = Vector2(x if key.x == 1 else w - x - 32.0, MARGIN + (key.y - 1) * ROW)
	board.queue_redraw()
	traffic.queue_redraw()

func _outer(side: int,lane: int) -> TrainController:
	for t in rail.active:
		if t.direction==side and t.approach_lane==lane and t.holds_outer():
			return t
	return null

func _select_ready() -> void:
	var ready := rail.get_ready_trains()
	if ready.is_empty():
		return
	_select(ready[(ready.find(selected) + 1) % ready.size()])

func _update_ready() -> void:
	var ready := rail.get_ready_trains()
	var current := {}
	var labels := PackedStringArray()
	var play_chime := false
	for train in ready:
		current[train.uid] = true
		if not alerted.has(train.uid):
			play_chime = true
		labels.append("P%d  %s" % [train.platform, train.id])
	alerted = current
	if play_chime:
		panel.game.audio.cue("departure_ready")
	priority_key.visible = ready.is_empty()
	ready_button.visible = not ready.is_empty()
	if not ready.is_empty():
		ready_button.text = "READY TO DEPART   •   " + "    /    ".join(labels) + "    •    Tap to select"
		ready_button.tooltip_text = ready_button.text

func _select(t: TrainController) -> void:
	selected = t
	message_until = 0
	panel.hud.desk.select_train(t,false)
	_update()

func _hint(message: String) -> void:
	last_message = message
	message_until = Time.get_ticks_msec()+2800
	_update()

func _end(side: int,lane: int) -> void:
	var t := _outer(side,lane)
	if t:
		_select(t)
	elif lane%2==0:
		_hint("No train at that outer signal")
	elif not selected or not selected.platform:
		_hint("Select an approaching train and reserve its platform first")
	elif rail.incidents.exit_obstructed(-side, lane):
		_hint("Freight obstruction • Choose another exit on this side")
	elif selected.direction==side:
		_hint("Choose a departure line on the opposite side")
	elif selected.green:
		_hint("Exit already cleared • route locked")
	else:
		message_until = 0
		rail.set_outbound(selected,lane)

func _berth(lane: int) -> void:
	var t := rail.occupant(lane)
	if t:
		_select(t)
	elif not rail.incidents.closed_reason(lane).is_empty():
		_hint("P%d closed • %s" % [lane, rail.incidents.closed_reason(lane)])
	elif selected and rail.available(selected,lane):
		message_until = 0
		rail.assign(selected,lane,true)
	elif selected and selected.can_route():
		_hint("P%d cannot take this train • check length and class" % lane)
	else:
		_hint("Select a train waiting at a red outer signal")

func _signal(outbound: bool) -> void:
	message_until = 0
	if not selected or selected not in rail.active:
		_hint("Select a train first")
	elif not selected.platform:
		_hint("Choose a platform before clearing Entry")
	elif outbound and selected.can_reset_exit():
		rail.reset_exit(selected)
	elif selected.state in [S.THROUGH, S.APPROACH, S.DEPART]:
		_hint("Train moving • route locked until clear")
	elif selected.auto_pass():
		_hint("Automatic route • cancel and reassign here for manual signals")
	elif not selected.crossing_train.is_empty():
		_hint("Entry blocked by " + selected.crossing_train)
	elif outbound and not selected.exit_blocker.is_empty():
		_hint("Exit blocked by " + selected.exit_blocker)
	elif outbound and not selected.can_clear_exit():
		_hint("Release the hold first" if selected.held_for_pass else "Exit available when ready")
	elif not outbound and not selected.can_clear_entry():
		_hint("Clear Exit first" if selected.required and not selected.green else "Entry already completed")
	else:
		rail.set_signal(selected,outbound)

func _hold() -> void:
	if selected and not selected.platform and selected.kind == "goods":
		rail.hold_outside(selected)
		return
	message_until = 0
	if selected:
		rail.toggle_hold(selected)

func _cancel() -> void:
	message_until = 0
	if selected:
		rail.cancel_route(selected)

func _follow() -> void:
	if selected and selected.model:
		panel._follow_train(selected)

func _paint(b: Button, text: String, color: Color, focused: bool) -> void:
	b.text = text
	b.add_theme_color_override("font_color",color)
	b.add_theme_color_override("font_hover_color",color)
	var edge := TSWTheme.CYAN if focused else TSWTheme.BORDER
	var skin := TSWTheme.box(TSWTheme.BLUE_MUTED if focused else TSWTheme.BG_CARD,edge,3,2 if focused else 1)
	skin.content_margin_top = 1
	skin.content_margin_bottom = 1
	b.add_theme_stylebox_override("normal",skin)

func _lamp(b: Button, name_text: String, green: bool, enabled: bool) -> void:
	b.disabled = not enabled
	b.text = name_text+(" ●" if green else " ○")
	var color := TSWTheme.GREEN if green else TSWTheme.RED
	b.add_theme_color_override("font_disabled_color",color if green else TSWTheme.TEXT_MUTED)
	b.add_theme_stylebox_override("normal",TSWTheme.box(TSWTheme.GREEN_DARK if green else TSWTheme.RED_DARK,color))

func _update() -> void:
	if not is_visible_in_tree() or panel.page!="Interlocking":
		return
	_update_ready()
	panel.hud.update_incident_button(panel.incident_button)
	if selected not in rail.active:
		selected = panel.hud.desk.current
	var t := selected
	var hint := "Select an occupied outer signal to start"
	var calls := rail.get_upcoming(0)
	var markers := {}
	var arrivals := PackedStringArray()
	for item in calls:
		var pf := rail.planner.target(item.id)
		if pf and not markers.has(pf):
			markers[pf] = "%s +%ds" % [item.id,ceili(item.eta)]
		if arrivals.size() < 2:
			arrivals.append("%s %s +%ds%s" % ["→" if item.direction == 1 else "←",item.id,ceili(item.eta)," P%d" % pf if pf else ""])
	legend.text = "NEXT   " + "    /    ".join(arrivals) + "     •    Cyan planned   /   Green locked   /   Red conflict"
	if panel.game.progression.active != "":
		legend.text = panel.game.progression.compact(rail)+"   /   NEXT  "+"    ".join(arrivals)
	for waiting in rail.get_outer_queue():
		var pf := rail.planner.target(waiting.id)
		if pf:
			markers[pf] = waiting.id+" waiting"
	caption.text = "Lines clear"
	caption.tooltip_text = ""
	caption.add_theme_color_override("font_color", TSWTheme.TEXT)
	if t:
		var route := "Turnback P%d" % t.platform if t.turned_back else t.inbound_label(t.platform != 0)
		if t.platform:
			route += " → " + TrainController.exit_label(t.exit_lane)
		caption.text = "#%d %s   %s   •   %s" % [t.priority,t.service_no(),route,t.direction_label()]
		if panel.game.training:
			caption.text = "#%d %s  •  %s\n%s" % [t.priority, t.service_no(), t.direction_label(), route]
		if not panel.game.training:
			caption.text += " • %dm  %d km/h" % [t.length_m,roundi(t.speed_mps(t.timer)*3.6)]
		caption.tooltip_text = caption.text + " • %.0f t" % t.mass_tonnes
		caption.add_theme_color_override("font_color", TSWTheme.PRIORITY[t.priority])
		hint = TrainController.NAMES[t.state]
		if not t.platform:
			hint = "Select a free platform" if t.approach_lane else "Waiting for an approach line"
			if t.auto_pass() and t.approach_lane and rail.planner.mode != "ASSISTED":
				hint = "Non-stop • select a platform, then clear Exit and Entry"
		elif t.held_for_pass:
			hint = "Held • admit on Entry, then Release and clear Exit after the pass" if t.state==S.OUTER else "Held • release after the faster service passes"
		elif t.auto_pass():
			hint = "Non-stop • automatic signals"
		elif t.required and not t.green:
			hint = "Non-stop • clear Exit first, then Entry"
		elif t.can_clear_entry():
			hint = "Route set • clear Entry"
		elif t.can_clear_exit():
			hint = "Ready • clear Exit"
		if rail.planner.plans.has(t.id):
			hint = "Waiting for planned P%d • Choose another platform to override" % rail.planner.target(t.id)
		elif rail.planner.waits.has(t.id):
			var rule: Dictionary = rail.planner.waits[t.id]
			hint = "%s %s • Release to cancel" % [rule.action,rule.id]
		elif rail.planner.assisted.has(t.id) and not t.held_for_pass:
			hint = "Assisted • Signals clear when safe"
		if t.crossing_train!="":
			hint = "Entry blocked by "+t.crossing_train
		elif t.exit_blocker!="":
			hint = "Exit blocked by %s • choose another outbound track or wait" % t.exit_blocker
		if t.auto_pass() and t.platform and t.state == S.OUTER and (t.crossing_train != "" or t.exit_blocker != ""):
			var blocker := t.crossing_train if t.crossing_train != "" else t.exit_blocker
			hint = "Non-stop • signals clear automatically after %s" % blocker
		if rail.incidents.service == t.id:
			hint = "Medical stop • Choose a long enough platform and clear Entry" if t.state == S.OUTER else "Exit held • " + rail.incidents.summary()
	_lamp(entry,"ENTRY",t!=null and t.entry_aspect(),t!=null and t.can_clear_entry())
	_lamp(departure,"EXIT",t!=null and t.green,t!=null and (t.can_clear_exit() or t.can_reset_exit()))
	departure.tooltip_text = "Return exit to red" if t and t.can_reset_exit() else "Clear exit"
	var freight_outer: bool = t != null and t.kind == "goods" and t.state == S.OUTER and not t.platform and not panel.game.training
	hold.disabled = not freight_outer and (t==null or not rail.can_hold(t))
	hold.text = "RELEASE" if t and t.held_for_pass else ("LOOP" if t and t.kind=="goods" and t.required else "HOLD")
	if freight_outer:
		hold.text = "RELEASE" if t.held_outside else "HOLD"
		if t.held_outside:
			hint = "Freight held at outer • Release to route"
	cancel_button.disabled = not t or not t.platform or t.state!=S.OUTER or t.entry_green
	follow.disabled = t==null or not t.model
	for lane in range(1,9):
		var occ := rail.occupant(lane)
		var note := "%dm" % int(rail.tracks[lane].length_m)
		var col := TSWTheme.TEXT_MUTED
		berths[lane].tooltip_text = "P%d • %s" % [lane,note]
		if occ:
			var phase: String = "HOLD" if occ.held_for_pass else TrainController.NAMES[occ.state]
			if occ.can_dispatch():
				phase = "READY"
			elif occ.state == S.READY and not occ.held_for_pass:
				phase = "Blocked"
			note = "#%d %s %s %s" % [occ.priority,occ.id,"→" if occ.direction==1 else "←",phase]
			if panel.game.training:
				note = "#%d %s %s\n%s" % [occ.priority, occ.id, "→" if occ.direction == 1 else "←", phase]
			col = TSWTheme.PRIORITY[occ.priority]
		elif not rail.incidents.closed_reason(lane).is_empty():
			note = "CLOSED"
			col = TSWTheme.RED
		elif t and rail.available(t,lane):
			col = TSWTheme.TEXT
			var warning := rail.preview(t,lane)
			if warning != "":
				note = warning
				col = TSWTheme.RED
				berths[lane].tooltip_text += " • " + warning + " • Reserve on red"
			elif markers.has(lane):
				note = markers[lane]
				col = TSWTheme.AMBER
		elif markers.has(lane) and (not t or not t.can_route()):
			note = markers[lane]
			col = TSWTheme.AMBER
		_paint(berths[lane],"P%d   %s" % [lane,note],col,occ!=null and occ==t)
		for side in [1,-1]:
			var incoming := _outer(side,lane)
			var title := TrainController.outer_label(lane, true) if lane % 2 == 0 else TrainController.exit_label(lane)
			var full_name := TrainController.outer_label(lane) if lane % 2 == 0 else title
			endpoints[side*lane].tooltip_text = full_name + (" • North side" if side == 1 else " • South side")
			var chosen := false
			var tint := TSWTheme.TEXT_DIM
			if incoming:
				title += "\n#%d %s" % [incoming.priority, incoming.id]
				chosen = incoming==t
				tint = TSWTheme.PRIORITY[incoming.priority]
			elif lane%2==1:
				chosen = t!=null and t.direction!=side and t.exit_lane==lane
				if t and t.direction!=side and t.platform and not t.green:
					tint = TSWTheme.TEXT if rail.lock_owner(t,true,lane)=="" else TSWTheme.RED
				for train in rail.active:
					if train.direction!=side and train.exit_lane==lane and train.green:
						title += "\n#%d %s" % [train.priority, train.id]
						tint = TSWTheme.PRIORITY[train.priority]
			if rail.incidents.exit_obstructed(-side, lane):
				title += "\nBLOCKED"
				tint = TSWTheme.RED
			_paint(endpoints[side*lane],title,tint,chosen)
	if Time.get_ticks_msec()<message_until:
		hint = last_message
	panel.notice.text = "%s  •  Passes %d  /  %s" % [panel.game.cycle.clock_text(),rail.overtakes,hint]
	board.queue_redraw()
	traffic.queue_redraw()
	for button in lamps.values():
		button.queue_redraw()

func _segment(side: int, lane: int, platform: int, color: Color, thickness: float) -> void:
	var w := board.size.x
	var x := w*(.17 if side==1 else .83)
	var y := MARGIN+16+(lane-1)*ROW
	var end_y := MARGIN+16+(platform-1)*ROW
	var line := PackedVector2Array([Vector2(x,y),Vector2(x+side*w*.035,y),
		Vector2(x+side*w*.155,end_y),Vector2(x+side*w*.19,end_y)])
	board.draw_polyline(line,color,thickness,true)

func _draw_plan() -> void:
	var w := board.size.x
	for side in [1,-1]:
		board.draw_string(TSWTheme.mono_bold(),Vector2(0 if side==1 else w*.83,15),"NORTH SIDE" if side==1 else "SOUTH SIDE",HORIZONTAL_ALIGNMENT_CENTER,w*.17,12,TSWTheme.CYAN_SOFT)
		for lane in range(1,9):
			_segment(side,lane,lane,TSWTheme.BORDER,2.)
	board.draw_string(TSWTheme.mono_bold(),Vector2(w*.36,15),"AHMEDABAD   /   ADI",HORIZONTAL_ALIGNMENT_CENTER,w*.28,12,TSWTheme.TEXT)
	var present := {}
	for t in rail.active:
		if not t.platform:
			continue
		var planned := TSWTheme.CYAN if t==selected else TSWTheme.TEXT_MUTED
		if t.state==S.OUTER or t.occupies_junction():
			var locked := t.entry_green or t.green
			_route(t.direction,t.approach_lane,t.platform,locked,TSWTheme.RED if t.crossing_train != "" else planned,present)
		_route(-t.direction,t.exit_lane,t.platform,t.green,TSWTheme.RED if t.exit_blocker != "" else planned,present)
	for key in switches.keys():
		if not present.has(key):
			switches.erase(key)

func _route(side: int, lane: int, pf: int, locked: bool, tint: Color, present: Dictionary) -> void:
	var color := TSWTheme.GREEN if locked else tint
	_segment(side,lane,pf,color,3.5)
	var key := Vector3i(side,lane,pf)
	present[key] = true
	var now := Time.get_ticks_msec()
	if not switches.has(key) or switches[key].locked != locked:
		switches[key] = {"locked":locked,"start":now}
		animation_until = now + 400
	var fraction := smoothstep(0.0,320.0,float(now-switches[key].start))
	var pivot := Vector2(board.size.x*(.205 if side==1 else .795),MARGIN+16+(lane-1)*ROW)
	var blade := Vector2(side*board.size.x*.12,(pf-lane)*ROW*fraction).normalized()
	board.draw_line(pivot,pivot+blade*17.0,color,5.0,true)
	board.draw_circle(pivot,4.0,color)
	if locked:
		board.draw_arc(pivot,6.0+5.0*(1.0-fraction),0,TAU,20,color,1.5,true)

func _draw_traffic() -> void:
	var w := board.size.x
	# Occupied portions of the approach and departure sections. These bars
	# move along the diagram even while the cab is off the 3D camera.
	for train in rail.active:
		if train.platform==0 or train.state not in [S.APPROACH,S.DEPART,S.THROUGH]:
			continue
		var z := train.direction * train.model.position.z
		var half := train.length_m*0.5
		for sign_side in [-1,1]:
			var near_edge := maxf(90.0,sign_side*z-half)
			var far_edge := minf(305.0,sign_side*z+half)
			if far_edge<=near_edge:
				continue
			var lane := train.approach_lane if sign_side<0 else train.exit_lane
			var side: int = -sign_side*train.direction
			var occupied := PackedVector2Array()
			# Keep the bends fixed at the switch points while the ends move.
			var first := (near_edge - 90.0) / 215.0
			var last := (far_edge - 90.0) / 215.0
			const BEND := 0.035 / 0.19
			for f in [first, BEND, 1.0 - BEND, last]:
				if f < first or f > last:
					continue
				var x := w * (0.5 - side * (0.14 + 0.19 * float(f)))
				var row := lerpf(train.platform, lane, clampf((float(f) - BEND) / (1.0 - 2.0 * BEND), 0.0, 1.0))
				occupied.append(Vector2(x, MARGIN + 16 + (row - 1) * ROW))
			traffic.draw_polyline(occupied,TSWTheme.AMBER,5.0,true)
