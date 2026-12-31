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
