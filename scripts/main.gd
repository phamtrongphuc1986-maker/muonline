extends Node2D
# Thánh Kiếm Đại Lục – bản chơi thử. Mọi hình vẽ bằng code, không dùng tài nguyên ngoài.

const FONT := preload("res://fonts/DejaVuSans-Bold.ttf")
const TW := 64.0
const TH := 32.0
const N := 48
const CENTER := Vector2(24, 24)
const SPAWN := Vector2i(24, 27)
const SAVE := "user://thanhkiem.json"

var CLASSES := {
	"kiemsi": {"ten": "Kiếm Sĩ", "hp": 170.0, "mp": 40.0, "atk": 14.0, "range": 70.0, "proj": false,
		"color": Color("c0392b"), "skill": "Lốc Kiếm", "cost": 12.0, "mo_ta": "Cận chiến, máu trâu"},
	"phapsu": {"ten": "Pháp Sư", "hp": 105.0, "mp": 120.0, "atk": 17.0, "range": 250.0, "proj": true,
		"color": Color("4f7fe0"), "skill": "Hoả Cầu", "cost": 18.0, "mo_ta": "Phép diện rộng"},
	"cungthu": {"ten": "Cung Thủ", "hp": 125.0, "mp": 70.0, "atk": 12.0, "range": 290.0, "proj": true,
		"color": Color("3f9b62"), "skill": "Tiễn Vũ", "cost": 14.0, "mo_ta": "Bắn xa, linh hoạt"},
}
const CLASS_ORDER := ["kiemsi", "phapsu", "cungthu"]

const MON := {
	"soi": {"ten": "Sói Xám", "hp": 45.0, "atk": 5.0, "exp": 12, "gold": 3, "lv": 1, "size": 14.0, "speed": 95.0},
	"nhen": {"ten": "Nhện Độc", "hp": 80.0, "atk": 9.0, "exp": 24, "gold": 6, "lv": 4, "size": 15.0, "speed": 85.0},
	"xuong": {"ten": "Bộ Xương", "hp": 130.0, "atk": 14.0, "exp": 42, "gold": 10, "lv": 8, "size": 16.0, "speed": 80.0},
	"quyda": {"ten": "Quỷ Đá", "hp": 240.0, "atk": 22.0, "exp": 80, "gold": 22, "lv": 12, "size": 22.0, "speed": 70.0},
}
const ZONES := ["Thành Ánh Kim", "Đồng Cỏ Bình Minh", "Rừng Sương Mù", "Hoang Mạc Tro Tàn"]

# 0 cỏ, 1 đường, 2 nước, 3 nền đá thị trấn, 4 cát
var tiles := PackedByteArray()
var solid := PackedByteArray()
var shade := PackedFloat32Array()
var rng := RandomNumberGenerator.new()

var world: Node2D
var fx: Node2D
var player
var monsters: Array = []
var cam: Camera2D
var mini_tex: ImageTexture
var hud_draw
var mini_draw

var state := "chon"   # chon | choi | chet
var msg := ""
var msg_t := 0.0
var auto_on := false
var big_map := false
var joy := Vector2.ZERO
var joy_knob := Vector2.ZERO
var joy_idx := -1
var potion_t := 0.0
var save_t := 0.0
var headless := false
var test_t := 0.0


# ---------------------------------------------------------------- khởi tạo

func _ready() -> void:
	rng.seed = 20261216
	headless = DisplayServer.get_name() == "headless"
	_gen_map()
	var ground := Ground.new()
	ground.game = self
	add_child(ground)
	world = Node2D.new()
	world.y_sort_enabled = true
	add_child(world)
	fx = Node2D.new()
	fx.z_index = 50
	add_child(fx)
	_place_objects()
	player = Player.new()
	player.game = self
	player.position = tile_center(SPAWN)
	world.add_child(player)
	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	player.add_child(cam)
	cam.make_current()
	_spawn_monsters()
	_build_minimap()
	_build_hud()
	if OS.get_environment("TK_SHOT") == "" and _load():
		state = "choi"
		say("Chào mừng trở lại đại lục!")
	if OS.get_environment("TK_SHOT") != "":
		_shots(OS.get_environment("TK_SHOT"))
	if headless:
		start_game("kiemsi")
		auto_on = true
		player.position = tile_center(Vector2i(24, 33))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_draw = HudDraw.new()
	hud_draw.game = self
	hud_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_draw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud_draw)
	var clip := Control.new()
	clip.name = "MiniClip"
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(clip)
	mini_draw = MiniDraw.new()
	mini_draw.game = self
	mini_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_draw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip.add_child(mini_draw)


func _shots(dir: String) -> void:
	await get_tree().create_timer(1.0).timeout
	_snap(dir + "/1-chon-lop.png")
	start_game("cungthu")
	player.position = tile_center(Vector2i(24, 32))
	auto_on = true
	await get_tree().create_timer(5.0).timeout
	_snap(dir + "/2-danh-quai.png")
	auto_on = false
	player.target = null
	player.position = tile_center(Vector2i(23, 27))
	await get_tree().create_timer(1.5).timeout
	_snap(dir + "/3-thi-tran.png")
	big_map = true
	await get_tree().create_timer(0.5).timeout
	_snap(dir + "/4-ban-do.png")
	get_tree().quit()


func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("TK-SHOT ", path)


# ---------------------------------------------------------------- bản đồ

func idx(i: int, j: int) -> int:
	return j * N + i


func g2s(g: Vector2) -> Vector2:
	return Vector2((g.x - g.y) * TW * 0.5, (g.x + g.y) * TH * 0.5)


func s2g(p: Vector2) -> Vector2:
	return Vector2(p.x / TW + p.y / TH, p.y / TH - p.x / TW)


func tile_center(t: Vector2i) -> Vector2:
	return g2s(Vector2(t.x + 0.5, t.y + 0.5))


func cell_of(p: Vector2) -> Vector2i:
	var g := s2g(p)
	return Vector2i(floori(g.x), floori(g.y))


func walkable(p: Vector2) -> bool:
	var c := cell_of(p)
	if c.x < 1 or c.y < 1 or c.x >= N - 1 or c.y >= N - 1:
		return false
	var k := idx(c.x, c.y)
	return solid[k] == 0 and tiles[k] != 2


func zone_of(p: Vector2) -> int:
	var d := s2g(p).distance_to(CENTER)
	if d < 6.5:
		return 0
	if d < 13.0:
		return 1
	if d < 18.5:
		return 2
	return 3


