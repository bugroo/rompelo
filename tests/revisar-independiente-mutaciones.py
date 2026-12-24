#!/usr/bin/env python3
"""Cada regla del revisor independiente, vista fallar (23-12-2026).

Cada entrada de MUT rompe UNA regla de `rompelo revisar --independiente` (cambia un trozo de bin/rompelo por otro) y
la batería `revisar-independiente-test.sh` tiene que verla: al menos un caso en rojo. Una regla que la batería no ve
fallar no está probada, y sale aquí como NO VISTA. Si el trozo a cambiar ya no está en el fuente, también falla: quien
cambia una regla cambia su mutación. El número de mutaciones vistas lo imprime este guion; no se lleva a mano.

Dos controles del instrumento: sin mutar, la batería sale en verde; y una mutación que no cambia nada NO se ve.
La batería usa un revisor doble: aquí no hay LLM. Qué hace el CLI de verdad con los argumentos lo cruza
`cruce-revisor.sh`.

Uso: revisar-independiente-mutaciones.py [índices…]   (con índices, enseña los casos en rojo de cada una)
     MUT_PARALELO=n (defecto 4) baterías a la vez
Salida: 0 todas vistas · 1 alguna no vista, sin aplicar o sin evaluar · 2 el instrumento no sirve
"""
import concurrent.futures, os, re, shutil, subprocess, sys, tempfile

AQUI = os.path.dirname(os.path.abspath(__file__))
FUENTE = os.path.join(os.path.dirname(AQUI), "bin", "rompelo")
BATERIA = os.path.join(AQUI, "revisar-independiente-test.sh")
solo = [int(x) for x in sys.argv[1:]]
orig = open(FUENTE, encoding="utf-8").read()

