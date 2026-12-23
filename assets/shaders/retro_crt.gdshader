shader_type canvas_item;

// 轻量级复古街机/掌机扫描线与暖色暗角滤镜（保持 Q 版角色清晰锐利，不糊字）
uniform float scanline_strength : hint_range(0.0, 0.35) = 0.11;
uniform float vignette_strength : hint_range(0.0, 0.5) = 0.22;
uniform float line_density : hint_range(120.0, 480.0) = 240.0;

void fragment() {
	vec2 uv = UV;
	float scan = sin(uv.y * line_density * 3.14159265);
	float scan_mask = 1.0 - scanline_strength * (0.5 + 0.5 * scan);

	vec2 dist = uv - vec2(0.5);
	float vig = 1.0 - dot(dist, dist) * vignette_strength * 2.2;
	float darkness = clamp(1.0 - scan_mask * vig, 0.0, 0.55);

	COLOR = vec4(0.05, 0.03, 0.08, darkness);
}