func _gen_map() -> void:
	tiles.resize(N * N)
	solid.resize(N * N)
	shade.resize(N * N)
	for j in N:
		for i in N:
			var d := Vector2(i + 0.5, j + 0.5).distance_to(CENTER)
			var t := 0
			if d < 6.0:
				t = 3
			elif d >= 18.5 + rng.randf_range(-0.6, 0.6):
				t = 4
			tiles[idx(i, j)] = t
			solid[idx(i, j)] = 0
			shade[idx(i, j)] = rng.randf_range(-0.05, 0.05)
	for k in N:
		for w in [23, 24]:
			_set_path(w, k)
			_set_path(k, w)
	_lake(Vector2(13, 35), 3.6)
	_lake(Vector2(35, 13), 3.0)
	_lake(Vector2(35, 35), 2.4)


func _set_path(i: int, j: int) -> void:
	var t := tiles[idx(i, j)]
	if t == 0 or t == 4:
		tiles[idx(i, j)] = 1


func _lake(c: Vector2, r: float) -> void:
	for j in N:
		for i in N:
			var k := idx(i, j)
			if tiles[k] == 1 or tiles[k] == 3:
				continue
			if Vector2(i + 0.5, j + 0.5).distance_to(c) < r + rng.randf_range(-0.4, 0.4):
				tiles[k] = 2


func _near_path(i: int, j: int) -> bool:
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var a := i + di
			var b := j + dj
			if a >= 0 and b >= 0 and a < N and b < N and tiles[idx(a, b)] == 1:
				return true
	return false


func _add_obj(kind: String, c: Vector2i, variant := 0) -> void:
	var o := Prop.new()
	o.game = self
	o.kind = kind
	o.variant = variant
	o.position = tile_center(c)
	world.add_child(o)
	solid[idx(c.x, c.y)] = 1


func _place_objects() -> void:
	for h in [Vector2i(20, 20), Vector2i(27, 20), Vector2i(20, 27), Vector2i(27, 27), Vector2i(20, 24), Vector2i(26, 21)]:
		if tiles[idx(h.x, h.y)] != 1:
			_add_obj("house", h, rng.randi_range(0, 2))
	_add_obj("fountain", Vector2i(25, 25))
	_add_obj("sword", Vector2i(22, 22))
	for j in N:
		for i in N:
			var k := idx(i, j)
			if solid[k] == 1 or tiles[k] == 2 or tiles[k] == 1 or tiles[k] == 3:
				continue
			var edge := i < 2 or j < 2 or i > N - 3 or j > N - 3
			var z := zone_of(tile_center(Vector2i(i, j)))
			if edge:
				_add_obj("rock" if tiles[k] == 4 else "tree", Vector2i(i, j), z)
				continue
			if _near_path(i, j) or z == 0:
				continue
			var r := rng.randf()
			if z == 1 and r < 0.07:
				_add_obj("tree", Vector2i(i, j), 1)
			elif z == 2 and r < 0.17:
				_add_obj("tree", Vector2i(i, j), 2)
			elif z == 3 and r < 0.06:
				_add_obj("rock", Vector2i(i, j), 3)


func _random_cell(zone: int) -> Vector2i:
	for _n in 400:
		var c := Vector2i(rng.randi_range(2, N - 3), rng.randi_range(2, N - 3))
		var p := tile_center(c)
		if walkable(p) and zone_of(p) == zone and tiles[idx(c.x, c.y)] != 1:
			return c
	return Vector2i(24, 36)


func _spawn_monsters() -> void:
	var plan := [[1, "soi", 16], [2, "nhen", 9], [2, "xuong", 6], [3, "quyda", 10], [3, "xuong", 4]]
	for p in plan:
		for _n in p[2]:
			var m := Monster.new()
			m.game = self
			var key: String = p[1]
			m.setup(key, tile_center(_random_cell(p[0])), rng.randi_range(0, 2))
			world.add_child(m)
			monsters.append(m)


func _build_minimap() -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var cols := [Color("3f7a3a"), Color("b59a63"), Color("2f6fb0"), Color("8a8f99"), Color("c9a86a")]
	for j in N:
		for i in N:
			var k := idx(i, j)
			var c: Color = cols[tiles[k]]
			if solid[k] == 1:
				c = c.darkened(0.45)
			img.set_pixel(i, j, c)
	mini_tex = ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- vòng lặp

func _process(delta: float) -> void:
	if msg_t > 0.0:
		msg_t -= delta
	if hud_draw:
		hud_draw.queue_redraw()
		var vs := get_viewport().get_visible_rect().size
		var clip: Control = hud_draw.get_parent().get_node("MiniClip")
		clip.visible = state != "chon"
		clip.position = Vector2(vs.x - 176, 44)
		clip.size = Vector2(160, 160)
		mini_draw.size = clip.size
		mini_draw.queue_redraw()
	if state != "choi":
		return
	var p = player
	p.atk_cd -= delta
	p.skill_cd -= delta
	_regen(delta)
	if joy.length() > 0.15:
		p.target = null
		_move_player(joy * 170.0 * delta)
	elif p.target != null:
		if not is_instance_valid(p.target) or p.target.dead_t > 0.0:
			p.target = nearest(320.0) if auto_on else null
		if p.target != null:
			_fight(delta)
		else:
			p.moving = false
	elif auto_on:
		p.target = nearest(320.0)
		p.moving = false
	else:
		p.moving = false
	if headless:
		test_t += delta
		if test_t >= 5.0:
			test_t = 0.0
			print("TK-TEST cap=", p.lv, " kn=", p.xp, " mau=", int(p.hp), "/", int(p.maxhp), " vang=", p.gold, " o=", cell_of(p.position), " vung=", ZONES[zone_of(p.position)])
	save_t += delta
	if save_t > 20.0:
		save_t = 0.0
		save()


func _regen(delta: float) -> void:
	var p = player
	p.regen_t += delta
	if p.regen_t >= 1.0:
		p.regen_t = 0.0
		var town := zone_of(p.position) == 0
		p.hp = minf(p.maxhp, p.hp + p.maxhp * (0.08 if town else 0.01))
		p.mp = minf(p.maxmp, p.mp + p.maxmp * (0.10 if town else 0.03))
	potion_t += delta
	if potion_t >= 25.0:
		potion_t = 0.0
		if p.potions < 5:
			p.potions += 1


