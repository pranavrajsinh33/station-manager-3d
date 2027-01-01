class_name TimetableManager
extends RefCounted

signal changed
signal notice(message: String)
signal announcement(train_id: String)
signal train_arrived(train: TrainController)
signal train_state_changed(train: TrainController, old_state: int, new_state: int)
signal train_cleared(train_id: String)
signal conflict_alert(message: String)

const S := TrainController.State
const OUTER_SOFT_LIMIT := 3
const OUTER_HARD_LIMIT := 5
const LOOKAHEAD := 16

var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Data/services.json"))
var history := []
var results := []
var active: Array[TrainController] = []
var tracks := {}
var signals := {}
var world: Node3D
var game
var planner := preload("res://Scripts/Trains/DispatchPlanner.gd").new()
var incidents := preload("res://Scripts/GameplayLoops/RailIncidents.gd").new()
var elapsed := 0.0
var cursor := 0
var total := 0
var punctual := 0
var streak := 0
var best_streak := 0
var overtakes := 0
var catalogue := {}
var schedule_serial := 0
var profile := {
	"Early service":["L101","VB22","EX12","M131","G701","VB28","GT40","RJ01"],
	"Morning rush":["M116","VB22","IC59","SF16","M191","DR68","M185","SH48"],
	"Midday":["G703","EX52","IC59","M116","G705","VB28","M131","VIP8"],
	"Evening peak":["M191","DR68","EX26","SF16","IC59","RJ50","M185","SH48"],
	"Late service":["G707","EX52","DR68","SL92","M116","VB28","SF16","G709"],
	"Night freight":["G701","RJ11","SL92","G703","G705","DR68","G709","RJ03"]
}
var delayed_count := 0
var outer_backlog := 0
var conflict_count := 0
var max_concurrent_seen := 0
var uid_counter := 0
var _delay_cue_cooldown := 0.0
var _safety_pa_timer := 95.0
var _express_cue_cooldown := 0.0

func configure(manager, scene: Node3D) -> void:
	game = manager
	world = scene
	var location: Dictionary = manager.station
	var fleet: Dictionary = data.fleet
	fleet.local.model = location.local
	fleet.local.name = {"memu":"69102 ADI–BRC MEMU", "western":"Western EMU", "local":"Mumbai EMU"}[location.local]
	fleet.local.pitch = 22 if location.local == "memu" else 21
	fleet.express.model = location.coach
	fleet.express.engine = location.engine
	fleet.express.name = "12933 Karnavati SF Express" if location.code == "ADI" else location.coach.capitalize() + (" • WAP-4" if location.engine == "wap4" else " • WAP-7")
	fleet.express.pitch = 24
	fleet.vande.model = location.vande
	fleet.vande.name = "20901 Vande Bharat Express"
	fleet.vande.pitch = 23
	fleet.goods.model = "boxn"
	fleet.goods.engine = "wag9"
	fleet.goods.pitch = 12
	fleet.goods.cars = 12
	fleet.sleeper = {"name":"12915 Ashram Express","cars":7,"pitch":22,"dwell":14,"model":"humsafar","engine":"wap7","reward":190}
	fleet.shatabdi = {"name":"12009 ADI–MMCT Shatabdi","cars":6,"pitch":24,"dwell":11,"model":"shatabdi","engine":"wap7","reward":200}
	fleet.charter = {"name":"82901 Tejas Express","cars":6,"pitch":25,"dwell":11,"model":"tejas","engine":"wap7","reward":230}
	fleet.gatimaan = {"name":"12901 Gujarat Mail","cars":6,"pitch":24,"dwell":10,"model":"shatabdi","engine":"wap7","reward":210}
	fleet.superfast = {"name":"12655 Navjeevan SF Express","cars":6,"pitch":24,"dwell":12,"model":"humsafar","engine":"wap7","reward":185}
	fleet.duronto = {"name":"12268 Hapa–MMCT Duronto","cars":7,"pitch":22,"dwell":11,"model":"rajdhani","engine":"wap7","reward":245}
	fleet.intercity = {"name":"22959 BRC–JAM Intercity","cars":6,"pitch":22,"dwell":10,"model":"humsafar","engine":"wap7","reward":130}
	fleet.memu_annd = {"name":"69116 ADI–ANND MEMU","cars":4,"pitch":22,"dwell":9,"model":"memu","reward":100}
	fleet.memu_vg = {"name":"69185 ADI–VG MEMU","cars":4,"pitch":22,"dwell":9,"model":"memu","reward":100}
	fleet.memu_gnc = {"name":"69131 ADI–GNC MEMU","cars":4,"pitch":22,"dwell":9,"model":"memu","reward":100}
	fleet.memu_cross = {"name":"69191 ANND–GNC MEMU","cars":4,"pitch":22,"dwell":9,"model":"memu","reward":100}
	catalogue.GT40 = [0,"GT40","gatimaan","Mumbai Dadar",0]
	catalogue.SF16 = [0,"SF16","superfast","Chennai Central",0]
	catalogue.DR68 = [0,"DR68","duronto","Mumbai Central",0]
	catalogue.IC59 = [0,"IC59","intercity","Jamnagar",0]
	catalogue.M116 = [0,"M116","memu_annd","Anand",0]
	catalogue.M185 = [0,"M185","memu_vg","Viramgam",0]
	catalogue.M131 = [0,"M131","memu_gnc","Gandhinagar",0]
	catalogue.M191 = [0,"M191","memu_cross","Gandhinagar",0]
	for row in data.schedule:
		catalogue[row[1]] = row
	catalogue.SH48 = [0,"SH48","shatabdi","Mumbai Central",0]
	catalogue.SL92 = [0,"SL92","sleeper","Old Delhi",0]
	catalogue.VIP8 = [0,"VIP8","charter","Mumbai Central",0]
	data.schedule = []
	for p in game.station.platforms:
		var id := int(p.id)
		tracks[id] = p
		signals[id] = []
		for direction in [1,-1]:
			for outbound in [false,true]:
				var head := preload("res://Scripts/Station/SignalHead.gd").new()
				world.add_child(head)
				head.setup(id,outbound,float(p.length_m),direction)
				signals[id].append(head)
	notice.connect(_log)
	train_cleared.connect(game.audio.clear_train)
	game.simulation_step.connect(step)
	if game.training:
		# Fixed encounters, using the same fleet, signals and scoring as live play.
		for call_row in [[0,"L101",1], [42,"VB22",1], [76,"EX12",-1], [154,"G701",-1], [193,"VB28",-1]]:
			var row: Array = catalogue[call_row[1]].duplicate()
			row[0] = float(call_row[0])
			row.append(call_row[2])
			data.schedule.append(row)
		step(0.0)
	elif not game.career.data.stations.has(game.station.key):
		fill_schedule()
		step(0.0)

