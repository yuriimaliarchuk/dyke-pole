extends "res://scripts/battle_view.gd"
## Поле бою в 3D, як у першому Shogun: справжній рельєф і вільна камера, а бійці — пласкі спрайти,
## повернуті до камери. Логіка бою (battle.gd), керування й накладки (контури, накази, корогви, дим)
## — ті самі, що в ізометрії; тут лише інша «проекція» і сцена.
## Камера: WASD/стрілки — рух, колесо — наближення, затиснута середня — обертати й нахиляти, Q/E — обертати.

const S := 0.25        # одиниця поля бою → метри
const HS := 0.3        # висота пагорба → метри
const ATLAS := preload("res://assets/battle/units.png")
const CORPSES := preload("res://assets/battle/corpses.png")
const TUFT := preload("res://assets/battle/tuft.png")
const BLOB := preload("res://assets/battle/blob.png")
const RIDERS := preload("res://assets/battle/riders.png")
const RIDERS_DEAD := preload("res://assets/battle/riders_dead.png")
const TREES := preload("res://assets/battle/trees.png")

const SPRITE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec2 grid = vec2(4.0, 3.0);
uniform bool billboard = true;
uniform float shade = 1.0;
varying vec3 tint;
varying vec4 cd;
varying float flip;
void vertex() {
	tint = COLOR.rgb;
	cd = INSTANCE_CUSTOM;
	vec3 cam_r = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 fwd = vec3(cos(cd.x), 0.0, sin(cd.x));
	flip = dot(fwd, cam_r) < 0.0 ? 1.0 : 0.0;
	if (billboard) {
		// стоїть прямо, але на крутому куті камери трохи нахиляється до неї (щоб згори не ставав смужкою)
		vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.55));
		vec3 wp = MODEL_MATRIX[3].xyz + cam_r * VERTEX.x + up * VERTEX.y;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}
