class_name PauseOverlay
extends Control
## Makes frozen time obvious: the world loses most of its colour and darkens at
## the edges, behind a bright frame and a big PAUSED sign. Orders still work, so
## nothing is covered up. Hidden while a story scene is playing.

const ACCENT := Color(1.0, 0.8, 0.3)
## Below the status text and the "Shots fired" alert.
const SIGN_TOP := 210.0
const FADE := 0.15
## Drains the picture behind the HUD by `amount` (0–1).
const DRAIN := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float amount = 0.0;
void fragment() {
	vec3 seen = texture(screen, SCREEN_UV).rgb;
	float edge = smoothstep(0.3, 0.8, distance(SCREEN_UV, vec2(0.5)));
	vec3 drained = mix(seen, vec3(dot(seen, vec3(0.3, 0.59, 0.11))) * vec3(0.9, 0.97, 1.1), 0.65);
	drained *= mix(0.85, 0.35, edge);
	COLOR = vec4(mix(seen, drained, amount), 1.0);
}"

var _drain: ColorRect
var _banner: PanelContainer
var _frame: Panel
var _amount := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drain = ColorRect.new()
	_drain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = DRAIN
	var material_ := ShaderMaterial.new()
	material_.shader = shader
	_drain.material = material_
	add_child(_drain)
	_frame = Panel.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.set_border_width_all(10)
	border.border_color = ACCENT
	_frame.add_theme_stylebox_override(&"panel", border)
	add_child(_frame)
	_build_sign()
	hide()


func _build_sign() -> void:
	_banner = PanelContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.07, 0.9)
	style.border_color = ACCENT
	style.border_width_top = 4
	style.border_width_bottom = 4
	style.content_margin_left = 44
	style.content_margin_right = 44
	style.content_margin_top = 10
	style.content_margin_bottom = 14
	_banner.add_theme_stylebox_override(&"panel", style)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", 2)
	_banner.add_child(rows)
	var title := Label.new()
	title.text = "❚❚  PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 58)
	title.add_theme_color_override(&"font_color", ACCENT)
	rows.add_child(title)
	var hint := RichTextLabel.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.bbcode_enabled = true
	hint.fit_content = true
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.add_theme_font_size_override(&"normal_font_size", 22)
	hint.text = "Orders still work  ·  %s to resume" % ObjectivePanel.key("Space")
	hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows.add_child(hint)
	add_child(_banner)


func _process(delta: float) -> void:
	var dialog := get_tree().get_first_node_in_group(&"dialog") as DialogBox
	# Hidden behind story scenes and full-screen cards: they own the pause.
	var covered := dialog and dialog.playing or get_tree().get_first_node_in_group(&"modal") != null
	if covered:
		_amount = 0.0
	else:
		_amount = move_toward(_amount, 1.0 if get_tree().paused else 0.0, delta / FADE)
	visible = _amount > 0.0
	if not visible:
		return
	(_drain.material as ShaderMaterial).set_shader_parameter(&"amount", _amount)
	_banner.modulate.a = _amount
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2.ONE * lerpf(1.25, 1.0, smoothstep(0.0, 1.0, _amount))
	_banner.position = Vector2((size.x - _banner.size.x) * 0.5, SIGN_TOP)
	_frame.modulate.a = _amount * (0.7 + 0.3 * sin(Time.get_ticks_msec() / 350.0))
