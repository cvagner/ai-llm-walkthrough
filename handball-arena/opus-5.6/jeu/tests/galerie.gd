extends Node3D
## Contrôle visuel : joueurs dans des situations tirées de la simulation. Arguments : -- <dossier de sortie> <vue>
var s := Simulation.new()
var gens: Array[Personnage] = []
var cam := Camera3D.new()
var n := 0
var vue := "groupe"
var out := ""
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]; vue = a[1]
	s.auto = true; s.debuter(int(a[2]) if a.size() > 2 else 3)
	var ten := ["herons", "atlas"]
	for q in s.p:
		var g := Personnage.new(); add_child(g)
		var nom: String = "arbitre" if q.arbitre else ("gardien_" if q.role == 0 else "") + ten[q.team]
		g.construire(q, nom, Color("0a2a6e") if q.team == 0 and q.role else Color("f4c542") if q.team == 1 and q.role else Color("20242c"), [0, 1, 2, 3, 4, 5, 6, 7, 8, 2, 0, 5, 4, 1, 9, 3][q.id])
		gens.append(g)
	var sol := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(46, 26); sol.mesh = pm
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.10, 0.36, 0.50); m.roughness = 0.35; sol.material_override = m; add_child(sol)
	for i in 2:
		var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-62, 35 + 150 * i, 0); l.light_energy = 1.25 if i == 0 else 0.6; l.shadow_enabled = i == 0; add_child(l)
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.13, 0.15, 0.19); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.8, 0.86, 1.0); e.ambient_light_energy = 0.45; e.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new(); we.environment = e; add_child(we); add_child(cam); cam.fov = 30; get_viewport().msaa_3d = Viewport.MSAA_4X
func _process(_d: float) -> void:
	n += 1
	var f := Instantane.prendre(s); s.pas()
	var g := Instantane.prendre(s)
	var bal := Vector3(g[Instantane.BALLON], g[Instantane.BALLON + 1], g[Instantane.BALLON + 2])
	for i in 16: gens[i].maj(f, g, i * Instantane.N, 1.0, 1.0 / 60.0, bal)
	var h := s.porteur() if s.porteur() else s.p[3]
	if vue == "groupe": cam.position = Vector3(h.x + 3.0, 2.4, h.z + 7.5); cam.look_at(Vector3(h.x + 0.6, 1.0, h.z))
	elif vue == "portrait":
		var k: Joueur = s.p[int((n / 40) % 14)]; var d := Vector3(cos(k.yaw), 0, sin(k.yaw)); cam.position = Vector3(k.x, 1.35, k.z) + d * 2.9 + Vector3(-d.z, 0, d.x) * 0.9; cam.look_at(Vector3(k.x, 0.98, k.z)); cam.fov = 42
	elif vue == "dos":
		var k: Joueur = s.p[int((n / 40) % 14)]; var d := Vector3(cos(k.yaw), 0, sin(k.yaw)); cam.position = Vector3(k.x, 1.5, k.z) - d * 2.9 + Vector3(-d.z, 0, d.x) * 0.9; cam.look_at(Vector3(k.x, 0.98, k.z)); cam.fov = 42
	if n % 40 == 38:
		get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, vue, n / 40])
	if n >= 40 * 9: get_tree().quit()
