class_name CareerSave
extends RefCounted

const PATH := "user://dispatch.json"
var recovered := false
var data := {"stations":{},"settings":{},"last":"ahmedabad"}

func _init() -> void:
	for path in [PATH,PATH+".tmp",PATH+".bak"]:
		if FileAccess.file_exists(path):
			var value = JSON.parse_string(FileAccess.get_file_as_string(path))
			if value is Dictionary and value.get("stations") is Dictionary and value.get("settings") is Dictionary:
				recovered = path != PATH
				data = value
				break

func _write() -> void:
	var file := FileAccess.open(PATH+".tmp",FileAccess.WRITE)
	if not file:
		push_warning("Cannot open career save")
		return
	file.store_string(JSON.stringify(data))
	file.flush()
	var err := file.get_error()
	file.close()
	if err!=OK:
		return
	var path := ProjectSettings.globalize_path(PATH)
	if FileAccess.file_exists(PATH) and not recovered:
		if DirAccess.rename_absolute(path,path+".bak")!=OK:
			return
	if DirAccess.rename_absolute(path+".tmp",path)==OK:
		recovered = false
	else:
		push_warning("Could not replace dispatch save. Keeping recovery files.")

func store_game(g) -> void:
	var r: TimetableManager = g.rail
	var trains := []
	for t in r.active:
		var row := {}
		for key in ["id","uid","kind","destination","required","state","platform","age","timer","dwell","start_z","start_x","spawn_z","staging","approach_lane","scored","entry_green","green","motion_rate","due","scheduled_at","priority","wave_tag","delay_ticks","penalty_paid"]:
			row[key] = t.get(key)
		trains.append(row)
	var state := {
		"camera":g.get_node("CameraControl").save_view(),"day":g.cycle.day,"elapsed":g.cycle.elapsed,"history":r.history,"results":r.results,
		"paced_schedule":r.data.schedule,"shift_level":r.shift_level,"trains":trains,"cursor":r.cursor,"total":r.total,"punctual":r.punctual,"streak":r.streak,
		"expanded":r.full_schedule,"switch_lane":r.switch_lane,"switch_time":r.switch_time,
		"pair_switch_times":r.pair_switch_times.duplicate(),"pair_switch_lanes":r.pair_switch_lanes.duplicate(),
		"uid_counter":r.uid_counter,"max_concurrent_seen":r.max_concurrent_seen,
		"report":g.last_report,"summary":r.summary
	}
	data.stations[g.station.key] = state.duplicate(true)
	data.settings = g.settings
	data.last = g.station.key
	_write()

