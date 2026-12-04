extends Node3D
## Controlador del Área de Tiro / Tutorial inicial.
## Conecta las dianas hijas y guía al jugador con avisos en el HUD sin bloquearle el paso.

signal tutorial_completado

var total_dianas: int = 0
var dianas_acertadas: int = 0
var completado: bool = false


func _ready() -> void:
	for hijo in get_children():
		if hijo.has_signal("impactada"):
			total_dianas += 1
			hijo.impactada.connect(_on_diana_impactada)

	if has_node("/root/EstadoNivel"):
		EstadoNivel.arma_obtenida.connect(_on_arma_obtenida)


func _on_arma_obtenida(tipo_arma: int) -> void:
	if tipo_arma == EstadoNivel.TipoArma.ARMA_1 and not completado and total_dianas > 0:
		_avisar_jugador("Área de tiro: apunta (Clic Der.) y acierta a las %d dianas (%d/%d)." % [total_dianas, dianas_acertadas, total_dianas], 4.5)


func _on_diana_impactada(_diana: Node3D) -> void:
	if completado:
		return
	dianas_acertadas += 1
	if dianas_acertadas >= total_dianas:
		completado = true
		if has_node("/root/Telemetria"):
			Telemetria.evento("tutorial_shooting_complete", {"targets": total_dianas})
		_avisar_jugador("¡Tutorial de tiro completado (%d/%d)! Consejo: llegar al jardín sin matar desbloquea el Arma 2." % [dianas_acertadas, total_dianas], 5.5)
		tutorial_completado.emit()
	else:
		_avisar_jugador("Diana acertada (%d/%d). Prueba apuntar con Clic Der. para las más altas." % [dianas_acertadas, total_dianas], 3.0)


func _avisar_jugador(texto: String, duracion: float = 3.5) -> void:
	var jugador := get_tree().get_first_node_in_group("jugador")
	if jugador and jugador.has_method("mostrar_aviso_hud"):
		jugador.mostrar_aviso_hud(texto, duracion)
