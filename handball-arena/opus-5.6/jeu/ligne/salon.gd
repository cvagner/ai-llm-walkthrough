class_name Salon extends Node
## Mise en relation de deux joueurs, sans serveur : l'hôte envoie un lien par messagerie, l'invité renvoie un code, l'hôte le colle. Navigateur seulement.
## La fenêtre des codes est en HTML : copier, coller et partager y marchent comme partout, au clavier comme au doigt.

const DELAI_MS := 25000 ## au-delà, après la réponse, la connexion directe est jugée impossible
const PAGE := """(function(){
if(window.hbSalon)return;
var css=document.createElement('style');
css.textContent='#hb{position:fixed;inset:0;z-index:50;display:none;align-items:center;justify-content:center;background:rgba(4,35,104,.6);font:500 17px/1.4 system-ui,sans-serif;color:#fff}#hb>div{box-sizing:border-box;width:min(620px,94vw);max-height:96vh;overflow:auto;background:#0f1826;border-top:5px solid #00b2a9;border-radius:10px;padding:20px 26px}#hb h2{margin:0 0 8px;font-size:26px}#hb p{margin:12px 0 6px}#hb .r{display:flex;gap:10px;align-items:stretch}#hb textarea{box-sizing:border-box;flex:1;min-width:0;height:64px;font:13px monospace;color:#c7d0dd;background:#042368;border:2px solid #1f3a93;border-radius:6px;padding:8px;resize:none}#hb button{font:600 17px system-ui,sans-serif;min-height:46px;padding:8px 20px;border:0;border-radius:5px;background:#00b2a9;color:#0f1826}#hb button.b{background:#1f3a93;color:#fff}#hb button:focus-visible,#hb textarea:focus-visible{outline:3px solid #80d8d4}#hb>div>button{margin-top:14px}#hb .e{min-height:24px;margin:4px 0;color:#80d8d4}#hb .e.k{color:#ffc53d}@media(max-height:480px){#hb{font-size:16px}#hb>div{width:min(760px,96vw);padding:10px 22px}#hb h2{font-size:22px;margin:0}#hb p{margin:6px 0 4px}#hb textarea{height:48px}#hb>div>button{margin-top:10px}}';
document.head.appendChild(css);
var f=document.createElement('div'),d=document.createElement('div'),e;f.id='hb';f.setAttribute('role','dialog');f.setAttribute('aria-modal','true');f.appendChild(d);document.body.appendChild(f);
var dire=function(q,v){if(window.hbRappel)window.hbRappel(q,v||'')};
var ici=d,el=function(n,t,c){var x=document.createElement(n);if(t)x.textContent=t;if(c)x.className=c;ici.appendChild(x);return x};
var rang=function(){ici=d;ici=el('div','','r')};
var bouton=function(t,c,g){var b=el('button',t,c);b.onclick=g;return b};
['keydown','keyup','keypress','paste','copy'].forEach(function(n){f.addEventListener(n,function(x){x.stopPropagation()})});
var etat=function(t,k){if(e){e.textContent=t||'';e.className=k?'e k':'e'}};
window.hbSalon={etat:etat,fermer:function(){f.style.display='none';d.textContent='';var c=document.querySelector('canvas');if(c)c.focus()},
montrer:function(o){d.textContent='';ici=d;f.style.display='flex';el('h2',o.titre);e=el('p','','e');e.setAttribute('aria-live','polite');etat(o.etat);
if(o.intro)el('p',o.intro);
if(o.envoi){el('p',o.envoi_titre);rang();var a=el('textarea');a.readOnly=true;a.value=o.envoi;a.setAttribute('aria-label',o.envoi_titre);a.onclick=function(){a.select()};
bouton('Copier','',function(){var ok=function(){etat('Copié. '+(o.apres||''))},non=function(){a.select();var r=false;try{r=document.execCommand('copy')}catch(x){}r?ok():etat('Sélectionnez le texte, puis copiez-le.',1)};if(navigator.clipboard&&navigator.clipboard.writeText)navigator.clipboard.writeText(o.envoi).then(ok,non);else non()});
if(navigator.share&&/Android|iPhone|iPad/.test(navigator.userAgent))bouton('Envoyer…','',function(){navigator.share({text:o.envoi}).catch(function(){})});ici=d}
if(o.saisie){el('p',o.saisie);rang();var z=el('textarea');z.setAttribute('aria-label',o.saisie);z.placeholder='Collez ici';var va=function(){if(z.value.trim().length>20)dire('colle',z.value)};z.oninput=va;
if(navigator.clipboard&&navigator.clipboard.readText)bouton('Coller','',function(){navigator.clipboard.readText().then(function(t){z.value=t;va()},function(){z.focus();etat('Collez avec un appui long, ou Ctrl+V.',1)})});ici=d}
if(o.bouton){var go=bouton(o.bouton,'',function(){go.disabled=true;go.style.opacity=.45;var x=document.documentElement;if(/Android|iPhone|iPad/.test(navigator.userAgent)&&!document.fullscreenElement&&x.requestFullscreen)x.requestFullscreen({navigationUI:'hide'}).then(function(){return screen.orientation.lock('landscape')}).catch(function(){});dire('commencer')});go.style.marginRight='10px';go.focus()}
bouton('Annuler','b',function(){dire('annuler')})}};
var verrou=null,veut=false,demande=false;
function veille(x){veut=x;if(!x){if(verrou)verrou.release().catch(function(){});verrou=null;return}
if(!navigator.wakeLock||document.hidden||verrou||demande)return;demande=true;
navigator.wakeLock.request('screen').then(function(v){demande=false;if(!veut){v.release();return}verrou=v;v.addEventListener('release',function(){if(verrou===v)verrou=null})}).catch(function(){demande=false})}
window.hbSalon.veille=veille;
document.addEventListener('visibilitychange',function(){if(veut)veille(true);dire(document.hidden?'cache':'revenu')});
window.addEventListener('hashchange',function(){if(location.hash.length>60){var h=location.hash;history.replaceState(null,'',location.pathname+location.search);dire('lien',h)}});
})()"""

