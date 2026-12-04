extends StaticBody3D
## Diana de práctica para el Área de Tiro / Tutorial.
## Responde a recibir_dano() SIN pertenecer al grupo "enemigos" y SIN activar ha_matado.
## Al recibir un disparo se abate cayendo hacia atrás sobre su bisagra en la base (y = 0).

signal impactada(diana: Node3D)

@export var altura_poste: float = 1.45
@export var angulo_caida_grados: float = 88.0

@onready var colision: CollisionShape3D = $CollisionShape3D
@onready var poste: MeshInstance3D = $Poste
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
	_aplicar_altura_poste()


func _aplicar_altura_poste() -> void:
	var h: float = maxf(altura_poste, 0.6)
	if poste:
		var box := BoxMesh.new()
		box.size = Vector3(0.12, h, 0.12)
		poste.mesh = box
		poste.position = Vector3(0.0, h * 0.5, 0.12)
	if colision:
		colision.position = Vector3(0.0, h, 0.0)
	if disco:
		disco.position = Vector3(0.0, h, 0.0)
	if centro:
		centro.position = Vector3(0.0, h, 0.0)
	if etiqueta:
		etiqueta.position = Vector3(0.0, h + 0.65, 0.0)


func recibir_dano(_cantidad: int, _direccion_impacto: Vector3 = Vector3.ZERO, _atacante: Node3D = null) -> void:
	if ya_impactada:
		return
	ya_impactada = true

	if colision:
		colision.set_deferred("disabled", true)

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

	# Animación de impacto + caída hacia atrás (+Z) con rebote al golpear el suelo
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", deg_to_rad(14.0), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation:x", deg_to_rad(angulo_caida_grados), 0.42).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	impactada.emit(self)
