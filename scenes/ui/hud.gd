class_name Hud
## Looks shared by the mission HUD.

const DARK := Color(0.05, 0.06, 0.07, 0.8)


static func box(color: Color, margin := 8.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	style.set_content_margin_all(margin)
	return style
