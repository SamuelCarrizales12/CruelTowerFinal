extends Node
# Autoload "Controles": ajustes, detección de pantalla táctil, vibración,
# zona segura y mapa de entrada (teclado, gamepad y táctil conviven).

signal ajustes_cambiados

const CONFIG_PATH: String = "user://settings.cfg"
const SECCION: String = "controles"

# Duraciones de vibración en ms (rango de referencia: 30-80)
const VIB_CORTA: int = 30
const VIB_MEDIA: int = 50
const VIB_LARGA: int = 80

enum ModoTactil { AUTO, SIEMPRE, NUNCA }

var modo_tactil: int = ModoTactil.AUTO
var opacidad: float = 0.6
var tamano: float = 1.0
var zona_muerta: float = 0.2
var vibracion: bool = true

# En modo táctil se quitan los clics de mouse de estas acciones: el sistema
# convierte cada toque en un clic y dispararía al tocar cualquier parte
const ACCIONES_CON_MOUSE: Array[String] = ["disparar", "apuntar"]
var _mouse_guardado: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_asegurar_acciones()
	cargar()
	ajustes_cambiados.connect(_aplicar_mapa)
	_aplicar_mapa()

# --- Estado ---

func es_tactil() -> bool:
	match modo_tactil:
		ModoTactil.SIEMPRE:
			return true
		ModoTactil.NUNCA:
			return false
	return DisplayServer.is_touchscreen_available()

# Con pantalla táctil el mouse queda libre; con teclado se captura
func aplicar_modo_mouse() -> void:
	if es_tactil():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# Notch y bordes: devuelve (izquierda, arriba, derecha, abajo) en coordenadas del canvas
func margenes_seguros(vp: Vector2) -> Vector4:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return Vector4.ZERO
	var pantalla := Vector2(DisplayServer.screen_get_size())
	if pantalla.x <= 0.0 or pantalla.y <= 0.0:
		return Vector4.ZERO
	var segura := Rect2(DisplayServer.get_display_safe_area())
	var k := vp / pantalla
	return Vector4(
		segura.position.x * k.x,
		segura.position.y * k.y,
		(pantalla.x - segura.end.x) * k.x,
		(pantalla.y - segura.end.y) * k.y)

# --- Vibración ---

func vibrar(ms: int = VIB_MEDIA) -> void:
	if vibracion and (OS.has_feature("android") or OS.has_feature("ios")):
		Input.vibrate_handheld(ms)

# --- Guardado en user://settings.cfg (mismo archivo que audio y video) ---

func cargar() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	modo_tactil = clampi(int(config.get_value(SECCION, "modo", ModoTactil.AUTO)), 0, 2)
	opacidad = clampf(float(config.get_value(SECCION, "opacidad", 0.6)), 0.2, 1.0)
	tamano = clampf(float(config.get_value(SECCION, "tamano", 1.0)), 0.7, 1.5)
	zona_muerta = clampf(float(config.get_value(SECCION, "zona_muerta", 0.2)), 0.05, 0.5)
	vibracion = bool(config.get_value(SECCION, "vibracion", true))

func guardar() -> void:
	var config := ConfigFile.new()
	config.load(CONFIG_PATH) # conserva las secciones de audio y video
	config.set_value(SECCION, "modo", modo_tactil)
	config.set_value(SECCION, "opacidad", opacidad)
	config.set_value(SECCION, "tamano", tamano)
	config.set_value(SECCION, "zona_muerta", zona_muerta)
	config.set_value(SECCION, "vibracion", vibracion)
	config.save(CONFIG_PATH)

# --- Mapa de entrada ---

func _aplicar_mapa() -> void:
	if es_tactil():
		for accion in ACCIONES_CON_MOUSE:
			if not InputMap.has_action(accion):
				continue
			for e in InputMap.action_get_events(accion):
				if e is InputEventMouseButton:
					_mouse_guardado.append([accion, e])
					InputMap.action_erase_event(accion, e)
	else:
		for par in _mouse_guardado:
			if not InputMap.action_has_event(par[0], par[1]):
				InputMap.action_add_event(par[0], par[1])
		_mouse_guardado.clear()

# Crea las acciones que falten y agrega el gamepad sin tocar tus teclas
func _asegurar_acciones() -> void:
	_tecla("saltar", KEY_SPACE)
	_tecla("arma_1", KEY_1)
	_tecla("arma_2", KEY_2)
	_tecla("cambiar_arma", KEY_Q)
	_pad_boton("saltar", JOY_BUTTON_A)
	_pad_boton("interactuar", JOY_BUTTON_X)
	_pad_boton("recargar", JOY_BUTTON_Y)
	_pad_boton("cambiar_arma", JOY_BUTTON_LEFT_SHOULDER)
	_pad_boton("correr", JOY_BUTTON_LEFT_STICK)
	_pad_eje("disparar", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_pad_eje("apuntar", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_pad_eje("mover_izquierda", JOY_AXIS_LEFT_X, -1.0)
	_pad_eje("mover_derecha", JOY_AXIS_LEFT_X, 1.0)
	_pad_eje("mover_adelante", JOY_AXIS_LEFT_Y, -1.0)
	_pad_eje("mover_atras", JOY_AXIS_LEFT_Y, 1.0)
	# Cámara con el stick derecho (la lee character.gd)
	_pad_eje("mirar_izquierda", JOY_AXIS_RIGHT_X, -1.0)
	_pad_eje("mirar_derecha", JOY_AXIS_RIGHT_X, 1.0)
	_pad_eje("mirar_arriba", JOY_AXIS_RIGHT_Y, -1.0)
	_pad_eje("mirar_abajo", JOY_AXIS_RIGHT_Y, 1.0)

func _asegurar(accion: String, evento: InputEvent) -> void:
	if not InputMap.has_action(accion):
		InputMap.add_action(accion, 0.2)
	if not InputMap.action_has_event(accion, evento):
		InputMap.action_add_event(accion, evento)

func _tecla(accion: String, tecla: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = tecla
	_asegurar(accion, e)

func _pad_boton(accion: String, boton: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = boton
	e.device = -1
	_asegurar(accion, e)

func _pad_eje(accion: String, eje: JoyAxis, signo: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = eje
	e.axis_value = signo
	e.device = -1
	_asegurar(accion, e)
