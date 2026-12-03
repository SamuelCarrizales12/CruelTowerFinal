extends Node3D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if has_node("/root/EstadoNivel"):
		EstadoNivel.iniciar_nivel(self)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_area_3d_body_entered(body: Node3D) -> void:
	if body.is_in_group("jugador"):
		print("¡El jugador ha entrado en la zona!")
		
		# --- AQUÍ TU EVENTO ---
		# Ejemplo: Hacer aparecer enemigos, cerrar una puerta, reproducir un sonido, etc.
		
		# (Opcional) Si quieres que la zona solo se active una vez y se borre:
		queue_free()
