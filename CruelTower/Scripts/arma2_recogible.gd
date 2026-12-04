extends StaticBody3D
## Arma 2 (Cazapasilleros): solo puede obtenerse llegando sin haber matado ningún enemigo.
## Requerida para eliminar a los enemigos "pasilleros" y completar el 100%.

@onready var visual: Node3D = $Visual
@onready var luz: OmniLight3D = $OmniLight3D
@onready var etiqueta: Label3D = $Label3D
@onready var malla: MeshInstance3D = $Visual/MeshArma2

var _tiempo: float = 0.0
var _y_base: float = 0.0
var _sellada: bool = false


func _ready() -> void:
	if visual:
		_y_base = visual.position.y
	if has_node("/root/EstadoNivel"):
		EstadoNivel.progreso_actualizado.connect(_on_progreso_actualizado)
	_actualizar_estado_visual()


func _process(delta: float) -> void:
	_tiempo += delta
	if visual:
		visual.rotation.y += delta * 1.4
		visual.position.y = _y_base + sin(_tiempo * 2.5) * 0.12


func obtener_texto_interaccion(_jugador: Node3D = null) -> String:
	_actualizar_estado_visual()
	if _sellada:
		return "Arma 2 SELLADA (solo disponible llegando sin matar)"
	if has_node("/root/Controles") and Controles.es_tactil():
		return "Toca [ E ] para tomar Arma 2 (Cazapasilleros)"
	return "Presiona [ E ] para tomar Arma 2 (Cazapasilleros)"


func recoger(jugador: Node3D) -> void:
	_actualizar_estado_visual()
	if _sellada:
		if jugador and jugador.has_method("mostrar_aviso_hud"):
			jugador.mostrar_aviso_hud("Arma 2 sellada: debes llegar hasta aquí sin matar ningún enemigo.", 3.5)
		_destello_bloqueado()
		return

	if jugador and jugador.has_method("desbloquear_arma_2"):
		jugador.desbloquear_arma_2()
	elif jugador:
		if "tiene_arma_2" in jugador:
			jugador.tiene_arma_2 = true
		if "arma_actual" in jugador:
			jugador.arma_actual = 2
		if has_node("/root/EstadoNivel"):
			EstadoNivel.registrar_arma_obtenida(EstadoNivel.TipoArma.ARMA_2)

	print("¡Arma 2 (Cazapasilleros) obtenida!")
	queue_free()


func _on_progreso_actualizado(_resumen: Dictionary) -> void:
	_actualizar_estado_visual()


func _actualizar_estado_visual() -> void:
	if has_node("/root/EstadoNivel"):
		_sellada = not EstadoNivel.puede_obtener_arma_2()
	else:
		_sellada = false

	if etiqueta:
		if _sellada:
			etiqueta.text = "ARMA 2\n[SELLADA]"
			etiqueta.modulate = Color(1.0, 0.35, 0.35, 1.0)
		else:
			etiqueta.text = "ARMA 2\n(Cazapasilleros)"
			etiqueta.modulate = Color(0.35, 0.95, 1.0, 1.0)

	if luz:
		luz.light_color = Color(0.95, 0.25, 0.25) if _sellada else Color(0.25, 0.9, 1.0)

	if malla and malla.material_override is StandardMaterial3D:
		var mat := malla.material_override as StandardMaterial3D
		if _sellada:
			mat.albedo_color = Color(0.45, 0.15, 0.15, 1.0)
			mat.emission = Color(0.65, 0.1, 0.1, 1.0)
		else:
			mat.albedo_color = Color(0.2, 0.85, 1.0, 1.0)
			mat.emission = Color(0.2, 0.75, 1.0, 1.0)


func _destello_bloqueado() -> void:
	if not luz:
		return
	var energia_orig := luz.light_energy
	var tw := create_tween()
	tw.tween_property(luz, "light_energy", energia_orig * 3.0, 0.1)
	tw.tween_property(luz, "light_energy", energia_orig, 0.25)
