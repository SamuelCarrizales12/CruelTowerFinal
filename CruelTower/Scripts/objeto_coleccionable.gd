extends StaticBody3D
## Coleccionable del nivel con clasificación de altura/visibilidad (N1, N2, N3).
## Puede recogerse interactuando con [E] de cerca o disparándole (ideal para N2 y N3).

@export var nombre_objeto: String = "Objeto Misterioso"
@export var imagen_objeto: Texture2D
@export_enum("N1", "N2", "N3") var nivel_altura: String = "N1"
@export var id_unico: String = ""
@export var flotacion_suave: bool = true

@onready var sprite: Sprite3D = $Sprite3D
@onready var colision: CollisionShape3D = $CollisionShape3D

var _ya_recogido := false
var _tiempo := 0.0
var _y_sprite_base := 0.0


func _ready() -> void:
	add_to_group("coleccionables")
	if id_unico.strip_edges() == "":
		id_unico = "%s#%d" % [name, get_instance_id()]

	if sprite != null:
		if imagen_objeto != null:
			sprite.texture = imagen_objeto
		_y_sprite_base = sprite.position.y
		_aplicar_estilo_nivel()


func _process(delta: float) -> void:
	if _ya_recogido or not flotacion_suave or sprite == null:
		return
	_tiempo += delta
	var amp := 0.06 if nivel_altura == "N3" else 0.1
	sprite.position.y = _y_sprite_base + sin(_tiempo * 2.2) * amp


func _aplicar_estilo_nivel() -> void:
	match nivel_altura:
		"N1":
			sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
		"N2":
			sprite.modulate = Color(1.0, 0.96, 0.84, 1.0)
			if colision != null:
				colision.scale = Vector3(0.28, 0.28, 0.28)
		"N3":
			# Más discreto en altura ("poco visible"), pero con colisión justa al apuntar
			sprite.scale = Vector3(0.085, 0.085, 0.085)
			sprite.modulate = Color(0.86, 0.92, 1.0, 0.92)
			if colision != null:
				colision.scale = Vector3(0.36, 0.36, 0.36)


func obtener_texto_interaccion(_jugador: Node3D = null) -> String:
	var verbo := "Toca" if (has_node("/root/Controles") and Controles.es_tactil()) else "Presiona"
	return "%s [ E ] para recoger %s [%s]" % [verbo, nombre_objeto, nivel_altura]


func recibir_dano(_cantidad: int, _direccion_impacto: Vector3 = Vector3.ZERO, atacante: Node3D = null) -> void:
	if _ya_recogido:
		return
	var jugador := _resolver_jugador(atacante)
	if jugador != null:
		recoger(jugador)


func recoger(jugador: Node3D) -> void:
	if _ya_recogido:
		return
	_ya_recogido = true

	if has_node("/root/Telemetria"):
		Telemetria.evento("collectible", {
			"name": nombre_objeto,
			"level": nivel_altura,
			"id": id_unico
		}, global_position)

	if jugador != null and "coleccionables_obtenidos" in jugador:
		jugador.coleccionables_obtenidos.append(nombre_objeto)

	var recogidos := 0
	var total := 0
	if has_node("/root/EstadoNivel"):
		EstadoNivel.registrar_coleccionable(id_unico, nivel_altura)
		recogidos = EstadoNivel.coleccionables_recogidos.size()
		total = EstadoNivel.total_coleccionables

	if jugador != null and jugador.has_method("mostrar_aviso_hud"):
		if total > 0:
			jugador.mostrar_aviso_hud("Coleccionable [%s]: %s (%d / %d)" % [nivel_altura, nombre_objeto, recogidos, total], 3.2)
		else:
			jugador.mostrar_aviso_hud("Coleccionable [%s]: %s" % [nivel_altura, nombre_objeto], 3.2)

	print("¡Has encontrado [%s]: %s!" % [nivel_altura, nombre_objeto])
	queue_free()


func _resolver_jugador(atacante: Node3D) -> Node3D:
	if is_instance_valid(atacante):
		if atacante.is_in_group("jugador") or atacante.has_method("curar"):
			return atacante
		if atacante.get_parent() != null and (atacante.get_parent().is_in_group("jugador") or atacante.get_parent().has_method("curar")):
			return atacante.get_parent()
	return get_tree().get_first_node_in_group("jugador") as Node3D