func _move_player(v: Vector2) -> void:
	var p = player
	p.moving = true
	if absf(v.x) > 0.05:
		p.facing = signf(v.x)
	if walkable(p.position + v):
		p.position += v
	elif walkable(p.position + Vector2(v.x, 0)):
		p.position.x += v.x
	elif walkable(p.position + Vector2(0, v.y)):
		p.position.y += v.y


func _fight(delta: float) -> void:
	var p = player
	var m = p.target
	var c: Dictionary = CLASSES[p.cls]
	var d: float = p.position.distance_to(m.position)
	if d > float(c["range"]):
		_move_player((m.position - p.position).normalized() * 170.0 * delta)
		return
	p.moving = false
	p.facing = signf(m.position.x - p.position.x) if absf(m.position.x - p.position.x) > 2.0 else p.facing
	if p.atk_cd <= 0.0:
		p.atk_cd = 0.75
		p.swing = 0.3
		var dmg: float = p.atk * rng.randf_range(0.85, 1.15)
		var crit := rng.randf() < 0.1
		if crit:
			dmg *= 1.8
		if c["proj"]:
			shoot(m, dmg, crit, "orb" if p.cls == "phapsu" else "arrow")
		else:
			damage_monster(m, dmg, crit)
			effect_ring(m.position, 10.0, 34.0, Color(1, 0.9, 0.6), 0.25)


func nearest(r: float):
	var best = null
	var bd := r
	for m in monsters:
		if m.dead_t > 0.0:
			continue
		var d: float = player.position.distance_to(m.position)
		if d < bd:
			bd = d
			best = m
	return best


func monsters_near(pos: Vector2, r: float) -> Array:
	var out: Array = []
	for m in monsters:
		if m.dead_t <= 0.0 and pos.distance_to(m.position) <= r:
			out.append(m)
	return out


# ---------------------------------------------------------------- chiến đấu

func damage_monster(m, dmg: float, crit := false) -> void:
	if m.dead_t > 0.0:
		return
	m.hp -= dmg
	m.hit_t = 0.15
	m.angry = true
	float_text(m.position + Vector2(0, -40), str(int(dmg)) + ("!" if crit else ""), Color(1, 0.85, 0.3) if crit else Color.WHITE)
	if m.hp <= 0.0:
		m.die()
		var d: Dictionary = MON[m.key]
		var gain := int(float(d["exp"]) * (1.0 + 0.15 * m.extra))
		var gold := int(d["gold"]) + rng.randi_range(0, int(d["gold"]))
		player.gold += gold
		float_text(m.position + Vector2(0, -62), "+" + str(gain) + " KN  +" + str(gold) + " vàng", Color(0.6, 1, 0.6))
		add_exp(gain)


func exp_need(lv: int) -> int:
	return 25 + lv * lv * 15


func add_exp(n: int) -> void:
	var p = player
	p.xp += n
	while p.xp >= exp_need(p.lv):
		p.xp -= exp_need(p.lv)
		p.lv += 1
		p.recalc()
		p.hp = p.maxhp
		p.mp = p.maxmp
		say("Lên cấp " + str(p.lv) + "!")
		effect_ring(p.position, 10.0, 90.0, Color(1, 0.85, 0.3), 0.8)
		save()


func hit_player(m, dmg: float) -> void:
	var p = player
	if state != "choi" or p.hp <= 0.0:
		return
	p.hp -= dmg
	p.hurt_t = 0.2
	float_text(p.position + Vector2(0, -70), "-" + str(int(dmg)), Color(1, 0.35, 0.3))
	if p.hp <= 0.0:
		p.hp = 0.0
		p.target = null
		state = "chet"
		say("Bạn đã gục ngã bởi " + String(MON[m.key]["ten"]))


func respawn() -> void:
	var p = player
	p.position = tile_center(SPAWN)
	p.hp = p.maxhp
	p.mp = p.maxmp
	state = "choi"
	say("Đã hồi sinh tại Thành Ánh Kim")


func use_skill() -> void:
	var p = player
	var c: Dictionary = CLASSES[p.cls]
	if p.skill_cd > 0.0:
		return
	if p.mp < float(c["cost"]):
		say("Không đủ năng lượng")
		return
	var targets: Array = []
	if p.cls == "kiemsi":
		targets = monsters_near(p.position, 130.0)
		effect_ring(p.position, 20.0, 130.0, Color(1, 0.4, 0.3), 0.4)
		p.swing = 0.45
		for m in targets:
			damage_monster(m, p.atk * 2.2, false)
	elif p.cls == "phapsu":
		var t = p.target if p.target != null and is_instance_valid(p.target) and p.target.dead_t <= 0.0 else nearest(300.0)
		if t == null:
			say("Không có mục tiêu")
			return
		var at: Vector2 = t.position
		effect_ring(at, 10.0, 95.0, Color(1, 0.55, 0.15), 0.5)
		effect_ring(at, 5.0, 60.0, Color(1, 0.9, 0.4), 0.35)
		for m in monsters_near(at, 95.0):
			damage_monster(m, p.atk * 2.6, false)
		targets = [t]
	else:
		targets = monsters_near(p.position, 320.0)
		targets.sort_custom(func(a, b): return p.position.distance_to(a.position) < p.position.distance_to(b.position))
		targets = targets.slice(0, 4)
		if targets.is_empty():
			say("Không có mục tiêu")
			return
		for m in targets:
			shoot(m, p.atk * 1.7, false, "arrow")
	p.mp -= float(c["cost"])
	p.skill_cd = 4.0


func use_potion() -> void:
	var p = player
	if p.potions <= 0:
		say("Hết bình máu")
		return
	if p.hp >= p.maxhp:
		return
	p.potions -= 1
	p.hp = minf(p.maxhp, p.hp + p.maxhp * 0.4)
	effect_ring(p.position, 10.0, 50.0, Color(0.4, 1, 0.5), 0.4)


func press_attack() -> void:
	var t = nearest(420.0)
	if t == null:
		say("Không có quái gần đây")
		return
	player.target = t


func start_game(cls: String) -> void:
	player.cls = cls
	player.lv = 1
	player.xp = 0
	player.gold = 0
	player.recalc()
	player.hp = player.maxhp
	player.mp = player.maxmp
	state = "choi"
	say("Chào mừng " + String(CLASSES[cls]["ten"]) + " đến Thánh Kiếm Đại Lục!")
	save()


# ---------------------------------------------------------------- hiệu ứng

func say(t: String) -> void:
	msg = t
	msg_t = 2.6
	if headless:
		print("TK-TEST ", t)


func float_text(pos: Vector2, t: String, c: Color) -> void:
	var f := FloatText.new()
	f.text = t
	f.color = c
	f.position = pos
	fx.add_child(f)


