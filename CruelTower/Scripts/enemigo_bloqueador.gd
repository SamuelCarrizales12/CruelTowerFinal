class_name EnemigoBloqueador
extends StaticBody3D
## Enemigo "Bloqueador": custodia pasos estrechos bloqueando el paso del jugador.
## - Puede ATURDIRSE SIN MATARLO (1-2 disparos abren paso temporalmente sin activar ha_matado).
## - Si el jugador insiste en dispararle hasta 0 HP, muere y cuenta para la ruta Exterminador / 100%.

signal estado_bloqueo_cambiado(aturdido: bool)

@export var vida_maxima: int = 105
@export var duracion_aturdimiento: float = 4.5
@export var dano_empuje: int = 5
@export var velocidad_giro_mirada: float = 5.0

@onready var visual: Node3D = $Visual
@onready var colision_bloqueo: CollisionShape3D = $CollisionShape3D
@onready var area_empuje: Area3D = $AreaEmpuje
@onready var luz: OmniLight3D = $OmniLight3D
@onready var etiqueta: Label3D = $Label3D

var vida_actual: int = 105
var esta_aturdido: bool = false
var muerto: bool = false
var nombre_manada: String = "bloqueador"

var _timer_aturdimiento: float = 0.0
var _escala_visual_base: Vector3 = Vector3.ONE
var _cooldown_empuje: float = 0.0
var _jugador: Node3D = null


func _ready() -> void:
	add_to_group("enemigos")
	vida_actual = vida_maxima
	if visual:
		_escala_visual_base = visual.scale
		visual.rotation.y = PI
	if area_empuje:
		area_empuje.body_entered.connect(_on_area_empuje_body_entered)
	_actualizar_visual()
	call_deferred("_mirar_al_jugador", 1.0)


func _process(delta: float) -> void:
	if muerto:
		return

	if _cooldown_empuje > 0.0:
		_cooldown_empuje = maxf(_cooldown_empuje - delta, 0.0)

	if esta_aturdido:
		_timer_aturdimiento -= delta
		if etiqueta:
			etiqueta.text = "ATURDIDO (%.1fs)" % maxf(_timer_aturdimiento, 0.0)
		if _timer_aturdimiento <= 0.0:
			_recuperar_bloqueo()
	else:
		_mirar_al_jugador(clampf(velocidad_giro_mirada * delta, 0.0, 1.0))


func _mirar_al_jugador(factor: float) -> void:
	if not visual:
		return
	if not is_instance_valid(_jugador):
		_jugador = get_tree().get_first_node_in_group("jugador") as Node3D
		if not is_instance_valid(_jugador):
			_jugador = get_tree().get_first_node_in_group("player") as Node3D
	if not is_instance_valid(_jugador):
		return

	var pos_local: Vector3 = to_local(_jugador.global_position)
	pos_local.y = 0.0
	if pos_local.length_squared() < 0.01:
		return
	var dir_local: Vector3 = pos_local.normalized()
	var angulo_obj: float = atan2(-dir_local.x, -dir_local.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, angulo_obj, factor)


func _on_area_empuje_body_entered(body: Node3D) -> void:
	if muerto or esta_aturdido or _cooldown_empuje > 0.0:
		return
	if not (body.is_in_group("jugador") or body.is_in_group("player") or body.has_method("curar")):
		return
	_cooldown_empuje = 1.0
	if body.has_method("recibir_dano"):
		var dir: Vector3 = (body.global_position - global_position)
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.BACK
		body.recibir_dano(dano_empuje, dir, self)
	if body.has_method("mostrar_aviso_hud"):
		body.mostrar_aviso_hud("Bloqueador: dispárale una vez para aturdirlo y pasar sin matarlo.", 3.0)


func recibir_dano(cantidad: int, _direccion_impacto: Vector3 = Vector3.ZERO, atacante: Node3D = null) -> void:
	if muerto:
		return

	vida_actual -= cantidad
	if has_node("/root/Telemetria"):
		get_node("/root/Telemetria").evento("hit", {"enemy": "bloqueador", "damage": cantidad}, global_position)

	if vida_actual <= 0:
		morir()
		return

	# Aturdimiento no letal: desactiva el bloqueo para dejar pasar sin matar
	aturdir(duracion_aturdimiento, atacante)


func aturdir(duracion: float = 4.5, atacante: Node3D = null) -> void:
	if muerto:
		return
	var recien_aturdido := not esta_aturdido
	esta_aturdido = true
	_timer_aturdimiento = duracion

	if colision_bloqueo:
		colision_bloqueo.set_deferred("disabled", true)

	_actualizar_visual()
	if recien_aturdido:
		estado_bloqueo_cambiado.emit(true)
		if is_instance_valid(atacante) and atacante.has_method("mostrar_aviso_hud"):
			atacante.mostrar_aviso_hud("¡Bloqueador aturdido! Pasa ahora sin matarlo.", 2.8)


func _recuperar_bloqueo() -> void:
	# Si el jugador sigue justo encima, esperar un poco más para no atraparlo
	if area_empuje:
		for b in area_empuje.get_overlapping_bodies():
			if b.is_in_group("jugador") or b.is_in_group("player"):
				_timer_aturdimiento = 0.5
				return

	esta_aturdido = false
	if colision_bloqueo:
		colision_bloqueo.set_deferred("disabled", false)
	_actualizar_visual()
	estado_bloqueo_cambiado.emit(false)


func morir() -> void:
	if muerto:
		return
	muerto = true
	esta_aturdido = false

	if colision_bloqueo:
		colision_bloqueo.set_deferred("disabled", true)
	if area_empuje:
		area_empuje.set_deferred("monitoring", false)
	if etiqueta:
		etiqueta.visible = false

	if has_node("/root/EstadoNivel"):
		get_node("/root/EstadoNivel").registrar_enemigo_muerto(str(get_instance_id()), false, "bloqueador")
	if has_node("/root/Telemetria"):
		get_node("/root/Telemetria").evento("enemy_kill", {"enemy": "bloqueador"}, global_position)

	if visual:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(visual, "scale", Vector3.ZERO, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(visual, "rotation:x", deg_to_rad(80.0), 0.35)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()


func _actualizar_visual() -> void:
	if visual:
		var tw := create_tween().set_parallel(true)
		if esta_aturdido:
			tw.tween_property(visual, "scale", _escala_visual_base * Vector3(0.85, 0.42, 0.85), 0.22)
			tw.tween_property(visual, "rotation:z", deg_to_rad(18.0), 0.22)
		else:
			tw.tween_property(visual, "scale", _escala_visual_base, 0.25)
			tw.tween_property(visual, "rotation:z", 0.0, 0.25)

	if luz:
		luz.light_color = Color(0.3, 0.9, 1.0) if esta_aturdido else Color(1.0, 0.65, 0.2)

	if etiqueta:
		if esta_aturdido:
			etiqueta.modulate = Color(0.35, 0.95, 1.0, 1.0)
		else:
			etiqueta.text = "BLOQUEADOR"
			etiqueta.modulate = Color(1.0, 0.78, 0.35, 1.0)
