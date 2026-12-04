class_name EnemigoPasillero
extends CharacterBody3D
## Enemigo "Pasillero": patrulla en línea recta ida y vuelta por pasillos largos.
## - Al contacto mata instantáneamente al jugador.
## - Es INMUNE al Arma 1 (pistola normal).
## - Solo puede ser eliminado con el Arma 2 (Cazapasilleros).

@export var desplazamiento_linea: Vector3 = Vector3(0.0, 0.0, 30.0)
@export var velocidad: float = 5.5
@export var vida_maxima: int = 70
@export var pausa_extremo: float = 0.35

@onready var visual: Node3D = $Visual
@onready var colision: CollisionShape3D = $CollisionShape3D
@onready var area_contacto: Area3D = $AreaContacto
@onready var luz: OmniLight3D = $OmniLight3D
@onready var etiqueta: Label3D = $Label3D

var vida_actual: int = 70
var muerto: bool = false
var nombre_manada: String = "pasillero"

var _punto_a: Vector3 = Vector3.ZERO
var _punto_b: Vector3 = Vector3.ZERO
var _yendo_a_b: bool = true
var _timer_pausa: float = 0.0
var _cooldown_aviso_inmune: float = 0.0


func _ready() -> void:
	add_to_group("enemigos")
	add_to_group("pasilleros")
	vida_actual = vida_maxima
	_punto_a = global_position
	_punto_b = global_position + desplazamiento_linea

	if area_contacto:
		area_contacto.body_entered.connect(_on_area_contacto_body_entered)


func _physics_process(delta: float) -> void:
	if muerto:
		return

	if _cooldown_aviso_inmune > 0.0:
		_cooldown_aviso_inmune = maxf(_cooldown_aviso_inmune - delta, 0.0)

	if _timer_pausa > 0.0:
		_timer_pausa -= delta
		return

	var objetivo: Vector3 = _punto_b if _yendo_a_b else _punto_a
	var diff: Vector3 = objetivo - global_position
	diff.y = 0.0
	var dist: float = diff.length()

	if dist <= 0.35:
		_yendo_a_b = not _yendo_a_b
		_timer_pausa = pausa_extremo
		velocity = Vector3.ZERO
		return

	var dir: Vector3 = diff / dist
	velocity = dir * velocidad
	move_and_slide()

	# Orientar visual hacia la dirección de avance
	if visual:
		var ang_obj: float = atan2(-dir.x, -dir.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, ang_obj, 10.0 * delta)

	# Chequeo de respaldo por colisiones directas de slide
	for i in get_slide_collision_count():
		var col := get_slide_collision(i).get_collider()
		if col is Node3D and _es_jugador(col):
			_matar_jugador_al_contacto(col)
			return


func _on_area_contacto_body_entered(body: Node3D) -> void:
	if muerto or not is_instance_valid(body):
		return
	if _es_jugador(body):
		_matar_jugador_al_contacto(body)


func _es_jugador(nodo: Node) -> bool:
	return nodo.is_in_group("jugador") or nodo.is_in_group("player") or nodo.has_method("curar")


func _matar_jugador_al_contacto(jugador: Node3D) -> void:
	if jugador.get("esta_muerto") == true or jugador.get("muerto") == true:
		return
	if jugador.has_method("recibir_dano"):
		var dir: Vector3 = (jugador.global_position - global_position)
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		jugador.recibir_dano(9999, dir, self)


func recibir_dano(cantidad: int, _direccion_impacto: Vector3 = Vector3.ZERO, atacante: Node3D = null) -> void:
	if muerto:
		return

	var puede_matar := false
	if is_instance_valid(atacante):
		if atacante.has_method("arma_actual_mata_pasilleros"):
			puede_matar = bool(atacante.arma_actual_mata_pasilleros())
		elif atacante.has_method("obtener_tipo_arma_actual"):
			puede_matar = int(atacante.obtener_tipo_arma_actual()) == 2

	if not puede_matar:
		_efecto_inmune(atacante)
		return

	vida_actual -= cantidad
	if has_node("/root/Telemetria"):
		get_node("/root/Telemetria").evento("hit", {"enemy": "pasillero", "damage": cantidad}, global_position)

	if vida_actual <= 0:
		morir()
	else:
		_destello_luz(Color(0.25, 0.9, 1.0), 3.0)


func morir() -> void:
	if muerto:
		return
	muerto = true
	velocity = Vector3.ZERO

	if colision:
		colision.set_deferred("disabled", true)
	if area_contacto:
		area_contacto.set_deferred("monitoring", false)
	if etiqueta:
		etiqueta.visible = false

	if has_node("/root/EstadoNivel"):
		get_node("/root/EstadoNivel").registrar_enemigo_muerto(str(get_instance_id()), false, "pasillero")
	if has_node("/root/Telemetria"):
		get_node("/root/Telemetria").evento("enemy_kill", {"enemy": "pasillero"}, global_position)

	if visual:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(visual, "scale", Vector3.ZERO, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(visual, "rotation:z", deg_to_rad(80.0), 0.35)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()


func _efecto_inmune(atacante: Node3D) -> void:
	_destello_luz(Color(1.0, 0.85, 0.3), 3.5)
	if _cooldown_aviso_inmune <= 0.0:
		_cooldown_aviso_inmune = 1.6
		if is_instance_valid(atacante) and atacante.has_method("mostrar_aviso_hud"):
			atacante.mostrar_aviso_hud("¡Inmune al Arma 1! Necesitas el Arma 2 para eliminar a los pasilleros.", 3.0)


func _destello_luz(color_destello: Color, energia: float) -> void:
	if not luz:
		return
	var color_orig := Color(1.0, 0.15, 0.12)
	luz.light_color = color_destello
	luz.light_energy = energia
	var tw := create_tween()
	tw.tween_property(luz, "light_energy", 1.8, 0.22)
	tw.tween_callback(func():
		if is_instance_valid(luz):
			luz.light_color = color_orig
	)
