extends Node3D

const S := TrainController.State
const Actor := preload("res://Scripts/Passengers/PassengerActor.gd")
const MODELS := [
	preload("res://Models/Passengers/realistic-young-indian-man.glb"),
	preload("res://Models/Passengers/realistic-young-indian-woman.glb"),
	preload("res://Models/Passengers/indian-man-in-kurta.glb"),
	preload("res://Models/Passengers/indian-woman-in-salwar-kameez.glb"),
	preload("res://Models/Passengers/indian-woman-in-saree.glb"),
	preload("res://Models/Passengers/sikh-man-in-turban.glb"),
	preload("res://Models/Passengers/indian-businessman-in-suit.glb")
]
const HEIGHTS := [1.76,1.63,1.72,1.64,1.61,1.84,1.78]
const STEP_UP := 0.28
var camera: Camera3D
var pools: Array[Array] = []
var used := PackedInt32Array()
var visible_load := 0.0
var count := 0
var limit := 0

func setup(view: Camera3D) -> void:
	camera = view
	used.resize(MODELS.size())
	for i in MODELS.size():
		pools.append([])

func _take(style: int) -> Actor:
	var index := used[style]
	if index == pools[style].size():
		var actor := Actor.new()
		add_child(actor)
		actor.setup(MODELS[style],style)
		pools[style].append(actor)
	used[style] += 1
	count += 1
	var passenger: Actor = pools[style][index]
	passenger.show()
	return passenger

func update_people(rail: TimetableManager, fraction: float, quality: int) -> void:
	used.fill(0)
	count = 0
	visible_load = 0.0
	limit = [8,14,24][quality]
	var range_m: float = [42.0,58.0,80.0][quality]
	for t in rail.active:
		if not t.platform or t.required or t.kind=="goods" or not is_instance_valid(t.model):
			continue
		if t.state not in [S.APPROACH,S.UNLOAD,S.BOARD]:
			continue
		var clock := t.timer+fraction*t.motion_rate-t.approach_seconds() if t.state==S.APPROACH else t.dwell+fraction
		var side := RailLayout.side(t.platform)
		var last_z := -1000.0
		for door in t.model.doors:
			if count>=limit:
				break
			var z := float(door.get_meta("berth_z",door.position.z))
			if absf(z-last_z)<2.4 or absf(z)>float(rail.tracks[t.platform].length_m)*0.5-2:
				continue
			last_z = z
			var origin := Vector3(RailLayout.x(t.platform,2.4+float(door.get_meta("offset"))),1.38,z)
			var distance := camera.global_position.distance_to(origin)
			if distance>range_m or not camera.is_position_in_frustum(origin+Vector3.UP):
				continue
			var key := absi(t.uid*97+roundi(z*37))
			var previous := count
			var dwell := float(t.spec.dwell)
			# The centre of each doorway stays free while people get off.
			if clock>=0.95 and clock<minf(8.65,dwell):
				_walk(origin,side,key+13,clock-0.95,7.7,15,true,0,clock)
			for j in range(4 if t.festival else 2):
				if count>=limit:
					break
				var board_at := dwell*0.35+j*1.08+float(key%5)*0.08
				var start := clock+14.0-float(key%6)-j
				if j >= 2:
					start = clock-board_at+4.1
					if start < 0.0:
						continue
				if clock>=board_at+2.85:
					continue
				var offset := (1.05 if j%2==0 else -1.05)*(1.0 if j<2 else 1.75)
				if start<3.8:
					_walk(origin,side,key+j,start,3.8,7,false,offset,clock,true)
				else:
					_walk(origin,side,key+j,clock-board_at,2.85,6,false,offset,clock)
			visible_load += (count-previous)*clampf(1-distance/range_m,0,1)
	for i in pools.size():
		for j in range(used[i],pools[i].size()):
			pools[i][j].hide()

# Local X is distance out from the train, Z runs along the platform.
func _path(u: float, exiting: bool, offset: float, approach: bool) -> Vector3:
	u = clampf(u,0,1)
	if approach:
		return Vector3(2.35+1.3*(1-u),0,offset*(1+3.5*(1-u)))
	if exiting:
		return Vector3(-0.45+minf(4.1,u*8.5),STEP_UP*(1-smoothstep(0.035,0.11,u)),maxf(0,u-0.4)*9.0)
	return Vector3(2.35-3.04*u,STEP_UP*smoothstep(0.68,0.87,u),offset*(1-smoothstep(0,0.63,u)))

func _walk(origin: Vector3, side: int, key: int, elapsed: float, duration: float,
		steps: int, exiting: bool, offset: float, clock: float, approach := false) -> void:
	var style := key%MODELS.size()
	var actor := _take(style)
	var u := clampf(elapsed/duration,0,1)
	var phase := u*steps
	var point := _path(u,exiting,offset,approach)
	var direction := (_path(u+0.075,exiting,offset,approach)-_path(u-0.075,exiting,offset,approach)).normalized()
	direction.y = 0
	direction = direction.normalized()
	var yaw := atan2(side*direction.x,direction.z)
	if not exiting and not approach:
		yaw = lerp_angle(-side*PI/2,yaw,smoothstep(-0.55,0.2,elapsed))
	elif approach:
		yaw = lerp_angle(yaw,-side*PI/2,smoothstep(0.84,1.0,u))
	actor.position = origin+Vector3(side*point.x,point.y,point.z)
	var left := _foot(phase,0,steps,point,direction,exiting,offset,approach)
	var right := _foot(phase,1,steps,point,direction,exiting,offset,approach)
	var motion := smoothstep(0,0.6,phase)*smoothstep(0,0.6,steps-phase)
	var lean := motion*(0.055+0.16*sin(PI*point.y/STEP_UP))
	var height: float = HEIGHTS[style]+(key%9-4)*0.009
	actor.pose(height,yaw,clock+key%17,phase,lean,left,right,motion)

func _foot(phase: float, parity: int, steps: int, point: Vector3, direction: Vector3,
		exiting: bool, offset: float, approach: bool) -> Vector2:
	var begin := floorf((phase-parity)/2.0)*2+parity
	var swing := clampf(phase-begin,0,1)
	var a := _path((begin-0.5)/steps,exiting,offset,approach)
	var b := _path((begin+1.5)/steps,exiting,offset,approach)
	if begin<=1:
		a = _path(0,exiting,offset,approach)
	if begin<0:
		b = _path(0,exiting,offset,approach)
	if begin>=steps:
		a = _path(1,exiting,offset,approach)
	if begin+1>=steps-1:
		b = _path(1,exiting,offset,approach)
	var shoe := a.lerp(b,smoothstep(0,1,swing))
	shoe.y += sin(PI*swing)*(0.085+absf(a.y-b.y)*0.38)
	return Vector2((shoe-point).dot(direction),shoe.y-point.y)
