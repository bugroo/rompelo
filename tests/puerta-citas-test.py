#!/usr/bin/env python3
"""Batería de la puerta ante texto CITADO y ante entregas con algo delante (23-12-2026).

Cada caso de `puerta-citas-casos.json` pasa por el gancho PreToolUse DE VERDAD (`bin/rompelo hook claude`), en un repo
alistado con el contrato sin cumplir: una entrega tiene que salir denegada y una cita en silencio. Los casos viven en un
fichero y no en la orden porque la puerta que corre en la máquina juzga también esta batería cuando se lanza.

Dos configuraciones: «versionada» = el `config/disparo.json` de este árbol (lo que corre en producción) y «defecto» = sin
fichero, los patrones del código (también commit, push y merge). Un caso sin `conf` corre con las dos.

Salida: 0 todo bien · 1 algún caso falla · 2 el instrumento no sirve (el gancho no arranca, o los dos controles del
principio no dan lo que deben).
"""
import json, os, shutil, subprocess, sys, tempfile

AQUI = os.path.dirname(os.path.abspath(__file__))
ARBOL = os.path.dirname(AQUI)
ROMPELO = os.environ.get("ROMPELO_BIN") or os.path.join(ARBOL, "bin", "rompelo")
CASOS = [c for c in json.load(open(os.path.join(AQUI, "puerta-citas-casos.json"), encoding="utf-8")) if "c" in c]


def preparar(versionada):
    """Un ROMPELO_HOME y un repo desechables, con el contrato abierto y sin cumplir (el check nunca se corre)."""
    t = tempfile.mkdtemp(prefix="rompelo-citas-")
    home, repo = os.path.join(t, "home"), os.path.join(t, "repo")
    os.makedirs(os.path.join(home, "checks"))
    os.makedirs(os.path.join(home, "config"))
    os.makedirs(os.path.join(repo, "src"))
    json.dump({"ko": {"argv": ["false"]}}, open(os.path.join(home, "checks", "registry.json"), "w"))
    if versionada:
        shutil.copy(os.path.join(ARBOL, "config", "disparo.json"), os.path.join(home, "config", "disparo.json"))
    env = dict(os.environ, ROMPELO_HOME=home, TMPDIR=os.path.join(t, "tmp"), GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull)
    os.makedirs(env["TMPDIR"])
    def sh(*a):
        return subprocess.run(a, cwd=repo, env=env, capture_output=True, text=True, timeout=60)
    sh("git", "init", "-q")
    sh("git", "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-q", "--allow-empty", "-m", "base")
    open(os.path.join(repo, "src", "a.txt"), "w").write("a\n")
    r = sh(sys.executable, ROMPELO, "init", "--force", "--id", "CITAS", "--check", "ko")
    if r.returncode != 0:
        print("no pude abrir el contrato de prueba:", (r.stdout + r.stderr)[-400:])
        sys.exit(2)
    return t, repo, env


def gancho(repo, env, orden):
    """('deny' | 'pasa' | 'roto', detalle). Roto = el gancho no terminó sano: no es una decisión de la puerta."""
    ent = json.dumps({"session_id": "s1", "cwd": repo, "hook_event_name": "PreToolUse", "tool_name": "Bash",
                      "tool_input": {"command": orden}, "tool_use_id": "t1"})
    try:
        r = subprocess.run([sys.executable, ROMPELO, "hook", "claude"], input=ent, cwd=repo, env=env, capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return "roto", str(exc)
    if r.returncode != 0 or r.stderr.strip():
        return "roto", f"código {r.returncode}: {r.stderr.strip()[-300:]}"
    if not r.stdout.strip():
        return "pasa", ""
    try:
        h = json.loads(r.stdout)["hookSpecificOutput"]
    except (ValueError, KeyError, TypeError):
        return "roto", "salida que no es el JSON del gancho: " + r.stdout[:200]
    if h.get("hookEventName") == "PreToolUse" and h.get("permissionDecision") == "deny" and "no está verificada" in str(h.get("permissionDecisionReason")):
        return "deny", ""
    return "roto", "JSON inesperado: " + r.stdout[:200]


def main():
    if not os.path.isfile(ROMPELO):
        print("no existe", ROMPELO)
        return 2
    fallos = rotos = bien = 0
    for nombre, versionada in (("versionada", True), ("defecto", False)):
        t, repo, env = preparar(versionada)
        try:
            # Los dos controles del instrumento: si la entrega más simple no se deniega o la orden más inocente no pasa,
            # lo que venga detrás no mide nada.
            if gancho(repo, env, "gh pr merge 5")[0] != "deny" or gancho(repo, env, "ls")[0] != "pasa":
                print(f"[{nombre}] el instrumento no sirve:", gancho(repo, env, "gh pr merge 5"), gancho(repo, env, "ls"))
                return 2
            for c in CASOS:
                if c.get("conf", nombre) != nombre:
                    continue
                que, detalle = gancho(repo, env, c["c"])
                if que == "roto":
                    rotos += 1
                    print(f"  ⟦ROTO⟧ [{nombre}] {c['n']}: {detalle}")
                elif que != c["e"]:
                    fallos += 1
                    print(f"  ❌ [{nombre}] {c['n']}: esperaba {c['e']} y salió {que}")
                else:
                    bien += 1
        finally:
            shutil.rmtree(t, ignore_errors=True)
    print(f"PASS={bien} FAIL={fallos} ROTOS={rotos}")
    return 2 if rotos else (1 if fallos else 0)


if __name__ == "__main__":
    sys.exit(main())
