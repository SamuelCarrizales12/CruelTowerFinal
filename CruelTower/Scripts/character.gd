extends CharacterBody3D

signal jugador_murio(causa: String)
signal arma_cambiada(arma_id: int)

const SPEED = 2.5
const SPEED_RUN = 3.5
const MOUSE_SENSITIVITY = 0.003
const SENS_TACTIL = 0.005        # radianes por píxel de arrastre
const VEL_MIRAR_PAD = 600.0      # "píxeles por segundo" con el stick derecho al máximo

# --- Game feel (igual con teclado, gamepad y táctil) ---
const VELOCIDAD_SALTO = 4.0
const COYOTE_TIME = 0.12         # segundos para saltar tras dejar el suelo
const BUFFER_TIME = 0.12         # segundos que se recuerda un botón presionado antes de tiempo

const TOUCH_CONTROLS = preload("res://Scripts/TouchControls.gd")
const PANTALLA_MUERTE = preload("res://Scripts/pantalla_muerte.gd")

@onready var cabeza: Node3D = $blockbench_export/Waist/Head2
@onready var pivot: Node3D = $blockbench_export/Waist/Head2/CameraPivot
@onready var spring_arm: SpringArm3D = $blockbench_export/Waist/Head2/CameraPivot/SpringArm3D
@onready var camara: Camera3D = $blockbench_export/Waist/Head2/CameraPivot/SpringArm3D/Camera3D
@onready var raycast: RayCast3D = $blockbench_export/Waist/Head2/CameraPivot/SpringArm3D/Camera3D/RayCast3D
@onready var mirilla = $CanvasLayer/ColorRect
@onready var mensaje_recarga: Label = get_node_or_null("CanvasLayer/MensajeRecarga")

const FOV_NORMAL = 75.0
const FOV_APUNTADO = 40.0
var esta_disparando := false
var cabeza_bloqueada := false
var tiempo_paso := 0.0

const ARMAS_CONFIG := {
	1: {
		"nombre": "Arma 1",
		"dano": 35,
		"mata_pasilleros": false,
		"retroceso_cam": 0.25,
		"pitch_disparo": 1.0,
		"color_hud": Color(1.0, 1.0, 1.0, 1.0),
		"color_mira_obj": Color(0.714, 0.0, 0.157, 1.0),
	},
	2: {
		"nombre": "Arma 2",
		"dano": 70,
		"mata_pasilleros": true,
		"retroceso_cam": 0.35,
		"pitch_disparo": 0.72,
		"color_hud": Color(0.35, 0.92, 1.0, 1.0),
		"color_mira_obj": Color(0.2, 0.9, 1.0, 1.0),
	}
}

var tiene_pistola := false
var tiene_arma_2 := false
var arma_actual := 0 # 0 = ninguna, 1 = Arma 1, 2 = Arma 2
@onready var texto_interaccion = $CanvasLayer/Label
@onready var texto_municion = $CanvasLayer/TextoMunicion
@onready var barra_vida = $CanvasLayer/BarraVida
var _label_aviso_hud: Label = null
var _timer_aviso_hud: float = 0.0
var _label_coleccionables: Label = null

var municion_actual := 12
var tamano_cargador := 12
var municion_reserva := 36
var recargando := false

var salud_maxima := 100
var salud_actual := 100
var vector_retroceso := Vector3.ZERO

var coleccionables_obtenidos := []
var esta_muerto := false

var _coyote := 0.0
var _buffer_salto := 0.0
var _buffer_disparo := 0.0

