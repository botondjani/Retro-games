class_name Backdrop
extends TextureRect
## Teljes képernyős, shaderrel rajzolt háttér külön SubViewportban:
## - álló háttér (is_static): egyszer számolódik ki (és méretváltáskor), utána csak kép;
## - mozgó háttér: csökkentett felbontásban (scale), felnagyítva.
## Telefonon így a háttér nem terheli a GPU-t natív felbontáson minden képkockában.
## A shader a "size" paramétert a teljes (vásznon mért) méretre kapja, így UV * size ugyanúgy működik.

var mat := ShaderMaterial.new()
var _vp := SubViewport.new()
var _rect := ColorRect.new()
var _scale := 1.0
var _static := true


func _init(shader: Shader, scale := 1.0, is_static := true) -> void:
	mat.shader = shader
	_scale = scale
	_static = is_static


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # fában vagyunk: az eltolásokat is nullázni kell
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if _static else SubViewport.UPDATE_ALWAYS
	_rect.material = mat
	_vp.add_child(_rect)
	add_child(_vp)
	texture = _vp.get_texture()
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	_vp.size = Vector2i((size * _scale).ceil().max(Vector2.ONE))
	_rect.size = Vector2(_vp.size)
	mat.set_shader_parameter("size", size)
	redraw()


## Álló háttérnél újraszámolás kérése (pl. paraméterváltás után).
func redraw() -> void:
	if _static:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_param(param: String, value: Variant) -> void:
	mat.set_shader_parameter(param, value)
	redraw()
