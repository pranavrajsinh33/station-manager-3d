extends MultiMeshInstance3D

var drops := ShaderMaterial.new()
var runoff: MultiMeshInstance3D
var drip_material := ShaderMaterial.new()

# One instanced draw. The shader clips drops below the platform canopies.
func setup() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.022,0.42)
	drops.shader = preload("res://Shaders/Rain.gdshader")
	mesh.material = drops
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = 10500
	multimesh.custom_aabb = AABB(Vector3(-99,0,-160),Vector3(198,24,320))
	var rng := RandomNumberGenerator.new()
	rng.seed = 381
	for i in multimesh.instance_count:
		var point := Vector3(rng.randf_range(-96,96),rng.randf_range(0,22),rng.randf_range(-160,160))
		multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,point))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Interleave edges and lanes so low quality retains the full coverage.
	var streak := QuadMesh.new()
	streak.size = Vector2(0.025,0.25)
	drip_material.shader = drops.shader
	drip_material.set_shader_parameter("runoff",true)
	streak.material = drip_material
	var batch := MultiMesh.new()
	batch.mesh = streak
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.instance_count = 640
	batch.custom_aabb = AABB(Vector3(-56,0,-36),Vector3(112,7,72))
	for i in batch.instance_count:
		var lane := 1+i%8
		var edge := 5.0 if i%16<8 else 13.2
		var pos := Vector3(RailLayout.x(lane,edge),rng.randf_range(0.0,4.9),rng.randf_range(-33.95,33.95))
		batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,pos))
	runoff = MultiMeshInstance3D.new()
	runoff.multimesh = batch
	runoff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(runoff)

func configure(amount: float, quality: int) -> void:
	visible = amount > 0.01
	if not visible:
		return
	if not multimesh:
		setup()
	multimesh.visible_instance_count = roundi(float([3400,6800,10500][quality])*sqrt(amount))
	runoff.multimesh.visible_instance_count = roundi(float([128,320,640][quality])*amount)
	drops.set_shader_parameter("strength",amount)
	drip_material.set_shader_parameter("strength",amount)
