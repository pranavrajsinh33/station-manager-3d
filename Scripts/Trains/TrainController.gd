class_name TrainController
extends RefCounted

enum State { OUTER, HELD, APPROACH, UNLOAD, BOARD, READY, PA, DEPART, THROUGH, CLEAR }
const NAMES := ["Outer signal","Held","Approaching","Alighting","Boarding","Ready","Closing doors","Departing","Passing","Clear"]
var state := State.OUTER
var id: String
var destination: String
var kind: String
var spec: Dictionary
var required := 0
var platform := 0
var length_m: int
var due: float
var age := 0.0
var timer := 0.0
var dwell := 0.0
var start_z: float
var start_x: float
var approach_lane := 0
var route_path: Curve3D
var start_distance := 0.0
var crossing_train := ""
var spawn_z: float
var outer_z: float
var staging := 1.0
var model: IndianTrain
var scored := false
var entry_green := false
var green := false
var motion_rate := 1.0
var blocked := false
var uid := 0
var scheduled_at := 0.0
var priority := 1
var wave_tag := ""
var delay_ticks := 0
var penalty_paid := 0

func _init(row: Array, fleet: Dictionary, service_uid := 0, slack_delta := 0.0, wave := "") -> void:
	scheduled_at = float(row[0])
	id = String(row[1])
	kind = String(row[2])
	spec = fleet[kind]
	destination = String(row[3])
	required = int(row[4])
	uid = service_uid
	wave_tag = wave
	length_m = int(spec.cars * spec.pitch)
	priority = 3 if (required != 0 or kind in ["vande", "rajdhani", "charter"]) else (2 if kind in ["express", "sleeper", "shatabdi"] else 1)
	if required != 0:
		due = maxf(32.0, 36.0 - slack_delta)
	else:
		var base_slack := 24.0
		if kind in ["express", "sleeper"]:
			base_slack = 22.0
		elif kind in ["vande", "rajdhani", "shatabdi", "charter"]:
			base_slack = 20.0
		due = APPROACH_SECONDS + 2.0 + float(spec.dwell) + maxf(18.0, base_slack - slack_delta)

func time_remaining() -> float:
	return due - age

func is_delayed() -> bool:
	return not scored and age > due

func is_urgent() -> bool:
	return not scored and (is_delayed() or (platform == 0 and due - age <= 8.0) or (state == State.READY and due - age <= 6.0))

func can_dispatch() -> bool:
	return state == State.READY

func can_route() -> bool:
	return state == State.OUTER and approach_lane>0 and not green and not entry_green

func progress_ratio() -> float:
	match state:
		State.OUTER, State.HELD:
			return clampf(age / maxf(1.0, due), 0.0, 1.0)
		State.APPROACH:
			return clampf(timer / APPROACH_SECONDS, 0.0, 1.0)
		State.UNLOAD, State.BOARD:
			return clampf(dwell / maxf(1.0, float(spec.dwell)), 0.0, 1.0)
		State.READY, State.PA:
			return 1.0
		State.THROUGH:
			return clampf(age / maxf(1.0, due), 0.0, 1.0)
		State.DEPART:
			return clampf(travel_z(timer) / (EXIT_CLEAR_Z + length_m * 0.5), 0.0, 1.0)
	return 0.0

# Arrival and reservation are separate operations. Only arrival sets the
# physical approach line. A red-signal reroute never relocates any vehicles.
func arrive_on(lane: int, world: Node3D) -> void:
	if model != null or lane < 1 or lane > RailLayout.COUNT:
		return
	approach_lane = lane
	start_x = RailLayout.rail(lane)
	spawn_z = SPAWN_TUNNEL_Z - length_m*0.5
	outer_z = OUTER_STOP_Z - length_m*0.5
	start_z = spawn_z
	staging = 0.0
	model = IndianTrain.new()
	world.add_child(model)
	model.build(self)
	model.position = Vector3(start_x,0,start_z)
	model.set_meta("lane",approach_lane)
	model.set_meta("train_id",id)

func reserve(track: int) -> void:
	if not can_route() or not model or track<1 or track>RailLayout.COUNT:
		return
	platform = track
	prepare_path()

func prepare_path() -> void:
	start_x = RailLayout.rail(approach_lane)
	route_path = RailLayout.crossover(start_x,RailLayout.rail(platform)) if platform>0 else null
	start_distance = RailLayout.distance_at_start(route_path,start_z)

func inbound_label() -> String:
	if approach_lane == 0:
		return "Waiting for outer track"
	var origin := "Outer %d" % approach_lane
	return origin + " → P%d" % platform if platform else origin

func holds_outer() -> bool:
	return approach_lane>0 and (state in [State.OUTER,State.HELD] or occupies_junction())

func occupies_junction() -> bool:
	return state in [State.APPROACH,State.THROUGH] and route_distance(timer)-length_m*0.5 < RailLayout.SOUTH

