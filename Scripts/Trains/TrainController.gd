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
var direction := 1
var exit_lane := 0
var exit_blocker := ""
var held_for_pass := false
var held_outside := false
var turned_back := false
var loop_stop := false
var loop_preference := 7
var pass_recorded := false
var approach_lane := 0
var route_path: Curve3D
var start_distance := 0.0
var crossing_train := ""
var spawn_z: float
var outer_z: float
var staging := 1.0
var model: IndianTrain
var scored := false
var manual_signals := false
var entry_green := false
var green := false
var motion_rate := 1.0
var legacy_motion := false
var festival := false
var mass_tonnes := 0.0
var traction_time := 20.0
var braking_time := 10.0
var blocked := false
var uid := 0
var scheduled_at := 0.0
var arrival_variance := 0
var wave_tag := ""
var delay_ticks := 0
var penalty_paid := 0
# A lower rank takes precedence. Stopping pattern never changes the class.
const PRIORITY_NAMES := ["", "Vande Bharat / Rajdhani / Duronto", "Tejas", "Gatimaan", "Superfast / Intercity", "MEMU", "Freight"]
var priority: int

static func priority_for(service: String) -> int:
	match service:
		"vande", "rajdhani", "duronto": return 1
		"express", "charter": return 2 # Ahmedabad uses Tejas for Express.
		"gatimaan": return 3
		"local", "memu_annd", "memu_vg", "memu_gnc", "memu_cross": return 5
		"goods": return 6
		_: return 4 # Superfast, Shatabdi, Sleeper and Intercity services.

func _init(row: Array, fleet: Dictionary, service_uid := 0, slack_delta := 0.0, wave := "", training := false) -> void:
	legacy_motion = training
	scheduled_at = float(row[0])
	arrival_variance = int(row[6]) if row.size() > 6 else 0
	direction = int(row[5]) if row.size()>5 else 1
	id = String(row[1])
	kind = String(row[2])
	spec = fleet[kind]
	destination = String(row[3])
	required = int(row[4])
	uid = service_uid
	wave_tag = wave
	length_m = int(spec.cars * spec.pitch)
	# Gameplay mass estimates for the shortened consists. Distributed traction
	# scales with powered cars, while a single locomotive hauls the whole rake.
	var cars := int(spec.cars)
	if kind == "goods":
		mass_tonnes = 123.0 + (cars-1)*78.0
		traction_time = clampf(18.0+mass_tonnes*0.014,26.0,34.0)
		braking_time = 16.0
	elif kind == "vande" or kind == "local" or kind.begins_with("memu_"):
		mass_tonnes = cars*49.0
		traction_time = 18.0 if kind == "vande" else 19.0
		braking_time = 9.0
	else:
		mass_tonnes = 112.0+(cars-1)*51.0
		traction_time = 17.0+mass_tonnes*0.015
		braking_time = 9.0+mass_tonnes*0.006
	priority = priority_for(kind)
	if required != 0:
		due = maxf(52.0, 58.0 - slack_delta) + run_up_seconds() * 0.5
	else:
		var base_slack := 45.0
		if kind in ["express", "sleeper"]:
			base_slack = 42.0
		elif kind in ["vande", "rajdhani", "shatabdi", "charter"]:
			base_slack = 38.0
		due = approach_seconds() + 2.0 + float(spec.dwell) + maxf(30.0, base_slack - slack_delta)

func add_festival_crowd() -> void:
	if required or kind == "goods" or spec.get("festival",false):
		return
	# A private copy prevents a single crowded train changing the fleet.
	festival = true
	spec = spec.duplicate()
	spec["festival"] = true
	spec.dwell = float(spec.dwell)+4.0

func time_remaining() -> float:
	return due - age

func service_no() -> String:
	return String(spec.name).get_slice(" ", 0)

func is_delayed() -> bool:
	return not scored and age > due

func is_urgent() -> bool:
	return not scored and (is_delayed() or (platform == 0 and due - age <= 8.0) or (state == State.READY and due - age <= 6.0))

func auto_pass() -> bool:
	return required != 0 and kind != "goods" and not manual_signals

func can_dispatch() -> bool:
	return state == State.READY and not held_for_pass and exit_blocker.is_empty()

