extends Node2D

## 绘制地图边界围栏、外围暗草区与四角标志柱，让边界一目了然


func _draw() -> void:
	var half: Vector2 = GameData.ARENA_HALF_SIZE
	var rect := Rect2(-half, half * 2.0)

	# 围栏外围的暗色草地遮罩（让边界外视觉明显区分）
	var pad: float = 900.0
	var out_col := Color(0.16, 0.28, 0.14, 0.55)
	draw_rect(Rect2(-half.x - pad, -half.y - pad, half.x * 2.0 + pad * 2.0, pad), out_col)
	draw_rect(Rect2(-half.x - pad, half.y, half.x * 2.0 + pad * 2.0, pad), out_col)
	draw_rect(Rect2(-half.x - pad, -half.y, pad, half.y * 2.0), out_col)
	draw_rect(Rect2(half.x, -half.y, pad, half.y * 2.0), out_col)

	# 场地内侧浅色跑道边界线
	draw_rect(rect.grow(-16.0), Color(1.0, 0.96, 0.82, 0.55), false, 4.0)

	# 红白相间的特摄活动围栏线
	var seg: float = 48.0
	var red := Color(0.92, 0.26, 0.30, 0.95)
	var white := Color(0.98, 0.96, 0.92, 0.95)
	var post_col := Color(0.32, 0.22, 0.18, 1.0)

	# 上下边
	var x: float = -half.x
	var idx: int = 0
	while x < half.x:
		var nx: float = minf(x + seg, half.x)
		var c: Color = red if idx % 2 == 0 else white
		draw_line(Vector2(x, -half.y), Vector2(nx, -half.y), c, 12.0)
		draw_line(Vector2(x, half.y), Vector2(nx, half.y), c, 12.0)
		if idx % 3 == 0:
			draw_circle(Vector2(x, -half.y), 9.0, post_col)
			draw_circle(Vector2(x, half.y), 9.0, post_col)
		x = nx
		idx += 1

	# 左右边
	var y: float = -half.y
	idx = 0
	while y < half.y:
		var ny: float = minf(y + seg, half.y)
		var c: Color = red if idx % 2 == 0 else white
		draw_line(Vector2(-half.x, y), Vector2(-half.x, ny), c, 12.0)
		draw_line(Vector2(half.x, y), Vector2(half.x, ny), c, 12.0)
		if idx % 3 == 0:
			draw_circle(Vector2(-half.x, y), 9.0, post_col)
			draw_circle(Vector2(half.x, y), 9.0, post_col)
		y = ny
		idx += 1

	# 四个角落的金色星标柱
	for corner in [
		Vector2(-half.x, -half.y),
		Vector2(half.x, -half.y),
		Vector2(-half.x, half.y),
		Vector2(half.x, half.y),
	]:
		draw_circle(corner, 16.0, post_col)
		draw_circle(corner, 11.0, Color(1.0, 0.84, 0.25))