func restore(g) -> void:
	var s: Dictionary = data.stations[g.station.key]
	var r: TimetableManager = g.rail
	g.cycle.day = int(s.get("day", 1))
	g.cycle.elapsed = float(s.get("elapsed", 0.0))
	g.cycle.minute = DayCycleManager.OPEN + floori(g.cycle.elapsed * float(DayCycleManager.CLOSE - DayCycleManager.OPEN) / DayCycleManager.DURATION + 0.000001)
	for minute in DayCycleManager.PERIODS:
		if minute<=g.cycle.minute:
			g.cycle.period = DayCycleManager.PERIODS[minute]
	g.last_report = s.get("report", {})
	r.summary = String(s.get("summary", ""))
	for old in r.active:
		old.release()
	r.active.clear()
	var migrating := not s.has("paced_schedule")
	r.apply_level(int(s.get("shift_level",1)),bool(s.get("expanded",false)),int(s.cursor) if migrating else -1,float(s.elapsed))
	if not migrating:
		r.data.schedule = s.paced_schedule.duplicate(true)
	r.elapsed = s.elapsed
	r.cursor = int(s.cursor)
	r.total = int(s.total)
	r.punctual = int(s.punctual)
	r.streak = int(s.streak)
	r.switch_time = float(s.get("switch_time", 0.0))
	r.switch_lane = int(s.get("switch_lane", 0))
	r.uid_counter = int(s.get("uid_counter", 0))
	r.max_concurrent_seen = int(s.get("max_concurrent_seen", 0))
	var saved_pair_times: Array = s.get("pair_switch_times", [])
	var saved_pair_lanes: Array = s.get("pair_switch_lanes", [])
	for p in TimetableManager.PAIR_COUNT:
		r.pair_switch_times[p] = float(saved_pair_times[p]) if p < saved_pair_times.size() else (r.switch_time if r.switch_lane and floori((r.switch_lane - 1) / 2.0) == p else 0.0)
		r.pair_switch_lanes[p] = int(saved_pair_lanes[p]) if p < saved_pair_lanes.size() else (r.switch_lane if r.switch_lane and floori((r.switch_lane - 1) / 2.0) == p else 0)
	r.history = s.get("history",[])
	r.results = s.get("results",[])
	var fleet_dict: Dictionary = r.data.fleet
	for record in s.trains:
		var matched_row: Array = []
		for row in r.data.schedule:
			if String(row[1]) == String(record.id):
				matched_row = row
				break
		if matched_row.is_empty():
			var fallback_kind := String(record.get("kind", ""))
			if fallback_kind != "" and fleet_dict.has(fallback_kind):
				matched_row = [float(record.get("scheduled_at", 0.0)), String(record.id), fallback_kind, String(record.get("destination", g.station.name)), int(record.get("required", 0))]
			else:
				continue
		var train := TrainController.new(matched_row, fleet_dict)
		var origin := int(record.get("approach_lane",0))
		if origin<1 or origin>RailLayout.COUNT:
			origin = int(record.get("platform",0))
		if origin>0:
			train.arrive_on(origin,r.world)
		for key in ["uid","state","platform","age","timer","dwell","start_z","start_x","spawn_z","staging","approach_lane","scored","entry_green","green","motion_rate","due","scheduled_at","priority","wave_tag","delay_ticks","penalty_paid"]:
			if not record.has(key):
				continue
			if key in ["uid","state","platform","approach_lane","priority","delay_ticks","penalty_paid"]:
				train.set(key, int(record[key]))
			elif key in ["scored","entry_green","green"]:
				train.set(key, bool(record[key]))
			elif key == "wave_tag":
				train.set(key, String(record[key]))
			else:
				train.set(key, float(record[key]))
		if migrating:
			# Preserve the train's position and give the player a fresh dispatch window.
			if not train.scored:
				train.due = maxf(train.due+18.0, train.age+36.0)
			if train.state == TrainController.State.APPROACH:
				train.timer *= TrainController.APPROACH_SECONDS/11.0
			elif train.state == TrainController.State.THROUGH:
				train.timer *= 31.0/TrainController.THROUGH_SPEED
		if train.model:
			if not record.has("approach_lane"):
				# Previous saves placed the outer stop inside today's junction.
				for lane in range(1,RailLayout.COUNT+1):
					if is_equal_approx(train.start_x,RailLayout.rail(lane)):
						train.approach_lane = lane
				train.staging = 1.0
				if train.state == TrainController.State.THROUGH:
					# Keep the existing longitudinal progress of a moving pass.
					train.approach_lane = train.platform
				else:
					train.start_z = train.outer_z
					if train.state == TrainController.State.APPROACH and not migrating:
						train.timer *= TrainController.APPROACH_SECONDS/15.0
				if not train.required and train.state in [TrainController.State.APPROACH,TrainController.State.OUTER]:
					train.due += 4.0
			train.model.set_meta("lane",train.approach_lane)
			train.prepare_path()
			if train.state not in [TrainController.State.OUTER,TrainController.State.HELD,TrainController.State.APPROACH,TrainController.State.THROUGH]:
				train.model.set_meta("lane",train.platform)
			if train.state in [TrainController.State.OUTER, TrainController.State.HELD]:
				train.model.position = Vector3(train.start_x,0,train.start_z)
				train.model.rail_distance = train.start_distance
			else:
				train.model.position = Vector3(RailLayout.rail(train.platform), 0, 0)
			if train.state in [TrainController.State.BOARD, TrainController.State.READY, TrainController.State.UNLOAD]:
				train.model.open_doors(train.platform, minf(1, train.dwell))
			train.present(0)
			if train.state in [TrainController.State.APPROACH, TrainController.State.DEPART, TrainController.State.THROUGH]:
				g.audio.train_sound(train)
		r.active.append(train)
	r._refresh()
