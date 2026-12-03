extends StaticBody3D

func recoger(jugador: Node3D):
	Telemetria.evento("weapon_pickup")
	jugador.tiene_pistola = true
	if "arma_actual" in jugador:
		jugador.arma_actual = 1
	if has_node("/root/EstadoNivel"):
		EstadoNivel.registrar_arma_obtenida(EstadoNivel.TipoArma.ARMA_1)
	print("¡Pistola recogida!")
	queue_free()
