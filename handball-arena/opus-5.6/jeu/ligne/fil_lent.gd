class_name FilLent extends RefCounted
## Pour les essais : retarde, perd et mélange les paquets d'un autre fil. Dans un navigateur, « ?retard=80,20,3 » ajoute 80 ms à l'aller, 20 ms d'irrégularité et 3 % de pertes.

var fil: Object
var retard := 0.0
var irregulier := 0.0
var pertes := 0.0          ## de 0 à 1
var horloge := -1.0
var alea := RandomNumberGenerator.new()
var _route: Array = []     ## [instant d'arrivée, paquet]

func _init(vers: Object, r: float, g: float, p: float) -> void:
	fil = vers; retard = r; irregulier = g; pertes = p
func _ms() -> float:
	return horloge if horloge >= 0.0 else Time.get_ticks_usec() / 1000.0
func ouverte() -> bool:
	return fil.ouverte()
func envoyer(o: PackedByteArray) -> void:
	fil.envoyer(o)
func recevoir() -> Array:
	for o in fil.recevoir():
		if alea.randf() >= pertes: _route.append([_ms() + retard + alea.randf() * irregulier, o])
	var t := _ms()
	var l := _route.filter(func(x): return x[0] <= t)
	_route = _route.filter(func(x): return x[0] > t)
	l.sort_custom(func(a, b): return a[0] < b[0])
	return l.map(func(x): return x[1])
func etat() -> String:
	return fil.etat() + ", retard ajouté"
func fermer() -> void:
	fil.fermer()
