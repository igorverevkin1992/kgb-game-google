shader_type canvas_item;
// Бумага: неровный тон листа, волокна и пятнышки поверх цвета подложки.
// Координаты — локальные, поэтому фактура не «плывёт» при прокрутке.

uniform float amount : hint_range(0.0, 0.3) = 0.09;
// Фотофактура бумаги (assets/textures/paper_*.webp): яркость листа, нормированная так, что
// среднее = 0.7. Отражается зеркально при повторе — без швов. photo_amount 0 — только шум.
uniform sampler2D photo : repeat_enable, filter_linear;
uniform float photo_amount : hint_range(0.0, 1.0) = 0.0;
uniform float photo_scale = 900.0;
varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	float k = 1.0;
	if (photo_amount < 1.0) {
		float blot = noise(local / 140.0) * 0.55 + noise(local / 40.0) * 0.3;
		float fiber = noise(local * vec2(0.9, 0.08)) * 0.5 + hash(floor(local)) * 0.5;
		float speck = step(0.997, hash(floor(local / 2.0) + 17.0));
		k = 1.0 - amount + amount * (blot * 0.8 + fiber * 0.35) - speck * 0.12;
	}
	if (photo_amount > 0.0) {
		vec2 uv = local / photo_scale;
		uv = 1.0 - abs(mod(uv, 2.0) - 1.0);
		float l = texture(photo, uv).r / 0.7;
		// С фотофактурой шумовые волокна и крапинки не нужны: только сам скан листа.
		k = mix(k, l, photo_amount);
	}
	COLOR.rgb *= k;
}
