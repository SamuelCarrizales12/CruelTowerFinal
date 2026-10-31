extends Node
## Autoload "Telemetria": registra lo que hace el jugador y lo manda a la API local.
## Se agrega en Proyecto > Configuración del proyecto > Globales > Autoload (nombre: Telemetria).
##
## Servidor: en PC prueba localhost; en celular lo descubre por la red WiFi
## (el servidor Node responde a un aviso UDP). Se guarda la última dirección que funcionó.

const PUERTO_API := 3000
const PUERTO_DESCUBRIMIENTO := 41234
const CLAVE_DESCUBRIMIENTO := "CRUEL_TOWER_DISCOVER"
## Respaldo opcional: IP fija de tu PC en el WiFi. Déjala vacía si el descubrimiento te basta.
const IP_PC_EN_RED := ""
const INTERVALO_BUSQUEDA := 10.0   # segundos entre intentos de encontrar el servidor

const GAME_VERSION := "1.0.0"
const INTERVALO_ENVIO := 5.0       # segundos entre envíos
const INTERVALO_POSICION := 1.0    # una muestra de posición por segundo
const MAX_EVENTOS := 2000
const MAX_COLA := 100
const CONFIG_PATH := "user://telemetria.cfg"

var username: String = ""          # Se puede cambiar: Telemetria.username = "Ana"
var session_id: String = ""
var run_id: String = ""            # vacío = no hay run activo
var level_name: String = "Nivel 1"
var t_run: float = 0.0             # segundos jugados (no cuenta el tiempo en pausa)

var servidor_base: String = ""     # ej. "http://192.168.1.50:3000"; vacío = aún no se encuentra

var _jugador: Node3D = null
var _eventos: Array = []
var _posiciones: Array = []
var _seq_evento := 0
var _seq_pos := 0
var _acc_pos := 0.0
var _acc_envio := 0.0
var _acc_latido := 0.0

var _http: HTTPRequest
var _cola: Array = []              # lotes JSON pendientes de enviar
var _ocupado := false
var _saliendo := false

# Búsqueda del servidor
var _http_salud: HTTPRequest
var _udp: PacketPeerUDP
var _candidatos: Array = []
var _probe_actual := ""
var _probando := false
var _buscando := false
var _acc_busqueda := 0.0
var _fallos_envio := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # sigue enviando aunque el juego esté en pausa
	get_tree().set_auto_accept_quit(false)   # para poder avisar al servidor antes de cerrar
	username = _cargar_username()
	session_id = _nuevo_id()
	_http = HTTPRequest.new()
	_http.timeout = 5.0
	add_child(_http)
	_http.request_completed.connect(_on_http_done)
	_http_salud = HTTPRequest.new()
	_http_salud.timeout = 2.0
	add_child(_http_salud)
	_http_salud.request_completed.connect(_on_salud)
	_encolar_lote()  # registra el inicio de sesión (sirve para medir quién abre y no juega)
	_buscar_servidor()

# ---------------------------------------------------------------- API pública

## Llamar desde Character._ready()
func iniciar_run(jugador: Node3D, nivel: String = "Nivel 1") -> void:
	if run_id != "":
		finalizar_run("quit", "cambio_de_escena")
	_jugador = jugador
	level_name = nivel
	run_id = _nuevo_id()
	t_run = 0.0
	_seq_evento = 0
	_seq_pos = 0
	_acc_pos = 0.0
	jugador.tree_exiting.connect(_on_jugador_sale, CONNECT_ONE_SHOT)
	evento("level_start")

## Registra un evento. Si no se pasa posición, usa la del jugador.
func evento(tipo: String, datos: Dictionary = {}, pos: Variant = null) -> void:
	if run_id == "" or _eventos.size() >= MAX_EVENTOS:
		return
	var p: Vector3 = Vector3.ZERO
	if pos is Vector3:
		p = pos
	elif is_instance_valid(_jugador):
		p = _jugador.global_position
	_eventos.append({
		"seq": _seq_evento, "type": tipo, "t": snappedf(t_run, 0.01),
		"x": snappedf(p.x, 0.01), "y": snappedf(p.y, 0.01), "z": snappedf(p.z, 0.01),
		"data": datos
	})
	_seq_evento += 1