void fragment() {
	vec2 uv = UV;
	if (billboard && flip > 0.5) uv.x = 1.0 - uv.x;
	vec4 t = texture(atlas, (vec2(cd.y, cd.z) + uv) / grid);
	if (t.a < 0.5) discard;
	vec3 c = t.rgb;
	if (t.g < 0.12 && abs(t.r - t.b) < 0.12 && t.r > 0.25) c = tint * (t.r + 0.2);
	c = mix(c, vec3(1.0), cd.w * 0.6);
	ALBEDO = c * shade;
}
"""

var vp: SubViewport
var cam3: Camera3D
var _target := Vector3.ZERO
var _yaw := -PI / 4.0
var _pitch := 0.75
var _dist := 140.0
var _units_mm: MultiMesh
var _dead_mm: MultiMesh
var _blob_mm: MultiMesh
var _riders_mm: MultiMesh
var _rdead_mm: MultiMesh
var _rdead_done := 0
var _guns := {}           # id ватаги → Node3D гармати
var _root3: Node3D
var _dead_done := 0


func start(b) -> void:
	super.start(b)
	_build_world()
	resized.connect(func(): if vp != null: vp.size = Vector2i(size))


func to3(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x * S, sim.height(p) * HS + up, p.y * S)


# ---------- Сцена ----------

func _build_world() -> void:
	if vp != null:
		vp.queue_free()
	vp = SubViewport.new()
	vp.size = Vector2i(maxi(64, int(size.x)), maxi(64, int(size.y)))
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	# небо, туман, світло
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var rain: bool = sim.weather == "rain"
	sky_mat.sky_top_color = Color("#6f9ccc") if not rain else Color("#6d7680")
	sky_mat.sky_horizon_color = Color("#d9ceb0") if not rain else Color("#a6a8a4")
	sky_mat.ground_horizon_color = Color("#d8c690")
	sky_mat.ground_bottom_color = Color("#a8925a")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color("#d9cca6")
	env.fog_density = 0.0011 if not rain else 0.004
	if rain:
		env.fog_light_color = Color("#9fa4a6")
	env.fog_sky_affect = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-35), 0)
	sun.light_energy = 1.3 if not rain else 0.6
	sun.light_color = Color("#fff1d6")
	root.add_child(sun)
	root.add_child(_terrain())
	root.add_child(_grass())
	_root3 = root
	if not sim.forests.is_empty():
		root.add_child(_trees())
	if not sim.river.is_empty():
		root.add_child(_water())
	_blob_mm = _mm_flat(BLOB, Vector2(1.3, 0.8), true)
	root.add_child(_mm_node(_blob_mm))
	_dead_mm = _mm_sprite(CORPSES, Vector2(1.0, 3.0), Vector2(1.9, 1.1), false, 0.75)
	root.add_child(_mm_node(_dead_mm))
	_dead_mm.instance_count = sim.total(0) + sim.total(1)
	_dead_mm.visible_instance_count = 0
	_dead_done = 0
	_units_mm = _mm_sprite(ATLAS, Vector2(6.0, 3.0), Vector2(1.1, 1.95), true, 1.0)
	root.add_child(_mm_node(_units_mm))
	_riders_mm = _mm_sprite(RIDERS, Vector2(4.0, 3.0), Vector2(2.5, 2.5), true, 1.0)
	root.add_child(_mm_node(_riders_mm))
	_rdead_mm = _mm_sprite(RIDERS_DEAD, Vector2(1.0, 3.0), Vector2(2.6, 1.3), false, 0.75)
	root.add_child(_mm_node(_rdead_mm))
	_rdead_mm.instance_count = sim.total(0) + sim.total(1)
	_rdead_mm.visible_instance_count = 0
	_rdead_done = 0
	_guns = {}
	for sq in sim.squads:
		if sq["gun"]:
			var g := _cannon_model()
			root.add_child(g)
			_guns[int(sq["id"])] = g
	cam3 = Camera3D.new()
	cam3.fov = 50.0
	cam3.far = 900.0
	root.add_child(cam3)
	fit_camera()


func _terrain() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := -500.0
	var hi := 1400.0
	var n := 150
	var step := (hi - lo) / n
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.004
	var grid: Array = []
	for j in n + 1:
		var row: Array = []
		for i in n + 1:
			var p := Vector2(lo + i * step, lo + j * step)
			var h: float = sim.height(p)
			var v := noise.get_noise_2d(p.x, p.y)
			var col := Color("#9c8f4e").lerp(Color("#7d7a3c"), clampf(0.5 + v, 0.0, 1.0) * 0.7)
			col = col.lerp(Color("#b8a565"), clampf(h / 30.0, 0.0, 0.6))
			if h < -1.0:
				col = col.lerp(Color("#5e5a30"), clampf(-h / 10.0, 0.0, 0.6))     # балка, береги
			if sim.in_forest(p):
				col = col.lerp(Color("#55633a"), 0.6)
			row.append([Vector3(p.x * S, h * HS, p.y * S), col, Vector2(p.x, p.y) / 40.0])
		grid.append(row)
	for j in n:
		for i in n:
			var q := [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[k][1])
				st.set_uv(q[k][2])
				st.add_vertex(q[k][0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.width = 256
	tex.height = 256
	var nz := FastNoiseLite.new()
	nz.frequency = 0.06
	tex.noise = nz
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.82, 0.8, 0.74))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	tex.color_ramp = ramp
	mat.albedo_texture = tex
	mi.material_override = mat
	return mi


## Гаї: дерева-спрайти по колу кожного гаю.
func _trees() -> MultiMeshInstance3D:
	var mm := _mm_sprite(TREES, Vector2(2.0, 1.0), Vector2(4.5, 9.0), true, 0.9)
	var pts: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for f in sim.forests:
		var r: float = f["r"]
		var n := int(r * r / 90.0)
		for i in n:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r
			pts.append([Vector2(f["c"]) + Vector2(cos(a), sin(a)) * d, rng.randi() % 2, rng.randf_range(0.75, 1.3)])
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(pts[i][2])), to3(pts[i][0], -0.1)))
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0, float(pts[i][1]), 0, 0))
	return _mm_node(mm)


## Річка: смуга води вздовж русла, з розривами на бродах.
func _water() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a: Vector2 = sim.river["a"]
	var b: Vector2 = sim.river["b"]
	var w: float = float(sim.river["w"]) * 1.15
	var dir := (b - a).normalized()
	var nrm := dir.orthogonal()
	var L := a.distance_to(b)
	var stp := 12.0
	var x := 0.0
	while x < L:
		var p0 := a + dir * x
		var p1 := a + dir * minf(x + stp, L)
		x += stp
		if sim.near_ford((p0 + p1) / 2.0):
			continue
		var y := -0.35
		var q := [Vector3((p0 - nrm * w).x * S, y, (p0 - nrm * w).y * S), Vector3((p0 + nrm * w).x * S, y, (p0 + nrm * w).y * S),
			Vector3((p1 + nrm * w).x * S, y, (p1 + nrm * w).y * S), Vector3((p1 - nrm * w).x * S, y, (p1 - nrm * w).y * S)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.45, 0.55, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.15
	m.metallic_specular = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


## Гармата: ствол на лафеті з двома колесами (прості 3D-тіла).
func _cannon_model() -> Node3D:
	var g := Node3D.new()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#3a3a3e")
	iron.metallic = 0.6
	iron.roughness = 0.4
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#6a4a2a")
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.24
	cyl.height = 2.4
	cyl.material = iron
	barrel.mesh = cyl
	barrel.rotation = Vector3(deg_to_rad(80), 0, 0)
	barrel.position = Vector3(0, 0.9, -0.3)
	g.add_child(barrel)
	var carriage := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.5, 0.3, 2.2)
	bx.material = wood
	carriage.mesh = bx
	carriage.position = Vector3(0, 0.55, 0.4)
	carriage.rotation = Vector3(deg_to_rad(-12), 0, 0)
	g.add_child(carriage)
	for sx in [-0.45, 0.45]:
		var wh := MeshInstance3D.new()
		var wc := CylinderMesh.new()
		wc.top_radius = 0.55
		wc.bottom_radius = 0.55
		wc.height = 0.12
		wc.material = wood
		wh.mesh = wc
		wh.rotation = Vector3(0, 0, deg_to_rad(90))
		wh.position = Vector3(sx, 0.55, -0.1)
		g.add_child(wh)
	return g


func _sprite_material(tex: Texture2D, grid: Vector2, billboard: bool, shade: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SPRITE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("atlas", tex)
	m.set_shader_parameter("grid", grid)
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("shade", shade)
	return m


func _mm_sprite(tex: Texture2D, grid: Vector2, quad: Vector2, billboard: bool, shade: float) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var mesh: Mesh
	if billboard:
		var q := QuadMesh.new()
		q.size = quad
		q.center_offset = Vector3(0, quad.y / 2.0, 0)
		mesh = q
	else:
		var pl := PlaneMesh.new()
		pl.size = quad
		mesh = pl
	(mesh as PrimitiveMesh).material = _sprite_material(tex, grid, billboard, shade)
	mm.mesh = mesh
	return mm


func _mm_flat(tex: Texture2D, quad: Vector2, transparent: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var pl := PlaneMesh.new()
	pl.size = quad
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pl.material = m
	mm.mesh = pl
	return mm


func _mm_node(mm: MultiMesh) -> MultiMeshInstance3D:
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


func _grass() -> MultiMeshInstance3D:
	var mm := _mm_sprite(TUFT, Vector2.ONE, Vector2(0.8, 0.8), true, 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	mm.instance_count = 5000
	for i in mm.instance_count:
		var p := Vector2(rng.randf_range(-150, 1050), rng.randf_range(-150, 1050))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), to3(p, -0.05)))
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(rng.randf() * TAU, 0, 0, 0))
	return _mm_node(mm)


# ---------- Камера ----------

func fit_camera() -> void:
	if sim == null or cam3 == null:
		return
	var c := Vector2.ZERO
	for sq in sim.squads:
		c += sq["center"]
	c /= maxf(1.0, sim.squads.size())
	_target = to3(c)
	var en: Vector2 = sim.enemy_centroid(0)
	var ours: Vector2 = sim._centroid(sim.our_squads())
	var fwd := (en - ours).normalized()
	_yaw = atan2(-fwd.x, -fwd.y)       # камера позаду наших, дивиться на ворога
	_dist = clampf(ours.distance_to(en) * S * 0.9, 50.0, 200.0)
	_target = to3(ours.lerp(en, 0.35))
	_pitch = 0.5
	_update_cam()


func _update_cam() -> void:
	_target.x = clampf(_target.x, -50.0, sim.FIELD * S + 50.0)
	_target.z = clampf(_target.z, -50.0, sim.FIELD * S + 50.0)
	_target.y = sim.height(Vector2(_target.x, _target.z) / S) * HS
	var off := Basis(Vector3.UP, _yaw) * (Basis(Vector3.RIGHT, -_pitch) * Vector3(0, 0, _dist))
	cam3.look_at_from_position(_target + off, _target)


func _zoom_at(screen: Vector2, f: float) -> void:
	if cam3 == null:
		return
	# наближення до точки під курсором
	var w := world(screen)
	var p := to3(w)
	_dist = clampf(_dist / f, 18.0, 320.0)
	_target = _target.lerp(Vector3(p.x, _target.y, p.z), 0.12 if f > 1.0 else 0.0)
	_update_cam()


func _tilt(d: float) -> void:
	if cam3 == null:
		return
	_pitch = clampf(_pitch + d, 0.2, 1.15)
	_update_cam()


func _pan_screen(d: Vector2) -> void:
	if cam3 == null:
		return
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var k := _dist / 520.0
	_target += (-right * d.x + fwd * d.y) * k
	_update_cam()


func _middle_drag(d: Vector2) -> void:
	if _mid_shift:
		_pan_screen(d)
		return
	_yaw -= d.x * 0.006
	_pitch = clampf(_pitch + d.y * 0.004, 0.2, 1.15)
	_update_cam()


# ---------- Проекція: поле ↔ екран ----------

func iso(p: Vector2) -> Vector2:
	if cam3 == null:
		return super.iso(p)
	var v := to3(p, 0.05)
	if cam3.is_position_behind(v):
		return Vector2(-9999, -9999)
	return cam3.unproject_position(v)


## Промінь з камери до перетину з землею.
func world(s: Vector2) -> Vector2:
	if cam3 == null:
		return super.world(s)
	var o := cam3.project_ray_origin(s)
	var dir := cam3.project_ray_normal(s)
	var t := 0.0
	var prev := 0.0
	while t < 1500.0:
		var p := o + dir * t
		var h: float = sim.height(Vector2(p.x, p.z) / S) * HS
		if p.y <= h:
			# уточнити між prev і t
			var a := prev
			var b := t
			for i in 10:
				var m := (a + b) / 2.0
				var q := o + dir * m
				if q.y <= sim.height(Vector2(q.x, q.z) / S) * HS:
					b = m
				else:
					a = m
			var r := o + dir * b
			return Vector2(r.x, r.z) / S
		prev = t
		t += 1.0 + t * 0.01
	var flat := o + dir * (-o.y / minf(-0.001, dir.y))
	return Vector2(flat.x, flat.z) / S


# ---------- Кадр ----------

func _process(delta: float) -> void:
	super._process(delta)
	if cam3 == null:
		return
	if Input.is_key_pressed(KEY_Q):
		_yaw += 1.4 * delta
		_update_cam()
	if Input.is_key_pressed(KEY_E):
		_yaw -= 1.4 * delta
		_update_cam()
	_sync_units()


## Перекладає бійців із симуляції в 3D: живі — спрайти з кадром, полеглі — лежать на землі.
func _sync_units() -> void:
	var live: Array = []
	var mounted: Array = []
	for sq in sim.squads:
		for m in sim.live_men(sq):
			if sq["cav"]:
				mounted.append([m, sq])
			else:
				live.append([m, sq])
	_sync_riders(mounted)
	for id in _guns:
		var gsq = sim.squad_by_id(id)
		var g: Node3D = _guns[id]
		g.visible = sim.active(gsq) or not sim.live_men(gsq).is_empty()
		var f: Vector2 = gsq["face"]
		var gp: Vector2 = Vector2(gsq["center"]) + f * (sim.half_d(gsq) + 3.0)
		g.position = to3(gp)
		g.rotation = Vector3(0, atan2(-f.x, -f.y), 0)
	if _units_mm.instance_count < live.size():
		_units_mm.instance_count = live.size() + 64
		_blob_mm.instance_count = _units_mm.instance_count
	_units_mm.visible_instance_count = live.size()
	_blob_mm.visible_instance_count = live.size()
	for i in live.size():
		var m: Dictionary = live[i][0]
		var sq: Dictionary = live[i][1]
		var p := to3(m["pos"])
		_units_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		_blob_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.25, 0)))
		var row := 2 if sq["kind"] == "janissary" else (1 if sq["kind"] == "naimyt" else 0)
		var frame := 0
		var ph := float(m["ph"])
		if sq["engaged"] and sin(ph * 1.3) > 0.2:
			frame = 3
		elif m.get("moving", false) or sq["routed"]:
			frame = 1 + (int(ph / PI) % 2)
		elif float(m.get("kneel", 0.0)) > 0.0:
			frame = 4          # присів, заряджає
		elif float(m["flash"]) > 0.0:
			frame = 5          # щойно вистрілив — рушниця при плечі
		var f: Vector2 = sq["face"]
		if sq["routed"]:
			f = -f
		_units_mm.set_instance_color(i, _cloth(sq))
		_units_mm.set_instance_custom_data(i, Color(atan2(f.y, f.x), frame, row, float(m["flash"]) * 3.0))
	# полеглі: додаються, коли падають, і лишаються
	for sq in sim.squads:
		for m in sq["men"]:
			if m["down"] and not m.get("_corpse", false):
				m["_corpse"] = true
				if sq["cav"]:
					if _rdead_done < _rdead_mm.instance_count:
						var rr := _rider_row(sq)
						_rdead_mm.set_instance_transform(_rdead_done, Transform3D(Basis(Vector3.UP, randf() * TAU), to3(m["pos"], 0.3)))
						_rdead_mm.set_instance_color(_rdead_done, _cloth(sq))
						_rdead_mm.set_instance_custom_data(_rdead_done, Color(0, 0, rr, 0))
						_rdead_done += 1
						_rdead_mm.visible_instance_count = _rdead_done
					continue
				if _dead_done >= _dead_mm.instance_count:
					continue
				var row := 2 if sq["kind"] == "janissary" else (1 if sq["kind"] == "naimyt" else 0)
				var yaw := randf() * TAU
				_dead_mm.set_instance_transform(_dead_done, Transform3D(Basis(Vector3.UP, yaw), to3(m["pos"], 0.3)))
				_dead_mm.set_instance_color(_dead_done, _cloth(sq))
				_dead_mm.set_instance_custom_data(_dead_done, Color(0, 0, row, 0))
				_dead_done += 1
				_dead_mm.visible_instance_count = _dead_done


func _rider_row(sq: Dictionary) -> int:
	match sq["kind"]:
		"rider": return 1
		"nogai": return 2
	return 0


func _sync_riders(list: Array) -> void:
	if _riders_mm.instance_count < list.size():
		_riders_mm.instance_count = list.size() + 32
	_riders_mm.visible_instance_count = list.size()
	for i in list.size():
		var m: Dictionary = list[i][0]
		var sq: Dictionary = list[i][1]
		var ph := float(m["ph"])
		var frame := 0
		if sq["engaged"] and sin(ph * 1.3) > 0.2:
			frame = 3
		elif m.get("moving", false) or sq["routed"]:
			frame = 1 + (int(ph / PI) % 2)
		var f: Vector2 = sq["face"]
		if sq["routed"]:
			f = -f
		_riders_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, to3(m["pos"])))
		_riders_mm.set_instance_color(i, _cloth(sq))
		_riders_mm.set_instance_custom_data(i, Color(atan2(f.y, f.x), frame, _rider_row(sq), float(m["flash"]) * 3.0))


func _cloth(sq: Dictionary) -> Color:
	if sq.has("cloth"):
		return Color(sq["cloth"])   # колір жупана зі спорядження отамана
	match sq["kind"]:
		"janissary": return Color("#3a5fa8")
		"naimyt": return Color("#e9e0c8")
		"hero": return Color("#b8281e")
	return CLOTH[int(sq["id"]) % CLOTH.size()].lightened(0.1)


# ---------- Малювання поверх 3D ----------

func _draw() -> void:
	if sim == null or vp == null:
		super._draw()
		return
	draw_texture_rect(vp.get_texture(), Rect2(Vector2.ZERO, size), false)
	var fs := 1.0
	_draw_orders()
	_draw_top(fs)


## Постріли й дим — на висоті рушниці, а не біля ніг.
func _draw_top(fs: float) -> void:
	for sq in sim.squads:
		if sim.active(sq):
			_draw_banner(sq, fs)
	# дим і пил — під кулями
	for p in _puffs:
		var big: bool = p.get("big", false)
		var life := puff_life(p)
		var tt := float(p["t"])
		var k := 1.0 - tt / life
		if p.get("dust", false):
			var cd := to3(p["pos"], 0.3 + tt * 1.5)
			var rd := (_p3(cd + Vector3((1.2 if big else 0.25) + tt * (3.0 if big else 1.0), 0, 0)) - _p3(cd)).length()
			draw_circle(_p3(cd), clampf(rd, 1.0, 70.0), Color(0.62, 0.53, 0.38, (0.6 if big else 0.45) * k))
			continue
		# дим пострілу: росте, повільно здіймається й зносить вітром
		var dr: Vector2 = p.get("drift", Vector2.ZERO) * tt * 0.8 + Vector2(tt * 0.6, 0)
		var c := to3(Vector2(p["pos"]) + dr, 1.5 + tt * 0.9)
		var r := (_p3(c + Vector3((1.6 if big else 0.5) + tt * (2.2 if big else 0.9), 0, 0)) - _p3(c)).length()
		draw_circle(_p3(c), clampf(r, 1.5, 110.0), Color(0.93, 0.91, 0.87, (0.6 if big else 0.42) * k * k))
	# кулі й ядра в польоті
	for sh in sim.shots:
		var k := shot_k(sh)
		if sh.get("big", false):
			var at := shot_at(sh, k)
			var c3 := to3(at[0], at[1])
			var sp := _p3(c3)
			var r := clampf((_p3(c3 + Vector3(0.35, 0, 0)) - sp).length(), 1.5, 12.0)
			draw_circle(_p3(to3(at[0], 0.05)), r * 0.9, Color(0, 0, 0, 0.25))      # тінь на землі
			var back := shot_at(sh, k - 0.06)
			draw_line(_p3(to3(back[0], back[1])), sp, Color(0.3, 0.27, 0.24, 0.35), r)
			draw_circle(sp, r, Color(0.13, 0.12, 0.11))
		else:
			var head := shot_at(sh, k)
			var tail := shot_at(sh, k - 0.1)
			var tail2 := shot_at(sh, k - 0.3)
			var h2 := _p3(to3(head[0], head[1]))
			var t2 := _p3(to3(tail[0], tail[1]))
			draw_line(_p3(to3(tail2[0], tail2[1])), t2, Color(1.0, 0.92, 0.7, 0.18), 1.0)
			draw_line(t2, h2, Color(1.0, 0.95, 0.78, 0.9), 2.0)
	_draw_weather()
	if paused and not sim.done:
		draw_string(get_theme_default_font(), Vector2(size.x / 2.0 - 80, 44), "ПАУЗА", HORIZONTAL_ALIGNMENT_CENTER, 160, 30, Color(1, 0.95, 0.8, 0.95))


func _p3(v: Vector3) -> Vector2:
	if cam3.is_position_behind(v):
		return Vector2(-9999, -9999)
	return cam3.unproject_position(v)


func _banner_base(sq: Dictionary, fs: float) -> Vector2:
	var head := to3(sq["leader"], 3.2)
	if cam3.is_position_behind(head):
		return Vector2(-9999, -9999)
	return cam3.unproject_position(head)