func effect_ring(pos: Vector2, r0: float, r1: float, c: Color, life: float) -> void:
	var e := Ring.new()
	e.position = pos
	e.r0 = r0
	e.r1 = r1
	e.color = c
	e.life = life
	fx.add_child(e)


func shoot(target, dmg: float, crit: bool, kind: String) -> void:
	var s := Shot.new()
	s.game = self
	s.target = target
	s.dmg = dmg
	s.crit = crit
	s.kind = kind
	s.position = player.position + Vector2(0, -34)
	fx.add_child(s)


func ell(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


func text(ci: CanvasItem, pos: Vector2, t: String, size: int, col: Color, center := false, outline := true) -> void:
	var w := -1.0
	var al := HORIZONTAL_ALIGNMENT_LEFT
	var at := pos
	if center:
		w = 600.0
		al = HORIZONTAL_ALIGNMENT_CENTER
		at = pos - Vector2(300, 0)
	if outline:
		ci.draw_string_outline(FONT, at, t, al, w, size, 5, Color(0, 0, 0, 0.85))
	ci.draw_string(FONT, at, t, al, w, size, col)


# ---------------------------------------------------------------- lưu

func save() -> void:
	if state == "chon" or headless or OS.get_environment("TK_SHOT") != "":
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"cls": player.cls, "lv": player.lv, "xp": player.xp, "gold": player.gold}))


func _load() -> bool:
	if headless or not FileAccess.file_exists(SAVE):
		return false
	var f := FileAccess.open(SAVE, FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or not CLASSES.has(str(d.get("cls", ""))):
		return false
	player.cls = str(d["cls"])
	player.lv = int(d.get("lv", 1))
	player.xp = int(d.get("xp", 0))
	player.gold = int(d.get("gold", 0))
	player.recalc()
	player.hp = player.maxhp
	player.mp = player.maxmp
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


# ---------------------------------------------------------------- điều khiển cảm ứng

func vsize() -> Vector2:
	return get_viewport().get_visible_rect().size


func joy_center() -> Vector2:
	return Vector2(150, vsize().y - 150)


func btn(which: String) -> Vector2:
	var vs := vsize()
	match which:
		"atk": return Vector2(vs.x - 120, vs.y - 120)
		"skill": return Vector2(vs.x - 255, vs.y - 85)
		"potion": return Vector2(vs.x - 95, vs.y - 260)
		"auto": return Vector2(vs.x - 230, vs.y - 215)
	return Vector2.ZERO


func class_cards() -> Array:
	var vs := vsize()
	var w := minf(300.0, (vs.x - 120) / 3.0)
	var h := 300.0
	var total := w * 3 + 40
	var x0 := (vs.x - total) / 2.0
	var y0 := vs.y * 0.5 - h * 0.5 + 40
	var out: Array = []
	for k in 3:
		out.append(Rect2(x0 + k * (w + 20), y0, w, h))
	return out


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			_touch_down(te.index, te.position)
		elif te.index == joy_idx:
			joy_idx = -1
			joy = Vector2.ZERO
			joy_knob = Vector2.ZERO
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == joy_idx:
			_joy_update(de.position)


func _touch_down(i: int, pos: Vector2) -> void:
	var vs := vsize()
	if state == "chon":
		var cards := class_cards()
		for k in 3:
			if cards[k].has_point(pos):
				start_game(CLASS_ORDER[k])
		return
	if state == "chet":
		respawn()
		return
	if big_map:
		big_map = false
		return
	if Rect2(vs.x - 176, 44, 160, 160).has_point(pos):
		big_map = true
		return
	if pos.distance_to(btn("atk")) < 68:
		press_attack()
		return
	if pos.distance_to(btn("skill")) < 48:
		use_skill()
		return
	if pos.distance_to(btn("potion")) < 42:
		use_potion()
		return
	if pos.distance_to(btn("auto")) < 40:
		auto_on = not auto_on
		say("Tự động đánh: " + ("BẬT" if auto_on else "TẮT"))
		return
	if joy_idx == -1 and pos.x < vs.x * 0.5 and pos.y > vs.y * 0.35:
		joy_idx = i
		_joy_update(pos)


func _joy_update(pos: Vector2) -> void:
	joy_knob = (pos - joy_center()).limit_length(80.0)
	joy = joy_knob / 80.0


# ================================================================ các lớp vẽ

class Ground extends Node2D:
	var game

	func _ready() -> void:
		z_index = -10

	func _draw() -> void:
		var n: int = game.N
		var base := [Color("4c8a3f"), Color("b59a63"), Color("2f6fb0"), Color("8d929c"), Color("cfae6e")]
		for j in n:
			for i in n:
				var k: int = game.idx(i, j)
				var t: int = game.tiles[k]
				var c: Color = base[t]
				if t == 0:
					var z: int = game.zone_of(game.tile_center(Vector2i(i, j)))
					if z == 2:
						c = Color("2f6a3a")
				c = c.lightened(game.shade[k]) if game.shade[k] > 0 else c.darkened(-game.shade[k])
				var pts := PackedVector2Array([game.g2s(Vector2(i, j)), game.g2s(Vector2(i + 1, j)), game.g2s(Vector2(i + 1, j + 1)), game.g2s(Vector2(i, j + 1))])
				draw_colored_polygon(pts, c)
				if t == 3:
					draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.12), 1.0)
				elif t == 2:
					var ctr: Vector2 = game.tile_center(Vector2i(i, j))
					draw_line(ctr + Vector2(-10, -2), ctr + Vector2(8, -2), Color(1, 1, 1, 0.25), 1.5)