func _ready():
	Controles.aplicar_modo_mouse()
	barra_vida.max_value = salud_maxima
	barra_vida.value = salud_actual
	if mensaje_recarga != null:
		mensaje_recarga.visible = false
	
	# HUD anclado a las esquinas + controles táctiles (solo se muestran si corresponde)
	_crear_label_aviso_hud()
	_crear_label_coleccionables()
	_acomodar_hud()
	if has_node("/root/EstadoNivel"):
		EstadoNivel.progreso_actualizado.connect(_on_progreso_nivel_actualizado)
		EstadoNivel.nivel_reiniciado.connect(func(_n): call_deferred("_actualizar_hud_coleccionables"))
		call_deferred("_actualizar_hud_coleccionables")
	Controles.ajustes_cambiados.connect(_acomodar_hud)
	get_viewport().size_changed.connect(_acomodar_hud)
	var tactil = TOUCH_CONTROLS.new()
	tactil.mirar.connect(_on_touch_mirar)
	add_child(tactil)
	
	# --- TELEMETRÍA ---
	add_to_group("jugador")
	Telemetria.iniciar_run(self, str(SaveLoad.contents_to_save.get("level_name", "Nivel 1")))

# Con canvas_items + expand el HUD debe anclarse, o se corre en pantallas anchas
func _acomodar_hud() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m: Vector4 = Controles.margenes_seguros(vp)  # izquierda, arriba, derecha, abajo
	
	# Texto de interacción: centrado, debajo de la mira
	texto_interaccion.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	texto_interaccion.offset_top += 60.0
	texto_interaccion.offset_bottom += 60.0
	
	if Controles.es_tactil():
		# Arriba a la izquierda: abajo viven el joystick y los botones
		barra_vida.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_KEEP_SIZE)
		barra_vida.position = Vector2(m.x + 24.0, m.y + 24.0)
		texto_municion.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_KEEP_SIZE)
		texto_municion.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		texto_municion.size = Vector2(240.0, 32.0)
		texto_municion.position = Vector2(m.x + 24.0, m.y + 24.0 + barra_vida.size.y + 12.0)
	else:
		barra_vida.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_KEEP_SIZE, 30)
		texto_municion.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		texto_municion.size = Vector2(240.0, 32.0)
		texto_municion.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 30)

	if _label_aviso_hud != null:
		_label_aviso_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE)
		_label_aviso_hud.size = Vector2(minf(vp.x - 80.0, 760.0), 56.0)
		_label_aviso_hud.position = Vector2((vp.x - _label_aviso_hud.size.x) * 0.5, m.y + 28.0)

	if _label_coleccionables != null:
		_label_coleccionables.size = Vector2(240.0, 28.0)
		if Controles.es_tactil():
			_label_coleccionables.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_KEEP_SIZE)
			_label_coleccionables.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_label_coleccionables.position = Vector2(m.x + 24.0, m.y + 24.0 + barra_vida.size.y + 48.0)
		else:
			_label_coleccionables.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
			_label_coleccionables.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_label_coleccionables.position = Vector2(vp.x - m.z - 264.0, m.y + 24.0)

func _unhandled_input(event):
	# En modo táctil el sistema inventa movimientos de mouse al tocar: se ignoran
	if event is InputEventMouseMotion and not Controles.es_tactil():
		_rotar_camara(event.relative, MOUSE_SENSITIVITY)
	elif event is InputEventMouseButton and event.pressed and not esta_muerto:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			alternar_arma()

func _on_touch_mirar(relativo: Vector2) -> void:
	_rotar_camara(relativo, SENS_TACTIL)

