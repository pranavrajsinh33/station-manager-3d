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
const PAIR_COUNT := 4

var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Data/services.json"))
var history := []
var results := []
var active: Array[TrainController] = []
var tracks := {}
var signals := {}
var world: Node3D
var game
var elapsed := 0.0
var cursor := 0
var total := 0
var punctual := 0
var streak := 0
var switch_time := 0.0
var summary := ""
var shift_level := 1
var full_schedule := true
var switch_lane := 0
var standard_schedule: Array = []

var pair_switch_times: Array[float] = [0.0, 0.0, 0.0, 0.0]
var pair_switch_lanes: Array[int] = [0, 0, 0, 0]
var delayed_count := 0
var outer_backlog := 0
var conflict_count := 0
var max_concurrent_seen := 0
var uid_counter := 0
var _backlog_penalty_timer := 0.0
var _delay_cue_cooldown := 0.0
var _express_cue_cooldown := 0.0

func configure(manager, scene: Node3D) -> void:
	game = manager
	world = scene
	var location: Dictionary = manager.station
	var fleet: Dictionary = data.fleet
	fleet.local.model = location.local
	fleet.local.name = {"memu":"MEMU", "western":"Western EMU", "local":"Mumbai EMU"}[location.local]
	fleet.local.pitch = 22 if location.local == "memu" else 21
	fleet.express.model = location.coach
	fleet.express.engine = location.engine
	fleet.express.name = location.coach.capitalize() + (" • WAP-4" if location.engine == "wap4" else " • WAP-7")
	fleet.express.pitch = 24
	fleet.vande.model = location.vande
	fleet.vande.pitch = 23
	fleet.goods.model = "boxn"
	fleet.goods.engine = "wag9"
	fleet.goods.pitch = 12
	fleet.goods.cars = 12
	standard_schedule = data.schedule.duplicate(true)
	for p in game.station.platforms:
		var id := int(p.id)
		tracks[id] = p
		signals[id] = []
		for outbound in [false,true]:
			var head := preload("res://Scripts/Station/SignalHead.gd").new()
			world.add_child(head)
			head.setup(id,outbound,float(p.length_m))
			signals[id].append(head)
	notice.connect(_log)
	train_cleared.connect(game.audio.clear_train)
	game.simulation_step.connect(step)
	begin()

func apply_level(value: int, expanded := true, legacy_cursor := -1, resume_time := 0.0) -> void:
	shift_level = value
	data.schedule = standard_schedule.duplicate(true)
	full_schedule = expanded
	if expanded:
		data.schedule.append_array(data.additional)
	var dests: Array = game.station.get("destinations", ["Nadiad", "Mumbai", "Anand", "Gandhinagar", "Mehsana", "Jaipur", "Mundra", "Surat"])
	if dests.is_empty():
		dests = [game.station.name]
	var day: int = game.cycle.day if game and game.cycle else 1
	if value >= 2 or day >= 2:
		data.fleet.sleeper = {"name":"Humsafar Sleeper","cars":7,"pitch":22,"dwell":14,"reward":270,"model":"humsafar","engine":"wap7"}
		data.fleet.shatabdi = {"name":"Shatabdi Express","cars":6,"pitch":24,"dwell":11,"reward":230,"model":"shatabdi","engine":"wap7"}
		data.schedule.append([124, "SH48", "shatabdi", String(dests[mini(4, dests.size() - 1)]), 0])
		data.schedule.append([412, "SL92", "sleeper", String(dests[mini(5, dests.size() - 1)]), 0])
	if value >= 3 or day >= 4:
		data.fleet.charter = {"name":"Tejas VIP Special","cars":6,"pitch":25,"dwell":11,"reward":340,"model":"tejas","engine":"wap7"}
		data.schedule.append([210, "VIP8", "charter", String(dests[mini(3, dests.size() - 1)]), 0])
	if day >= 2:
		var existing_ids := {}
		for row in data.schedule:
			existing_ids[String(row[1])] = true
		var rng := RandomNumberGenerator.new()
		rng.seed = int(game.station.get("seed", 4883)) + day * 97
		var slots := [68, 78, 93, 106, 309, 326, 340, 368, 381, 396]
		var kinds := ["local", "express", "vande", "goods", "local", "rajdhani", "local", "goods", "express", "vande"]
		var extra_count := mini(slots.size(), (day - 1) * 2)
		for idx in extra_count:
			var k: String = kinds[idx % kinds.size()]
			var prefix: String = {"local":"L2", "express":"EX5", "vande":"VB5", "goods":"G8", "rajdhani":"RJ2"}[k]
			var num := 10 + idx
			var sid := "%s%d" % [prefix, num]
			while existing_ids.has(sid):
				num += 1
				sid = "%s%d" % [prefix, num]
			existing_ids[sid] = true
			var req := rng.randi_range(1, RailLayout.COUNT) if k == "goods" else 0
			var dest := String(dests[rng.randi_range(0, dests.size() - 1)])
			var t_at: int = int(slots[idx]) + rng.randi_range(-2, 2)
			data.schedule.append([t_at, sid, k, dest, req])
	data.schedule.sort_custom(func(a, b): return float(a[0]) < float(b[0]) if not is_equal_approx(float(a[0]), float(b[0])) else String(a[1]) < String(b[1]))

	_space_services(day, legacy_cursor, resume_time)

