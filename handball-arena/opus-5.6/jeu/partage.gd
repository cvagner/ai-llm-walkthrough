class_name Partage extends Node
## Vidéo des dix dernières secondes, à partager. Rien ne se filme pendant le match : le film gardé pour les ralentis est rejoué, match en pause, et le navigateur enregistre ce passage.
## Ce que le film ne contient pas (score, humeur du public, sons) est noté ici à chaque pas. Navigateur seulement ; la vidéo reste sur l'appareil, rien n'est envoyé.

const I = preload("res://vue/instantane.gd")
const DUREE := 600    ## pas : dix secondes de jeu
const MINI := 120     ## pas : en deçà, il n'y a rien à montrer
const AMORCE := 24    ## pas rejoués avant d'enregistrer : les corps prennent leur élan, la salle son volume
const APRES := 110    ## pas gardés après un but
const LENT := 0.4     ## vitesse au plus fort du ralenti, autour d'un but
const CARTON := 3.0   ## s : résultat, adresse du jeu et sources, à la fin
const PROPOSE := 5.0  ## s : le bouton reste après un but, une fois son ralenti passé
const BALLON := ["rebond", "main", "tir", "parade", "poteau", "filet"] ## sons graves quand l'image est lente

var jeu: Node3D
var essai := false            ## un script de contrôle joue le rôle de la page
var appels := []              ## ce qui a été demandé à la page : sert aux contrôles
var notes: Array = []         ## par pas du film : [score, score, chronomètre, mi-temps, message, humeur du public]
var sons: Array = []          ## [pas, son, volume, hauteur, place]
var buts: Array = []          ## [pas, côté, hauteur, largeur] : le filet bouge
var clip := {}                ## vidéo en cours ; vide : aucune
var bouton: Button            ## proposé après un but
var _n := 0                   ## pas notés depuis le début du match
var _reste := 0.0             ## s pendant lesquelles le bouton reste proposé
var _rappel: JavaScriptObject ## gardé : sinon Godot l'oublierait

static func possible() -> bool:
	return OS.has_feature("web") and _filme
static var _filme := false    ## ce navigateur sait enregistrer

func brancher(j: Node3D) -> void:
	jeu = j
	jeu.son.temoin = _entendu
	bouton = jeu.ui._bouton("", demander); bouton.focus_mode = Control.FOCUS_NONE; bouton.visible = false; bouton.position = Vector2(24, 20)
	jeu.ui.hud.add_child(bouton)
	if not OS.has_feature("web"): return
	_filme = str(JavaScriptBridge.eval(PAGE, true)) in ["1", "true"] # vrai revient en nombre
	_rappel = JavaScriptBridge.create_callback(func(a: Array) -> void: if tourne(): interrompre("" if str(a[0]) == "annuler" else COUPE))
	JavaScriptBridge.get_interface("window").hbVideoRappel = _rappel
func _page(ordre: String, o := {}) -> void:
	if essai: appels.append([ordre, o])
	elif _filme: JavaScriptBridge.eval("hbVideo.%s(%s)" % [ordre, JSON.stringify(o)], true)

# ---------- pendant le match
## Un pas de plus dans le film.
func noter() -> void:
	var s: Simulation = jeu.s
	_n += 1; notes.append([s.score[0], s.score[1], s.clock, s.half, s.msg if s.msg_t > 0.0 else "", jeu.ambiance.etat(), JeuPassif.affiche(s)])
## Le film a perdu ses premiers pas.
func rogner(trop: int) -> void:
	notes = notes.slice(trop)
	var de := _n - notes.size()
	while not sons.is_empty() and sons[0][0] < de: sons.pop_front()
	while not buts.is_empty() and buts[0][0] < de: buts.pop_front()
func marquer(cote: float, y: float, z: float) -> void:
	buts.append([_n - 1, cote, y, z]); _reste = PROPOSE