# (qué deja de valer, trozo del fuente, por qué se cambia)
MUT = [
 # ── cuándo se lanza
 ("un argumento que no conoce lanza el revisor con el modelo por defecto",
  'if args and not (len(args) == 2 and args[0] == "--modelo" and args[1] and not args[1].startswith("-")):', 'if False:'),
 ("sin manifiesto se lanza igual",
  '    if not isinstance(rv, dict) or rv.get("huella") != hu:\n        print("rompelo revisar --independiente: no hay manifiesto',
  '    if False:\n        print("rompelo revisar --independiente: no hay manifiesto'),
 ("con el manifiesto cerrado se lanza igual (y se paga)",
  '    if rv.get("cerrada"):\n        print("rompelo revisar --independiente: el manifiesto ya está cerrado',
  '    if False:\n        print("rompelo revisar --independiente: el manifiesto ya está cerrado'),
 ("se lanza aunque el repo esté bajo una carpeta que el revisor tiene negada", '        if m and real.startswith(', '        if False and real.startswith('),
 # ── con qué permisos
 ("`--modelo` no se respeta", 'modelo = valor(args, "--modelo") or REVISOR_MODELO', 'modelo = REVISOR_MODELO'),
 ("el modelo no se fija: hereda el de quien lo lanza", '"-p", encargo, "--model", modelo, "--output-format"', '"-p", encargo, "--output-format"'),
 ("Bash entre las herramientas", 'REVISOR_PERMITIDO = ("Read", "Grep", "Glob")', 'REVISOR_PERMITIDO = ("Read", "Grep", "Glob", "Bash")'),
 ("sin lista cerrada de herramientas: solo se quita la pregunta", '"--tools", ",".join(REVISOR_PERMITIDO), "--allowedTools"', '"--allowedTools"'),
 ("sin modo restringido", '"--strict-mcp-config", "--restricted", "--add-dir", tmp,', '"--strict-mcp-config", "--add-dir", tmp,'),
 ("vuelve a cargar los ajustes del repo revisado", '"--strict-mcp-config", "--restricted", "--add-dir", tmp,', '"--strict-mcp-config", "--setting-sources", "project", "--restricted", "--add-dir", tmp,'),
 ("la carpeta del diff no se añade: en modo restringido no podría leerlo", '"--restricted", "--add-dir", tmp,', '"--restricted",'),
 ("con los servidores MCP de quien lo lanza", '"--no-session-persistence", "--strict-mcp-config",', '"--no-session-persistence",'),
 ("la sesión del revisor se guarda", '"--no-session-persistence", "--strict-mcp-config",', '"--strict-mcp-config",'),
 ("sin tope de gasto", '"--max-budget-usd", REVISOR_TOPE_USD, ', ''),
 ("no niega ejecutar", 'REVISOR_NEGADO = ("Bash", "Edit",', 'REVISOR_NEGADO = ("Edit",'),
 ("no niega la red", '"NotebookEdit", "WebFetch", "WebSearch", "Agent",', '"NotebookEdit", "WebSearch", "Agent",'),
 ("no niega el almacén de contraseñas", '"Read(~/.gnupg/**)", "Read(~/.password-store/**)", ', '"Read(~/.gnupg/**)", '),
 ("no niega los .env", ', "Read(**/.env)", "Read(**/.env.*)")', ')'),
 # ── el diff que se le da
 ("el diff se escribe dentro del repo (cambia la huella y entra en el commit)", 'tempfile.mkdtemp(prefix="rompelo-revisor-")', 'tempfile.mkdtemp(prefix="rompelo-revisor-", dir=root)'),
 ("el diff lo puede leer cualquiera", 'os.open(f_diff, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)', 'os.open(f_diff, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)'),
 ("la copia del diff se queda en el disco", '        shutil.rmtree(tmp, ignore_errors=True)', '        pass'),
 ("un `.env` que cambió viaja en el diff", '    con_diff = [p for p in cambiados if p not in sin_diff]', '    con_diff = list(cambiados)'),
 ("si solo cambian ficheros negados se le da el diff entero", '*con_diff], capture_output=True) if con_diff else None', '*con_diff], capture_output=True) if True else None'),
 ("el encargo no dice qué ficheros van sin diff", '    if sin_diff:\n        lista +=', '    if False:\n        lista +='),
 # ── qué se hace con lo que contesta
 ("una respuesta rota cuenta como «sin hallazgos»", 'hall = resp.get("hallazgos") if isinstance(resp, dict) else None', 'hall = resp.get("hallazgos") if isinstance(resp, dict) else []'),
 ("un error del revisor con JSON bueno cuenta como revisado", '        if r.returncode == 0 and not j.get("is_error"):', '        if not j.get("is_error"):'),
 ("una respuesta marcada como error cuenta como revisado", '        if r.returncode == 0 and not j.get("is_error"):', '        if r.returncode == 0:'),
 ("un hallazgo sin texto se apunta", ' and str(h.get("texto") or "").strip() for h in hall):', ' for h in hall):'),
 ("los hallazgos no llevan su origen", '"texto": str(h["texto"]).strip(), "origen": "independiente"}', '"texto": str(h["texto"]).strip()}'),
 ("una categoría desconocida entra tal cual", ' in CATEGORIAS else "other"', ' in CATEGORIAS else str(h.get("categoria"))'),
 ("una severidad desconocida baja a la mínima", ' in SEVERIDADES else "high"', ' in SEVERIDADES else "low"'),
 ("repetir duplica los hallazgos del revisor",
  '    propios = [h for h in (rv.get("hallazgos") or []) if not (isinstance(h, dict) and h.get("origen") == "independiente")]', '    propios = list(rv.get("hallazgos") or [])'),
 ("un id que ya está en el contrato se repite (y el hallazgo nuevo se pierde al cerrar)", 'for h in propios + list(c.get("hallazgos") or []) if isinstance(h, dict)}', 'for h in propios if isinstance(h, dict)}'),
 ("no deja evidencia de que el revisor miró", '    escribir_evidencia(ev, "revisor.json", resumen)\n', ''),
 ("el cierre no cuenta que hubo revisor", ' and rv["independiente"].get("huella") == hu else None', ' and False else None'),
 # ── lo que cambia mientras mira
 ("lo marcado mientras el revisor mira se pierde: se escribe la copia de antes de lanzarlo",
  '    rv = leer_evidencia(ev, "revision.json")\n    if not isinstance(rv, dict) or rv.get("huella") != hu or rv.get("cerrada"):', '    if not isinstance(rv, dict) or rv.get("huella") != hu or rv.get("cerrada"):'),
 ("un manifiesto que se cierra mientras el revisor mira vuelve a abrirse",
  '    if not isinstance(rv, dict) or rv.get("huella") != hu or rv.get("cerrada"):\n        print(f"rompelo revisar --independiente: el manifiesto se cerró',
  '    if not isinstance(rv, dict) or rv.get("huella") != hu:\n        print(f"rompelo revisar --independiente: el manifiesto se cerró'),
]
NEUTRA = ('REVISOR_PLAZO = 1200', 'REVISOR_PLAZO = 1201')


