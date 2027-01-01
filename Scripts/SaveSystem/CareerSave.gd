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
		for key in ["id","uid","kind","destination","required","state","platform","age","timer","dwell","start_z","start_x","spawn_z","staging","approach_lane","direction","exit_lane","held_for_pass","held_outside","turned_back","loop_stop","loop_preference","pass_recorded","scored","manual_signals","festival","legacy_motion","entry_green","green","motion_rate","due","scheduled_at","arrival_variance","wave_tag","delay_ticks","penalty_paid"]:
			row[key] = t.get(key)
		trains.append(row)
	var state := {
		"camera":g.get_node("CameraControl").save_view(),"day":g.cycle.day,"elapsed":g.cycle.elapsed,"history":r.history,"results":r.results,
		"incidents":r.incidents.snapshot(),
		"surface_water":g.weather.wet,"weather_mode":g.settings.weather,
		"dispatch":r.planner.snapshot(),
		"progression":g.progression.snapshot(),
		"continuous":true,"motion_version":3,"upcoming":r.data.schedule.slice(r.cursor),"serial":r.schedule_serial,
		"trains":trains,"total":r.total,"punctual":r.punctual,"overtakes":r.overtakes,
		"streak":r.streak,"best_streak":r.best_streak,
		"funds":g.economy.funds,"opening_balance":g.economy.opening_balance,"ledger":g.economy.ledger,
		"stars":g.rating.stars,"rating_scores":g.rating.scores,"complaints":g.rating.complaints,
		"upgrades":g.upgrades,
		"contract":{"offer":g.contracts.offer,"decision":g.contracts.decision,"served":g.contracts.served,"punctual":g.contracts.punctual},
		"uid_counter":r.uid_counter,"max_concurrent_seen":r.max_concurrent_seen
	}
	data.stations[g.station.key] = state.duplicate(true)
	data.settings = g.settings
	data.last = g.station.key
	_write()

const OLD_APPROACH_SECONDS := 19.0

# Reconstruct the old signed rail position before switching the saved clock
# to the new acceleration curve. This keeps an occupied junction occupied.
func _upgrade_motion(train: TrainController) -> void:
	var at := train.timer
	var distance := 0.0
	match train.state:
		TrainController.State.APPROACH:
			var cruise := -train.start_distance / 15.0
			if at < 2.5:
				distance = train.start_distance + cruise * at * at / 5.0
			elif at < 13.5:
				distance = train.start_distance + cruise * (at - 1.25)
			else:
				var left := maxf(0.0, OLD_APPROACH_SECONDS - at)
				distance = -cruise * left * left / 11.0
		TrainController.State.THROUGH:
			distance = train.start_distance + TrainController.THROUGH_SPEED * at
		TrainController.State.DEPART:
			distance = 1.6 * at * at if at < 8.0 else TrainController.DEPART_SPEED * (at - 4.0)
		_:
			return
	var low := 0.0
	var high := at + TrainController.APPROACH_SECONDS
	for i in range(32):
		var mid := (low + high) * 0.5
		if train.movement(mid) < distance:
			low = mid
		else:
			high = mid
	train.timer = high