# Keep the service catalogue intact but run a smaller roster each shift.
# Legacy saves retain their completed prefix so contracts and IDs stay consistent.
func _space_services(day: int, legacy_cursor: int, resume_time: float) -> void:
	var roster := ["L101","EX12","L103","VB20","RJ01","G701","L107","EX14",
		"VB22","L115","EX20","RJ05","L119","VB26","G709","L125","VB30","EX30",
		"SH48","SL92","VIP8"]
	var future := []
	var scheduled := []
	var extras := mini(2, maxi(0, day-1))
	var extra_prefixes := ["L2", "EX5", "VB5", "G8", "RJ2"]
	for i in data.schedule.size():
		var row: Array = data.schedule[i]
		if i < legacy_cursor:
			scheduled.append(row)
		elif row[1] in roster:
			future.append(row.duplicate())
		elif extras > 0:
			var sid := String(row[1])
			var is_extra := false
			for prefix in extra_prefixes:
				if sid.begins_with(prefix):
					is_extra = true
					break
			if is_extra:
				future.append(row.duplicate())
				extras -= 1
	var first := resume_time + 26.0 if legacy_cursor > 0 else 0.0
	var last := DayCycleManager.DURATION - 50.0
	var count := mini(future.size(), maxi(0, 1 + floori((last-first)/18.0)))
	for i in count:
		var row: Array = future[i]
		if legacy_cursor <= 0 and count > 2:
			# Let the first local reach the platform before introducing EX12.
			row[0] = 0 if i==0 else roundi(lerpf(34.0,last,float(i-1)/(count-2)))
		else:
			row[0] = roundi(lerpf(first,last,float(i)/maxi(1,count-1)))
		scheduled.append(row)
	data.schedule = scheduled


func begin() -> void:
	for old in active:
		old.release()
	active.clear()
	apply_level(1)
	elapsed = 0.0
	cursor = 0
	total = 0
	punctual = 0
	streak = 0
	switch_time = 0.0
	switch_lane = 0
	pair_switch_times.fill(0.0)
	pair_switch_lanes.fill(0)
	delayed_count = 0
	outer_backlog = 0
	conflict_count = 0
	max_concurrent_seen = 0
	uid_counter = 0
	_backlog_penalty_timer = 0.0
	_delay_cue_cooldown = 0.0
	_express_cue_cooldown = 0.0
	summary = ""
	history.clear()
	results.clear()
	step(0)

func _pair_index(id: int) -> int:
	return clampi(floori((id - 1) / 2.0), 0, PAIR_COUNT - 1)