func _rotar_camara(relativo: Vector2, sensibilidad: float) -> void:
	if esta_muerto or cabeza_bloqueada:
		return
	rotate_y(-relativo.x * sensibilidad)
	cabeza.rotate_x(-relativo.y * sensibilidad)
	cabeza.rotation.x = clamp(cabeza.rotation.x, deg_to_rad(-75), deg_to_rad(45))

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Cámara con el stick derecho del gamepad
	var mirar_pad := Input.get_vector("mirar_izquierda", "mirar_derecha", "mirar_arriba", "mirar_abajo")
	if mirar_pad != Vector2.ZERO:
		_rotar_camara(mirar_pad * VEL_MIRAR_PAD * delta, MOUSE_SENSITIVITY)

	# --- Coyote time e input buffering ---
	if is_on_floor():
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(_coyote - delta, 0.0)
	_buffer_salto = maxf(_buffer_salto - delta, 0.0)
	_buffer_disparo = maxf(_buffer_disparo - delta, 0.0)
	if Input.is_action_just_pressed("saltar"):
		_buffer_salto = BUFFER_TIME
	if Input.is_action_just_pressed("disparar") and tiene_algun_arma():
		_buffer_disparo = BUFFER_TIME

	if _timer_aviso_hud > 0.0:
		_timer_aviso_hud -= delta
		if _timer_aviso_hud <= 0.0 and _label_aviso_hud != null:
			_label_aviso_hud.visible = false

	if not esta_muerto:
		if InputMap.has_action("arma_1") and Input.is_action_just_pressed("arma_1"):
			equipar_arma(1)
		elif InputMap.has_action("arma_2") and Input.is_action_just_pressed("arma_2"):
			equipar_arma(2)
		elif InputMap.has_action("cambiar_arma") and Input.is_action_just_pressed("cambiar_arma"):
			alternar_arma()

		var velocidad_actual = SPEED
		if Input.is_action_pressed("correr") and not Input.is_action_pressed("apuntar"):
			velocidad_actual = SPEED_RUN
			
		var input_dir := Input.get_vector("mover_izquierda", "mover_derecha", "mover_adelante", "mover_atras")
		var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
		if direction:
			velocity.x = direction.x * velocidad_actual
			velocity.z = direction.z * velocidad_actual
		else:
			velocity.x = move_toward(velocity.x, 0, velocidad_actual)
			velocity.z = move_toward(velocity.z, 0, velocidad_actual)
		
		# Salto: vale si se presionó hace poco (buffer) y se estaba en el suelo hace poco (coyote)
		if _buffer_salto > 0.0 and _coyote > 0.0:
			velocity.y = VELOCIDAD_SALTO
			_buffer_salto = 0.0
			_coyote = 0.0
	
		# Disparo con buffer: si se pulsó durante la recarga, sale al terminar
		if _buffer_disparo > 0.0 and tiene_algun_arma() and not recargando and not esta_disparando and not cabeza_bloqueada:
			_buffer_disparo = 0.0
			disparar()
		
		if Input.is_action_just_pressed("recargar") and tiene_algun_arma() and not recargando:
			recargar()
			
		if Input.is_action_just_pressed("interactuar"):
			raycast.force_raycast_update()
			if raycast.is_colliding():
				var objeto_mirado = raycast.get_collider()
				if is_instance_valid(objeto_mirado) and objeto_mirado.has_method("recoger"):
					var distancia = global_position.distance_to(objeto_mirado.global_position)
					if distancia <= 3.0:
						objeto_mirado.recoger(self)
						Controles.vibrar(Controles.VIB_MEDIA)
			
		if direction and is_on_floor():
			tiempo_paso += delta * velocity.length() * 1.5
			var amplitud = 0.02
			if velocidad_actual == SPEED_RUN:
				amplitud = 0.06
				
			camara.h_offset = cos(tiempo_paso * 0.5) * amplitud
			camara.v_offset = sin(tiempo_paso) * amplitud
		else:
			camara.h_offset = lerp(camara.h_offset, 0.0, 8.0 * delta)
			camara.v_offset = lerp(camara.v_offset, 0.0, 8.0 * delta)
			
		if Input.is_action_pressed("apuntar"):
			camara.fov = lerp(camara.fov, FOV_APUNTADO, 10.0 * delta)
		else:
			camara.fov = lerp(camara.fov, FOV_NORMAL, 10.0 * delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 8.0 * delta)
		
	# --- LÓGICA DE COLOR DE LA MIRA Y TEXTO DE INTERACCIÓN ---
	if raycast.is_colliding():
		var objetivo_mirado = raycast.get_collider()
		if is_instance_valid(objetivo_mirado):
			if objetivo_mirado.has_method("recibir_dano") or objetivo_mirado.has_method("alertar"):
				var cfg_mira: Dictionary = _obtener_config_arma()
				mirilla.color = cfg_mira.get("color_mira_obj", Color(0.714, 0.0, 0.157, 1.0))
				texto_interaccion.visible = false
			elif objetivo_mirado.has_method("recoger"):
				var distancia = global_position.distance_to(objetivo_mirado.global_position)
				if distancia <= 3.0:
					mirilla.color = Color(1, 1, 1) 
					texto_interaccion.visible = true
					if objetivo_mirado.has_method("obtener_texto_interaccion"):
						texto_interaccion.text = str(objetivo_mirado.obtener_texto_interaccion(self))
					elif Controles.es_tactil():
						texto_interaccion.text = "Toca [ E ] para interactuar"
					else:
						texto_interaccion.text = "Presiona [ E ] para interactuar"
				else:
					mirilla.color = Color(1, 1, 1)
					texto_interaccion.visible = false
			else:
				mirilla.color = Color(1, 1, 1) 
				texto_interaccion.visible = false
		else:
			mirilla.color = Color(1, 1, 1)
			texto_interaccion.visible = false
	else:
		mirilla.color = Color(1, 1, 1)
		texto_interaccion.visible = false
	
	if vector_retroceso.length() > 0.1:
		velocity.x += vector_retroceso.x
		velocity.z += vector_retroceso.z
		vector_retroceso = vector_retroceso.lerp(Vector3.ZERO, 10.0 * delta)
	else:
		vector_retroceso = Vector3.ZERO
		
	move_and_slide()
	
	if tiene_algun_arma():
		var cfg_hud: Dictionary = _obtener_config_arma()
		texto_municion.visible = true
		texto_municion.modulate = cfg_hud.get("color_hud", Color.WHITE)
		texto_municion.text = "[%s] %d / %d" % [str(cfg_hud.get("nombre", "Arma 1")), municion_actual, municion_reserva]
	else:
		texto_municion.visible = false

