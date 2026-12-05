extends Node3D

@export var foliage_radius_range := Vector2(0.8, 1.25)
@export var foliage_dark := Color(0.10, 0.28, 0.12)
@export var foliage_light := Color(0.20, 0.42, 0.17)

func _ready() -> void:
	var leaves: MeshInstance3D = $Leaves
	var foliage_mesh := leaves.mesh.duplicate() as CylinderMesh
	foliage_mesh.bottom_radius = randf_range(
		foliage_radius_range.x, foliage_radius_range.y
	)

	var foliage_material := foliage_mesh.material.duplicate() as StandardMaterial3D
	foliage_material.albedo_color = foliage_dark.lerp(foliage_light, randf())
	foliage_mesh.material = foliage_material
	leaves.mesh = foliage_mesh

	var bushes: MeshInstance3D = $bushes
	var bush_mesh := bushes.mesh.duplicate() as SphereMesh
	foliage_mesh.bottom_radius = randf_range(
		foliage_radius_range.x, foliage_radius_range.y
	)

	var bush_material := bush_mesh.material.duplicate() as StandardMaterial3D
	bush_material.albedo_color = foliage_dark.lerp(foliage_light, randf())
	bush_mesh.material = bush_material
	leaves.mesh = bush_mesh

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
