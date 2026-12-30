extends RefCounted
## Personne simulée aux commandes, pour les contrôles : elle avance, garde le ballon 0,8 à 2,2 s, passe au voisin, sert le pivot ou attaque l'intervalle quand il bloque, tire de près.
var h := RandomNumberGenerator.new()
var _vu := -1
var _t0 := 0.0
var _garde := 1.0
var _z := 1.0
var _tir := 0.0
var _fait := false
var _fonce := 0.0
var _coin := 0

func _init(graine: int) -> void:
	h.seed = graine

func jouer(s: Simulation, c: Commande) -> void:
	c.passe = false; c.feinte = false; c.tir = false; c.mx = 0.0; c.mz = 0.0
	if not s.vs.is_empty():
		if s.vs.t < 0.02: _coin = h.randi() % 4
		c.vise_auto = false; c.vise_h = 1.0 if _coin & 1 else -1.0; c.vise_v = 1.0 if _coin & 2 else 0.0
	var p := s.porteur()
	if s.phase != Regles.Phase.JEU or p == null or p.id != c.joueur or p.role == 0:
		_tir = 0.0
		return
	if _vu != p.id:
		_vu = p.id; _fonce = 0.0; _t0 = s.t; _garde = h.randf_range(0.8, 2.2); _z = -signf(p.z) if absf(p.z) > 5.5 else 1.0 if h.randf() < 0.5 else -1.0
	var d: float = s.dir[c.team]
	var z := Terrain.zone_dist(Regles.DL - d * p.x, p.z)
	var e := s.tm[c.team]
	if z > 9.5: c.mx = d
	elif s.t - _t0 > _garde * 0.5: c.mx = d * 0.5; c.mz = _z * 0.4
	var bloc := e.mvt == Appels.BLOC and e.mvt_c == p.id
	if bloc and e.mvt_pas and not _fait and s.t - _t0 < 3.0: _garde = maxf(_garde, s.t - _t0 + 0.4) # elle voit le pivot venir bloquer : elle garde le ballon
	if bloc and e.mvt_e == 1 and e.mvt_t > 0.25 and not _fait:
		_fait = true
		var pv := s.p[e.mvt_j]
		if h.randf() < 0.35: c.mx = pv.x - p.x; c.mz = pv.z - p.z; c.passe = true
		elif Appels.voie_du_bloc(s, p) != Vector2.INF: _fonce = 1.5; c.feinte = h.randf() < 0.3
	elif not bloc: _fait = false
	if _fonce > 0.0: # elle part du côté du bloc : le défenseur qui la suit bute dans le dos du pivot
		_fonce -= Regles.DT; _t0 = s.t
		var voie := Appels.voie_du_bloc(s, p)
		var v := (Appels.trajet(s, p, e, voie) if voie != Vector2.INF else Vector2(d * Regles.DL, p.z * 0.7)) - Vector2(p.x, p.z)
		v = v.normalized(); c.mx = v.x; c.mz = v.y
		if z < 7.7: _fonce = 0.0; _tir = 0.35
	if s.t - _t0 > _garde and not c.passe:
		if p.role == Terrain.PVT or z < 8.6 and h.randf() < 0.35 or z < 7.0: _tir = 0.35
		else: c.mz = _z; c.mx = -d * 0.6 if absf(p.z) > 5.5 else 0.0; c.passe = true
		_t0 = s.t; _garde = h.randf_range(0.8, 2.2)
	if _tir > 0.0:
		_tir -= Regles.DT; c.tir = _tir > 0.0