func can_route() -> bool:
	return not held_outside and state == State.OUTER and approach_lane>0 and not green and not entry_green

func progress_ratio() -> float:
	match state:
		State.OUTER, State.HELD:
			return clampf(age / maxf(1.0, due), 0.0, 1.0)
		State.APPROACH:
			return clampf(timer / approach_seconds(), 0.0, 1.0)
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
	model.set_headlight(true)
	model.position = Vector3(start_x,0,direction*start_z)
	model.set_meta("lane",approach_lane)
	model.set_meta("train_id",id)

func reserve(track: int) -> void:
	if not can_route() or not model or track<1 or track>RailLayout.COUNT:
		return
	platform = track
	exit_lane = track if track%2==1 else track-1
	prepare_path()

func prepare_path() -> void:
	start_x = RailLayout.rail(approach_lane)
	route_path = RailLayout.crossover(start_x,RailLayout.rail(platform)) if platform>0 else null
	start_distance = RailLayout.distance_at_start(route_path,start_z)
	if platform>0:
		if exit_lane==0:
			exit_lane = platform if platform%2==1 else platform-1
		model.exit_path = RailLayout.crossover(RailLayout.rail(exit_lane),RailLayout.rail(platform))

func direction_label() -> String:
	return "Southbound" if direction == 1 else "Northbound"

# The outer signal stays on the original line even after a reroute.
static func outer_label(lane: int, compact := false) -> String:
	if lane == 0:
		return "Queued" if compact else "Waiting for an outer signal"
	return ("Outer P%d" if compact else "Outer at Platform %d") % lane

static func exit_label(lane: int) -> String:
	return "Exit line %d" % lane

func inbound_label(compact := false) -> String:
	var origin := outer_label(approach_lane, compact)
	return origin + " → P%d" % platform if platform else origin

func holds_outer() -> bool:
	return approach_lane>0 and (state in [State.OUTER,State.HELD] or occupies_junction())

func occupies_junction() -> bool:
	return state in [State.APPROACH,State.THROUGH] and route_distance(timer)-length_m*0.5 < RailLayout.SOUTH

func entry_aspect() -> bool:
	return entry_green and occupies_junction()

func can_clear_entry() -> bool:
	if not model or not platform or state!=State.OUTER or entry_green or not crossing_train.is_empty():
		return false
	if approach_lane != platform and route_path == null:
		return false
	return required==0 or green

func can_reset_exit() -> bool:
	# A through route is committed on Entry, a platform start on departure.
	return green and not entry_green and state in [State.OUTER, State.PA]

func can_clear_exit() -> bool:
	return platform>0 and not green and not held_for_pass and exit_blocker.is_empty() and (state==State.READY or (required!=0 and state==State.OUTER and crossing_train.is_empty()))

func signal_entry() -> void:
	if can_clear_entry():
		entry_green = true
		start_z = direction*model.position.z
		start_distance = RailLayout.distance_at_start(route_path,start_z)
		model.rail_distance = start_distance
		model.set_headlight(true)
		timer = 0
		state = State.THROUGH if required else State.APPROACH

func signal_exit() -> void:
	if can_clear_exit():
		green = true
		if not required:
			state = State.PA
			timer = 0

const APPROACH_SECONDS := 33.0
const APPROACH_BRAKE := 9.0
const DEPART_SPEED := 25.6
const THROUGH_SPEED := 23.0
const STAGING_SECONDS := 4.0
const SPAWN_TUNNEL_Z := RailLayout.PORTAL-6.0
const OUTER_STOP_Z := RailLayout.OUTER
const EXIT_CLEAR_Z := 355.0

func run_up_seconds() -> float:
	if legacy_motion:
		return 26.0 if kind == "goods" else 20.0
	return traction_time

func approach_seconds() -> float:
	if legacy_motion:
		return APPROACH_SECONDS
	return maxf(APPROACH_SECONDS, traction_time + braking_time + 2.0)

func _staging_seconds() -> float:
	if legacy_motion:
		return STAGING_SECONDS
	return 8.5 if kind == "goods" else 6.5

