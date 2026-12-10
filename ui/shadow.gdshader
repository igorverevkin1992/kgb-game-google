shader_type canvas_item;
// Мягкая тень предмета: силуэт его рисунка (альфа), размытый и затемнённый.
// Прямоугольник тени шире рисунка на inset с каждой стороны — размытию есть куда растечься.

uniform vec2 inset = vec2(0.05, 0.05);
uniform vec2 blur = vec2(0.01, 0.01);
uniform float opacity : hint_range(0.0, 1.0) = 0.55;

float alpha_at(sampler2D tex, vec2 uv) {
	vec2 t = (uv - inset) / (vec2(1.0) - 2.0 * inset);
	if (t.x < 0.0 || t.y < 0.0 || t.x > 1.0 || t.y > 1.0) {
		return 0.0;
	}
	return texture(tex, t).a;
}

void fragment() {
	float a = 0.0;
	for (int i = -3; i <= 3; i++) {
		for (int j = -3; j <= 3; j++) {
			a += alpha_at(TEXTURE, UV + vec2(float(i), float(j)) * blur);
		}
	}
	COLOR = vec4(0.0, 0.0, 0.0, a / 49.0 * opacity);
}