class Prop extends Node2D:
	var game
	var kind := "tree"
	var variant := 0

	func _ready() -> void:
		set_process(kind == "fountain" or kind == "sword")

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		match kind:
			"tree": _tree()
			"rock": _rock()
			"house": _house()
			"fountain": _fountain()
			"sword": _sword()

	func _tree() -> void:
		game.ell(self, Vector2(0, 2), 22, 10, Color(0, 0, 0, 0.25))
		draw_rect(Rect2(-4, -26, 8, 28), Color("5a3c1e"))
		var c := Color("2e7d32") if variant <= 1 else Color("1f4d2b")
		if variant == 0:
			c = Color("3a6b35")
		draw_circle(Vector2(0, -44), 22, c.darkened(0.2))
		draw_circle(Vector2(-10, -36), 16, c)
		draw_circle(Vector2(10, -38), 15, c)
		draw_circle(Vector2(2, -54), 14, c.lightened(0.15))

	func _rock() -> void:
		game.ell(self, Vector2(0, 2), 22, 9, Color(0, 0, 0, 0.25))
		draw_colored_polygon(PackedVector2Array([Vector2(-22, 2), Vector2(-16, -18), Vector2(-2, -28), Vector2(16, -20), Vector2(22, 2)]), Color("6d6259"))
		draw_colored_polygon(PackedVector2Array([Vector2(-2, -28), Vector2(16, -20), Vector2(22, 2), Vector2(4, 2)]), Color("564c45"))

	func _house() -> void:
		var h := 42.0
		var L := Vector2(-30, 0)
		var R := Vector2(30, 0)
		var B := Vector2(0, 15)
		var T := Vector2(0, -15)
		var up := Vector2(0, -h)
		var walls := [Color("d8c7a3"), Color("c7b08a"), Color("e0d2b4")]
		var roofs := [Color("a33a2c"), Color("2f5d9a"), Color("6b4a8a")]
		var wc: Color = walls[variant]
		var rc: Color = roofs[variant]
		game.ell(self, Vector2(0, 4), 38, 18, Color(0, 0, 0, 0.25))
		draw_colored_polygon(PackedVector2Array([L, B, B + up, L + up]), wc.darkened(0.15))
		draw_colored_polygon(PackedVector2Array([B, R, R + up, B + up]), wc)
		draw_colored_polygon(PackedVector2Array([B + Vector2(8, -3), B + Vector2(20, -9), B + Vector2(20, -33), B + Vector2(8, -27)]), Color("5a3c1e"))
		draw_colored_polygon(PackedVector2Array([L + Vector2(10, 2), L + Vector2(20, 7), L + Vector2(20, -9), L + Vector2(10, -14)]), Color("f5d27a"))
		var apex := Vector2(0, -h - 36)
		draw_colored_polygon(PackedVector2Array([L + up + Vector2(-6, 2), B + up + Vector2(0, 6), apex]), rc.darkened(0.2))
		draw_colored_polygon(PackedVector2Array([B + up + Vector2(0, 6), R + up + Vector2(6, 2), apex]), rc)

	func _fountain() -> void:
		game.ell(self, Vector2(0, 0), 30, 15, Color("7d838e"))
		game.ell(self, Vector2(0, -3), 24, 11, Color("3d82c9"))
		draw_rect(Rect2(-4, -30, 8, 28), Color("a7adb8"))
		game.ell(self, Vector2(0, -30), 10, 5, Color("bfe0ff"))
		var t := Time.get_ticks_msec() / 1000.0
		for k in 3:
			var a := t * 2.0 + k * 2.1
			draw_circle(Vector2(cos(a) * 8, -30 + fmod(t * 20 + k * 6, 18)), 2, Color(0.8, 0.9, 1, 0.8))

	func _sword() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		game.ell(self, Vector2(0, 2), 26, 12, Color("5c5f66"))
		draw_circle(Vector2(0, -40), 26 + sin(t * 2) * 3, Color(1, 0.85, 0.4, 0.18))
		draw_colored_polygon(PackedVector2Array([Vector2(0, -78), Vector2(5, -68), Vector2(5, -6), Vector2(-5, -6), Vector2(-5, -68)]), Color("dfe6f6"))
		draw_rect(Rect2(-16, -8, 32, 5), Color("e8c35a"))
		draw_circle(Vector2(0, -6), 3.5, Color("c0392b"))


class Player extends Node2D:
	var game
	var cls := "kiemsi"
	var lv := 1
	var xp := 0
	var gold := 0
	var hp := 100.0
	var maxhp := 100.0
	var mp := 50.0
	var maxmp := 50.0
	var atk := 10.0
	var facing := 1.0
	var moving := false
	var t := 0.0
	var swing := 0.0
	var hurt_t := 0.0
	var atk_cd := 0.0
	var skill_cd := 0.0
	var regen_t := 0.0
	var potions := 5
	var target = null

	func recalc() -> void:
		var d: Dictionary = game.CLASSES[cls]
		maxhp = float(d["hp"]) * (1.0 + 0.18 * (lv - 1))
		maxmp = float(d["mp"]) * (1.0 + 0.12 * (lv - 1))
		atk = float(d["atk"]) * (1.0 + 0.16 * (lv - 1))

	func _process(delta: float) -> void:
		t += delta
		swing = maxf(0.0, swing - delta)
		hurt_t = maxf(0.0, hurt_t - delta)
		queue_redraw()

	func _draw() -> void:
		var d: Dictionary = game.CLASSES[cls]
		var col: Color = d["color"]
		var bob := sin(t * 12.0) * 2.0 if moving else sin(t * 2.0) * 0.8
		var f := facing
		game.ell(self, Vector2(0, 2), 16, 7, Color(0, 0, 0, 0.3))
		if game.state == "chet":
			draw_colored_polygon(PackedVector2Array([Vector2(-22, -4), Vector2(22, -4), Vector2(22, 4), Vector2(-22, 4)]), col.darkened(0.4))
			return
		var by := -bob
		var leg := sin(t * 12.0) * 4.0 if moving else 0.0
		draw_line(Vector2(-4, -12 + by), Vector2(-4 - leg, 0), Color("3b2a1a"), 5)
		draw_line(Vector2(4, -12 + by), Vector2(4 + leg, 0), Color("3b2a1a"), 5)
		draw_colored_polygon(PackedVector2Array([Vector2(-10 * f, -40 + by), Vector2(-16 * f, -8 + by), Vector2(-4 * f, -10 + by)]), col.darkened(0.35))
		var body := col if hurt_t <= 0.0 else Color(1, 0.5, 0.5)
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -40 + by), Vector2(10, -40 + by), Vector2(12, -12 + by), Vector2(-12, -12 + by)]), body)
		draw_rect(Rect2(-11, -22 + by, 22, 4), Color("e8c35a"))
		draw_circle(Vector2(0, -50 + by), 9, Color("f1c9a0"))
		draw_circle(Vector2(3 * f, -51 + by), 1.6, Color("2a1a10"))
		var sw := swing / 0.3
		var hand := Vector2(13 * f, -28 + by)
		match cls:
			"kiemsi":
				draw_colored_polygon(PackedVector2Array([Vector2(-9, -56 + by), Vector2(9, -56 + by), Vector2(10, -48 + by), Vector2(-10, -48 + by)]), Color("9aa3b5"))
				var ang := (-0.9 + sw * 2.2) * f
				var tip := hand + Vector2(sin(ang), -cos(ang)) * 34
				draw_line(hand, tip, Color("e6ecf8"), 4)
				draw_line(hand + Vector2(-6, 0).rotated(ang), hand + Vector2(6, 0).rotated(ang), Color("e8c35a"), 3)
			"phapsu":
				draw_colored_polygon(PackedVector2Array([Vector2(-11, -54 + by), Vector2(11, -54 + by), Vector2(2 * f, -76 + by)]), col.darkened(0.3))
				draw_line(hand + Vector2(0, 16), hand + Vector2(0, -30), Color("8a6a3a"), 3)
				draw_circle(hand + Vector2(0, -32), 6 + sw * 4, Color(0.6, 0.85, 1, 0.9))
			"cungthu":
				draw_colored_polygon(PackedVector2Array([Vector2(-10, -54 + by), Vector2(10, -54 + by), Vector2(0, -62 + by)]), col.darkened(0.3))
				if f > 0:
					draw_arc(hand, 18, -1.3, 1.3, 12, Color("8a6a3a"), 3)
				else:
					draw_arc(hand, 18, PI - 1.3, PI + 1.3, 12, Color("8a6a3a"), 3)
				draw_line(hand + Vector2(0, -17), hand + Vector2(0, 17), Color(0.9, 0.9, 0.9, 0.8), 1)
		game.text(self, Vector2(0, -84 + by), String(d["ten"]) + " Lv" + str(lv), 13, Color("ffe9a6"), true)