func _wave_for_time(seconds: float) -> String:
	var minute := DayCycleManager.absolute_minute(seconds)%1440
	var wave := "Night freight"
	for start in DayCycleManager.PERIODS:
		if minute>=start:
			wave = DayCycleManager.PERIODS[start]
	return wave

func _arrival_variance(kind: String, serial: int) -> float:
	var variation := 0.0
	if serial >= 4:
		var roll := randf()
		if kind == "rajdhani" and (serial == 7 or roll < 0.55):
			variation = float(randi_range(10, 17))
		elif roll < 0.22:
			variation = float(randi_range(5, 13))
		elif roll < 0.34:
			variation = -float(randi_range(3, 7))
	return variation

func restore_forecasts() -> void:
	# Add forecasts to pre-incident saves once. Leave the next two calls
	# untouched so a player returning from a save can keep their route plan.
	for i in data.schedule.size():
		var record: Array = data.schedule[i]
		if record.size() != 6:
			continue
		var planned := float(record[0])
		var offset := 0.0
		if i >= 2:
			offset = _arrival_variance(String(record[2]), schedule_serial - data.schedule.size() + i)
			offset = maxf(offset, float(data.schedule[i-1][0]) + 16.0 - planned)
		record[0] = planned + offset
		record.append(offset)

# Only the next few calls are retained. There is no midnight reset or
# unbounded event list. A pair of same-direction calls creates passing slots.
func fill_schedule() -> void:
	if game.training:
		return
	while data.schedule.size()-cursor < LOOKAHEAD:
		var slot := schedule_serial%8
		var at := elapsed
		var previous_at := elapsed - 16.0
		if not data.schedule.is_empty():
			var previous: Array = data.schedule.back()
			var wave := _wave_for_time(float(previous[0]))
			var gap := 24.0 if wave in ["Morning rush","Evening peak"] else 34.0
			if wave=="Night freight":
				gap = 48.0
			if slot in [1,5]:
				gap = 21.0
			previous_at = float(previous[0])
			# Recover the planned time rather than passing every upstream
			# delay on to the next service. Keep 16 seconds of separation.
			var offset := float(previous[6]) if previous.size() > 6 else 0.0
			at = previous_at - offset + gap
		var pattern: Array = profile[_wave_for_time(at)]
		var record: Array = catalogue[pattern[slot]].duplicate()
		var variation := _arrival_variance(String(record[2]), schedule_serial)
		record[0] = maxf(previous_at + 16.0, at + variation)
		if schedule_serial>=8:
			record[1] = String(record[1]).left(2)+str(schedule_serial+100)
		var direction := 1 if slot in [0,1,3,6] else -1
		record.append(direction)
		record.append(float(record[0]) - at)
		data.schedule.append(record)
		schedule_serial += 1