func disparar():
	if cabeza_bloqueada or esta_disparando:
		return

	if municion_actual <= 0:
		cabeza_bloqueada = true
		var rotacion_y_previa: float = cabeza.rotation.y
		if mensaje_recarga != null:
			mensaje_recarga.visible = true

		var tween = create_tween()
		tween.tween_property(cabeza, "rotation:y", rotacion_y_previa + deg_to_rad(12), 0.08)
		tween.tween_property(cabeza, "rotation:y", rotacion_y_previa - deg_to_rad(12), 0.08)
		tween.tween_property(cabeza, "rotation:y", rotacion_y_previa, 0.08)
		tween.tween_callback(func():
			cabeza.rotation.y = rotacion_y_previa
			cabeza_bloqueada = false
		)

		if mensaje_recarga != null:
			await get_tree().create_timer(1.5).timeout
			mensaje_recarga.visible = false
		return
		
	var tipo_arma := obtener_tipo_arma_actual()
	var cfg: Dictionary = _obtener_config_arma()
	var dano_arma: int = int(cfg.get("dano", 35))
	var retroceso_cam: float = float(cfg.get("retroceso_cam", 0.25))
	var pitch_disparo: float = float(cfg.get("pitch_disparo", 1.0))

	municion_actual -= 1
	Telemetria.evento("shot", {"ammo": municion_actual, "weapon": tipo_arma})
	if has_node("/root/EventosSonido"):
		get_node("/root/EventosSonido").emitir_ruido(global_position, 14.0)
	Controles.vibrar(Controles.VIB_CORTA)
	esta_disparando = true
	
	var sonido_disparo = get_node_or_null("SonidoDisparo")
	if sonido_disparo != null:
		sonido_disparo.pitch_scale = pitch_disparo
		sonido_disparo.play()
	
	var direccion_retroceso = transform.basis.z.normalized()
	velocity.x = direccion_retroceso.x * 10.0
	velocity.z = direccion_retroceso.z * 10.0
	
	raycast.force_raycast_update()
	
	if raycast.is_colliding():
		var objetivo = raycast.get_collider()
		if is_instance_valid(objetivo) and objetivo.has_method("recibir_dano"):
			var direccion_tiro = global_position.direction_to(objetivo.global_position)
			objetivo.recibir_dano(dano_arma, direccion_tiro, self)
		
	var z_previa: float = camara.position.z
	var tween = create_tween()
	tween.tween_property(camara, "position:z", z_previa + retroceso_cam, 0.05)
	tween.tween_property(camara, "position:z", z_previa, 0.2)
	tween.tween_callback(func():
		camara.position.z = z_previa
		esta_disparando = false
	)