def bateria(fuente):
    """Corre la batería contra ese fuente. Devuelve (PASS, FAIL, casos en rojo), o None si el fuente no compila o no se
    pudo leer el resumen de la batería (plazo, entorno)."""
    try:
        compile(fuente, FUENTE, "exec")
    except SyntaxError:
        return None
    d = tempfile.mkdtemp(prefix="mut-revisor-")
    try:
        b = os.path.join(d, "rompelo")
        with open(b, "w", encoding="utf-8") as fh:
            fh.write(fuente)
        os.chmod(b, 0o755)
        r = subprocess.run(["bash", BATERIA], env=dict(os.environ, ROMPELO_BIN=b), stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=900)
        m = re.search(r"PASS=(\d+) FAIL=(\d+)", r.stdout)
        if not m:
            return None
        return int(m.group(1)), int(m.group(2)), [l.strip()[2:] for l in r.stdout.splitlines() if l.strip().startswith("❌")]
    except (OSError, subprocess.TimeoutExpired):
        return None
    finally:
        shutil.rmtree(d, ignore_errors=True)


base = bateria(orig)
if base is None or base[1] or not base[0]:
    print("ROTO: sin mutar la batería no sale en verde (corre antes revisar-independiente-test.sh):", base)
    sys.exit(2)
neutra = bateria(orig.replace(*NEUTRA)) if orig.count(NEUTRA[0]) == 1 else None
if neutra is None or neutra[1]:
    print("ROTO: una mutación que no cambia nada se ve (o su trozo ya no está): el instrumento no distingue", neutra)
    sys.exit(2)
print(f"control: sin mutar, {base[0]} casos en verde; una mutación que no cambia nada no se ve")
elegidas = [(k, m) for k, m in enumerate(MUT) if not solo or k in solo]
aplicables = [(k, m) for k, m in elegidas if orig.count(m[1]) == 1]
with concurrent.futures.ThreadPoolExecutor(max_workers=int(os.environ.get("MUT_PARALELO") or 4)) as ex:
    res = dict(zip((k for k, _m in aplicables), ex.map(lambda km: bateria(orig.replace(km[1][1], km[1][2])), aplicables)))
mal = 0
for k, (nombre, viejo, _nuevo) in elegidas:
    if k not in res:
        print(f"{k:2} SIN APLICAR {nombre}: el trozo a cambiar aparece {orig.count(viejo)} veces en bin/rompelo")
        mal += 1
    elif res[k] is None:
        # Un fuente mutado que no compila, un plazo agotado o un fallo del entorno no son «un caso que la ve».
        mal += 1
        print(f"{k:2} NO EVALUADA {nombre}: el fuente mutado no compila o la batería no llegó a su resumen; ningún caso la ha visto")
    elif res[k][1]:
        print(f"{k:2} vista       {nombre}: {res[k][1]} caso(s) en rojo · p. ej. «{res[k][2][0] if res[k][2] else '?'}»")
        if solo:
            for x in res[k][2]:
                print("      ", x)
    else:
        mal += 1
        print(f"{k:2} NO VISTA    {nombre}")
print(f"PASS={len(elegidas) - mal} FAIL={mal}  (mutaciones: {len(elegidas)} · no vistas, sin aplicar o sin evaluar: {mal})")
sys.exit(1 if mal else 0)