func speed_mps(at: float) -> float:
	if state == State.OUTER:
		return _entry_speed()
	if state not in [State.APPROACH, State.DEPART, State.THROUGH] or not _has_clearance():
		return 0.0
	var before := maxf(0.0,at-0.025)
	return maxf(0.0,(movement(at+0.025)-movement(before))/(at+0.025-before))*motion_rate

# The outer approach is a quadratic stop. If cleared before it finishes,
# carry its remaining speed through the signal instead of restarting.
func _entry_speed() -> float:
	return 2.0 * (outer_z - spawn_z) * (1.0 - staging) / _staging_seconds()

# Integrate smoothstep velocity so traction builds gently from rest and
# tapers off at cruise. Distance stays independent of frame and tick rates.
func _run_distance(at: float, initial: float, cruise: float, rise: float) -> float:
	if at >= rise:
		return cruise * at + (initial - cruise) * rise * 0.5
	var u := at / rise
	return at * (initial + (cruise - initial) * u * u * (1.0 - 0.5 * u))

func route_distance(at: float) -> float:
	var initial := _entry_speed()
	var rise := run_up_seconds()
	if state == State.THROUGH:
		var limit := 17.5 if kind == "goods" and not legacy_motion else THROUGH_SPEED
		return start_distance + _run_distance(at, initial, limit, rise)
	# Solve the area under the speed curve for this exact crossover distance.
	# The final leg integrates the traction curve backwards for a soft stop.
	var duration := approach_seconds()
	var braking := APPROACH_BRAKE if legacy_motion else braking_time
	rise = minf(rise,duration-braking)
	var cruise := (-start_distance-initial*rise*0.5)/(duration-(rise+braking)*0.5)
	if at < duration-braking:
		return start_distance + _run_distance(at,initial,cruise,rise)
	var left := maxf(0.0,duration-at)
	if legacy_motion:
		return -cruise*left*left/(2.0*braking)
	return -_run_distance(left,0.0,cruise,braking)

func movement(at: float) -> float:
	if state == State.DEPART:
		var limit := 18.0 if kind == "goods" and not legacy_motion else DEPART_SPEED
		return _run_distance(at, 0.0, limit, run_up_seconds())
	if state in [State.APPROACH, State.THROUGH]:
		return route_distance(at)
	return 0.0

# Longitudinal distance in the train's own direction, even for south arrivals.
func travel_z(at: float) -> float:
	var d := movement(at)
	if d<0.0:
		return RailLayout.point(route_path,RailLayout.rail(platform),d).z
	if model and model.exit_path:
		return -RailLayout.point(model.exit_path,RailLayout.rail(platform),-d).z
	return d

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
		var next_s := clampf(staging + fractional_seconds / _staging_seconds(), 0.0, 1.0)
		model.position.z = direction*_staging_z(next_s)
		return
	if not _has_clearance():
		return
	var at := timer + fractional_seconds * motion_rate
	match state:
		State.APPROACH, State.THROUGH, State.DEPART:
			var slowing := state == State.APPROACH and at >= approach_seconds()-braking_time
			model.ride(route_path,RailLayout.rail(platform),movement(at),speed_mps(at),slowing)
		State.UNLOAD:
			model.rotation.y = 0.0
			model.open_doors(platform, minf(dwell if blocked else dwell + fractional_seconds, 1.0))
		State.PA:
			model.open_doors(platform, clampf(2.0 - at, 0.0, 1.0))

func step(dt: float) -> void:
	age += dt
	if state == State.OUTER and staging < 1.0 and model != null:
		staging = minf(1.0, staging + dt / _staging_seconds())
		if staging >= 1.0:
			model.set_headlight(false)
		model.position.z = direction*_staging_z(staging)
		start_z = direction*model.position.z
	if not _has_clearance():
		return
	if blocked and state in [State.UNLOAD,State.BOARD,State.PA]:
		return
	timer += dt*motion_rate
	match state:
		State.APPROACH:
			if timer + 0.000001 >= approach_seconds():
				model.ride(route_path,RailLayout.rail(platform),0.0)
				model.set_meta("lane",platform)
				route_path = null
				entry_green = false
				motion_rate = 1.0
				state = State.UNLOAD
				timer = 0
		State.UNLOAD, State.BOARD:
			dwell += dt
			if dwell >= (1.0 if loop_stop else float(spec.dwell)):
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
