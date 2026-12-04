extends CharacterBody3D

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

@export var ruta_menu_inicio: String = "res://Menu Inicio.tscn"
@export var altura_muerte_y: float = -20.0
@export var total_coleccionables_hud: int = 0
@export var tiene_pistola: bool = false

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

@onready var texto_interaccion = $CanvasLayer/Label
@onready var texto_municion = $CanvasLayer/TextoMunicion
@onready var barra_vida = $CanvasLayer/BarraVida
@onready var texto_objetivo: RichTextLabel = get_node_or_null("CanvasLayer/ContadorCirculo")
@onready var texto_coleccionables: Label = get_node_or_null("CanvasLayer/ContadorColeccionables")

var municion_actual := 12
var tamano_cargador := 12
var municion_reserva := 36
var recargando := false

var salud_maxima := 100
var salud_actual := 100
var vector_retroceso := Vector3.ZERO

var coleccionables_obtenidos := []
var esta_muerto := false

var _posicion_inicio: Vector3 = Vector3.ZERO
var _pantalla_game_over: CanvasLayer = null
var _coyote := 0.0
var _buffer_salto := 0.0
var _buffer_disparo := 0.0

func _ready():
	_posicion_inicio = global_position
	Controles.aplicar_modo_mouse()
	barra_vida.max_value = salud_maxima
	barra_vida.value = salud_actual
	if is_instance_valid(mirilla):
		mirilla.visible = true
	if is_instance_valid(raycast):
		raycast.enabled = true
		raycast.add_exception(self)
	if mensaje_recarga != null:
		mensaje_recarga.visible = false
	if texto_objetivo != null:
		texto_objetivo.bbcode_enabled = true
	
	# HUD anclado a las esquinas + controles táctiles (solo se muestran si corresponde)
	_acomodar_hud()
	Controles.ajustes_cambiados.connect(_acomodar_hud)
	get_viewport().size_changed.connect(_acomodar_hud)
	var tactil = TOUCH_CONTROLS.new()
	tactil.mirar.connect(_on_touch_mirar)
	add_child(tactil)
	
	# --- TELEMETRÍA ---
	add_to_group("jugador")
	Telemetria.iniciar_run(self, str(SaveLoad.contents_to_save.get("level_name", "Nivel 1")))
	call_deferred("_inicializar_meta_coleccionables")

func equipar_pistola() -> void:
	tiene_pistola = true

func _inicializar_meta_coleccionables() -> void:
	if total_coleccionables_hud <= 0:
		var en_grupo := get_tree().get_nodes_in_group("coleccionables").size()
		if en_grupo > 0:
			total_coleccionables_hud = en_grupo
	actualizar_hud_coleccionables()

func actualizar_hud_coleccionables(total_objetivo: int = -1) -> void:
	if total_objetivo > 0:
		total_coleccionables_hud = total_objetivo
	elif total_coleccionables_hud <= 0:
		var en_grupo := get_tree().get_nodes_in_group("coleccionables").size()
		if en_grupo > 0:
			total_coleccionables_hud = en_grupo

	if texto_coleccionables == null:
		return

	var actuales := coleccionables_obtenidos.size()
	if total_coleccionables_hud > 0:
		texto_coleccionables.text = "Coleccionables: %d / %d" % [actuales, total_coleccionables_hud]
	else:
		texto_coleccionables.text = "Coleccionables: %d" % actuales
	texto_coleccionables.visible = true

# Con canvas_items + expand el HUD debe anclarse, o se corre en pantallas anchas
func _acomodar_hud() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := Controles.margenes_seguros(vp)  # izquierda, arriba, derecha, abajo
	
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
		texto_municion.size = Vector2(160.0, 32.0)
		texto_municion.position = Vector2(m.x + 24.0, m.y + 24.0 + barra_vida.size.y + 12.0)
	else:
		barra_vida.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_KEEP_SIZE, 30)
		texto_municion.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		texto_municion.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 30)