## El jugador murió: guarda el evento y cierra el run
func muerte(causa: String = "desconocido") -> void:
	evento("death", {"cause": causa})
	finalizar_run("died")

## Cambia el nombre con el que se reporta al jugador (lo llama SaveLoad al elegir/cargar una partida).
## Lo guarda en user://telemetria.cfg para recordarlo la próxima vez que se abra el juego.
func set_username(nombre: String) -> void:
	nombre = nombre.strip_edges()
	if nombre == "" or nombre == username:
		return
	username = nombre
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("jugador", "username", nombre)
	cfg.save(CONFIG_PATH)
	_encolar_lote()  # actualiza la sesión en la base de datos con el nombre nuevo

## Para cuando agregues una meta al nivel
func nivel_completado() -> void:
	evento("level_complete")
	finalizar_run("completed")

func finalizar_run(resultado: String, motivo: String = "") -> void:
	if run_id == "":
		return
	if resultado == "quit":
		evento("quit", {"reason": motivo})
	_encolar_lote(resultado)
	run_id = ""
	_jugador = null

## Fija el servidor a mano, por ejemplo "http://192.168.1.50:3000"
func set_servidor(url: String) -> void:
	url = url.strip_edges().trim_suffix("/")
	if url == "":
		return
	_guardar_servidor(url)
	servidor_base = ""
	_buscando = false
	_buscar_servidor()

## Usar en lugar de get_tree().quit()
func salir_del_juego() -> void:
	if _saliendo:
		return
	_saliendo = true
	finalizar_run("quit", "cerrar_juego")
	_encolar_lote("", "quit_game")
	var limite := Time.get_ticks_msec() + 2500  # espera máximo 2.5 s a que se envíe
	# Si no hay servidor no tiene sentido esperar
	while servidor_base != "" and (_ocupado or not _cola.is_empty()) and Time.get_ticks_msec() < limite:
		_enviar_siguiente()
		await get_tree().process_frame
	get_tree().quit()

# ------------------------------------------------------------------ internos

func _process(delta: float) -> void:
	_acc_envio += delta
	_acc_latido += delta
	var en_pausa := get_tree().paused

	if run_id != "" and not en_pausa:
		t_run += delta
		_acc_pos += delta
		if _acc_pos >= INTERVALO_POSICION:
			_acc_pos = 0.0
			_muestrear_posicion()

	if _acc_envio >= INTERVALO_ENVIO:
		_acc_envio = 0.0
		if run_id != "" or not _eventos.is_empty():
			_encolar_lote()
		elif _acc_latido >= 20.0:  # en menús: señal de vida cada 20 s
			_acc_latido = 0.0
			_encolar_lote()
	
	# Si no hay servidor, se vuelve a buscar cada cierto tiempo
	_revisar_udp()
	if servidor_base == "" and not _buscando:
		_acc_busqueda += delta
		if _acc_busqueda >= INTERVALO_BUSQUEDA:
			_acc_busqueda = 0.0
			_buscar_servidor()
	
	_enviar_siguiente()

func _muestrear_posicion() -> void:
	if not is_instance_valid(_jugador):
		return
	var p := _jugador.global_position
	_posiciones.append({
		"seq": _seq_pos, "t": snappedf(t_run, 0.01),
		"x": snappedf(p.x, 0.01), "y": snappedf(p.y, 0.01), "z": snappedf(p.z, 0.01)
	})
	_seq_pos += 1

func _encolar_lote(fin_run: String = "", fin_sesion: String = "") -> void:
	var slot := 1
	if has_node("/root/SaveLoad"):
		slot = SaveLoad.current_slot
	var lote := {
		"username": username, "session_id": session_id,
		"game_version": GAME_VERSION, "platform": OS.get_name(),
		"run_id": run_id, "level_name": level_name, "slot": slot,
		"t": snappedf(t_run, 0.01),
		"events": _eventos, "positions": _posiciones,
		"run_end": fin_run, "session_end": fin_sesion
	}
	_cola.append(JSON.stringify(lote))
	_eventos = []
	_posiciones = []
	while _cola.size() > MAX_COLA:
		_cola.pop_front()
	_enviar_siguiente()

