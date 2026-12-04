extends CharacterBody3D

@onready var sprite = $Sprite3D

# --- VARIABLES DE MANADA ---
@export var nombre_manada: String = "manada_1"

# --- VARIABLES DE LEVITACIÓN ---
var tiempo := 0.0
const AMPLITUD := 0.5
const VELOCIDAD_FLOTE := 3.0
@onready var pos_y_inicial = sprite.position.y

# --- VARIABLES DE PERSECUCIÓN ---
var persiguiendo := false
var objetivo: Node3D = null
const SPEED = 1.5
var _tiempo_ruta := 0.0
var _dir_movimiento := Vector3.ZERO
var _manada_alertada := false

var vida := 100
var aturdido := false

var muerto := false
var _en_circulo := false
@export var tex_explosion1: Texture2D
@export var tex_explosion2: Texture2D
@export var tex_explosion3: Texture2D
@export var tex_explosion4: Texture2D
@export var tex_explosion5: Texture2D

@export var textura_dano: Texture2D
@export var textura_dano2: Texture2D
@onready var textura_normal = sprite.texture

var cooldown_ataque := 0.0
const TIEMPO_ENTRE_GOLPES := 1.0
var cooldown_rebote := 0.0

func _ready():
	add_to_group("enemigos")
	add_to_group(nombre_manada)
	$CyberRadio.play()

func alertar(quien_disparo: Node3D):
	if not is_instance_valid(quien_disparo) or muerto or _en_circulo:
		return

	var cambio_objetivo := not persiguiendo or objetivo != quien_disparo
	persiguiendo = true
	objetivo = quien_disparo
	_tiempo_ruta = 0.0

	if cambio_objetivo and not _manada_alertada:
		_manada_alertada = true
		get_tree().call_group(nombre_manada, "alertar", quien_disparo)

func _unirse_a_persecucion(nuevo_objetivo: Node3D) -> void:
	if not is_instance_valid(nuevo_objetivo) or muerto or _en_circulo:
		return
	if not persiguiendo or objetivo != nuevo_objetivo:
		persiguiendo = true
		objetivo = nuevo_objetivo
		_tiempo_ruta = 0.0
		if not _manada_alertada:
			_manada_alertada = true
			get_tree().call_group(nombre_manada, "alertar", nuevo_objetivo)

func rebotar_contra(direccion_empuje: Vector3) -> void:
	if muerto or _en_circulo or cooldown_rebote > 0.0:
		return
	cooldown_rebote = 0.25
	aturdido = true
	direccion_empuje.y = 0.4
	velocity = direccion_empuje.normalized() * 8.0
	await get_tree().create_timer(0.2).timeout
	if not muerto and not _en_circulo:
		aturdido = false

func entrar_en_circulo() -> void:
	if _en_circulo or muerto:
		return
	_en_circulo = true
	muerto = true
	persiguiendo = false
	aturdido = true
	set_physics_process(false)
	set_process(false)
	if has_node("CollisionShape3D"):
		$CollisionShape3D.set_deferred("disabled", true)
	queue_free()

func _notificar_eliminacion_externa() -> void:
	if _en_circulo:
		return
	var circulo := get_tree().get_first_node_in_group("circulo_objetivo")
	if is_instance_valid(circulo) and circulo.has_method("registrar_enemigo_eliminado"):
		circulo.registrar_enemigo_eliminado(self)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	if cooldown_ataque > 0.0:
		cooldown_ataque = maxf(cooldown_ataque - delta, 0.0)
	if cooldown_rebote > 0.0:
		cooldown_rebote = maxf(cooldown_rebote - delta, 0.0)

	if not aturdido:
		if persiguiendo and is_instance_valid(objetivo):
			_tiempo_ruta -= delta
			if _tiempo_ruta <= 0.0:
				_tiempo_ruta = 0.15
				var dir := global_position.direction_to(objetivo.global_position)
				dir.y = 0.0
				_dir_movimiento = dir.normalized()

			velocity.x = _dir_movimiento.x * SPEED
			velocity.z = _dir_movimiento.z * SPEED
		else:
			_dir_movimiento = Vector3.ZERO
			velocity.x = move_toward(velocity.x, 0, SPEED)
			velocity.z = move_toward(velocity.z, 0, SPEED)
	else:
		velocity.x = lerp(velocity.x, 0.0, 5.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 5.0 * delta)

	move_and_slide()
	
	# --- COLISIONES: REBOTE ENTRE ENEMIGOS, ENLACE ENTRE MANADAS Y DAÑO AL JUGADOR ---
	if not muerto and not _en_circulo:
		for i in get_slide_collision_count():
			var colision = get_slide_collision(i)
			var objeto_chocado = colision.get_collider()
			
			if not is_instance_valid(objeto_chocado):
				continue

			# 1. Choque contra otro enemigo: contagia persecución y rebota sin dañar
			if objeto_chocado.has_method("rebotar_contra"):
				if persiguiendo and is_instance_valid(objetivo):
					objeto_chocado._unirse_a_persecucion(objetivo)
				
				var dir_rebote = global_position.direction_to(objeto_chocado.global_position)
				if dir_rebote.length_squared() < 0.001:
					dir_rebote = Vector3.RIGHT
				objeto_chocado.rebotar_contra(dir_rebote)
				rebotar_contra(-dir_rebote)
				continue

			# 2. Choque contra el jugador: aplica daño sin aturdir al enemigo
			if not aturdido and cooldown_ataque <= 0.0 and (objeto_chocado.is_in_group("jugador") or objeto_chocado.has_method("curar")):
				var direccion_golpe = global_position.direction_to(objeto_chocado.global_position)
				direccion_golpe.y = 0
				direccion_golpe = direccion_golpe.normalized()
				
				objeto_chocado.recibir_dano(3, direccion_golpe, self)
				cooldown_ataque = TIEMPO_ENTRE_GOLPES
				break

# --- LEVITACIÓN VISUAL ---
func _process(delta: float) -> void:
	tiempo += delta
	sprite.position.y = pos_y_inicial + sin(tiempo * VELOCIDAD_FLOTE) * AMPLITUD

func recibir_dano(cantidad: int, direccion_impacto: Vector3, atacante: Node3D):
	if muerto or _en_circulo:
		return
		
	vida -= cantidad
	Telemetria.evento("hit", {"enemy": nombre_manada, "damage": cantidad}, global_position)
	alertar(atacante)
	
	if vida <= 0:
		morir()
		return
		
	if vida <= 35:
		textura_normal = textura_dano2
	elif vida <= 70:
		textura_normal = textura_dano
		
	sprite.texture = textura_normal
		
	aturdido = true
	direccion_impacto.y = 0.5
	velocity = direccion_impacto * 12.0
	
	await get_tree().create_timer(0.3).timeout
	if not muerto and not _en_circulo:
		aturdido = false

func morir():
	if muerto:
		return
	muerto = true
	_notificar_eliminacion_externa()
	Telemetria.evento("enemy_kill", {"enemy": nombre_manada}, global_position)
	aturdido = true
	$CollisionShape3D.set_deferred("disabled", true)
	
	sprite.texture = tex_explosion1
	await get_tree().create_timer(0.05).timeout
	sprite.texture = tex_explosion2
	await get_tree().create_timer(0.05).timeout
	sprite.texture = tex_explosion3
	await get_tree().create_timer(0.05).timeout
	sprite.texture = tex_explosion4
	await get_tree().create_timer(0.05).timeout
	sprite.texture = tex_explosion5
	await get_tree().create_timer(0.05).timeout
	
	queue_free()
