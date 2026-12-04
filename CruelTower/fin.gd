extends StaticBody3D

@export var textura_png: Texture2D
@export var tamano_fuente_dialogo: int = 24

@onready var sprite: Sprite3D = get_node_or_null("Sprite3D")

var _dialogo_activo: CanvasLayer = null
var _pantalla_final_activa: CanvasLayer = null
var _tiempo_inicio_ms: int = 0
var _esperando_e := false
var _e_presionada := false
var _jugador_bloqueado: Node = null
var _prev_bloqueo_cabeza := false
var _prev_physics_process := true
var _prev_unhandled_input := true

const TEXTO_SIN_METAS := (
	"Acaso no sabes qué haces aquí?\n"
	+ "no eres el primero, no te preocupes cariño\n"
	+ "sólo sal a explorar y analiza todo, seguro que encuentras una respuesta\n"
	+ "ven a verme [i]cuando cumplas tu objetivo[/i]"
)

const DIALOGO_SOLO_COLECCIONABLES := (
	"veo que te gusta coleccionar cosas, que adorable,\n"
	+ "anda, puedes pasar."
)

const DIALOGO_SOLO_ELIMINADOS := (
	"Pudiste salvarlos a todos y decidiste hacer una masacre?\n"
	+ "no sé que pasa contigo, pero mereces estar aquí."
)

const DIALOGO_ELIMINADOS_Y_COLECCIONABLES := (
	"supongo que te aburriste una vez mataste todo lo que se movia aquí,\n"
	+ "no te dejaria pasar, pero por alguna razon solo piden que tengas todas las figuras,\n"
	+ "anda, pasa, solo no me hables nunca más."
)

const DIALOGO_SOLO_CIRCULO := (
	"pocos tienen la paciencia de ayudar a cada una de esas criaturas sin saber lo que son,\n"
	+ "no se lo digas a nadie, pero esa clase de personas me agradan,\n"
	+ "anda, pasa, no importa que no tengas todas las figuras, jiji."
)

const DIALOGO_CIRCULO_Y_COLECCIONABLES := (
	"en verdad te gustó este lugar, no?\n"
	+ "admira tu paciencia, anda, puedes pasar,\n"
	+ "y si ves un número en tu chaqueta cuando llegues, no dudes en llamarme."
)

func _ready() -> void:
	_tiempo_inicio_ms = Time.get_ticks_msec()
	if textura_png != null and sprite != null:
		sprite.texture = textura_png

func _unhandled_input(event: InputEvent) -> void:
	if not _esperando_e:
		return
	if event.is_action_pressed("interactuar"):
		_e_presionada = true
		get_viewport().set_input_as_handled()

func recoger(jugador: Node3D) -> void:
	if not is_instance_valid(jugador):
		return
	if _pantalla_final_activa != null and is_instance_valid(_pantalla_final_activa):
		return
	if _esperando_e:
		return

	var cumplio_circulo := _meta_circulo_cumplida()
	var cumplio_coleccionables := _meta_coleccionables_cumplida(jugador)
	var cumplio_eliminados := _meta_eliminados_cumplida()

	var total_cumplidas := int(cumplio_circulo) + int(cumplio_coleccionables) + int(cumplio_eliminados)
	if total_cumplidas <= 0:
		_bloquear_jugador(jugador)
		await _mostrar_cuadro_dialogo(TEXTO_SIN_METAS, "Cerrar [ E ]")
		_cerrar_dialogo()
		_desbloquear_jugador()
		return

	var texto_previo := _obtener_dialogo_previo(
		cumplio_circulo,
		cumplio_coleccionables,
		cumplio_eliminados
	)

	if not texto_previo.is_empty():
		_bloquear_jugador(jugador)
		await _mostrar_cuadro_dialogo(texto_previo, "Avanzar [ E ]")
		_cerrar_dialogo()
		_desbloquear_jugador()

	_mostrar_pantalla_final()

func _bloquear_jugador(jugador: Node3D) -> void:
	_desbloquear_jugador()
	_jugador_bloqueado = jugador
	if "velocity" in jugador:
		jugador.velocity = Vector3.ZERO
	if "cabeza_bloqueada" in jugador:
		_prev_bloqueo_cabeza = bool(jugador.cabeza_bloqueada)
		jugador.cabeza_bloqueada = true
	_prev_physics_process = jugador.is_physics_processing()
	_prev_unhandled_input = jugador.is_processing_unhandled_input()
	jugador.set_physics_process(false)
	jugador.set_process_unhandled_input(false)

func _desbloquear_jugador() -> void:
	if is_instance_valid(_jugador_bloqueado):
		if "cabeza_bloqueada" in _jugador_bloqueado:
			_jugador_bloqueado.cabeza_bloqueada = _prev_bloqueo_cabeza
		_jugador_bloqueado.set_physics_process(_prev_physics_process)
		_jugador_bloqueado.set_process_unhandled_input(_prev_unhandled_input)
	_jugador_bloqueado = null

func _obtener_dialogo_previo(circulo: bool, coleccionables: bool, eliminados: bool) -> String:
	if circulo and coleccionables:
		return DIALOGO_CIRCULO_Y_COLECCIONABLES
	if eliminados and coleccionables:
		return DIALOGO_ELIMINADOS_Y_COLECCIONABLES
	if circulo:
		return DIALOGO_SOLO_CIRCULO
	if coleccionables:
		return DIALOGO_SOLO_COLECCIONABLES
	if eliminados:
		return DIALOGO_SOLO_ELIMINADOS
	return ""