func _enviar_siguiente() -> void:
	if _ocupado or _cola.is_empty() or servidor_base == "":
		return
	_ocupado = true
	var err := _http.request(servidor_base + "/api/telemetry/batch", ["Content-Type: application/json"], HTTPClient.METHOD_POST, _cola[0])
	if err != OK:
		_ocupado = false

func _on_http_done(resultado: int, codigo: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_ocupado = false
	if resultado != HTTPRequest.RESULT_SUCCESS:
		# Sin conexión: el lote se queda en la cola. Tras 3 fallos seguidos se vuelve a buscar el servidor
		_fallos_envio += 1
		if _fallos_envio >= 3:
			_fallos_envio = 0
			servidor_base = ""
			_acc_busqueda = INTERVALO_BUSQUEDA
		return
	_fallos_envio = 0
	if codigo == 200 or (codigo >= 400 and codigo < 500):
		_cola.pop_front()  # 4xx se descarta para que un lote inválido no bloquee la cola
	if not _cola.is_empty():
		_enviar_siguiente()

# ----------------------------------------------------- búsqueda del servidor

func _es_movil() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")

func _buscar_servidor() -> void:
	if _buscando or servidor_base != "":
		return
	_buscando = true
	_candidatos.clear()
	
	var guardado := _cargar_servidor_guardado()
	if guardado != "":
		_candidatos.append(guardado)
	if _es_movil():
		_enviar_descubrimiento()  # la respuesta llega después y se agrega a los candidatos
	else:
		_candidatos.append("http://localhost:%d" % PUERTO_API)
		_candidatos.append("http://127.0.0.1:%d" % PUERTO_API)
	if IP_PC_EN_RED != "":
		_candidatos.append("http://%s:%d" % [IP_PC_EN_RED, PUERTO_API])
	_probar_siguiente()

func _probar_siguiente() -> void:
	if _probando or servidor_base != "":
		return
	if _candidatos.is_empty():
		_buscando = false
		return
	_buscando = true
	_probe_actual = _candidatos.pop_front()
	_probando = true
	if _http_salud.request(_probe_actual + "/api/health") != OK:
		_probando = false
		_probar_siguiente()

func _on_salud(resultado: int, codigo: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_probando = false
	if resultado == HTTPRequest.RESULT_SUCCESS and codigo == 200:
		_fijar_servidor(_probe_actual)
	else:
		_probar_siguiente()

func _fijar_servidor(base: String) -> void:
	servidor_base = base
	_buscando = false
	_fallos_envio = 0
	_guardar_servidor(base)
	print("[Telemetria] Servidor encontrado: ", base)
	_enviar_siguiente()

# Aviso UDP a toda la red local: el servidor responde con su puerto y su IP sale del paquete
func _enviar_descubrimiento() -> void:
	if _udp == null:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
	_udp.set_dest_address("255.255.255.255", PUERTO_DESCUBRIMIENTO)
	_udp.put_packet(CLAVE_DESCUBRIMIENTO.to_utf8_buffer())

func _revisar_udp() -> void:
	if _udp == null:
		return
	while _udp.get_available_packet_count() > 0:
		var texto := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		if servidor_base != "":
			continue
		var datos = JSON.parse_string(texto)
		if ip != "" and datos is Dictionary and datos.has("port"):
			var base := "http://%s:%d" % [ip, int(datos["port"])]
			if not _candidatos.has(base):
				_candidatos.push_front(base)
			_probar_siguiente()

func _cargar_servidor_guardado() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		return str(cfg.get_value("servidor", "url", ""))
	return ""

func _guardar_servidor(base: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("servidor", "url", base)
	cfg.save(CONFIG_PATH)

# ------------------------------------------------------------------ varios

func _on_jugador_sale() -> void:
	# El jugador salió del árbol (cambio de escena) sin haber muerto: cuenta como abandono
	if run_id != "":
		finalizar_run("quit", "salio_de_la_escena")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		salir_del_juego()

func _nuevo_id() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()

func _cargar_username() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK and str(cfg.get_value("jugador", "username", "")) != "":
		return str(cfg.get_value("jugador", "username"))
	var nuevo := "Jugador_%d" % randi_range(1000, 9999)
	cfg.set_value("jugador", "username", nuevo)
	cfg.save(CONFIG_PATH)
	return nuevo
