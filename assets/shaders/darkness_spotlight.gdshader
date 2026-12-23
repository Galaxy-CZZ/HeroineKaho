shader_type canvas_item;

// 大崎甜花「关灯限制视野」聚光灯暗幕滤镜
uniform vec2 spotlight_uv = vec2(0.5, 0.5);
uniform float darkness : hint_range(0.0, 0.96) = 0.0;
uniform float radius : hint_range(0.08, 0.45) = 0.19;
uniform float softness : hint_range(0.02, 0.25) = 0.11;
uniform float aspect_ratio = 1.7777;

void fragment() {
	vec2 diff = UV - spotlight_uv;
	diff.x *= aspect_ratio;
	float dist = length(diff);
	float mask = smoothstep(radius, radius + softness, dist);
	COLOR = vec4(0.02, 0.01, 0.06, mask * darkness);
}
