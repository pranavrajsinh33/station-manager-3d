class_name RailLayout
extends RefCounted

# Four pairs of running lines. Each platform lies outside its pair.
const COUNT := 8
const SPACING := 28.0
const EDGE := 42.0
const STAIRS := [-54.0,-28.0,0.0,28.0,54.0]

static func origin(lane: int) -> float:
	return floori((lane-1)/2.0)*SPACING-EDGE

static func side(lane: int) -> int:
	return -1 if lane%2==1 else 1

static func x(lane: int, offset: float) -> float:
	return origin(lane)+side(lane)*offset

static func rail(lane: int) -> float:
	return x(lane,2.4)

static func stairs(x_pos: float) -> float:
	return STAIRS[clampi(roundi(x_pos/SPACING)+2,0,4)]

# North approach. Distances are signed metres along the route, zero at berth.
# Both diagonal ladders have a common slope, so longer moves share the same
# straight rail between turnouts. Short moves join the two easements directly.
const NORTH := -300
const SOUTH := -94
const PORTAL := -349.0
const SLOPE := 0.55
const LEAD := 42.0
const OUTER := -305.0

static func crossover_x(source: float, target: float, z: float) -> float:
	var direction := signf(target-source)
	var gap := absf(target-source)
	var begin := NORTH + (rail(COUNT)+direction*source)/SLOPE
	var span := gap/SLOPE + LEAD
	var u := clampf(z-begin,0.0,span)
	var ramp := minf(LEAD,span*0.5)
	var speed := gap/(span-ramp)
	var run := speed*(u-ramp*0.5)
	if u<ramp:
		run = speed*u*u/(2.0*ramp)
	elif u>span-ramp:
		run = gap-speed*(span-u)*(span-u)/(2.0*ramp)
	return source+direction*run

static func crossover(source: float, target: float) -> Curve3D:
	if is_equal_approx(source,target):
		return null
	var path := Curve3D.new()
	path.bake_interval = 0.35
	path.up_vector_enabled = false
	for z in range(NORTH,SOUTH+1):
		path.add_point(Vector3(crossover_x(source,target,z),0,z))
	return path

static func distance_at_start(path: Curve3D, z: float) -> float:
	return z if not path else z-NORTH+SOUTH-path.get_baked_length()

static func point(path: Curve3D, target: float, distance: float) -> Vector3:
	if not path or distance>=SOUTH:
		return Vector3(target,0,distance)
	var offset := path.get_baked_length()+distance-SOUTH
	if offset<=0.0:
		return path.get_point_position(0)+Vector3.BACK*offset
	return path.sample_baked(offset)