func can_clear_entry() -> bool:
	if not model or not platform or state!=State.OUTER or entry_green or not crossing_train.is_empty():
		return false
	if approach_lane != platform and route_path == null:
		return false
	return required==0 or green

func can_clear_exit() -> bool:
	return platform>0 and not green and (state==State.READY or (required!=0 and state==State.OUTER))

func signal_entry() -> void:
	if can_clear_entry():
		entry_green = true
		start_z = model.position.z
		start_distance = RailLayout.distance_at_start(route_path,start_z)
		model.rail_distance = start_distance
		timer = 0
		state = State.THROUGH if required else State.APPROACH

func signal_exit() -> void:
	if can_clear_exit():
		green = true
		if not required:
			state = State.PA
			timer = 0

const APPROACH_SECONDS := 19.0
const THROUGH_SPEED := 23.0
const STAGING_SECONDS := 4.0
const SPAWN_TUNNEL_Z := RailLayout.PORTAL-6.0
const OUTER_STOP_Z := RailLayout.OUTER
const EXIT_CLEAR_Z := 208.0

# Accelerate, cruise, then brake. The clock advances along the rails instead
# of world Z, so a diagonal segment never produces a lateral speed spike.
func route_distance(at: float) -> float:
	if state==State.THROUGH:
		return start_distance+THROUGH_SPEED*at
	const RISE := 2.5
	const BRAKE := 5.5
	var cruise := -start_distance/(APPROACH_SECONDS-(RISE+BRAKE)*0.5)
	if at<RISE:
		return start_distance+cruise*at*at/(2.0*RISE)
	if at<APPROACH_SECONDS-BRAKE:
		return start_distance+cruise*(at-RISE*0.5)
	var left := maxf(0.0,APPROACH_SECONDS-at)
	return -cruise*left*left/(2.0*BRAKE)

func travel_z(at: float) -> float:
	match state:
		State.APPROACH, State.THROUGH:
			return RailLayout.point(route_path,RailLayout.rail(platform),route_distance(at)).z
		State.DEPART:
			return 1.6 * at * at if at < 8.0 else 102.4 + 25.6 * (at - 8.0)
	return 0.0

func _has_clearance() -> bool:
	match state:
		State.APPROACH:
			return entry_green
		State.THROUGH:
			return entry_green and green
		State.PA, State.DEPART:
			return green
	return true

func _staging_z(progress: float) -> float:
	var eased := 1.0 - (1.0 - progress) * (1.0 - progress)
	return lerpf(spawn_z, outer_z, eased)

func present(fractional_seconds: float) -> void:
	# Keep the rendered train still between simulation ticks on red, except while
	# emerging smoothly from the entry tunnel to the red outer signal.
	if model == null:
		return
	if state == State.OUTER and staging < 1.0:
		var next_s := clampf(staging + fractional_seconds / STAGING_SECONDS, 0.0, 1.0)
		model.position.z = _staging_z(next_s)
		return
	if not _has_clearance():
		return
	var at := timer + fractional_seconds * motion_rate
	match state:
		State.APPROACH, State.THROUGH:
			model.ride(route_path,RailLayout.rail(platform),route_distance(at))
		State.DEPART:
			model.position.z = travel_z(at)
			model.rail_distance = model.position.z
			model.rotation.y = 0.0
		State.UNLOAD:
			model.rotation.y = 0.0
			model.open_doors(platform, minf(dwell if blocked else dwell + fractional_seconds, 1.0))
		State.PA:
			model.open_doors(platform, clampf(2.0 - at, 0.0, 1.0))

func step(dt: float) -> void:
	age += dt
	if state == State.OUTER and staging < 1.0 and model != null:
		staging = minf(1.0, staging + dt / STAGING_SECONDS)
		model.position.z = _staging_z(staging)
		start_z = model.position.z
	if not _has_clearance():
		return
	if blocked and state in [State.UNLOAD,State.BOARD,State.PA]:
		return
	timer += dt*motion_rate
	match state:
		State.APPROACH:
			if timer + 0.000001 >= APPROACH_SECONDS:
				model.ride(route_path,RailLayout.rail(platform),0.0)
				model.set_meta("lane",platform)
				route_path = null
				entry_green = false
				state = State.UNLOAD
				timer = 0
		State.UNLOAD, State.BOARD:
			dwell += dt
			if dwell >= spec.dwell:
				state = State.READY
			elif dwell >= spec.dwell * 0.35:
				state = State.BOARD
		State.PA:
			if timer >= 2:
				model.open_doors(platform, 0.0)
				state = State.DEPART
				timer = 0
		State.DEPART, State.THROUGH:
			if travel_z(timer) > EXIT_CLEAR_Z + length_m * 0.5:
				state = State.CLEAR

func release() -> void:
	if is_instance_valid(model):
		model.queue_free()
		model = null