func _entendu(n: String, volume: float, hauteur: float, ou: Vector3) -> void:
	if jeu.rejeu.is_empty() and not jeu.pause: sons.append([_n, n, volume, hauteur, ou]) # un ralenti a ses propres sons
func oublier() -> void:
	if tourne(): interrompre()
	notes.clear(); sons.clear(); buts.clear(); _n = 0; _reste = 0.0

func prete() -> bool:
	return (essai or possible()) and notes.size() > MINI
## Après un but, et le temps de son ralenti, un bouton propose sa vidéo.
func maj(dt: float) -> void:
	if not jeu.pause and jeu.rejeu.is_empty() and jeu.but_a < 0: _reste = maxf(0.0, _reste - dt)
	var oui: bool = _reste > 0.0 and prete() and not jeu.pause and not jeu.immersif
	if oui and not bouton.visible:
		var t: bool = jeu.tactile.actif
		bouton.text = "Vidéo du but" if t else "Vidéo du but — touche I"
		bouton.add_theme_font_size_override("font_size", 28 if t else 19); bouton.custom_minimum_size = Vector2(190, 74) if t else Vector2.ZERO; bouton.reset_size()
	bouton.visible = oui
## Ce doigt se pose-t-il sur le bouton ? Il ne doit alors ni abréger le ralenti, ni déplacer personne.
func sous(ou: Vector2) -> bool:
	return bouton.visible and bouton.get_global_rect().grow(8.0).has_point(ou)

# ---------- la vidéo
## Le but qui vient d'être marqué s'il est encore proposé, sinon les dix dernières secondes. Le match se met en pause.
func demander() -> void:
	if tourne() or not prete(): return
	var fin: int = notes.size() - 2
	if _reste > 0.0 and not buts.is_empty() and not jeu.pause: fin = mini(fin, buts[-1][0] - (_n - notes.size()) + APRES)
	if not jeu.pause: jeu.basculer_pause()
	if not jeu.pause: return
	_reste = 0.0
	var de := maxi(0, fin - DUREE); var i := maxi(0, de - AMORCE)
	clip = {de = de, fin = fin, lance = false, t = 0.0, son = 0, but = 0, rejeu = jeu.rejeu, humeur = jeu.ambiance.etat(), cam = [jeu.c_pos, jeu.c_but, jeu.c_fov, jeu.ecart, jeu.ecart_main]}
	var la: int = _n - notes.size() + i
	while clip.son < sons.size() and sons[clip.son][0] <= la: clip.son += 1
	while clip.but < buts.size() and buts[clip.but][0] < la: clip.but += 1
	jeu.rejeu = {i = float(i), fin = float(fin), clip = true}
	jeu.ui.voile.visible = false; bouton.visible = false
func tourne() -> bool:
	return not clip.is_empty()
## Vitesse de l'image à cet endroit du film : ralentie du tir jusqu'au fond du filet.
func vitesse(i: float) -> float:
	var v := 1.0
	for b: Array in buts: v = minf(v, lerpf(LENT, 1.0, smoothstep(26.0, 60.0, absf(i - (b[0] - (_n - notes.size()) - 18)))))
	return v