func _unhandled_input(event):
	if esta_muerto:
		return
	# En modo táctil el sistema inventa movimientos de mouse al tocar: se ignoran
	if event is InputEventMouseMotion and not Controles.es_tactil():
		_rotar_camara(event.relative, MOUSE_SENSITIVITY)

func _on_touch_mirar(relativo: Vector2) -> void:
	if esta_muerto:
		return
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
	if not esta_muerto and mirar_pad != Vector2.ZERO:
		_rotar_camara(mirar_pad * VEL_MIRAR_PAD * delta, MOUSE_SENSITIVITY)

	# --- Coyote time e input buffering ---
	if is_on_floor():
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(_coyote - delta, 0.0)
	_buffer_salto = maxf(_buffer_salto - delta, 0.0)
	_buffer_disparo = maxf(_buffer_disparo - delta, 0.0)
	if not esta_muerto and Input.is_action_just_pressed("saltar"):
		_buffer_salto = BUFFER_TIME
	if not esta_muerto and Input.is_action_just_pressed("disparar") and tiene_pistola:
		_buffer_disparo = BUFFER_TIME

	if not esta_muerto:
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
		if _buffer_disparo > 0.0 and tiene_pistola and not recargando and not esta_disparando and not cabeza_bloqueada:
			_buffer_disparo = 0.0
			disparar()
		
		if Input.is_action_just_pressed("recargar") and tiene_pistola and not recargando:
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
	if not esta_muerto:
		raycast.force_raycast_update()
		if raycast.is_colliding():
			var objetivo_mirado = raycast.get_collider()
			var receptor_dano := _obtener_receptor_dano(objetivo_mirado)
			if receptor_dano != null or (is_instance_valid(objetivo_mirado) and objetivo_mirado.has_method("alertar")):
				mirilla.color = Color(0.714, 0.0, 0.157, 1.0)
				texto_interaccion.visible = false
			elif is_instance_valid(objetivo_mirado) and objetivo_mirado.has_method("recoger"):
				var distancia = global_position.distance_to(objetivo_mirado.global_position)
				if distancia <= 3.0:
					mirilla.color = Color(1, 1, 1)
					texto_interaccion.visible = true
					if Controles.es_tactil():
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

	if not esta_muerto and global_position.y < altura_muerte_y:
		_morir_por_caida()
	
	if tiene_pistola:
		texto_municion.visible = true
		texto_municion.text = str(municion_actual) + " / " + str(municion_reserva)
	else:
		texto_municion.visible = false

func _obtener_receptor_dano(objetivo: Object) -> Node:
	if not is_instance_valid(objetivo):
		return null
	if objetivo.has_method("recibir_dano"):
		return objetivo as Node
	if objetivo is Node and objetivo.get_parent() != null and objetivo.get_parent().has_method("recibir_dano"):
		return objetivo.get_parent()
	return null

func disparar():
	if esta_muerto or cabeza_bloqueada or esta_disparando:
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
		
	municion_actual -= 1
	Telemetria.evento("shot", {"ammo": municion_actual})
	Controles.vibrar(Controles.VIB_CORTA)
	esta_disparando = true
	
	var sonido_disparo = get_node_or_null("SonidoDisparo")
	if sonido_disparo != null:
		sonido_disparo.play()
	
	var direccion_retroceso = transform.basis.z.normalized()
	velocity.x = direccion_retroceso.x * 10.0
	velocity.z = direccion_retroceso.z * 10.0
	
	raycast.force_raycast_update()
	
	if raycast.is_colliding():
		var objetivo = raycast.get_collider()
		var receptor := _obtener_receptor_dano(objetivo)
		if receptor != null:
			var direccion_tiro := Vector3.ZERO
			if receptor is Node3D:
				direccion_tiro = global_position.direction_to(receptor.global_position)
			receptor.recibir_dano(35, direccion_tiro, self)
		
	var z_previa: float = camara.position.z
	var tween = create_tween()
	tween.tween_property(camara, "position:z", z_previa + 0.25, 0.05)
	tween.tween_property(camara, "position:z", z_previa, 0.2)
	tween.tween_callback(func():
		camara.position.z = z_previa
		esta_disparando = false
	)