var jeu: Node3D
var liaison: Liaison
var reglages := {}
var _etape := ""         ## "" fermé ; "cherche" adresses ; "attend" le code ou l'ouverture ; "relie" réponse donnée ; "pret" reliés, chacun doit toucher Commencer ; "colle" une invitation à coller
var _invite := false
var _bout: Object        ## fil de la partie, une fois reliés
var _pret := false
var _vu := 0             ## dernier signe de l'autre page, en ms
var _depuis := 0
var _rappel: JavaScriptObject ## gardé : sinon Godot l'oublierait

static func possible() -> bool:
	return OS.has_feature("web")
static func _js(code: String) -> Variant:
	return JavaScriptBridge.eval(code, true)

func brancher(j: Node3D) -> void:
	jeu = j
	if not possible(): set_process(false); return
	_js(PAGE)
	_rappel = JavaScriptBridge.create_callback(_repondre)
	JavaScriptBridge.get_interface("window").hbRappel = _rappel
	var h: Variant = _js("(function(){var h=location.hash;if(h.length>60)history.replaceState(null,'',location.pathname+location.search);return h})()")
	if h is String and h.length() > 60: _rejoindre.call_deferred(h)

func _montrer(o: Dictionary) -> void:
	_js("hbSalon.montrer(%s)" % JSON.stringify(o))
func _dire(t: String, alerte := false) -> void:
	_js("hbSalon.etat(%s,%d)" % [JSON.stringify(t), int(alerte)])

# ---------- les deux parcours
func creer(ensemble: bool, duree: float, duels: bool, defense: int) -> void:
	reglages = {ensemble = ensemble, duree = duree, duels = duels, defense = defense, graine = randi() & 0xffffff, feminin = jeu.tirer(), entree = jeu.arrivee.premier} # hommes ou femmes, entrée des équipes : la personne qui invite décide pour les deux
	_invite = false
	_ouvrir("")
func coller() -> void:
	_etape = "colle"
	_montrer({titre = "Rejoindre une partie", saisie = "Collez le lien d'invitation reçu"})
func _rejoindre(texte: String) -> void:
	if jeu.s.phase != Regles.Phase.MENU: return
	var c := CodePartie.lire(texte)
	if not c.get("invitation", false):
		if _etape != "colle": coller()
		_dire(c.get("erreur", "Ce n'est pas une invitation."), true); return
	reglages = {ensemble = c.ensemble, duree = c.duree, duels = c.duels, defense = c.defense, graine = c.graine, feminin = c.feminin, entree = c.entree}
	_invite = true
	_ouvrir(c.sdp)
func _ouvrir(invitation: String) -> void:
	_lacher()
	liaison = Liaison.new(); _js("hbSalon.veille(true)") # sans geste, un téléphone éteint son écran et se tait : la partie s'interromprait à chaque longue pause
	_montrer({titre = "Jouer en ligne", etat = "Recherche de votre adresse…"})
	if liaison.ouvrir(invitation): _etape = "cherche"; _depuis = Time.get_ticks_msec()
	else: _dire("Ce navigateur ne permet pas la connexion directe.", true)

func _resume() -> String:
	var e := 1 if _invite and not reglages.ensemble else 0 # les couleurs viennent de la graine : celles du match qui va suivre
	return "%s, 2 × %d min, équipes %s. Vous jouez les %s, en %s." % ["Même équipe, contre l'ordinateur" if reglages.ensemble else "Face à face", roundi(reglages.duree / 60.0), "féminines" if reglages.feminin else "masculines", ["Hérons", "Atlas"][e], Tenues.tirer(reglages.graine, reglages.feminin)[e]]