func occupant(id: int) -> TrainController:
	for t in active:
		if t.platform == id:
			return t
	return null

func get_train(train_id: String) -> TrainController:
	for t in active:
		if t.id == train_id:
			return t
	return null

func available(t: TrainController, id: int) -> bool:
	if not tracks.has(id) or not incidents.closed_reason(id).is_empty():
		return false
	if not t or t.held_outside or occupant(id):
		return false
	if not t.can_route() or t.green:
		return false
	return fits(t.kind, t.length_m, t.required != 0 or (t.kind == "goods" and not t.loop_stop), id)

func fits(kind: String, length_m: int, through: bool, lane: int) -> bool:
	return tracks.has(lane) and _contract_kind(kind) in tracks[lane].accepts and (through or length_m <= tracks[lane].length_m)

func preview(t: TrainController, platform: int) -> String:
	var blocker := lock_owner(t,false,t.approach_lane,platform)
	if blocker != "":
		return "In • " + blocker
	var line := platform if platform % 2 else platform - 1
	blocker = lock_owner(t,true,line,platform)
	return "Out • " + blocker if blocker != "" else ""

func reserved_for(lane: int, horizon := 20.0) -> Dictionary:
	for t in active:
		if not t.scored and not t.platform and planner.target(t.id,t.required) == lane:
			return {"id": t.id, "kind": t.kind, "name": String(t.spec.name), "eta": 0.0, "active": true, "priority": t.priority}
	for i in range(cursor, data.schedule.size()):
		var row: Array = data.schedule[i]
		var eta := float(row[0]) - elapsed
		if eta > horizon:
			break
		if planner.target(String(row[1]),int(row[4])) == lane:
			var kind := String(row[2])
			var info: Dictionary = data.fleet.get(kind, {})
			return {"id": String(row[1]), "kind": kind, "name": String(info.get("name", kind)), "eta": maxf(0.0, eta), "active": false, "priority": TrainController.priority_for(kind)}
	return {}

func best_route_for(t: TrainController) -> int:
	if not t:
		return 0
	if t.required != 0 and available(t, t.required):
		return t.required
	var candidates: Array[int] = []
	for id in tracks:
		if available(t, id):
			candidates.append(id)
	if candidates.is_empty():
		return 0
	candidates.sort_custom(func(a: int, b: int) -> bool:
		var res_a := not reserved_for(a, 22.0).is_empty()
		var res_b := not reserved_for(b, 22.0).is_empty()
		if res_a != res_b:
			return not res_a
		var len_a := int(tracks[a].length_m)
		var len_b := int(tracks[b].length_m)
		if len_a != len_b:
			return len_a < len_b
		return a > b
	)
	return candidates[0]

func get_route_options(t: TrainController, max_count := 3) -> Array[int]:
	var options: Array[int] = []
	if not t:
		return options
	if t.required != 0 and available(t, t.required):
		options.append(t.required)
	for id in tracks:
		var lane := int(id)
		if lane == t.required or lane == t.platform:
			continue
		if available(t, lane):
			options.append(lane)
	# Sort preferring unreserved tracks, then closer/descending platform numbers.
	options.sort_custom(func(a: int, b: int) -> bool:
		var a_req := a == t.required
		var b_req := b == t.required
		if a_req != b_req:
			return a_req
		var res_a := not reserved_for(a, 22.0).is_empty()
		var res_b := not reserved_for(b, 22.0).is_empty()
		if res_a != res_b:
			return not res_a
		return a > b
	)
	if options.size() > max_count:
		options.resize(max_count)
	return options

func quick_route(t: TrainController) -> int:
	var lane := best_route_for(t)
	if lane != 0:
		assign(t, lane)
	return lane

func has_conflict(t: TrainController) -> bool:
	if not t or t.scored or t.held_outside:
		return false
	if t.approach_lane == 0:
		return true
	if t.platform == 0:
		for id in tracks:
			if available(t, id):
				return false
		return true
	return false

func conflict_reason(t: TrainController) -> String:
	if not t or t.scored:
		return ""
	var route_type := "local" if t.kind in ["memu_annd", "memu_vg", "memu_gnc", "memu_cross"] else ("express" if t.kind in ["charter", "sleeper", "rajdhani", "shatabdi", "gatimaan", "superfast", "duronto", "intercity"] else t.kind)
	if t.approach_lane == 0:
		return "Waiting for an outer track"
	if t.platform == 0:
		var has_type := false
		var has_fit := false
		for id in tracks:
			if available(t, id):
				return ""
			if route_type in tracks[id].accepts:
				has_type = true
				if t.length_m <= tracks[id].length_m:
					has_fit = true
		if not has_type:
			return "No track accepts %s" % t.spec.name
		if not has_fit:
			return "No %dm berth available" % t.length_m
		return "All compatible tracks busy"
	return ""