func restore(g) -> void:
	var s: Dictionary = data.stations[g.station.key]
	var r: TimetableManager = g.rail
	var continuous := bool(s.get("continuous",false))
	var seconds := float(s.get("elapsed",0.0))
	if not continuous:
		# Old files used 480 seconds for the 05:00–24:00 window.
		seconds = (int(s.get("day",1))-1)*3600.0+clampf(seconds/480.0,0.0,1.0)*2850.0
	g.cycle.restore(seconds)
	r.elapsed = seconds
	r.planner.restore(s.get("dispatch", {}))
	r.incidents.restore(s.get("incidents", {}), seconds)
	if s.has("surface_water") and s.get("weather_mode","") == g.settings.weather:
		g.weather.wet = clampf(float(s.surface_water),0.0,1.0)
		g.weather.previous_time = seconds
		g.weather.previous_mode = g.settings.weather
	g.apply_weather()
	r.cursor = 0
	r.total = int(s.get("total",0))
	r.punctual = int(s.get("punctual",0))
	r.overtakes = int(s.get("overtakes",0))
	g.progression.restore(s.get("progression",{}),r)
	r.streak = int(s.get("streak",0))
	r.best_streak = int(s.get("best_streak",0))
	if g.economy != null and s.has("funds"):
		g.economy.funds = int(s.get("funds", g.economy.funds))
		g.economy.opening_balance = int(s.get("opening_balance", g.economy.funds))
		if s.get("ledger") is Dictionary:
			var saved_ledger: Dictionary = s.get("ledger")
			for category in g.economy.ledger.keys():
				var str_key := String(category)
				if saved_ledger.has(str_key):
					g.economy.ledger[category] = int(saved_ledger[str_key])
				elif saved_ledger.has(category):
					g.economy.ledger[category] = int(saved_ledger[category])
	if g.rating != null:
		g.rating.stars = float(s.get("stars", g.rating.stars))
		g.rating.complaints = int(s.get("complaints", 0))
		if s.get("rating_scores") is Dictionary:
			var saved_scores: Dictionary = s.get("rating_scores")
			for key in saved_scores:
				g.rating.update_metric(String(key), float(saved_scores[key]))
	g.upgrades = s.get("upgrades", []).duplicate()
	for key in g.upgrades:
		g.apply_upgrade_effect(String(key))
	if g.contracts != null:
		if s.get("contract") is Dictionary:
			var saved_contract: Dictionary = s.get("contract")
			if saved_contract.get("offer") is Dictionary and not saved_contract.get("offer").is_empty():
				g.contracts.offer = saved_contract.get("offer").duplicate(true)
			g.contracts.decision = int(saved_contract.get("decision", 0))
			g.contracts.served = int(saved_contract.get("served", 0))
			g.contracts.punctual = int(saved_contract.get("punctual", 0))
		else:
			g.contracts.begin(g.cycle.day)
	r.uid_counter = int(s.get("uid_counter",s.get("cursor",0)))
	r.max_concurrent_seen = int(s.get("max_concurrent_seen",0))
	r.schedule_serial = int(s.get("serial",r.uid_counter))
	r.data.schedule = s.get("upcoming",[]).duplicate(true)
	r.restore_forecasts()
	r.fill_schedule()
	if not continuous:
		for event in r.data.schedule:
			event[0] = float(event[0])+25.0
	var migrating := not continuous and not s.has("paced_schedule")
	r.history = s.get("history",[])
	r.results = s.get("results",[])
	var fleet_dict: Dictionary = r.data.fleet
	for record in s.trains:
		var kind := String(record.get("kind",""))
		if not fleet_dict.has(kind):
			continue
		var matched_row := [float(record.get("scheduled_at",0.0)),String(record.id),kind,
			String(record.destination),int(record.required),int(record.get("direction",1))]
		var train := TrainController.new(matched_row, fleet_dict)
		train.legacy_motion = int(s.get("motion_version",1)) < 3
		var origin := int(record.get("approach_lane",0))
		if origin<1 or origin>RailLayout.COUNT:
			origin = int(record.get("platform",0))
		if origin>0:
			train.arrive_on(origin,r.world)
		for key in ["uid","state","platform","age","timer","dwell","start_z","start_x","spawn_z","staging","approach_lane","direction","exit_lane","held_for_pass","held_outside","turned_back","loop_stop","loop_preference","pass_recorded","scored","manual_signals","festival","legacy_motion","entry_green","green","motion_rate","due","scheduled_at","arrival_variance","wave_tag","delay_ticks","penalty_paid"]:
			if not record.has(key):
				continue
			if key in ["uid","state","platform","approach_lane","direction","exit_lane","loop_preference","arrival_variance","delay_ticks","penalty_paid"]:
				train.set(key, int(record[key]))
			elif key in ["held_for_pass","held_outside","turned_back","loop_stop","pass_recorded","scored","manual_signals","festival","legacy_motion","entry_green","green"]:
				train.set(key, bool(record[key]))
			elif key == "wave_tag":
				train.set(key, String(record[key]))
			else:
				train.set(key, float(record[key]))
		if train.festival:
			train.add_festival_crowd()
		if migrating:
			# Preserve the train's position and give the player a fresh dispatch window.
			if not train.scored:
				train.due = maxf(train.due+18.0, train.age+36.0)
			if train.state == TrainController.State.APPROACH:
				train.timer *= OLD_APPROACH_SECONDS/11.0
			elif train.state == TrainController.State.THROUGH:
				train.timer *= 31.0/TrainController.THROUGH_SPEED
		var old_motion := int(s.get("motion_version", 1)) < 2
		if old_motion and not train.scored and train.state in [TrainController.State.OUTER, TrainController.State.HELD, TrainController.State.APPROACH, TrainController.State.THROUGH]:
			train.due += train.run_up_seconds() * 0.5 if train.required or train.loop_stop else TrainController.APPROACH_SECONDS - OLD_APPROACH_SECONDS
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
						train.timer *= OLD_APPROACH_SECONDS/15.0
				if not train.required and train.state in [TrainController.State.APPROACH,TrainController.State.OUTER]:
					train.due += 4.0
			train.model.set_meta("lane",train.approach_lane)
			train.prepare_path()
			if old_motion:
				_upgrade_motion(train)
			if train.state not in [TrainController.State.OUTER,TrainController.State.HELD,TrainController.State.APPROACH,TrainController.State.THROUGH]:
				train.model.set_meta("lane",train.platform)
			if train.state in [TrainController.State.OUTER, TrainController.State.HELD]:
				train.model.position = Vector3(train.start_x,0,train.direction*train.start_z)
				train.model.rail_distance = train.start_distance
			else:
				train.model.position = Vector3(RailLayout.rail(train.platform), 0, 0)
			if train.state in [TrainController.State.BOARD, TrainController.State.READY, TrainController.State.UNLOAD]:
				if not train.loop_stop:
					train.model.open_doors(train.platform, minf(1, train.dwell))
			train.model.set_headlight(train.state in [TrainController.State.APPROACH,TrainController.State.THROUGH,TrainController.State.DEPART] or (train.state == TrainController.State.OUTER and train.staging < 1.0))
			train.present(0)
			if train.state in [TrainController.State.APPROACH, TrainController.State.DEPART, TrainController.State.THROUGH]:
				g.audio.train_sound(train)
		r.active.append(train)
		r.uid_counter = maxi(r.uid_counter,train.uid)
	r._refresh()