func recargar():
	if municion_actual == tamano_cargador or municion_reserva <= 0:
		return
	
	recargando = true
	var sonido_recarga = get_node_or_null("SonidoRecarga")
	if sonido_recarga != null:
		sonido_recarga.play()
	Telemetria.evento("reload")
	print("Recargando...")
	
	await get_tree().create_timer(1.5).timeout
	var balas_faltantes = tamano_cargador - municion_actual
	
	if municion_reserva >= balas_faltantes:
		municion_reserva -= balas_faltantes
		municion_actual += balas_faltantes
	else:
		municion_actual += municion_reserva
		municion_reserva = 0
		
	recargando = false
	print("Arma lista. Munición: ", municion_actual, "/", municion_reserva)

func recibir_dano(cantidad: int, direccion_impacto: Vector3 = Vector3.ZERO, _atacante: Node3D = null):
	if esta_muerto:
		return
	
	salud_actual -= cantidad
	barra_vida.value = salud_actual
	Controles.vibrar(Controles.VIB_LARGA)
	
	# --- TELEMETRÍA: quién nos golpeó ---
	var fuente := "desconocido"
	if _atacante != null:
		if _atacante.get("nombre_manada") != null:
			fuente = str(_atacante.get("nombre_manada"))
		elif _atacante.get("grupo_alerta") != null:
			fuente = str(_atacante.get("grupo_alerta"))
		else:
			fuente = _atacante.name
	Telemetria.evento("damage_taken", {"amount": cantidad, "hp": salud_actual, "source": fuente})
	
	if direccion_impacto != Vector3.ZERO:
		vector_retroceso = direccion_impacto * 3.0 
		velocity.y = 5.0 
	
	if salud_actual <= 0:
		print("¡ESTÁS MUERTO!")
		esta_muerto = true
		Telemetria.muerte(fuente)
		jugador_murio.emit(fuente)
		if has_node("/root/EstadoNivel"):
			EstadoNivel.registrar_muerte_jugador(fuente)
		_mostrar_pantalla_muerte(fuente)


func _mostrar_pantalla_muerte(causa: String) -> void:
	if get_tree() == null:
		return
	var contenedor: Node = get_tree().current_scene
	if contenedor == null:
		contenedor = get_tree().root
	if contenedor == null or contenedor.get_node_or_null("PantallaMuerte") != null:
		return
	var pantalla := PANTALLA_MUERTE.new()
	pantalla.name = "PantallaMuerte"
	pantalla.causa_muerte = causa
	contenedor.add_child(pantalla)

func tiene_algun_arma() -> bool:
	return tiene_pistola or tiene_arma_2

func obtener_tipo_arma_actual() -> int:
	if arma_actual == 2 and tiene_arma_2:
		return 2
	if arma_actual == 1 and tiene_pistola:
		return 1
	if tiene_arma_2:
		return 2
	return 1 if tiene_pistola else 0

func arma_actual_mata_pasilleros() -> bool:
	var cfg: Dictionary = _obtener_config_arma()
	return bool(cfg.get("mata_pasilleros", false))

func desbloquear_arma_1() -> void:
	tiene_pistola = true
	Telemetria.evento("weapon_pickup", {"weapon": 1})
	if has_node("/root/EstadoNivel"):
		EstadoNivel.registrar_arma_obtenida(EstadoNivel.TipoArma.ARMA_1)
	if arma_actual == 0:
		equipar_arma(1, false)
	mostrar_aviso_hud("Arma 1 obtenida. Clic Der. para apuntar, Clic Izq. para disparar, [R] recargar.", 4.5)