func platform_status(id: int) -> Dictionary:
	if not tracks.has(id):
		return {}
	var occ := occupant(id)
	return {
		"id": id,
		"length_m": int(tracks[id].length_m),
		"accepts": tracks[id].accepts,
		"occupant": occ,
		"reserved_by": reserved_for(id, 20.0)
	}

# Keep actionable trains ahead of trains already moving. Within each group
# dispatch by class, then deadline and finally arrival order.
func _dispatch_group(t: TrainController) -> int:
	if t.scored:
		return 3
	if t.can_dispatch() or t.can_route() or t.can_clear_entry() or t.can_clear_exit():
		return 0
	return 1 if t.state in [S.READY, S.OUTER] else 2

func _priority_before(a: TrainController, b: TrainController) -> bool:
	if a.priority != b.priority:
		return a.priority < b.priority
	if a.time_remaining() != b.time_remaining():
		return a.time_remaining() < b.time_remaining()
	return a.uid < b.uid

func get_sorted_active() -> Array[TrainController]:
	var sorted: Array[TrainController] = []
	sorted.assign(active)
	sorted.sort_custom(func(a: TrainController, b: TrainController) -> bool:
		var first := _dispatch_group(a)
		var second := _dispatch_group(b)
		return first < second if first != second else _priority_before(a, b)
	)
	return sorted

func get_outer_queue() -> Array[TrainController]:
	var queue: Array[TrainController] = []
	for t in active:
		if t.platform == 0 and not t.scored:
			queue.append(t)
	queue.sort_custom(_priority_before)
	return queue

func get_ready_trains() -> Array[TrainController]:
	var ready: Array[TrainController] = []
	for t in active:
		if t.can_dispatch():
			ready.append(t)
	ready.sort_custom(_priority_before)
	return ready

func get_upcoming(limit := 6) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sched: Array = data.schedule
	var fleet_dict: Dictionary = data.fleet
	var end: int = sched.size() if limit <= 0 else mini(sched.size(), cursor + limit)
	for i in range(cursor, end):
		var record: Array = sched[i]
		var kind := String(record[2])
		var info: Dictionary = fleet_dict.get(kind, {})
		var minute_at := DayCycleManager.absolute_minute(float(record[0]))
		var req := int(record[4])
		var pri := TrainController.priority_for(kind)
		out.append({
			"id": String(record[1]),
			"kind": kind,
			"name": String(info.get("name", kind)),
			"destination": String(record[3]),
			"length_m": int(info.get("pitch", 20)) * int(info.get("cars", 4)),
			"eta": maxf(0.0, float(record[0]) - elapsed),
			"variance": int(record[6]) if record.size() > 6 else 0,
			"clock": DayCycleManager.time_at(float(record[0])),
			"day": 1+floori(minute_at/1440.0),
			"direction": int(record[5]),
			"required": req,
			"priority": pri,
			"wave_tag": _wave_for_time(float(record[0]))
		})
	return out

# The outer signals have their own occupancy, independent of the eight
# platform reservations. Queue off-scene only when all approaches are held.
func stage_arrivals() -> void:
	for direction in [1,-1]:
		var used := 0
		for train in active:
			if train.direction==direction and train.holds_outer():
				used |= 1 << train.approach_lane
		for train in active:
			if train.direction!=direction or train.state!=S.OUTER or train.model:
				continue
			for offset in 4:
				var lane := 2+2*posmod(train.uid-1+offset,4)
				if (used & (1<<lane))==0:
					train.arrive_on(lane,world)
					used |= 1<<lane
					break

func assign(t: TrainController, id: int, manual_signals := false) -> void:
	if t not in active or not available(t, id):
		return
	if t.platform!=0 and t.platform!=id:
		game.audio.cue("change")
		if not game.training:
			game.audio.announce_platform_change(id, t.kind, t.id)
	planner.reserve(t,id,"CLASSIC" if game.training else planner.mode,manual_signals)
	var instruction := "Clear exit first" if t.required else "Clear entry when ready"
	if planner.assisted.has(t.id):
		instruction = "Assisted • automatic signals"
	elif t.auto_pass():
		instruction = "Non-stop • automatic signals"
	notice.emit("%s • %s reserved • %s" % [t.id,t.inbound_label(),instruction])
	_refresh()

func _log(message: String) -> void:
	history.push_front(game.cycle.clock_text()+"   "+message)
	if history.size()>60:
		history.pop_back()

func _horn_key(t: TrainController) -> String:
	var horn_key := "horn_express"
	match t.kind:
		"local", "memu_annd", "memu_vg", "memu_gnc", "memu_cross":
			horn_key = "horn_local"
		"vande":
			horn_key = "horn_vande"
		"goods":
			horn_key = "horn_goods"
	return horn_key if game.audio.clips.has(horn_key) else "horn"