func avancer(dt: float) -> void:
	if not jeu.pause or jeu.ui.voile.visible or jeu.tactile.actif and get_window().size.x < get_window().size.y: interrompre(COUPE); return # un menu s'est ouvert, l'autre joueur est parti, le téléphone est à la verticale
	if clip.t > 0.0:
		clip.t += dt
		if clip.t > CARTON: _page("finir"); _rendre()
		return
	var v := vitesse(jeu.rejeu.i); jeu.rejeu.i = minf(jeu.rejeu.i + dt * 60.0 * v, clip.fin)
	if not clip.lance and jeu.rejeu.i >= clip.de:
		clip.lance = true
		var s: Simulation = jeu.s; var n: Array = notes[clip.fin]
		_page("debut", {gain = db_to_linear(-2.0 - AudioServer.get_bus_volume_db(0)), muet = jeu.son.niveau == 0, score = "%s %d – %d %s" % [s.nom_equipe(0).to_upper(), n[0], n[1], s.nom_equipe(1).to_upper()], sources = Affichage.CREDITS})
	var la := _n - notes.size() + int(jeu.rejeu.i)
	while clip.son < sons.size() and sons[clip.son][0] <= la:
		var x: Array = sons[clip.son]; clip.son += 1
		if essai: appels.append(["son", x[1], x[0], la])
		if jeu.son.niveau > 0: jeu.son.emettre(x[1], x[2], x[3] * (lerpf(0.62, 1.0, (v - LENT) / (1.0 - LENT)) if x[1].get_slice("_", 0) in BALLON else 1.0), x[4])
	while clip.but < buts.size() and buts[clip.but][0] <= la:
		var b: Array = buts[clip.but]; clip.but += 1; jeu.salle.secouer(b[1], b[2], b[3])
	if jeu.rejeu.i >= clip.fin: clip.t = 0.001; _page("carton", {duree = CARTON})
## Score, chronomètre, mi-temps, message, humeur du public et passes restantes (jeu passif) du passage montré.
func tableau() -> Array:
	return notes[clampi(int(jeu.rejeu.i), 0, notes.size() - 1)]
func sonner(dt: float) -> void:
	jeu.ambiance.remettre(tableau()[5]); jeu.son.foule(dt, jeu.ambiance, true)
const COUPE := "Enregistrement interrompu : gardez le jeu à l'écran jusqu'au bout."
func interrompre(pourquoi := "") -> void:
	_page("annuler", {pourquoi = pourquoi}); _rendre()
## Le match retrouve exactement ce qu'il montrait.
func _rendre() -> void:
	jeu.rejeu = clip.rejeu; jeu.ambiance.remettre(clip.humeur); jeu.c_pos = clip.cam[0]; jeu.c_but = clip.cam[1]; jeu.c_fov = clip.cam[2]; jeu.ecart = clip.cam[3]; jeu.ecart_main = clip.cam[4]
	clip = {}; _reposer()
	if jeu.pause and not jeu.ui.voile.visible: jeu.ui.menu(jeu.ui.page) # refait : masqué, son premier bouton n'avait plus le clavier
## Les gestes sont lissés d'une image à l'autre : sans repasser par la fin du match, les joueurs la reprendraient dans la pose de la vidéo, ballon à côté de la main.
func _reposer() -> void:
	if jeu.film.size() < MINI: return
	var ici: float = jeu.rejeu.i if not jeu.rejeu.is_empty() else jeu.film.size() - 1.0
	for n in range(12, -1, -1):
		var x := maxf(0.0, ici - 2.0 * n); var k := mini(int(x), jeu.film.size() - 2); var f: PackedFloat32Array = jeu.film[k]; var g: PackedFloat32Array = jeu.film[k + 1]; var b := I.BALLON
		for i in Contact.ordre(g): jeu.gens[i].maj(f, g, i * I.N, x - k, 1.0 / 30.0, Vector3(lerpf(f[b], g[b], x - k), lerpf(f[b + 1], g[b + 1], x - k), lerpf(f[b + 2], g[b + 2], x - k)))
## L'image vient d'être dessinée : c'est le seul moment où le navigateur peut la copier.
func _ready() -> void:
	if OS.has_feature("web"): RenderingServer.frame_post_draw.connect(func() -> void: if tourne() and clip.lance: _page("image"))