func desbloquear_arma_2() -> void:
	tiene_arma_2 = true
	Telemetria.evento("weapon_pickup", {"weapon": 2})
	if has_node("/root/EstadoNivel"):
		EstadoNivel.registrar_arma_obtenida(EstadoNivel.TipoArma.ARMA_2)
	equipar_arma(2, false)
	mostrar_aviso_hud("¡Arma 2 obtenida! Ahora puedes eliminar a los pasilleros. Cambia con [1]/[2] o [Q].", 5.0)

func equipar_arma(tipo: int, mostrar_aviso: bool = true) -> bool:
	if tipo == 1 and not tiene_pistola:
		return false
	if tipo == 2 and not tiene_arma_2:
		return false
	if arma_actual == tipo:
		return true
	arma_actual = tipo
	arma_cambiada.emit(arma_actual)
	if mostrar_aviso:
		var cfg: Dictionary = _obtener_config_arma()
		mostrar_aviso_hud("Equipado: %s" % str(cfg.get("nombre", "Arma")), 1.8)
	return true

func alternar_arma() -> void:
	if tiene_pistola and tiene_arma_2:
		equipar_arma(2 if obtener_tipo_arma_actual() == 1 else 1)

func _obtener_config_arma() -> Dictionary:
	var tipo := obtener_tipo_arma_actual()
	if ARMAS_CONFIG.has(tipo):
		return ARMAS_CONFIG[tipo]
	return ARMAS_CONFIG[1]

func _crear_label_aviso_hud() -> void:
	var canvas := get_node_or_null("CanvasLayer")
	if canvas == null or _label_aviso_hud != null:
		return
	_label_aviso_hud = Label.new()
	_label_aviso_hud.name = "AvisoHUD"
	_label_aviso_hud.visible = false
	_label_aviso_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_aviso_hud.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_aviso_hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label_aviso_hud.add_theme_font_size_override("font_size", 18)
	_label_aviso_hud.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82, 1.0))
	_label_aviso_hud.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 1.0))
	_label_aviso_hud.add_theme_constant_override("outline_size", 6)
	canvas.add_child(_label_aviso_hud)

func mostrar_aviso_hud(texto: String, duracion: float = 3.0) -> void:
	if _label_aviso_hud == null:
		_crear_label_aviso_hud()
	if _label_aviso_hud == null:
		return
	_label_aviso_hud.text = texto
	_label_aviso_hud.visible = true
	_timer_aviso_hud = maxf(duracion, 0.5)

func _crear_label_coleccionables() -> void:
	var canvas := get_node_or_null("CanvasLayer")
	if canvas == null or _label_coleccionables != null:
		return
	_label_coleccionables = Label.new()
	_label_coleccionables.name = "TextoColeccionables"
	_label_coleccionables.add_theme_font_size_override("font_size", 16)
	_label_coleccionables.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86, 1.0))
	_label_coleccionables.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 1.0))
	_label_coleccionables.add_theme_constant_override("outline_size", 5)
	_label_coleccionables.text = "Coleccionables: 0 / 0"
	canvas.add_child(_label_coleccionables)

func _on_progreso_nivel_actualizado(resumen: Dictionary) -> void:
	_actualizar_hud_coleccionables(resumen)

func _actualizar_hud_coleccionables(resumen: Dictionary = {}) -> void:
	if _label_coleccionables == null:
		return
	var datos := resumen
	if datos.is_empty() and has_node("/root/EstadoNivel"):
		datos = EstadoNivel.obtener_resumen()
	if datos.is_empty():
		return
	var rec: int = int(datos.get("coleccionables_recogidos", 0))
	var tot: int = int(datos.get("total_coleccionables", 0))
	_label_coleccionables.visible = tot > 0
	_label_coleccionables.text = "Coleccionables: %d / %d" % [rec, tot]
	if tot > 0 and rec >= tot:
		_label_coleccionables.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35, 1.0))
	else:
		_label_coleccionables.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86, 1.0))

func curar(cantidad: int):
	Telemetria.evento("heal", {"amount": cantidad})
	Controles.vibrar(Controles.VIB_CORTA)
	salud_actual += cantidad
	if salud_actual > salud_maxima:
		salud_actual = salud_maxima
	
	barra_vida.value = salud_actual