func reset_exit(t: TrainController) -> void:
	if t not in active or not t.can_reset_exit() or occupant(t.platform) != t:
		return
	planner.assisted.erase(t.id)
	t.manual_signals = true
	t.green = false
	if t.state == S.PA:
		t.state = S.READY
		t.timer = 0.0
		if not t.loop_stop:
			t.model.open_doors(t.platform, 1.0)
		train_state_changed.emit(t, S.PA, S.READY)
	notice.emit("%s • P%d exit red" % [t.id, t.platform])
	_refresh()

func set_signal(t: TrainController, outbound: bool, refresh_panel := true) -> void:
	if not t or t not in active or not t.platform or occupant(t.platform)!=t:
		return
	var before := t.state
	if outbound:
		if lock_owner(t,true,t.exit_lane)!="" or (t.required and lock_owner(t,false,t.approach_lane)!=""):
			return
		if not t.can_clear_exit():
			return
		t.signal_exit()
		if not t.required:
			announcement.emit(t.id)
			game.audio.cue("pa",t.model.position+Vector3.UP*3)
			game.audio.cue("door_warning",t.model.position+Vector3.UP*1.6)
		notice.emit("P%d exit green • %s" % [t.platform,"Clear entry for through service" if t.required else "Closing doors"])
	else:
		if not t.can_clear_entry() or lock_owner(t,false,t.approach_lane)!="":
			return
		_admit(t)
	if before!=t.state:
		train_state_changed.emit(t,before,t.state)
	if refresh_panel:
		_refresh()

func _admit(t: TrainController) -> void:
	t.signal_entry()
	game.audio.train_sound(t)
	game.audio.cue(_horn_key(t),t.model.cab_position())
	if not game.training:
		game.audio.announce_arrival(t.kind, t.platform, t.required != 0, t.id)
	notice.emit("%s • %s • Entry green" % [t.id,t.inbound_label()])