class Monster extends Node2D:
	var game
	var key := "soi"
	var hp := 10.0
	var maxhp := 10.0
	var extra := 0
	var home := Vector2.ZERO
	var goal := Vector2.ZERO
	var wander_t := 0.0
	var atk_cd := 0.0
	var dead_t := 0.0
	var hit_t := 0.0
	var t := 0.0
	var angry := false
	var facing := 1.0

	func setup(k: String, pos: Vector2, ex: int) -> void:
		key = k
		extra = ex
		home = pos
		position = pos
		goal = pos
		var d: Dictionary = game.MON[k]
		maxhp = float(d["hp"]) * (1.0 + 0.2 * ex)
		hp = maxhp
		t = game.rng.randf() * 10.0

	func lv() -> int:
		return int(game.MON[key]["lv"]) + extra

	func die() -> void:
		dead_t = 9.0
		angry = false
		hp = 0.0

	func _process(delta: float) -> void:
		t += delta
		if dead_t > 0.0:
			dead_t -= delta
			if dead_t <= 0.0:
				hp = maxhp
				position = home
				goal = home
			queue_redraw()
			return
		hit_t = maxf(0.0, hit_t - delta)
		atk_cd -= delta
		var d: Dictionary = game.MON[key]
		var spd: float = d["speed"]
		var p = game.player
		var dp: float = position.distance_to(p.position)
		var in_town: bool = game.zone_of(p.position) == 0
		var chase: bool = game.state == "choi" and p.hp > 0.0 and not in_town and (dp < 170.0 or (angry and dp < 320.0)) and position.distance_to(home) < 380.0
		if chase:
			if dp > 30.0:
				_step((p.position - position).normalized() * spd * delta)
			elif atk_cd <= 0.0:
				atk_cd = 1.3
				game.hit_player(self, float(d["atk"]) * (1.0 + 0.15 * extra) * game.rng.randf_range(0.8, 1.2))
		else:
			angry = false
			wander_t -= delta
			if wander_t <= 0.0:
				wander_t = game.rng.randf_range(2.0, 5.0)
				goal = home + Vector2(game.rng.randf_range(-70, 70), game.rng.randf_range(-35, 35))
			if position.distance_to(goal) > 4.0:
				_step((goal - position).normalized() * spd * 0.45 * delta)
		queue_redraw()

	func _step(v: Vector2) -> void:
		if absf(v.x) > 0.01:
			facing = signf(v.x)
		var np := position + v
		if game.walkable(np) and game.zone_of(np) != 0:
			position = np

	func _draw() -> void:
		if dead_t > 0.0:
			return
		var d: Dictionary = game.MON[key]
		var s: float = d["size"]
		var b := sin(t * 6.0) * 1.5
		var f := facing
		var flash := hit_t > 0.0
		game.ell(self, Vector2(0, 2), s * 1.2, s * 0.5, Color(0, 0, 0, 0.3))
		match key:
			"soi":
				var c := Color("8a8f99") if not flash else Color.WHITE
				game.ell(self, Vector2(0, -12 + b), s * 1.2, s * 0.6, c)
				draw_circle(Vector2(14 * f, -20 + b), 9, c.lightened(0.1))
				draw_colored_polygon(PackedVector2Array([Vector2(10 * f, -27 + b), Vector2(13 * f, -36 + b), Vector2(17 * f, -27 + b)]), c.darkened(0.2))
				draw_circle(Vector2(18 * f, -21 + b), 1.8, Color("ffdd55"))
				draw_line(Vector2(-16 * f, -14 + b), Vector2(-26 * f, -22 + b), c, 4)
			"nhen":
				var c := Color("5d2f78") if not flash else Color.WHITE
				for k in 4:
					var yy := -10 + k * 3 + b
					draw_line(Vector2(0, yy), Vector2(-22, yy + 8), Color("2a1238"), 2)
					draw_line(Vector2(0, yy), Vector2(22, yy + 8), Color("2a1238"), 2)
				draw_circle(Vector2(0, -12 + b), s * 0.8, c)
				draw_circle(Vector2(8 * f, -16 + b), 7, c.lightened(0.15))
				draw_circle(Vector2(11 * f, -18 + b), 1.8, Color("ff4040"))
			"xuong":
				var c := Color("e6e0cf") if not flash else Color(1, 0.6, 0.6)
				draw_line(Vector2(-4, -14 + b), Vector2(-6, 0), c, 3)
				draw_line(Vector2(4, -14 + b), Vector2(6, 0), c, 3)
				for k in 3:
					draw_line(Vector2(-9, -32 + k * 6 + b), Vector2(9, -32 + k * 6 + b), c, 2)
				draw_line(Vector2(0, -36 + b), Vector2(0, -14 + b), c, 2)
				draw_circle(Vector2(0, -44 + b), 9, c)
				draw_circle(Vector2(-3, -45 + b), 2.4, Color("1a1a1a"))
				draw_circle(Vector2(3, -45 + b), 2.4, Color("1a1a1a"))
				draw_line(Vector2(10 * f, -30 + b), Vector2(22 * f, -52 + b), Color("9aa3b5"), 3)
			"quyda":
				var c := Color("7a5a3a") if not flash else Color.WHITE
				draw_colored_polygon(PackedVector2Array([Vector2(-22, 0), Vector2(-26, -26 + b), Vector2(-12, -46 + b), Vector2(12, -48 + b), Vector2(26, -24 + b), Vector2(22, 0)]), c)
				draw_colored_polygon(PackedVector2Array([Vector2(-12, -46 + b), Vector2(-4, -58 + b), Vector2(4, -46 + b)]), c.darkened(0.25))
				draw_circle(Vector2(-7, -32 + b), 3, Color("ff5a1f"))
				draw_circle(Vector2(7, -32 + b), 3, Color("ff5a1f"))
				draw_line(Vector2(-8, -18 + b), Vector2(8, -18 + b), Color("2a1a10"), 2)
		var top := -s * 3.4 - 10
		game.text(self, Vector2(0, top), String(d["ten"]) + " Lv" + str(lv()), 11, Color("ffb3a8") if angry else Color("e8e8e8"), true)
		if hp < maxhp:
			draw_rect(Rect2(-18, top + 4, 36, 4), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(-18, top + 4, 36 * hp / maxhp, 4), Color("e0443a"))