func _process(dt: float) -> void:
	if liaison == null: return
	match _etape:
		"cherche":
			if liaison.decrite(dt):
				var code := CodePartie.coder(not _invite, liaison.sdp, liaison.candidats, reglages)
				_etape = "attend"
				if _invite:
					_montrer({titre = "On vous invite à jouer", intro = _resume(), envoi_titre = "Renvoyez ce code à l'autre joueur :", envoi = code, apres = "Envoyez le code, puis revenez ici.", etat = "Gardez cette page ouverte : le match commence dès que l'autre joueur a collé le code."})
				else:
					_montrer({titre = "Jouer en ligne", intro = _resume(), envoi_titre = "1. Envoyez cette invitation à l'autre joueur :", envoi = str(_js("location.href.split('#')[0]")) + "#j=" + code, apres = "Envoyez l'invitation, puis attendez la réponse.", saisie = "2. Collez ici la réponse reçue :", etat = "Gardez cette page ouverte."})
			elif Time.get_ticks_msec() - _depuis > 20000: _dire("Aucune adresse trouvée : cet appareil est-il connecté ?", true)
		"attend", "relie":
			if liaison.ouverte():
				_etape = "pret"; _pret = false; _bout = _fil(); _vu = 0
				_montrer({titre = "Vous êtes reliés", intro = _resume(), bouton = "Commencer"})
			elif _etape == "relie" and Time.get_ticks_msec() - _depuis > DELAI_MS:
				_etape = "attend"
				_dire("La connexion directe ne s'établit pas. Certains réseaux mobiles ou d'entreprise la bloquent : essayez en Wi-Fi, puis recréez une partie.", true)

		"pret": _attendre_a_deux()

## Le match ne part que lorsque les deux personnes sont devant leur écran et ont touché Commencer : au moment où la liaison s'ouvre, l'une est souvent encore dans sa messagerie.
const SIGNE := 0xB1
func _attendre_a_deux() -> void:
	if not _bout.ouverte():
		_etape = ""; _dire("La connexion s'est fermée : l'autre joueur a quitté la page, ou est resté trop longtemps dans une autre application. Annulez, puis recréez une partie.", true); return
	var autre := false
	for o: PackedByteArray in _bout.recevoir():
		if o.is_empty(): continue
		_vu = Time.get_ticks_msec()
		autre = autre or o[0] == PartieEnLigne.GENRE or o[0] == SIGNE and o.size() == 2 and o[1] == 1 # son match a commencé, ou il est prêt
	_bout.envoyer(PackedByteArray([SIGNE, int(_pret)]))
	if _pret and autre:
		_etape = ""; _js("hbSalon.fermer()")
		jeu.commencer_ligne(PartieEnLigne.new(null, _bout, 1 if _invite else 0, reglages)); return
	var la := _vu > 0 and Time.get_ticks_msec() - _vu < 1500
	var t := ("L'autre joueur est prêt." if autre else "") if not _pret else "En attente de l'autre joueur : il doit toucher Commencer." if la else "L'autre joueur n'est pas revenu sur le jeu. Le match l'attend."
	if t != _dit: _dit = t; _dire(t)
var _dit := ""

## Appels de la page : texte collé, lien ouvert dans l'onglet du jeu, annulation.
func _repondre(a: Array) -> void:
	var texte := str(a[1]).left(4000)
	match str(a[0]):
		"annuler": annuler()
		"commencer": _pret = _etape == "pret"
		"cache", "revenu":
			if jeu.ligne != null: jeu.ligne.absenter(a[0] == "cache")
			if a[0] == "revenu" and liaison != null: liaison.reveil()
		"lien": _rejoindre(texte)
		"colle":
			if _etape == "colle": _rejoindre(texte); return
			if _etape != "attend" or _invite: return
			var c := CodePartie.lire(texte)
			if c.has("erreur"): _dire(c.erreur, true)
			elif c.is_empty(): _dire("Ce n'est pas un code de réponse.", true)
			elif c.invitation: _dire("C'est votre invitation. Il faut coller ici la réponse de l'autre joueur.", true)
			elif c.graine != reglages.graine: _dire("Cette réponse correspond à une autre invitation.", true)
			elif liaison.accepter(c.sdp): _etape = "relie"; _depuis = Time.get_ticks_msec(); _dire("Connexion en cours…")
			else: _dire("Le navigateur refuse cette réponse.", true)

## Pour les essais, « ?retard=80,20,3 » : ms à l'aller, irrégularité, pertes en %.
func _fil() -> Object:
	var r: Variant = _js("new URLSearchParams(location.search).get('retard')||''")
	if not r is String or r == "": return liaison
	var v: PackedFloat64Array = r.split_floats(",")
	v.resize(3)
	return FilLent.new(liaison, clampf(v[0], 0.0, 1000.0), clampf(v[1], 0.0, 1000.0), clampf(v[2] / 100.0, 0.0, 0.9))
func annuler() -> void:
	_etape = ""; _lacher(); _js("hbSalon.fermer()")
func _lacher() -> void:
	if liaison != null: liaison.fermer(); _js("hbSalon.veille(false)")
	liaison = null; _bout = null; _dit = ""
## Fin d'une partie : les derniers paquets partent avant la fermeture.
func raccrocher() -> void:
	var l := liaison
	liaison = null; _bout = null; _dit = ""
	if l != null: _js("hbSalon.veille(false)"); get_tree().create_timer(0.5).timeout.connect(l.fermer)