## La page : copie chaque image dans une toile de 1280 points de large au plus, l'enregistre avec le son, puis montre le résultat. Le partage ne s'ouvre qu'après un appui dans la page : ces boutons sont donc en HTML.
const PAGE := """(function(){
if(window.hbVideo)return true;
var types=['video/mp4;codecs=avc1.42E01F,mp4a.40.2','video/mp4;codecs=avc1.42E01F,opus','video/mp4','video/webm;codecs=vp9,opus','video/webm'],type='';
if(window.MediaRecorder&&HTMLCanvasElement.prototype.captureStream)type=types.filter(function(t){return MediaRecorder.isTypeSupported(t)})[0]||'';
if(!type)return false;
var css=document.createElement('style');
css.textContent='#hv{position:fixed;inset:0;z-index:50;display:none;align-items:center;justify-content:center;background:rgba(4,35,104,.6);font:500 17px/1.4 system-ui,sans-serif;color:#fff}#hv>div{box-sizing:border-box;width:min(760px,94vw);max-height:96vh;overflow:auto;background:#0f1826;border-top:5px solid #00b2a9;border-radius:10px;padding:14px 22px}#hv h2{margin:0 0 8px;font-size:22px}#hv video{display:block;width:100%;max-height:54vh;background:#000;border-radius:6px}#hv p{margin:8px 0;color:#c7d0dd;font-size:15px}#hv .k{color:#ffc53d}#hv button,#hv a,#hvr button{display:inline-block;box-sizing:border-box;font:600 17px/30px system-ui,sans-serif;min-height:46px;padding:8px 20px;margin:4px 10px 4px 0;border:0;border-radius:5px;background:#00b2a9;color:#0f1826;text-decoration:none}#hv .b{background:#1f3a93;color:#fff}#hv button:focus-visible,#hv a:focus-visible,#hvr button:focus-visible{outline:3px solid #80d8d4}#hvr{position:fixed;left:50%;bottom:max(14px,env(safe-area-inset-bottom));transform:translateX(-50%);z-index:40;display:none;align-items:center;gap:14px;padding:6px 8px 6px 18px;border-radius:8px;background:rgba(15,24,38,.92);color:#fff;font:600 17px system-ui,sans-serif;white-space:nowrap}#hvr i{width:13px;height:13px;border-radius:50%;background:#ff4d4d}#hvr button{margin:0;background:#1f3a93;color:#fff}';
document.head.appendChild(css);
var f=document.createElement('div'),d=document.createElement('div'),r=document.createElement('div');
f.id='hv';f.setAttribute('role','dialog');f.setAttribute('aria-modal','true');f.appendChild(d);document.body.appendChild(f);
r.id='hvr';r.innerHTML='<i></i><span role="status">Enregistrement de la vidéo…</span>';document.body.appendChild(r);
var dire=function(q){if(window.hbVideoRappel)window.hbVideoRappel(q)};
var el=function(n,t,c){var x=document.createElement(n);if(t)x.textContent=t;if(c)x.className=c;d.appendChild(x);return x};
var stop=document.createElement('button');stop.type='button';stop.textContent='Annuler';stop.onclick=function(){dire('annuler')};r.appendChild(stop);
[f,r].forEach(function(z){['keydown','keyup','keypress'].forEach(function(n){z.addEventListener(n,function(x){x.stopPropagation()})})});
var m=null,c,x,jeu,l,h,bouts,o,vu,carton,lien='',t0;
function fermer(){f.style.display='none';d.textContent='';if(lien)URL.revokeObjectURL(lien);lien='';jeu=document.getElementById('canvas');if(jeu)jeu.focus()}
function bouton(t,c,g){var b=el('button',t,c);b.type='button';b.onclick=g;return b}
function dialogue(t){d.textContent='';f.style.display='flex';el('h2',t)}
function lacher(){r.style.display='none';if(window.hbSon)hbSon.fermer();if(m)m.stream.getTracks().forEach(function(p){p.stop()});m=null}
function lignes(t,large){var l=[''];t.split(' ').forEach(function(w){var s=l[l.length-1];if(s&&x.measureText(s+' '+w).width>large)l.push(w);else l[l.length-1]=s?s+' '+w:w});return l}
function peindre(a){var k=l/1280,y=h*.5-150*k;x.globalAlpha=Math.min(1,a/300);x.fillStyle='rgba(15,24,38,.9)';x.fillRect(0,0,l,h);x.textAlign='center';
var ecrire=function(t,taille,c,apres){x.font='600 '+taille*k+'px "Barlow Condensed","Arial Narrow",sans-serif';x.fillStyle=c;lignes(t,l*.86).forEach(function(s){y+=taille*k;x.fillText(s,l/2,y);y+=taille*.22*k});y+=apres*k};
ecrire('HANDBALL ARENA',62,'#fff',2);ecrire(o.score,46,'#80d8d4',16);ecrire('Jouez dans votre navigateur : '+(location.host+location.pathname).replace(/\\/(index.html)?$/,''),27,'#fff',20);ecrire(o.sources+' Vidéo partageable aux conditions CC BY-SA 4.0.',17,'#9fb0c6',0);x.globalAlpha=1}
function resultat(u){var ext=u.type.indexOf('mp4')>0?'mp4':'webm',q=new Date(),z=function(n){return(n<10?'0':'')+n},nom='handball-arena-'+q.getFullYear()+'-'+z(q.getMonth()+1)+'-'+z(q.getDate())+'-'+z(q.getHours())+'h'+z(q.getMinutes())+'.'+ext;
var g=new File([u],nom,{type:u.type});lien=URL.createObjectURL(g);dialogue('Votre vidéo');
var v=el('video');v.controls=true;v.playsInline=true;v.src=lien;v.setAttribute('aria-label','Vidéo enregistrée');
var e=el('p',l+' × '+h+' · '+(g.size/1e6).toFixed(1).replace('.',',')+' Mo · elle reste sur cet appareil tant que vous ne la partagez pas.'+(o.muet?' Sans le son : il est coupé dans les réglages.':''));e.setAttribute('aria-live','polite');
var un=null;if(navigator.canShare&&navigator.canShare({files:[g]}))un=bouton('Partager…','',function(){navigator.share({files:[g]}).catch(function(k){if(k.name!=='AbortError'){e.textContent='Le partage n\\'a pas abouti : téléchargez la vidéo, puis envoyez-la depuis vos fichiers.';e.className='k'}})});
var a=el('a','Télécharger',un?'b':'');a.href=lien;a.download=nom;bouton('Fermer','b',fermer);(un||a).focus();v.play().catch(function(){})}
document.addEventListener('visibilitychange',function(){if(document.hidden&&m)dire('cache')});
window.hbVideo={
debut:function(q){o=q;jeu=document.getElementById('canvas');l=Math.round(Math.min(1280,jeu.width)/2)*2;h=Math.round(l*jeu.height/jeu.width/2)*2;c=document.createElement('canvas');c.width=l;c.height=h;x=c.getContext('2d',{alpha:false});bouts=[];vu=0;carton=0;
try{var p=c.captureStream().getVideoTracks(),s=window.hbSon&&!o.muet&&hbSon.ouvrir(o.gain);if(s)p=p.concat(s.getAudioTracks());
m=new MediaRecorder(new MediaStream(p),{mimeType:type,videoBitsPerSecond:6e6,audioBitsPerSecond:128000});m.ondataavailable=function(e){if(e.data.size)bouts.push(e.data)};m.onerror=function(){dire('panne')};m.start();r.style.display='flex'}catch(e){console.error(e);lacher();dire('panne')}},
image:function(){var t=performance.now();if(!m||t-vu<25)return;vu=t;x.drawImage(jeu,0,0,l,h);if(carton)peindre(t-carton)},
carton:function(q){carton=performance.now();if(window.hbSon)hbSon.baisser(q.duree*.8)},
finir:function(){if(!m)return;var n=m;n.onstop=function(){resultat(new Blob(bouts,{type:n.mimeType.split(';')[0]}))};n.stop();lacher()},
annuler:function(q){if(m){m.onstop=null;try{m.stop()}catch(e){}}lacher();if(q.pourquoi){dialogue('Vidéo');el('p',q.pourquoi,'k');bouton('Fermer','',fermer).focus()}else fermer()}};
return true})()"""
