class_name PassengerAI
extends RefCounted

const LIMIT := 192
const S := TrainController.State
var ops
var people: Array[Dictionary] = []
var pool: Array[Dictionary] = []
var spawn := 0.0
var gate := PackedFloat32Array()
var ranks := PackedInt32Array()
var waiting := 0
var boarded := 0
var lost := 0
var wait_total := 0.0
var entries := 0
var arrivals := {}
var visuals: MultiMesh
var rng := RandomNumberGenerator.new()
const OUTFITS := ["bd503b","137985","314a78","d5a136","ece0ca","456147","713e77"]

func setup(owner_ops, world: Node3D) -> void:
	ops = owner_ops
	gate.resize(RailLayout.COUNT)
	ranks.resize(RailLayout.COUNT)
	for i in LIMIT:
		pool.append({})
	var group := MultiMeshInstance3D.new()
	visuals = MultiMesh.new()
	visuals.transform_format = MultiMesh.TRANSFORM_3D
	visuals.use_colors = true
	visuals.instance_count = LIMIT*6
	visuals.visible_instance_count = 0
	var body := CapsuleMesh.new()
	body.radius = 0.5
	body.height = 2.0
	body.radial_segments = 8
	body.rings = 3
	var fabric := StandardMaterial3D.new()
	fabric.vertex_color_use_as_albedo = true
	body.material = fabric
	visuals.mesh = body
	group.multimesh = visuals
	group.visibility_range_end = 125
	world.add_child(group)

func reset() -> void:
	pool.append_array(people)
	people.clear()
	arrivals.clear()
	visuals.visible_instance_count = 0
	wait_total = 0
	lost = 0
	boarded = 0
	entries = 0
	waiting = 0
	spawn = 0
	gate.fill(0)

func add(lane: int, exiting := false) -> void:
	if pool.is_empty():
		return
	var p: Dictionary = pool.pop_back()
	var side := RailLayout.side(lane)
	p.lane = lane
	p.state = "exit" if exiting else "queue"
	p.age = 0.0
	p.x = RailLayout.x(lane,4.4 if exiting else 13.1)
	p.z = rng.randf_range(-10,10) if exiting else rng.randf_range(-1,1)
	p.slot = rng.randf_range(-14,14)
	p.color = OUTFITS[rng.randi_range(0,OUTFITS.size()-1)]
	p.patience = rng.randf_range(18,34)
	p.mood = "Neutral"
	p.walk = 0.0
	p.height = rng.randf_range(0.92,1.08)
	people.append(p)

func waiting_on(lane: int) -> int:
	var count := 0
	for p in people:
		if int(p.lane) == lane and p.state in ["queue", "wait", "board", "retail"]:
			count += 1
	return count

func _remove(i: int) -> void:
	pool.append(people[i])
	people.remove_at(i)

