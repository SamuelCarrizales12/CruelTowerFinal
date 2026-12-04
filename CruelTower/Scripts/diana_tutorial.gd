extends StaticBody3D
## Diana de práctica para el Área de Tiro / Tutorial.
## Responde a recibir_dano() SIN pertenecer al grupo "enemigos" y SIN activar ha_matado.

signal impactada(diana: Node3D)

@onready var disco: MeshInstance3D = $Disco
@onready var centro: MeshInstance3D = $Centro
@onready var etiqueta: Label3D = $Label3D

var ya_impactada: bool = false


func _ready() -> void:
	# Asegurar materiales independientes por instancia
	if disco and disco.material_override:
		disco.material_override = disco.material_override.duplicate()
	if centro and centro.material_override:
		centro.material_override = centro.material_override.duplicate()


func recibir_dano(_cantidad: int, _direccion_impacto: Vector3 = Vector3.ZERO, _atacante: Node3D = null) -> void:
	if ya_impactada:
		return
	ya_impactada = true

	if disco and disco.material_override is StandardMaterial3D:
		var mat := disco.material_override as StandardMaterial3D
		mat.albedo_color = Color(0.18, 0.78, 0.35, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.1, 0.55, 0.2, 1.0)
	if centro and centro.material_override is StandardMaterial3D:
		var mat_c := centro.material_override as StandardMaterial3D
		mat_c.albedo_color = Color(0.85, 1.0, 0.85, 1.0)
	if etiqueta:
		etiqueta.text = "OK"
		etiqueta.modulate = Color(0.4, 1.0, 0.5, 1.0)

	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.18, 1.18, 1.18), 0.08)
	tw.tween_property(self, "scale", Vector3.ONE, 0.16)

	impactada.emit(self)