func recargar():
	if esta_muerto or municion_actual == tamano_cargador or municion_reserva <= 0:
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
	if _atacante != null and _atacante.get("nombre_manada") != null:
		fuente = str(_atacante.get("nombre_manada"))
	Telemetria.evento("damage_taken", {"amount": cantidad, "hp": salud_actual, "source": fuente})
	
	if direccion_impacto != Vector3.ZERO:
		vector_retroceso = direccion_impacto * 3.0 
		velocity.y = 5.0 
	
	if salud_actual <= 0:
		print("¡ESTÁS MUERTO!")
		esta_muerto = true
		cabeza_bloqueada = true
		Telemetria.muerte(fuente)
		_mostrar_pantalla_game_over()

func _morir_por_caida() -> void:
	if esta_muerto:
		return
	salud_actual = 0
	barra_vida.value = 0
	esta_muerto = true
	cabeza_bloqueada = true
	velocity = Vector3.ZERO
	Telemetria.muerte("caida_mapa")
	_mostrar_pantalla_game_over()

func _mostrar_pantalla_game_over() -> void:
	if _pantalla_game_over != null and is_instance_valid(_pantalla_game_over):
		return

	if is_instance_valid(mirilla):
		mirilla.visible = false
	texto_interaccion.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var layer := CanvasLayer.new()
	layer.name = "PantallaGameOver"
	layer.layer = 110
	_pantalla_game_over = layer

	var fondo := ColorRect.new()
	fondo.color = Color(0.08, 0.02, 0.03, 0.92)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(centro)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 20)
	centro.add_child(vbox)

	var lbl_titulo := Label.new()
	lbl_titulo.text = "GAME OVER"
	lbl_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_titulo.add_theme_font_size_override("font_size", 48)
	lbl_titulo.add_theme_color_override("font_color", Color(0.95, 0.25, 0.3, 1.0))
	vbox.add_child(lbl_titulo)

	var hbox_botones := HBoxContainer.new()
	hbox_botones.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox_botones.add_theme_constant_override("separation", 18)
	vbox.add_child(hbox_botones)

	var btn_reaparecer := Button.new()
	btn_reaparecer.text = "Reaparecer"
	btn_reaparecer.add_theme_font_size_override("font_size", 22)
	btn_reaparecer.pressed.connect(_reaparecer_en_inicio)
	hbox_botones.add_child(btn_reaparecer)

	var btn_menu := Button.new()
	btn_menu.text = "Menú Inicio"
	btn_menu.add_theme_font_size_override("font_size", 22)
	btn_menu.pressed.connect(func():
		if ResourceLoader.exists(ruta_menu_inicio):
			get_tree().change_scene_to_file(ruta_menu_inicio)
		else:
			push_warning("No se encontró la escena: " + ruta_menu_inicio)
	)
	hbox_botones.add_child(btn_menu)

	get_tree().current_scene.add_child(layer)

func _reaparecer_en_inicio() -> void:
	if is_instance_valid(_pantalla_game_over):
		_pantalla_game_over.queue_free()
	_pantalla_game_over = null

	global_position = _posicion_inicio
	velocity = Vector3.ZERO
	vector_retroceso = Vector3.ZERO
	salud_actual = salud_maxima
	barra_vida.value = salud_actual
	esta_muerto = false
	cabeza_bloqueada = false
	esta_disparando = false
	recargando = false
	if is_instance_valid(mirilla):
		mirilla.visible = true
	Controles.aplicar_modo_mouse()

func curar(cantidad: int):
	if esta_muerto:
		return
	Telemetria.evento("heal", {"amount": cantidad})
	Controles.vibrar(Controles.VIB_CORTA)
	salud_actual += cantidad
	if salud_actual > salud_maxima:
		salud_actual = salud_maxima
	
	barra_vida.value = salud_actual