func pair_lock_remaining(id: int) -> float:
	if id < 1 or id > RailLayout.COUNT:
		return 0.0
	return pair_switch_times[_pair_index(id)]

func _wave_for_time(t_sec: float) -> String:
	if t_sec < 63.0:
		return "Opening"
	if t_sec < 126.0:
		return "Morning Rush"
	if t_sec < 303.0:
		return "Midday"
	if t_sec < 404.0:
		return "Evening Peak"
	return "Night Bank"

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
	if not tracks.has(id):
		return false
	if not t or occupant(id):
		return false
	if not t.can_route() or t.green:
		return false
	var route_type := "express" if t.kind in ["charter", "sleeper", "rajdhani", "shatabdi"] else t.kind
	if route_type not in tracks[id].accepts:
		return false
	# Freight/through trains don't stop at the platform edge, so they can use any compatible line.
	if t.required != 0 or t.kind == "goods":
		return true
	return t.length_m <= tracks[id].length_m

func reserved_for(lane: int, horizon := 20.0) -> Dictionary:
	for t in active:
		if not t.scored and t.required == lane:
			return {"id": t.id, "kind": t.kind, "name": String(t.spec.name), "eta": 0.0, "active": true, "priority": t.priority}
	for i in range(cursor, data.schedule.size()):
		var row: Array = data.schedule[i]
		var eta := float(row[0]) - elapsed
		if eta > horizon:
			break
		if int(row[4]) == lane:
			var kind := String(row[2])
			var info: Dictionary = data.fleet.get(kind, {})
			return {"id": String(row[1]), "kind": kind, "name": String(info.get("name", kind)), "eta": maxf(0.0, eta), "active": false, "priority": 3}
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
	if not t or t.scored:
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
	var route_type := "express" if t.kind in ["charter", "sleeper", "rajdhani", "shatabdi"] else t.kind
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

func _urgency_rank(t: TrainController) -> float:
	if t.scored:
		return 1000.0 + t.age
	if t.state == S.READY:
		return -500.0 + t.time_remaining()
	if t.is_delayed() or has_conflict(t):
		return -400.0 + t.time_remaining()
	if t.platform == 0:
		return -200.0 + t.time_remaining() - t.priority * 2.0
	return t.time_remaining()

func get_sorted_active() -> Array[TrainController]:
	var sorted: Array[TrainController] = []
	sorted.assign(active)
	sorted.sort_custom(func(a: TrainController, b: TrainController) -> bool:
		var ra := _urgency_rank(a)
		var rb := _urgency_rank(b)
		if not is_equal_approx(ra, rb):
			return ra < rb
		return a.uid < b.uid
	)
	return sorted

func get_outer_queue() -> Array[TrainController]:
	var queue: Array[TrainController] = []
	for t in active:
		if t.platform == 0 and not t.scored:
			queue.append(t)
	queue.sort_custom(func(a: TrainController, b: TrainController) -> bool:
		var ta := a.time_remaining()
		var tb := b.time_remaining()
		if not is_equal_approx(ta, tb):
			return ta < tb
		return a.uid < b.uid
	)
	return queue

func get_ready_trains() -> Array[TrainController]:
	var ready: Array[TrainController] = []
	for t in active:
		if t.state == S.READY:
			ready.append(t)
	ready.sort_custom(func(a: TrainController, b: TrainController) -> bool:
		return a.time_remaining() < b.time_remaining()
	)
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
		var minute_at := DayCycleManager.OPEN + floori(float(record[0]) * float(DayCycleManager.CLOSE - DayCycleManager.OPEN) / DayCycleManager.DURATION)
		var req := int(record[4])
		var pri := 3 if (req != 0 or kind in ["vande", "rajdhani", "charter"]) else (2 if kind in ["express", "sleeper", "shatabdi"] else 1)
		out.append({
			"id": String(record[1]),
			"kind": kind,
			"name": String(info.get("name", kind)),
			"destination": String(record[3]),
			"length_m": int(info.get("pitch", 20)) * int(info.get("cars", 4)),
			"eta": maxf(0.0, float(record[0]) - elapsed),
			"clock": "%02d:%02d" % [floori(minute_at / 60.0) % 24, minute_at % 60],
			"required": req,
			"priority": pri,
			"wave_tag": _wave_for_time(float(record[0]))
		})
	return out

