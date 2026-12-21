// Перефарбовує одяг на портреті ватаги (пурпурові пікселі) у колір ватаги.
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.25, 0.37, 0.54, 1.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV) * COLOR;
	if (t.g < 0.12 && abs(t.r - t.b) < 0.12 && t.r > 0.25) t.rgb = tint.rgb * (t.r + 0.2);
	COLOR = t;
}
