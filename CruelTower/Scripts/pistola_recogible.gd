extends StaticBody3D

func obtener_texto_interaccion(_jugador: Node3D = null) -> String:
	if has_node("/root/Controles") and Controles.es_tactil():
		return "Toca [ E ] para tomar Arma 1 (Pistola)"
	return "Presiona [ E ] para tomar Arma 1 (Pistola)"

func recoger(jugador: Node3D):
	if jugador.has_method("desbloquear_arma_1"):
		jugador.desbloquear_arma_1()
	else:
		Telemetria.evento("weapon_pickup", {"weapon": 1})
		jugador.tiene_pistola = true
		if "arma_actual" in jugador:
			jugador.arma_actual = 1
		if has_node("/root/EstadoNivel"):
			EstadoNivel.registrar_arma_obtenida(EstadoNivel.TipoArma.ARMA_1)
	print("¡Pistola (Arma 1) recogida!")
	queue_free()
