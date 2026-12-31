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
	return state == State.OUTER and not green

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

func route(track: int, world: Node3D) -> void:
	var target_outer := OUTER_STOP_Z - length_m * 0.5
	var hidden_spawn := SPAWN_TUNNEL_Z - length_m * 0.5
	if model == null:
		model = IndianTrain.new()
		world.add_child(model)
		model.build(self)
		model.position = Vector3(RailLayout.rail(track), 0, hidden_spawn)
		model.rotation.y = 0.0
		spawn_z = hidden_spawn
		staging = 0.0
	else:
		# Keep the train on its current track while waiting at red so it visibly
		# steers across the crossover throat when Entry is cleared (no teleport).
		spawn_z = model.position.z
		staging = 1.0 if absf(model.position.z - target_outer) < 1.0 else 0.0
	outer_z = target_outer
	model.set_meta("lane", track)
	model.set_meta("train_id", id)
	start_z = model.position.z
	start_x = model.position.x
	platform = track
	state = State.OUTER
	timer = 0
	entry_green = false
	green = false

func can_clear_entry() -> bool:
	return platform>0 and state==State.OUTER and not entry_green and (required==0 or green)

func can_clear_exit() -> bool:
	return platform>0 and not green and (state==State.READY or (required!=0 and state==State.OUTER))

func signal_entry() -> void:
	if can_clear_entry():
		entry_green = true
		if model != null:
			start_z = model.position.z
			start_x = model.position.x
		timer = 0
		state = State.THROUGH if required else State.APPROACH

func signal_exit() -> void:
	if can_clear_exit():
		green = true
		if not required:
			state = State.PA
			timer = 0

const APPROACH_SECONDS := 15.0
const THROUGH_SPEED := 23.0
const STAGING_SECONDS := 4.0
const SPAWN_TUNNEL_Z := -198.0
const OUTER_STOP_Z := -105.0
const EXIT_CLEAR_Z := 208.0

func travel_z(at: float) -> float:
	match state:
		State.APPROACH:
			var remaining := maxf(0.0, 1.0 - at / APPROACH_SECONDS)
			return start_z * remaining * remaining
		State.DEPART:
			return 1.6 * at * at if at < 8.0 else 102.4 + 25.6 * (at - 8.0)
		State.THROUGH:
			return start_z + THROUGH_SPEED * at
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
	if state == State.OUTER and platform > 0 and staging < 1.0:
		var next_s := clampf(staging + fractional_seconds / STAGING_SECONDS, 0.0, 1.0)
		model.position.z = _staging_z(next_s)
		return
	if not _has_clearance():
		return
	var at := timer + fractional_seconds * motion_rate
	match state:
		State.APPROACH:
			var lane := RailLayout.rail(platform)
			var u := at / APPROACH_SECONDS
			var x := lerpf(start_x, lane, smoothstep(0.0, 0.48, u))
			var z := travel_z(at)
			var dt_yaw := 0.12
			var u2 := clampf((at + dt_yaw) / APPROACH_SECONDS, 0.0, 1.0)
			var x2 := lerpf(start_x, lane, smoothstep(0.0, 0.48, u2))
			var z2 := travel_z(minf(APPROACH_SECONDS, at + dt_yaw))
			var dz := z2 - z
			model.position = Vector3(x, 0, z)
			if absf(dz) > 0.001:
				model.rotation.y = clampf(atan2(x2 - x, dz), -0.32, 0.32)
		State.THROUGH:
			var lane := RailLayout.rail(platform)
			var progress := clampf(at / 5.5, 0.0, 1.0)
			var x := lerpf(start_x, lane, smoothstep(0.0, 1.0, progress))
			var z := travel_z(at)
			var p2 := clampf((at + 0.12) / 5.5, 0.0, 1.0)
			var x2 := lerpf(start_x, lane, smoothstep(0.0, 1.0, p2))
			var z2 := travel_z(at + 0.12)
			var dz := z2 - z
			model.position = Vector3(x, 0, z)
			if absf(dz) > 0.001:
				model.rotation.y = clampf(atan2(x2 - x, dz), -0.32, 0.32)
		State.DEPART:
			model.position.z = travel_z(at)
			model.rotation.y = 0.0
		State.UNLOAD:
			model.rotation.y = 0.0
			model.open_doors(platform, minf(dwell if blocked else dwell + fractional_seconds, 1.0))
		State.PA:
			model.open_doors(platform, clampf(2.0 - at, 0.0, 1.0))

func step(dt: float) -> void:
	age += dt
	if state == State.OUTER and platform > 0 and staging < 1.0 and model != null:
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
				model.position = Vector3(RailLayout.rail(platform), 0, 0)
				model.rotation.y = 0.0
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
