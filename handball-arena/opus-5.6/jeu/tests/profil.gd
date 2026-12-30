extends SceneTree
## Coût de la simulation : godot --headless --script tests/profil.gd -- <graine> <durée d'une mi-temps en s>
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var graine := int(a[0]) if a.size() > 0 else 1
	var mt := float(a[1]) if a.size() > 1 else 300.0
	var s := Simulation.new()
	s.auto = true
	s.debuter(graine, mt)
	var n := 0
	var pire := 0
	var t0 := Time.get_ticks_usec()
	while s.phase != Regles.Phase.FIN and n < 200000:
		var t1 := Time.get_ticks_usec()
		s.pas(); n += 1; s.sons.clear()
		pire = maxi(pire, Time.get_ticks_usec() - t1)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var c := {}
	for e in s.ev:
		c[e.c] = c.get(e.c, 0) + 1
	print("graine %d : %d pas, %.3f ms par pas, pire %.2f ms, score %s" % [graine, n, ms / n, pire / 1000.0, s.score])
	var k := c.keys(); k.sort()
	var l := PackedStringArray()
	for x in k:
		l.append("%s %d" % [x, c[x]])
	print("  " + ", ".join(l))
	quit()
