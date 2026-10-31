extends StaticBody3D

@export var nombre_objeto := "Botiquin"
@export var cantidad_curacion := 35

func recoger(jugador: Node3D):
	if jugador.salud_actual >= jugador.salud_maxima:
		print("Salud al máximo: el botiquín se queda donde está")
		return
	
	# El servidor cuenta "medkit"; curar() además registra "heal"
	Telemetria.evento("medkit", {"amount": cantidad_curacion})
	jugador.curar(cantidad_curacion)
	print("Botiquín usado: +", cantidad_curacion)
	queue_free()