func step(dt: float) -> void:
	var previous := floori(elapsed * 4)
	elapsed += dt
	_delay_cue_cooldown = maxf(0.0, _delay_cue_cooldown - dt)
	_express_cue_cooldown = maxf(0.0, _express_cue_cooldown - dt)
	if not game.training and not active.is_empty():
		_safety_pa_timer -= dt
		if _safety_pa_timer <= 0.0:
			_safety_pa_timer = 110.0
			game.audio.announce_safety()
	# Stop admitting new trains when backed up. Move the future time slots
	# together on recovery so a pause in capacity never causes a spawn burst.
	var fleet_dict: Dictionary = data.fleet
	var dirty := false
	if cursor < data.schedule.size() and active.size()<12 and outer_backlog<OUTER_HARD_LIMIT and float(data.schedule[cursor][0])<=elapsed+0.00001:
		var slip := elapsed-float(data.schedule[cursor][0])
		if slip>0.11:
			for index in range(cursor,data.schedule.size()):
				data.schedule[index][0] = float(data.schedule[index][0])+slip
		var row: Array = data.schedule[cursor]
		uid_counter += 1
		var incoming := TrainController.new(row, fleet_dict, uid_counter, 0.0, _wave_for_time(float(row[0])),game.training)
		if not game.training and game.progression.active == "festival":
			incoming.add_festival_crowd()
		active.append(incoming)
		stage_arrivals()
		if incoming.priority <= 3 and _express_cue_cooldown <= 0.0:
			game.audio.cue("express")
			_express_cue_cooldown = 2.0
		cursor += 1
		if cursor>=32:
			data.schedule = data.schedule.slice(cursor)
			cursor = 0
		fill_schedule()
		dirty = true
		train_arrived.emit(incoming)
		notice.emit("%s • %s • %s to %s" % [incoming.id,incoming.inbound_label(),incoming.direction_label(),incoming.destination])
		if incoming.arrival_variance != 0:
			notice.emit("%s • %ds %s at outer" % [incoming.id, absi(incoming.arrival_variance), "late" if incoming.arrival_variance > 0 else "early"])
		if incoming.priority < 6:
			for slower in active:
				if slower!=incoming and slower.direction==incoming.direction and slower.priority > incoming.priority and not slower.scored:
					notice.emit("%s following %s • Hold on a separate platform to allow a pass" % [incoming.id,slower.id])
					break

		if incoming.kind == "rajdhani" and incoming.arrival_variance > 0:
			notice.emit("%s • Late Rajdhani • Depart with 6s left for Rs 150 recovery bonus" % incoming.id)

	if not game.training and incidents.advance(self, dt):
		dirty = true
	for i in range(active.size() - 1, -1, -1):
		var t := active[i]
		var before := t.state
		if not game.training:
			if t.state in [S.APPROACH, S.DEPART, S.THROUGH]:
				t.motion_rate = move_toward(t.motion_rate, 0.75 if incidents.kind == "rain" else 1.0, dt * 0.08)
			else:
				t.motion_rate = 1.0
		var previous_timer := t.timer
		t.step(dt)
		if t.state == S.APPROACH and t.model:
			var brake_cue := t.approach_seconds()-minf(4.0,t.braking_time*0.3)
			if previous_timer < brake_cue and t.timer >= brake_cue:
				game.audio.cue("brake",t.model.position+Vector3.UP)
		if before != t.state and t.model:
			if t.state == S.UNLOAD:
				game.audio.cancel_train_pa(t.id, ["arrival", "change"])
				var rolling_node = game.audio.rolling.get(t.id)
				if is_instance_valid(rolling_node):
					rolling_node.stop()
			elif t.state == S.DEPART:
				game.audio.cancel_train_pa(t.id, ["arrival", "change", "departure", "delay"])
				game.audio.train_sound(t)
				game.audio.cue("door", t.model.position + Vector3.UP * 2)
				game.audio.cue(_horn_key(t),t.model.cab_position())
		if before != t.state:
			dirty = true
			if t.state == S.READY:
				var reason := lock_owner(t, true, t.exit_lane)
				var departure_note := "Held for pass" if t.held_for_pass else "Ready for Exit"
				if planner.waits.has(t.id):
					departure_note = "Waiting for " + String(planner.waits[t.id].id)
				if not reason.is_empty():
					departure_note = "Exit held • " + reason
				if not game.training and not t.required and not t.loop_stop:
					game.audio.announce_departure(t.platform, t.kind, t.id)
				notice.emit("%s • P%d • %s" % [t.id,t.platform,departure_note])
			train_state_changed.emit(t, before, t.state)
		if t.state in [S.DEPART,S.THROUGH] and not t.pass_recorded and t.travel_z(t.timer)>=t.length_m*0.5:
			t.pass_recorded = true
			for waiting in active:
				if waiting.direction==t.direction and waiting.uid<t.uid and waiting.platform!=t.platform and waiting.state in [S.UNLOAD,S.BOARD,S.READY]:
					overtakes += 1
					if not game.training:
						game.progression.award(self,5)
					var pass_bonus := roundi(120.0 * priority_weight(t.priority))
					if not game.training and game.economy != null:
						game.economy.post(&"bonus", pass_bonus)
					notice.emit("Pass %d • %s ahead of %s (+Rs %d)" % [overtakes,t.id,waiting.id,pass_bonus])
			dirty = true
		if not t.scored:
			if t.state == S.DEPART or (t.state == S.THROUGH and t.travel_z(t.timer) >= 0):
				if t.state==S.THROUGH:
					game.audio.cue("whoosh",t.model.position+Vector3.UP*2)
				_score(t, true)
				dirty = true
			elif t.age > t.due and t.delay_ticks==0:
				t.delay_ticks = 1
				game.audio.cue("delay")
				if not game.training:
					game.audio.announce_delay(t.kind, t.id)
				notice.emit("%s delayed • waiting for clearance" % t.id)
		if t.state == S.CLEAR:
			game.audio.cancel_train_pa(t.id)
			planner.forget(t.id)
			train_cleared.emit(t.id)
			t.release()
			active.remove_at(i)
			dirty = true

	if not game.training:
		game.progression.advance(self)
	delayed_count = 0
	outer_backlog = 0
	conflict_count = 0
	for t in active:
		if t.is_delayed():
			delayed_count += 1
		if t.platform == 0 and not t.scored:
			outer_backlog += 1
		if has_conflict(t):
			conflict_count += 1
	max_concurrent_seen = maxi(max_concurrent_seen, active.size())
	if game.rating != null and (dirty or previous != floori(elapsed * 4)):
		game.rating.update_metric("queue", clampf(100.0 - outer_backlog * 12.0 - delayed_count * 8.0, 0.0, 100.0))
	if dirty or previous != floori(elapsed * 4) or dt == 0:
		_refresh(dt > 0 and not game.training)

# Each throat is protected independently. A moving service owns the
# intervening switches until its last vehicle clears. Through trains reserve
# both ends together when Exit is armed, before the entry lamp can clear.
func lock_owner(train: TrainController, outbound: bool, lane: int, candidate := 0) -> String:
	var obstruction := incidents.blocker(train, outbound, lane)
	if not obstruction.is_empty():
		return obstruction
	var end_sign := -train.direction if outbound else train.direction
	var platform := candidate if candidate else train.platform
	var low := mini(lane,platform)
	var high := maxi(lane,platform)
	for other in active:
		if other==train or other.platform==0:
			continue
		var inbound := other.direction==end_sign
		var route_lane := other.approach_lane if inbound else other.exit_lane
		if inbound:
			if not other.occupies_junction() and not (other.state==S.OUTER and other.green):
				continue
		elif not other.green:
			continue
		if low<=maxi(route_lane,other.platform) and high>=mini(route_lane,other.platform):
			return other.id
	return ""