class Shot extends Node2D:
	var game
	var target
	var dmg := 0.0
	var crit := false
	var kind := "arrow"
	var dir := Vector2.RIGHT

	func _process(delta: float) -> void:
		if not is_instance_valid(target) or target.dead_t > 0.0:
			queue_free()
			return
		var aim: Vector2 = target.position + Vector2(0, -16)
		dir = (aim - position).normalized()
		position += dir * 620.0 * delta
		if position.distance_to(aim) < 14.0:
			game.damage_monster(target, dmg, crit)
			queue_free()
		queue_redraw()

	func _draw() -> void:
		if kind == "arrow":
			draw_line(-dir * 16, dir * 4, Color("e8d8b0"), 2)
			draw_line(dir * 4, dir * 9, Color("cfd6e6"), 3)
		else:
			draw_circle(Vector2.ZERO, 9, Color(0.5, 0.75, 1, 0.35))
			draw_circle(Vector2.ZERO, 5, Color(0.85, 0.95, 1))


class FloatText extends Node2D:
	var text := ""
	var color := Color.WHITE
	var life := 0.0

	func _process(delta: float) -> void:
		life += delta
		position.y -= 38.0 * delta
		if life > 0.9:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var a := clampf(1.3 - life * 1.4, 0.0, 1.0)
		var font: Font = preload("res://fonts/DejaVuSans-Bold.ttf")
		draw_string_outline(font, Vector2(-150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300, 16, 5, Color(0, 0, 0, a))
		draw_string(font, Vector2(-150, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 300, 16, Color(color.r, color.g, color.b, a))


class Ring extends Node2D:
	var r0 := 10.0
	var r1 := 60.0
	var color := Color.WHITE
	var life := 0.5
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		if t >= life:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := clampf(t / life, 0.0, 1.0)
		var r := lerpf(r0, r1, k)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 0.5))
		draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(color.r, color.g, color.b, 1.0 - k), 5.0)
		draw_circle(Vector2.ZERO, r, Color(color.r, color.g, color.b, (1.0 - k) * 0.15))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class MiniDraw extends Control:
	var game

	func _draw() -> void:
		var s := 4.0
		var g: Vector2 = game.s2g(game.player.position)
		var origin := size * 0.5 - Vector2(s * (g.x - g.y), s * 0.5 * (g.x + g.y))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.12, 0.85))
		draw_set_transform_matrix(Transform2D(Vector2(s, s * 0.5), Vector2(-s, s * 0.5), origin))
		draw_texture(game.mini_tex, Vector2.ZERO)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		for m in game.monsters:
			if m.dead_t > 0.0:
				continue
			var mg: Vector2 = game.s2g(m.position)
			draw_circle(origin + Vector2(s * (mg.x - mg.y), s * 0.5 * (mg.x + mg.y)), 2.0, Color("ff5545"))
		draw_circle(size * 0.5, 3.5, Color("ffe066"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("e8c35a"), false, 2.0)
		draw_rect(Rect2(4, 4, 22, 22), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(4, 4, 22, 22), Color.WHITE, false, 2.0)
		draw_line(Vector2(9, 15), Vector2(9, 9), Color.WHITE, 2)
		draw_line(Vector2(9, 9), Vector2(15, 9), Color.WHITE, 2)
		draw_line(Vector2(21, 15), Vector2(21, 21), Color.WHITE, 2)
		draw_line(Vector2(21, 21), Vector2(15, 21), Color.WHITE, 2)
		draw_rect(Rect2(0, size.y - 24, size.x, 24), Color(0, 0, 0, 0.6))
		var c: Vector2i = game.cell_of(game.player.position)
		game.text(self, Vector2(size.x * 0.5, size.y - 7), "X: " + str(c.x) + "   Y: " + str(c.y), 13, Color("ffe9a6"), true, false)


class HudDraw extends Control:
	var game

	func _draw() -> void:
		var vs: Vector2 = game.vsize()
		if game.state == "chon":
			_choose(vs)
			return
		var p = game.player
		var d: Dictionary = game.CLASSES[p.cls]
		# khung thông tin
		draw_rect(Rect2(10, 10, 300, 92), Color(0.03, 0.05, 0.1, 0.72))
		draw_rect(Rect2(10, 10, 300, 92), Color("a8842c"), false, 2)
		draw_circle(Vector2(46, 56), 28, d["color"])
		draw_arc(Vector2(46, 56), 28, 0, TAU, 32, Color("e8c35a"), 3)
		game.text(self, Vector2(46, 64), String(d["ten"]).substr(0, 1), 24, Color.WHITE, true)
		game.text(self, Vector2(84, 32), String(d["ten"]) + "  Cấp " + str(p.lv), 16, Color("ffe9a6"))
		_bar(Rect2(84, 42, 214, 16), p.hp / p.maxhp, Color("d83a32"), str(int(p.hp)) + "/" + str(int(p.maxhp)))
		_bar(Rect2(84, 62, 214, 14), p.mp / p.maxmp, Color("3a6fd8"), str(int(p.mp)) + "/" + str(int(p.maxmp)))
		game.text(self, Vector2(84, 96), "Vàng: " + str(p.gold), 13, Color("ffd76a"))
		# vùng + bản đồ nhỏ
		var zone: String = game.ZONES[game.zone_of(p.position)]
		draw_string_outline(game.FONT, Vector2(vs.x - 616, 32), zone, HORIZONTAL_ALIGNMENT_RIGHT, 600, 18, 5, Color(0, 0, 0, 0.85))
		draw_string(game.FONT, Vector2(vs.x - 616, 32), zone, HORIZONTAL_ALIGNMENT_RIGHT, 600, 18, Color("ffd76a"))
		# kinh nghiệm
		var need: float = game.exp_need(p.lv)
		draw_rect(Rect2(0, vs.y - 6, vs.x, 6), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(0, vs.y - 6, vs.x * float(p.xp) / need, 6), Color("e8c35a"))
		# joystick kiểu EasyTouch, 50% trong suốt
		var jc: Vector2 = game.joy_center()
		var a := 0.75 if game.joy_idx != -1 else 0.5
		draw_circle(jc, 84, Color(0.25, 0.25, 0.28, 0.55 * a))
		draw_arc(jc, 84, 0, TAU, 48, Color(1, 1, 1, 0.5 * a), 2)
		draw_circle(jc, 58, Color(0.4, 0.4, 0.44, 0.5 * a))
		draw_circle(jc + game.joy_knob, 34, Color(1, 1, 1, 0.9 * a))
		draw_circle(jc + game.joy_knob, 24, Color(0.85, 0.85, 0.9, 0.9 * a))
		# nút
		_btn(game.btn("atk"), 62, "Đánh", Color("8e1d22"), 0.0)
		_btn(game.btn("skill"), 44, String(d["skill"]), Color("5e3a17"), maxf(0.0, p.skill_cd) / 4.0)
		_btn(game.btn("potion"), 38, "Máu x" + str(p.potions), Color("1f6b3a"), 0.0)
		_btn(game.btn("auto"), 36, "Tự động" + ("\nBẬT" if game.auto_on else ""), Color("a8842c") if game.auto_on else Color("2a3a66"), 0.0)
		# thông báo
		if game.msg_t > 0.0:
			game.text(self, Vector2(vs.x * 0.5, 140), game.msg, 22, Color("ffe9a6"), true)
		if game.big_map:
			_big_map(vs)
		if game.state == "chet":
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.2, 0, 0, 0.55))
			game.text(self, vs * 0.5, "Bạn đã gục ngã", 34, Color("ff9a8a"), true)
			game.text(self, vs * 0.5 + Vector2(0, 44), "Chạm để hồi sinh tại thị trấn", 18, Color.WHITE, true)

	func _bar(r: Rect2, k: float, c: Color, label: String) -> void:
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y)), c)
		draw_rect(r, Color(1, 1, 1, 0.25), false, 1)
		game.text(self, r.position + Vector2(r.size.x * 0.5, r.size.y - 2), label, 11, Color.WHITE, true)

	func _btn(c: Vector2, r: float, label: String, col: Color, cd: float) -> void:
		draw_circle(c, r, Color(col.r, col.g, col.b, 0.85))
		if cd > 0.0:
			var pts := PackedVector2Array([c])
			for k in 25:
				var ang := -PI / 2 + TAU * cd * k / 24.0
				pts.append(c + Vector2(cos(ang), sin(ang)) * r)
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		draw_arc(c, r, 0, TAU, 40, Color("e8c35a"), 3)
		var lines := label.split("\n")
		var y := c.y + 6 - (lines.size() - 1) * 8
		for ln in lines:
			game.text(self, Vector2(c.x, y), ln, 15 if r > 50 else 12, Color.WHITE, true)
			y += 16

	func _big_map(vs: Vector2) -> void:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.7))
		var s := minf(vs.x / (game.N * 2.0 + 8), vs.y / (game.N + 6.0))
		var origin := Vector2(vs.x * 0.5, (vs.y - game.N * s) * 0.5)
		draw_set_transform_matrix(Transform2D(Vector2(s, s * 0.5), Vector2(-s, s * 0.5), origin))
		draw_texture(game.mini_tex, Vector2.ZERO)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		var g: Vector2 = game.s2g(game.player.position)
		draw_circle(origin + Vector2(s * (g.x - g.y), s * 0.5 * (g.x + g.y)), 6, Color("ffe066"))
		var names := [[Vector2(24, 24), 0], [Vector2(24, 14), 1], [Vector2(40, 24), 2], [Vector2(44, 44), 3]]
		for n in names:
			var q: Vector2 = n[0]
			game.text(self, origin + Vector2(s * (q.x - q.y), s * 0.5 * (q.x + q.y)), game.ZONES[n[1]], 14, Color("ffe9a6"), true)
		game.text(self, Vector2(vs.x * 0.5, vs.y - 20), "Chạm để đóng bản đồ", 14, Color.WHITE, true)

	func _choose(vs: Vector2) -> void:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.03, 0.05, 0.11, 0.92))
		game.text(self, Vector2(vs.x * 0.5, 74), "THÁNH KIẾM ĐẠI LỤC", 42, Color("e8c35a"), true)
		game.text(self, Vector2(vs.x * 0.5, 112), "Chọn lớp nhân vật", 20, Color.WHITE, true)
		var cards: Array = game.class_cards()
		for k in 3:
			var r: Rect2 = cards[k]
			var key: String = game.CLASS_ORDER[k]
			var d: Dictionary = game.CLASSES[key]
			draw_rect(r, Color("141f3d"))
			draw_rect(r, Color("a8842c"), false, 3)
			var c := r.position + Vector2(r.size.x * 0.5, 110)
			draw_circle(c, 52, Color(d["color"]).darkened(0.2))
			draw_arc(c, 52, 0, TAU, 40, Color("e8c35a"), 3)
			game.text(self, c + Vector2(0, 14), String(d["ten"]).substr(0, 1), 44, Color.WHITE, true)
			game.text(self, r.position + Vector2(r.size.x * 0.5, 200), d["ten"], 26, Color("ffe9a6"), true)
			game.text(self, r.position + Vector2(r.size.x * 0.5, 230), d["mo_ta"], 15, Color("c9cfe0"), true)
			game.text(self, r.position + Vector2(r.size.x * 0.5, 258), "Kỹ năng: " + String(d["skill"]), 14, Color("ffd76a"), true)
			game.text(self, r.position + Vector2(r.size.x * 0.5, 282), "Máu " + str(int(d["hp"])) + "  ·  Công " + str(int(d["atk"])), 13, Color("c9cfe0"), true)
