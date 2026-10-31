extends Control
# Panel de ajustes de controles táctiles. Se abre desde Settings (menú y pausa).

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	var fondo := ColorRect.new()
	fondo.color = Color(0, 0, 0, 0.6)
	add_child(fondo)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var centro := CenterContainer.new()
	add_child(centro)
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var panel := PanelContainer.new()
	centro.add_child(panel)
	
	var margen := MarginContainer.new()
	for lado in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margen.add_theme_constant_override(lado, 24)
	panel.add_child(margen)
	
	var caja := VBoxContainer.new()
	caja.custom_minimum_size = Vector2(560, 0)
	caja.add_theme_constant_override("separation", 14)
	margen.add_child(caja)
	
	var titulo := Label.new()
	titulo.text = "CONTROLES TÁCTILES"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(titulo)
	
	# Mostrar: automático / siempre (prueba en PC) / nunca
	var fila_modo := HBoxContainer.new()
	fila_modo.add_theme_constant_override("separation", 12)
	fila_modo.add_child(_etiqueta("MOSTRAR"))
	var opcion := OptionButton.new()
	opcion.custom_minimum_size = Vector2(0, 44)
	opcion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opcion.add_item("Automático (si hay pantalla táctil)")
	opcion.add_item("Siempre (modo prueba en PC)")
	opcion.add_item("Nunca")
	opcion.select(Controles.modo_tactil)
	opcion.item_selected.connect(_on_modo)
	fila_modo.add_child(opcion)
	caja.add_child(fila_modo)
	
	_fila_slider(caja, "OPACIDAD", 0.2, 1.0, 0.05, Controles.opacidad, "opacidad")
	_fila_slider(caja, "TAMAÑO", 0.7, 1.5, 0.05, Controles.tamano, "tamano")
	_fila_slider(caja, "ZONA MUERTA", 0.05, 0.5, 0.01, Controles.zona_muerta, "zona_muerta")
	
	var vibracion := CheckBox.new()
	vibracion.text = " Vibración (solo móvil)"
	vibracion.button_pressed = Controles.vibracion
	vibracion.toggled.connect(_on_vibracion)
	caja.add_child(vibracion)
	
	var cerrar := Button.new()
	cerrar.text = "CERRAR"
	cerrar.custom_minimum_size = Vector2(0, 48)
	cerrar.pressed.connect(queue_free)
	caja.add_child(cerrar)

# Se guarda siempre al cerrar el panel, incluso si la pausa lo cierra por ESC
func _exit_tree() -> void:
	Controles.guardar()

func _etiqueta(texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	l.custom_minimum_size = Vector2(150, 0)
	return l

func _fila_slider(caja: VBoxContainer, titulo: String, minimo: float, maximo: float, paso: float, valor: float, propiedad: String) -> void:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	fila.add_child(_etiqueta(titulo))
	
	var s := HSlider.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = paso
	s.value = valor
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 36)
	fila.add_child(s)
	
	var numero := Label.new()
	numero.custom_minimum_size = Vector2(56, 0)
	numero.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	numero.text = "%.2f" % valor
	fila.add_child(numero)
	
	s.value_changed.connect(func(v: float) -> void: numero.text = "%.2f" % v)
	s.value_changed.connect(_on_slider.bind(propiedad))
	caja.add_child(fila)

func _on_modo(indice: int) -> void:
	Controles.modo_tactil = indice
	Controles.ajustes_cambiados.emit()

func _on_slider(valor: float, propiedad: String) -> void:
	Controles.set(propiedad, valor)
	Controles.ajustes_cambiados.emit()

func _on_vibracion(activada: bool) -> void:
	Controles.vibracion = activada
	if activada:
		Controles.vibrar(Controles.VIB_MEDIA) # muestra cómo se siente