func step(dt: float) -> void:
	var game = ops.game
	var rail: TimetableManager = game.rail
	var active_services := 0
	var approaching_outer := 0
	for service in rail.active:
		if service.required or service.kind == "goods":
			continue
		if service.platform and service.state in [S.APPROACH, S.UNLOAD, S.BOARD, S.READY]:
			active_services += 1
		elif not service.platform and service.state in [S.OUTER, S.HELD]:
			approaching_outer += 1
	var demand_mult := 1.0 + minf(1.8, active_services * 0.38 + approaching_outer * 0.15)
	var rate := (1.1 if ops.peak() else 0.55) * demand_mult
	if ops.events.surge > 0:
		rate *= 3.2
	spawn -= dt*rate*(0.7+game.rating.stars*0.12)
	var spawned_this_step := 0
	while spawn <= 0 and spawned_this_step < 3:
		var destination_lane := rng.randi_range(1,RailLayout.COUNT)
		# Send most passengers to an actual approaching or boarding service.
		if rng.randf()<0.88:
			var options := 0
			for service in rail.active:
				if service.platform and not service.required and service.kind != "goods" and service.state in [S.APPROACH,S.UNLOAD,S.BOARD,S.READY]:
					options += 1
					if rng.randi_range(1,options)==1:
						destination_lane = service.platform
		add(destination_lane)
		spawn += 1.0
		spawned_this_step += 1
	if spawn < -1.0:
		spawn = -1.0
	for t in rail.active:
		var arrival_key: String = str(t.uid) if t.uid > 0 else String(t.id)
		if t.state == S.UNLOAD and t.kind != "goods" and not arrivals.has(arrival_key):
			arrivals[arrival_key] = true
			var alight_count := (5 if t.kind == "local" else 7) if game.cycle.period == "Evening peak" else (6 if t.kind == "local" else 10)
			for j in alight_count:
				add(t.platform,true)
	ranks.fill(0)
	var speed := 1.9 if ops.has_upgrade("stairs") else 1.55
	if ops.events.weather == "Rain":
		speed *= 0.75
	if ops.events.has("Escalator jam"):
		speed *= 0.55
	for n in RailLayout.COUNT:
		gate[n] -= dt
	waiting = 0
	var i := 0
	while i < people.size():
		var p := people[i]
		var lane := int(p.lane)
		var side := RailLayout.side(lane)
		var base := RailLayout.origin(lane)
		var t: TrainController = rail.occupant(lane)
		var target := Vector2(p.x,p.z)
		p.age += dt
		match p.state:
			"queue":
				waiting += 1
				var rank: int = ranks[lane-1]
				ranks[lane-1] += 1
				target = Vector2(base+side*(11.4+minf(rank,2)*0.6),maxf(0,rank-2)*0.65)
				var ratio: float = p.age/p.patience
				p.mood = "Frustrated" if ratio>0.75 else ("Hurried" if ratio>0.45 else "Neutral")
				if ratio >= 1.0:
					lost += 1
					game.rating.complaints += 1
					p.state = "exit"
				elif rank == 0 and gate[lane-1]<=0 and absf(p.x-base-side*11.4)<0.15:
					var interval: float = 1.65 - ops.benefit("gates",0.55) - ops.benefit("kiosk",0.25) - ops.benefit("entry",0.35)
					if ops.events.has("Gate jam",lane) or ops.events.has("Unattended bag",lane):
						interval *= 6
					if ops.events.power>0:
						interval *= 2
					gate[lane-1] = 0.32 if ops.overflow>0 else interval
					wait_total += p.age
					entries += 1
					game.economy.post(&"fares",5)
					game.audio.cue("scan",Vector3(p.x,2,p.z))
					p.age = 0.0
					p.state = "retail" if ops.retail_chance()>rng.randf() else "wait"
			"retail":
				target = Vector2(base+side*11.6,-5)
				if p.age >= 4:
					game.economy.post(&"retail",roundi(4+game.rating.stars+ops.benefit("shop",5)))
					game.audio.cue("purchase",Vector3(p.x,2,p.z))
					p.state = "wait"
					p.age = 0.0
			"wait":
				var sit: bool = ops.has_upgrade("bench") and absf(p.slot)<3
				target = Vector2(base+side*(8.4 if sit else 6.3+fmod(absf(p.slot),1.7)),p.slot)
				if t and t.state in [S.BOARD,S.READY]:
					p.state = "board"
				elif p.age > 60 + ops.benefit("lounge",25) + ops.benefit("bench",15):
					p.state = "exit"
					game.rating.complaints += 1
			"board":
				target = Vector2(base+side*3.9,p.z)
				if not t or t.state not in [S.BOARD,S.READY,S.PA]:
					p.state = "wait"
				elif absf(p.x-base)<4.22:
					boarded += 1
					_remove(i)
					continue
			"exit":
				target = Vector2(base+side*13.6,2)
				if absf(p.x-base)>13.38:
					_remove(i)
					continue
		var origin := Vector2(p.x,p.z)
		var dest := origin.move_toward(target,dt*speed*(1.3 if ops.has_upgrade("boards") else 1.0))
		p.walk = p.walk+dt*9 if origin.distance_to(dest)>0.01 else 0.0
		p.x = dest.x
		p.z = dest.y
		i += 1
	draw_people()

func _part(index: int, pos: Vector3, size: Vector3, color: Color, swing := 0.0) -> void:
	visuals.set_instance_transform(index,Transform3D(Basis(Vector3.RIGHT,swing)*Basis.from_scale(size),pos))
	visuals.set_instance_color(index,color)

func draw_people() -> void:
	var k := 0
	for p in people:
		var h := float(p.height)
		var pos := Vector3(p.x,1.4,p.z)
		var shirt := Color(p.color)
		var swing := sin(float(p.walk))*0.42
		_part(k,pos+Vector3.UP*1.58*h,Vector3(0.23,0.15,0.24),Color("a76746"))
		_part(k+1,pos+Vector3.UP*1.13*h,Vector3(0.4,0.36,0.29),shirt)
		for j in 2:
			var d := j*2-1
			_part(k+2+j,pos+Vector3(0.108*d,0.45*h,0),Vector3(0.16,0.45*h,0.17),Color("253143"),d*swing)
			_part(k+4+j,pos+Vector3(0.225*d,1.1*h,0),Vector3(0.11,0.32,0.12),shirt,-d*swing)
		k += 6
	visuals.visible_instance_count = k