# The outer signals have their own occupancy, independent of the eight
# platform reservations. Queue off-scene only when all approaches are held.
func stage_arrivals() -> void:
	var used := 0
	for t in active:
		if t.holds_outer():
			used |= 1 << (t.approach_lane-1)
	for t in active:
		if t.state != S.OUTER or t.model:
			continue
		for offset in RailLayout.COUNT:
			var lane := 1+posmod(t.uid+offset,RailLayout.COUNT)
			var bit := 1 << (lane-1)
			if (used & bit) == 0:
				t.arrive_on(lane,world)
				used |= bit
				break

func assign(t: TrainController, id: int) -> void:
	if t not in active or not available(t, id):
		return
	if t.platform!=0 and t.platform!=id:
		game.audio.cue("change")
	t.reserve(id)
	notice.emit("%s • %s reserved • %s" % [t.id,t.inbound_label(),"Clear exit first" if t.required else "Clear entry when ready"])
	_refresh()

func _log(message: String) -> void:
	history.push_front(game.cycle.clock_text()+"   "+message)
	if history.size()>60:
		history.pop_back()

func _horn_key(t: TrainController) -> String:
	var horn_key := "horn_express"
	match t.kind:
		"local":
			horn_key = "horn_local"
		"vande":
			horn_key = "horn_vande"
		"goods":
			horn_key = "horn_goods"
	return horn_key if game.audio.clips.has(horn_key) else "horn"

func set_signal(t: TrainController, outbound: bool) -> void:
	if not t or t not in active or not t.platform or occupant(t.platform)!=t:
		return
	var before := t.state
	if outbound:
		if not t.can_clear_exit():
			return
		t.signal_exit()
		if not t.required:
			announcement.emit(t.id)
			game.audio.cue("pa",t.model.position+Vector3.UP*3)
			game.audio.cue("door_warning",t.model.position+Vector3.UP*1.6)
		notice.emit("P%d exit green • %s" % [t.platform,"Clear entry for through service" if t.required else "Closing doors"])
	else:
		if not t.can_clear_entry():
			return
		t.signal_entry()
		game.audio.train_sound(t)
		game.audio.cue(_horn_key(t), Vector3(t.model.position.x, 3, -45))
		notice.emit("%s • %s • Entry green" % [t.id,t.inbound_label()])
	if before!=t.state:
		train_state_changed.emit(t,before,t.state)
	_refresh()