func cancel_route(t: TrainController) -> void:
	# Before Entry the train is still behind its protecting signal. Cancelling
	# a through route returns its distant exit to red before releasing points.
	if t not in active or t.state!=S.OUTER or not t.platform or t.entry_green:
		return
	t.green = false
	planner.forget(t.id)
	t.manual_signals = false
	t.platform = 0
	t.exit_lane = 0
	t.model.exit_path = null
	t.held_for_pass = false
	if t.loop_stop:
		t.required = t.loop_preference
		t.loop_stop = false
		t.due -= 32.0 + t.approach_seconds() - TrainController.APPROACH_SECONDS
	t.prepare_path()
	notice.emit("%s • Route released, train remains on red" % t.id)
	_refresh()

func set_outbound(t: TrainController, lane: int) -> void:
	if t not in active or not t.platform or t.green or lane not in [1,3,5,7]:
		return
	t.exit_lane = lane
	t.model.exit_path = RailLayout.crossover(RailLayout.rail(lane),RailLayout.rail(t.platform))
	notice.emit("%s • P%d → %s • %s" % [t.id,t.platform,TrainController.exit_label(lane),t.direction_label()])
	_refresh()

func hold_outside(t: TrainController) -> void:
	if t not in active or t.kind != "goods" or t.state != S.OUTER or t.platform or t.green:
		return
	t.held_outside = not t.held_outside
	notice.emit(t.id + (" • Held at outer" if t.held_outside else " • Available for routing"))
	_refresh()

func can_turn_back(t: TrainController) -> bool:
	return t in active and t.state == S.READY and not t.green and not t.turned_back and not t.held_for_pass and not t.blocked and incidents.service != t.id and t.spec.model == "memu"

func turn_back(t: TrainController) -> void:
	if not can_turn_back(t):
		return
	# Only symmetric, double-ended MEMUs can change cabs at the berth.
	planner.assisted.erase(t.id)
	t.turned_back = true
	t.direction *= -1
	t.destination = "North return" if t.direction == -1 else "South return"
	t.model.direction = t.direction
	t.model.set_meta("direction",t.direction)
	t.model.set_destination(t.id,t.destination)
	t.model.ride(null,RailLayout.rail(t.platform),0.0)
	for door in t.model.doors:
		door.set_meta("berth_z",door.get_parent().position.z+t.direction*door.position.z)
	t.model.open_doors(t.platform,1.0)
	notice.emit("%s • Reversed • Check %s exit" % [t.id,t.direction_label()])
	_refresh()

func can_hold(t: TrainController) -> bool:
	if t not in active or not t.platform or t.green or t.scored:
		return false
	if t.required:
		return t.kind=="goods" and t.state==S.OUTER and t.length_m<=int(tracks[t.platform].length_m)
	return t.state in [S.OUTER,S.APPROACH,S.UNLOAD,S.BOARD,S.READY]

func toggle_hold(t: TrainController) -> void:
	if not can_hold(t):
		return
	if t.required:
		# Freight can be brought to a stand on a long enough loop.
		t.loop_stop = true
		t.loop_preference = t.required
		t.required = 0
		t.due += 32.0 + t.approach_seconds() - TrainController.APPROACH_SECONDS
	planner.waits.erase(t.id)
	t.held_for_pass = not t.held_for_pass
	notice.emit("%s • %s" % [t.id,"Hold for passing traffic" if t.held_for_pass else ("Released • Assisted" if planner.assisted.has(t.id) else "Released • Exit still needs clearance")])
	_refresh()

