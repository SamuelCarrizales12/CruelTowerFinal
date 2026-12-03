extends StaticBody3D

@export var nombre_objeto: String = "Objeto Misterioso"
@export var imagen_objeto: Texture2D

@onready var sprite = $Sprite3D

var _ya_recogido := false

func _ready():
	add_to_group("coleccionables")
	if imagen_objeto != null:
		sprite.texture = imagen_objeto

func recibir_dano(_cantidad: int, _direccion_impacto: Vector3 = Vector3.ZERO, atacante: Node3D = null):
	if _ya_recogido:
		return
	var jugador := _resolver_jugador(atacante)
	if jugador != null:
		recoger(jugador)

func recoger(jugador: Node3D):
	if _ya_recogido:
		return
	_ya_recogido = true
	
	Telemetria.evento("collectible", {"name": nombre_objeto})
	jugador.coleccionables_obtenidos.append(nombre_objeto)
	if has_node("/root/EstadoNivel"):
		EstadoNivel.registrar_coleccionable("%s#%d" % [nombre_objeto, get_instance_id()], "N1")
	
	print("¡Has encontrado: ", nombre_objeto, "!")
	print("Tu mochila ahora tiene: ", jugador.coleccionables_obtenidos)
	
	queue_free()

func _resolver_jugador(atacante: Node3D) -> Node3D:
	if is_instance_valid(atacante):
		if atacante.is_in_group("jugador") or atacante.has_method("curar"):
			return atacante
		if atacante.get_parent() != null and (atacante.get_parent().is_in_group("jugador") or atacante.get_parent().has_method("curar")):
			return atacante.get_parent()
	return get_tree().get_first_node_in_group("jugador") as Node3D