func _mostrar_cuadro_dialogo(texto_cuerpo: String, etiqueta_accion: String) -> void:
	_cerrar_dialogo()
	_esperando_e = true
	_e_presionada = false

	var layer := CanvasLayer.new()
	layer.name = "CuadroDialogoMeta"
	layer.layer = 50
	_dialogo_activo = layer

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 48.0
	panel.offset_right = -48.0
	panel.offset_top = -255.0
	panel.offset_bottom = -28.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.12, 0.95)
	style.border_color = Color(0.85, 0.25, 0.35, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.text = "[center]" + texto_cuerpo + "[/center]"
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rtl.scroll_active = false
	rtl.add_theme_font_size_override("normal_font_size", tamano_fuente_dialogo)
	rtl.add_theme_color_override("default_color", Color(0.96, 0.96, 0.98, 1.0))
	vbox.add_child(rtl)

	var lbl_hint := Label.new()
	lbl_hint.text = etiqueta_accion
	lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hint.add_theme_font_size_override("font_size", 18)
	lbl_hint.add_theme_color_override("font_color", Color(0.95, 0.65, 0.68, 1.0))
	vbox.add_child(lbl_hint)

	get_tree().current_scene.add_child(layer)

	var token := layer.get_instance_id()
	while is_instance_valid(_dialogo_activo) and _dialogo_activo.get_instance_id() == token:
		if _e_presionada:
			break
		await get_tree().process_frame

	_esperando_e = false
	if is_instance_valid(_dialogo_activo) and _dialogo_activo.get_instance_id() == token:
		_cerrar_dialogo()

func _mostrar_pantalla_final() -> void:
	_cerrar_dialogo()
	_desbloquear_jugador()
	if _pantalla_final_activa != null and is_instance_valid(_pantalla_final_activa):
		return

	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var tiempo_transcurrido_seg := maxf((Time.get_ticks_msec() - _tiempo_inicio_ms) / 1000.0, 0.0)
	var texto_tiempo := _formatear_tiempo(tiempo_transcurrido_seg)

	var layer := CanvasLayer.new()
	layer.name = "PantallaJuegoCompletado"
	layer.layer = 100
	_pantalla_final_activa = layer

	var fondo := ColorRect.new()
	fondo.color = Color(0.05, 0.05, 0.08, 0.96)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(centro)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	centro.add_child(vbox)

	var lbl_gracias := Label.new()
	lbl_gracias.text = "Gracias por jugar"
	lbl_gracias.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_gracias.add_theme_font_size_override("font_size", 42)
	lbl_gracias.add_theme_color_override("font_color", Color(1.0, 0.95, 0.95, 1.0))
	vbox.add_child(lbl_gracias)

	var lbl_tiempo := Label.new()
	lbl_tiempo.text = "Tiempo jugado: %s" % texto_tiempo
	lbl_tiempo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_tiempo.add_theme_font_size_override("font_size", 26)
	lbl_tiempo.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95, 1.0))
	vbox.add_child(lbl_tiempo)

	var hbox_botones := HBoxContainer.new()
	hbox_botones.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox_botones.add_theme_constant_override("separation", 16)
	vbox.add_child(hbox_botones)

	var btn_reintentar := Button.new()
	btn_reintentar.text = "Reintentar"
	btn_reintentar.add_theme_font_size_override("font_size", 20)
	btn_reintentar.pressed.connect(func():
		Controles.aplicar_modo_mouse()
		get_tree().reload_current_scene()
	)
	hbox_botones.add_child(btn_reintentar)

	var btn_salir := Button.new()
	btn_salir.text = "Salir"
	btn_salir.add_theme_font_size_override("font_size", 20)
	btn_salir.pressed.connect(func():
		get_tree().quit()
	)
	hbox_botones.add_child(btn_salir)

	get_tree().current_scene.add_child(layer)

func _formatear_tiempo(segundos_totales: float) -> String:
	var total_seg := int(segundos_totales)
	var horas := total_seg / 3600
	var minutos := (total_seg % 3600) / 60
	var segundos := total_seg % 60
	if horas > 0:
		return "%02d:%02d:%02d" % [horas, minutos, segundos]
	return "%02d:%02d" % [minutos, segundos]

func _cerrar_dialogo() -> void:
	_esperando_e = false
	if is_instance_valid(_dialogo_activo):
		_dialogo_activo.queue_free()
	_dialogo_activo = null

func _meta_circulo_cumplida() -> bool:
	var circulo := get_tree().get_first_node_in_group("circulo_objetivo")
	if not is_instance_valid(circulo):
		return false
	var meta: int = int(circulo.get("meta_enemigos"))
	var actuales: int = int(circulo.get("enemigos_en_circulo"))
	return meta > 0 and actuales >= meta

func _meta_coleccionables_cumplida(jugador: Node3D) -> bool:
	var meta: int = int(jugador.get("total_coleccionables_hud"))
	var obtenidos: Array = jugador.get("coleccionables_obtenidos")
	if obtenidos == null:
		return false
	return meta > 0 and obtenidos.size() >= meta

func _meta_eliminados_cumplida() -> bool:
	var circulo := get_tree().get_first_node_in_group("circulo_objetivo")
	if not is_instance_valid(circulo):
		return false
	var meta: int = int(circulo.get("meta_enemigos"))
	var eliminados: int = int(circulo.get("enemigos_eliminados"))
	return meta > 0 and eliminados >= meta
