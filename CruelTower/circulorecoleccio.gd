extends Area3D

signal contadores_actualizados(en_circulo: int, eliminados: int, meta: int)
signal objetivo_completado

@export var meta_enemigos: int = 0
@export var auto_contar_grupos_manada: bool = true
@export var prefijo_manada: String = "manada_"
@export var color_texto: Color = Color(1.0, 0.18, 0.18, 1.0)
@export var mensaje_completado: String = "¡Objetivo completado!"
@export var segundos_tras_completar: float = 2.5

var enemigos_en_circulo := 0
var enemigos_eliminados := 0
var _contados_ids := {}
var _completado := false

func _ready() -> void:
	add_to_group("circulo_objetivo")
	body_entered.connect(_on_body_entered)
	if meta_enemigos <= 0:
		meta_enemigos = _contar_enemigos_iniciales()
	_refrescar_hud(true)

func _obtener_jugador() -> Node:
	return get_tree().get_first_node_in_group("jugador")

func _refrescar_hud(mantener_visible: bool, texto_extra: String = "") -> void:
	var jugador := _obtener_jugador()
	if is_instance_valid(jugador) and "texto_objetivo" in jugador:
		var ctrl = jugador.texto_objetivo
		if is_instance_valid(ctrl):
			var linea_circulo := "En círculo: %d / %d" % [enemigos_en_circulo, meta_enemigos]
			var linea_eliminados := "[color=#ff3333]Eliminados: %d[/color]" % [enemigos_eliminados]
			var cuerpo := linea_circulo + "\n" + linea_eliminados
			if not texto_extra.is_empty():
				cuerpo += "\n" + texto_extra

			if ctrl is RichTextLabel:
				ctrl.bbcode_enabled = true
				ctrl.text = cuerpo
			else:
				ctrl.text = linea_circulo + "\nEliminados: %d" % [enemigos_eliminados]
				if not texto_extra.is_empty():
					ctrl.text += "\n" + texto_extra
			ctrl.visible = mantener_visible
	emit_signal("contadores_actualizados", enemigos_en_circulo, enemigos_eliminados, meta_enemigos)

func _contar_enemigos_iniciales() -> int:
	var total := 0
	for nodo in get_tree().get_nodes_in_group("enemigos"):
		if is_instance_valid(nodo):
			total += 1
	if total == 0 and auto_contar_grupos_manada:
		var visitados := {}
		for nodo in get_tree().get_nodes_in_group("enemigo"):
			if is_instance_valid(nodo):
				visitados[nodo.get_instance_id()] = true
		for i in range(1, 20):
			for nodo in get_tree().get_nodes_in_group(prefijo_manada + str(i)):
				if is_instance_valid(nodo):
					visitados[nodo.get_instance_id()] = true
		total = visitados.size()
	return max(total, 1)

func registrar_enemigo_eliminado(enemigo: Node) -> void:
	if _completado or not is_instance_valid(enemigo):
		return
	var id := enemigo.get_instance_id()
	if _contados_ids.has(id):
		return
	if enemigo.get("_en_circulo") == true:
		return
	_contados_ids[id] = true
	enemigos_eliminados += 1
	_refrescar_hud(true)

func _on_body_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	if body.has_method("entrar_en_circulo") or body.has_method("rebotar_contra"):
		var id := body.get_instance_id()
		if _contados_ids.has(id) or body.get("_en_circulo") == true or body.get("muerto") == true:
			return

		_contados_ids[id] = true
		enemigos_en_circulo += 1
		_refrescar_hud(true)

		if body.has_method("entrar_en_circulo"):
			body.entrar_en_circulo()
		else:
			body.queue_free()

		if enemigos_en_circulo >= meta_enemigos and not _completado:
			_completado = true
			_refrescar_hud(true, mensaje_completado)
			emit_signal("objetivo_completado")
			await get_tree().create_timer(segundos_tras_completar).timeout
			_refrescar_hud(false)