func _refresh(advance := false) -> void:
	stage_arrivals()
	if advance:
		planner.update_waits(self)
		planner.apply_orders(self)
	# Re-read the live locks after every grant, including opposing moves.
	var requests: Array[TrainController] = []
	for t in active:
		if not t.platform or not t.model or t.state not in [S.OUTER,S.READY]:
			continue
		if planner.assisted.has(t.id):
			if advance:
				requests.append(t)
		elif t.auto_pass() and t.state == S.OUTER:
			requests.append(t)
	requests.sort_custom(_priority_before)
	for t in requests:
		t.exit_blocker = lock_owner(t,true,t.exit_lane)
		if t.state == S.READY:
			if t.can_dispatch():
				set_signal(t,true,false)
			continue
		t.crossing_train = lock_owner(t,false,t.approach_lane)
		if t.crossing_train != "":
			continue
		if t.required:
			if t.exit_blocker != "" or t.held_for_pass:
				continue
			if t.can_clear_exit():
				t.signal_exit()
		if t.can_clear_entry():
			_admit(t)
			train_state_changed.emit(t,S.OUTER,t.state)
	# Update all manual reservations after automatic routes have locked.
	for waiting in active:
		waiting.crossing_train = ""
		waiting.exit_blocker = ""
		if not waiting.platform:
			continue
		if waiting.state==S.OUTER:
			waiting.crossing_train = lock_owner(waiting,false,waiting.approach_lane)
		if not waiting.green:
			waiting.exit_blocker = lock_owner(waiting,true,waiting.exit_lane)
	for id in tracks:
		var tenant := occupant(id)
		for direction in [1,-1]:
			var offset := 0 if direction==1 else 2
			var clear_entry := false
			for other in active:
				if other.direction==direction and other.approach_lane==id and other.entry_green and other.occupies_junction():
					clear_entry = true
					break
			signals[id][offset].set_green(clear_entry)
			signals[id][offset+1].set_green(tenant!=null and tenant.direction==direction and tenant.green)
	changed.emit()

static func priority_weight(priority: int) -> float:
	match priority:
		1: return 2.0
		2: return 1.5
		3: return 1.35
		4: return 1.15
		5: return 1.0
		_: return 0.75

func _contract_kind(kind: String) -> String:
	if kind in ["memu_annd", "memu_vg", "memu_gnc", "memu_cross"]:
		return "local"
	if kind in ["charter", "sleeper", "rajdhani", "shatabdi", "gatimaan", "superfast", "duronto", "intercity"]:
		return "express"
	return kind

func _score(t: TrainController, served: bool) -> void:
	t.scored = true
	total += 1
	var late := maxi(0,ceili(t.age-t.due-0.001))
	var weight := priority_weight(t.priority)
	var base_reward := int(t.spec.get("reward", 100))
	var earned := 0
	var streak_bonus := 0
	var recovery := 0
	var fine := 0
	var retail := 0
	if served and late==0:
		punctual += 1
		streak += 1
		best_streak = maxi(best_streak, streak)
		earned = roundi(base_reward * weight)
		if t.kind == "rajdhani" and t.arrival_variance > 0 and t.time_remaining() >= 6.0:
			recovery = 150
		if streak >= 3:
			streak_bonus = mini(250, (streak - 2) * 25)
		if not game.training and game.economy != null:
			game.economy.post(&"fares", earned)
			if recovery > 0:
				game.economy.post(&"bonus", recovery)
			if streak_bonus > 0:
				game.economy.post(&"bonus", streak_bonus)
	else:
		streak = 0
		if served:
			earned = roundi(base_reward * maxf(0.4, 1.0 - late * 0.02))
			fine = mini(600, roundi(late * 4.0 * weight))
			if not game.training and game.economy != null:
				game.economy.post(&"fares", earned)
				if fine > 0:
					game.economy.post(&"fines", fine)
		if not game.training and game.rating != null:
			game.rating.complaints += 1 if t.priority >= 4 else 2
	if served and not game.training and game.economy != null:
		retail = game.retail_bonus_for(t)
		if retail > 0:
			game.economy.post(&"retail", retail)
	if not game.training and game.contracts != null:
		game.contracts.record(_contract_kind(t.kind), served, late == 0)
	if not game.training and game.rating != null and total > 0:
		game.rating.update_metric("punctuality", (float(punctual) / float(total)) * 100.0)
	var outcome := "Unfinished" if not served else ("On time" if late==0 else "%ds late" % late)
	results.append({
		"id":t.id, "destination":t.destination, "platform":t.platform,
		"through":t.required>0, "served":served, "late":late,
		"clock":game.cycle.clock_text(), "outcome":outcome,
		"state":TrainController.NAMES[t.state], "priority":t.priority,
		"arrival_variance":t.arrival_variance, "reward":earned + streak_bonus + recovery + retail, "fine":fine
	})
	if results.size()>80:
		results.pop_front()
	if not served:
		notice.emit("%s • %s" % [t.id, outcome])
	elif late == 0:
		var extra := (" • Streak %d (+Rs %d)" % [streak, streak_bonus]) if streak_bonus > 0 else ""
		if recovery > 0:
			extra += " • Rajdhani recovery +Rs %d" % recovery
		var shop_note := (" • Retail +Rs %d" % retail) if retail > 0 else ""
		notice.emit("%s • #%d On time (+Rs %d)%s%s" % [t.id, t.priority, earned, extra, shop_note])
	else:
		notice.emit("%s • #%d %s (+Rs %d, -Rs %d fine)" % [t.id, t.priority, outcome, earned, fine])
	if not game.training:
		game.progression.record(self,t,late,served)