func step(dt: float) -> void:
	var previous := floori(elapsed * 4)
	elapsed += dt
	_delay_cue_cooldown = maxf(0.0, _delay_cue_cooldown - dt)
	_express_cue_cooldown = maxf(0.0, _express_cue_cooldown - dt)
	var max_lock := 0.0
	for p in PAIR_COUNT:
		pair_switch_times[p] = maxf(0.0, pair_switch_times[p] - dt)
		max_lock = maxf(max_lock, pair_switch_times[p])
	switch_time = max_lock

	var day: int = game.cycle.day if game and game.cycle else 1
	var slack_delta := clampf((day - 1) * 0.4 + (shift_level - 1) * 0.5, 0.0, 2.0)
	var fleet_dict: Dictionary = data.fleet
	var dirty := false
	while cursor < data.schedule.size() and data.schedule[cursor][0] <= elapsed + 0.00001:
		var row: Array = data.schedule[cursor]
		uid_counter += 1
		var incoming := TrainController.new(row, fleet_dict, uid_counter, slack_delta, _wave_for_time(float(row[0])))
		active.append(incoming)
		stage_arrivals()
		if incoming.priority == 3 and _express_cue_cooldown <= 0.0:
			game.audio.cue("express")
			_express_cue_cooldown = 2.0
		cursor += 1
		dirty = true
		train_arrived.emit(incoming)
		notice.emit("%s • %s • %s" % [incoming.id,incoming.inbound_label(),incoming.destination])
		if incoming.required != 0 and occupant(incoming.required) != null:
			conflict_alert.emit("%s blocked: keep P%d clear!" % [incoming.id, incoming.required])

	for i in range(active.size() - 1, -1, -1):
		var t := active[i]
		var before := t.state
		t.step(dt)
		if before != t.state and t.model:
			if t.state == S.UNLOAD:
				var rolling_node = game.audio.rolling.get(t.id)
				if is_instance_valid(rolling_node):
					rolling_node.stop()
				game.audio.cue("brake", t.model.position + Vector3.UP * 2)
			elif t.state == S.DEPART:
				game.audio.train_sound(t)
				game.audio.cue("door", t.model.position + Vector3.UP * 2)
				game.audio.cue(_horn_key(t), t.model.position + Vector3.UP * 3)
		if before != t.state:
			dirty = true
			if t.state == S.READY:
				notice.emit("%s ready • Clear Exit on P%d" % [t.id, t.platform])
			train_state_changed.emit(t, before, t.state)
		if not t.scored:
			if t.state == S.DEPART or (t.state == S.THROUGH and t.travel_z(t.timer) >= 0):
				if t.state==S.THROUGH:
					game.audio.cue("whoosh",t.model.position+Vector3.UP*2)
				_score(t, true)
				dirty = true
			elif t.age > t.due and t.delay_ticks==0:
				t.delay_ticks = 1
				game.audio.cue("delay")
				notice.emit("%s delayed • waiting for clearance" % t.id)
		if t.state == S.CLEAR:
			train_cleared.emit(t.id)
			t.release()
			active.remove_at(i)
			dirty = true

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
	if dirty or previous != floori(elapsed * 4) or dt == 0:
		_refresh()

func _refresh() -> void:
	stage_arrivals()
	# The entry lamp belongs to the physical approach, the exit lamp to
	# the reserved berth. Keep crossing routes red until the tail clears.
	for id in tracks:
		var t := occupant(id)
		var green := false
		for other in active:
			if other.approach_lane==id and other.entry_green and other.occupies_junction():
				green = true
				break
		signals[id][0].set_green(green)
		signals[id][1].set_green(t!=null and t.green)
	for waiting in active:
		waiting.crossing_train = ""
		if waiting.state != S.OUTER or waiting.platform == 0:
			continue
		var low := mini(waiting.approach_lane,waiting.platform)
		var high := maxi(waiting.approach_lane,waiting.platform)
		for other in active:
			if not other.occupies_junction():
				continue
			if low<=maxi(other.approach_lane,other.platform) and high>=mini(other.approach_lane,other.platform):
				waiting.crossing_train = other.id
				break
	changed.emit()

func _score(t: TrainController, served: bool) -> void:
	t.scored = true
	total += 1
	var late := maxi(0,ceili(t.age-t.due-0.001))
	if served and late==0:
		punctual += 1
	var outcome := "Unfinished" if not served else ("On time" if late==0 else "%ds late" % late)
	results.append({
		"id":t.id, "destination":t.destination, "platform":t.platform,
		"through":t.required>0, "served":served, "late":late,
		"clock":game.cycle.clock_text(), "outcome":outcome,
		"state":TrainController.NAMES[t.state]
	})
	notice.emit("%s • %s" % [t.id,outcome])

func finish() -> void:
	for t in active:
		if not t.scored:
			_score(t, t.state == S.PA and t.green)
		train_cleared.emit(t.id)
		t.release()
	active.clear()
	outer_backlog = 0
	delayed_count = 0
	conflict_count = 0
	summary = "%d of %d on time • Peak %d active" % [punctual,total,max_concurrent_seen]
	_refresh()
