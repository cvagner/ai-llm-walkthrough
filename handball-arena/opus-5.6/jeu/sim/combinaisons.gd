class_name Combinaisons
## Combinaisons d'attaque placée, dans le repère d'attaque (u = distance au but, w < 0 à gauche).
## Étape : by = porteur, t = délai avant l'action, to = passe à ce poste, sh = tir, hold = attendre la course du partenaire, mv = courses.
## Sources : fiches f196 et f703, captures de match pour yago. Données reprises telles quelles de la version Fable 5.2.

const A := Terrain.ALG
const B := Terrain.ARG
const C := Terrain.DC
const D := Terrain.ARD
const E := Terrain.ALD
const P := Terrain.PVT

static var LISTE := [
	{k = "espagnole", n = "L'espagnole", start = C, v = [
		{n = "l'ailier croise, l'arrière tire", s = [
			{by = C, t = 1.5, hold = true, to = A, mv = {C: Vector2(8.4, -3.4), A: Vector2(10.2, -4.2), B: Vector2(10.8, -0.6), D: Vector2(10.4, 5.4)}},
			{by = A, t = 0.55, to = B, mv = {C: Vector2(8.1, -3.5), A: Vector2(9.4, -1.6), B: Vector2(9.8, 1.2), D: Vector2(10.8, 6.4)}},
			{by = B, t = 0.6, sh = Gestes.SUSPENSION, mv = {C: Vector2(8.1, -3.5), B: Vector2(7.0, 1.6), A: Vector2(9.6, -1.0), D: Vector2(9.6, 5.0)}}]},
		{n = "l'arrière croise et tire", s = [
			{by = C, t = 1.1, hold = true, to = B, mv = {C: Vector2(8.2, -3.8), B: Vector2(10.4, -3.0), A: Vector2(10.4, -6.6), D: Vector2(10.4, 4.6)}},
			{by = B, t = 0.8, sh = Gestes.SUSPENSION, mv = {C: Vector2(8.0, -3.8), B: Vector2(7.4, 0.2), A: Vector2(9.6, -4.4), D: Vector2(9.8, 3.8)}}]},
		{n = "l'ailier croise et tire", s = [
			{by = C, t = 1.5, hold = true, to = A, mv = {C: Vector2(8.4, -3.4), A: Vector2(10.2, -4.2), B: Vector2(11.6, -1.6)}},
			{by = A, t = 0.85, sh = Gestes.SUSPENSION, mv = {C: Vector2(8.1, -3.5), A: Vector2(7.6, -0.8), B: Vector2(9.4, 2.0)}}]},
		{n = "le demi-centre tire", s = [
			{by = C, t = 0.85, sh = Gestes.SUSPENSION, mv = {C: Vector2(7.8, -2.6), A: Vector2(10.4, -5.0), B: Vector2(11.0, -2.0)}}]},
	]},
	{k = "yago", n = "Yago", start = C, v = [
		{n = "renversement : entrée à droite, tir de l'ailier gauche", s = [
			{by = C, t = 0.55, to = D, mv = {C: Vector2(10.6, 2.0), D: Vector2(10.8, 6.0), B: Vector2(11.2, -2.4), P: Vector2(8.6, -3.6), A: Vector2(1.7, -9.2)}},
			{by = D, t = 0.75, hold = true, to = B, mv = {D: Vector2(9.6, 5.4), C: Vector2(6.8, 3.2), B: Vector2(10.6, -0.8), P: Vector2(9.8, -5.6), A: Vector2(1.7, -9.2)}},
			{by = B, t = 0.85, to = P, mv = {B: Vector2(7.9, -2.0), C: Vector2(6.8, 3.2), P: Vector2(9.0, -6.0), A: Vector2(2.0, -9.0), D: Vector2(10.2, 5.6)}},
			{by = P, t = 0.4, to = A, mv = {P: Vector2(7.9, -6.4), B: Vector2(7.9, -2.0), C: Vector2(6.8, 3.2), A: Vector2(2.3, -8.8)}},
			{by = A, t = 0.06, sh = Gestes.AILIER, mv = {A: Vector2(2.8, -8.2), C: Vector2(6.8, 3.2)}}]},
		{n = "l'arrière fixe et décale l'ailier", s = [
			{by = C, t = 0.50, to = B, mv = {C: Vector2(10.4, 1.4), B: Vector2(11.4, -3.6), P: Vector2(7.0, -2.6), A: Vector2(1.7, -9.2), D: Vector2(10.4, 5.6)}},
			{by = B, t = 1.0, to = A, mv = {B: Vector2(7.5, -5.8), C: Vector2(6.8, 2.4), P: Vector2(6.9, -3.8), A: Vector2(2.2, -8.9), D: Vector2(9.6, 4.8)}},
			{by = A, t = 0.06, sh = Gestes.AILIER, mv = {A: Vector2(2.8, -8.2), C: Vector2(6.8, 2.4), P: Vector2(6.9, -3.8)}}]},
		{n = "relais au pivot, tir en plongeant", s = [
			{by = C, t = 0.50, to = B, mv = {C: Vector2(10.4, 1.4), B: Vector2(11.4, -3.6), P: Vector2(7.0, -2.6), D: Vector2(10.4, 5.6)}},
			{by = B, t = 1.0, hold = true, to = P, mv = {B: Vector2(8.2, -5.2), C: Vector2(6.8, 2.4), P: Vector2(6.8, -2.2), A: Vector2(2.2, -8.9), D: Vector2(9.6, 4.8)}},
			{by = P, t = 0.12, sh = Gestes.PLONGEANT, mv = {P: Vector2(6.8, -2.2), C: Vector2(6.8, 2.4)}}]},
		{n = "l'arrière tire derrière le bloc", s = [
			{by = C, t = 0.50, to = B, mv = {C: Vector2(10.4, 1.4), B: Vector2(11.4, -3.6), P: Vector2(7.0, -2.6), D: Vector2(10.4, 5.6)}},
			{by = B, t = 0.9, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.8, -4.6), C: Vector2(6.8, 2.4), P: Vector2(6.9, -3.4), D: Vector2(9.6, 4.8)}}]},
	]},
	{k = "croise-ar-al", n = "Croisé arrière-ailier", start = D, v = [
		{n = "passe à l'opposé, l'arrière gauche tire", s = [
			{by = D, t = 1.6, to = E, mv = {D: Vector2(7.2, 7.2), E: Vector2(11.6, 6.4), B: Vector2(12.4, -6.0), C: Vector2(12.2, 0.4)}},
			{by = E, t = 0.80, to = B, mv = {E: Vector2(9.6, 1.4), D: Vector2(3.0, 9.0), B: Vector2(8.4, -2.0), C: Vector2(12.4, 1.0)}},
			{by = B, t = 0.12, sh = Gestes.SUSPENSION, mv = {B: Vector2(7.6, -1.6), E: Vector2(9.6, 1.4), D: Vector2(1.8, 9.2), C: Vector2(12.4, 1.0)}}]},
	]},
]
