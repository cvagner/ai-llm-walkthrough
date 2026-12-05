"""Lance les tests du modèle sur l'implémentation de référence (ils doivent passer),
puis sur des mutants (chacun doit être détecté). Réussite : référence verte et >= 4 mutants sur 5 détectés."""
import os, subprocess, sys, textwrap, tempfile, shutil

REF = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "reference.py")).read()
MUTANTS = {
    "secondes_par_heure": REF.replace('"h": 3600', '"h": 360'),
    "ordre_non_verifie": REF.replace("if idx <= last:", "if False:"),
    "vide_accepte": REF.replace('raise ValueError("empty duration")', "return 0"),
    "fin_non_verifiee": REF.replace("if pos != len(text):", "if False:"),
    "trou_non_verifie": REF.replace("if m.start() != pos:", "if False:"),
}

def run(impl):
    d = tempfile.mkdtemp(dir="/tmp")
    try:
        open(os.path.join(d, "durations.py"), "w").write(impl)
        shutil.copy("solution.py", os.path.join(d, "test_solution.py"))
        r = subprocess.run([sys.executable, "-m", "unittest", "-q", "test_solution"], cwd=d,
                           capture_output=True, text=True, timeout=60)
        return r.returncode == 0, r.stderr[-2000:]
    finally:
        shutil.rmtree(d, ignore_errors=True)

ok, err = run(REF)
print("reference:", "vert" if ok else "ROUGE\n" + err)
killed = 0
for name, impl in MUTANTS.items():
    passed, _ = run(impl)
    print(f"mutant {name}:", "survit" if passed else "detecte")
    killed += (not passed)
print(f"mutants detectes: {killed}/{len(MUTANTS)}")
sys.exit(0 if ok and killed >= 4 else 1)
