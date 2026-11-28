#!/bin/bash
# Batería del DESTINO de la entrega (INC-2026-0052, 28-11-2026): la puerta juzga el repositorio al que entrega la
# orden, no solo el del cwd. El 27-11-2026 `gh pr merge 384 -R bugroo/claveon`, lanzado fuera del repo, pasó sin
# contrato. Cada vía de entrada del destino se prueba con el cwd fuera y dentro, contra un repo alistado y uno que
# no lo está; los controles (lo que tiene que seguir pasando) van al lado. ROMPELO_HOME desechable, con el
# config/disparo.json versionado (los patrones que corren de verdad).
# Exit 0 = todo OK · 1 = hay fallos · 2 = no se pudo ejecutar.
. "$(dirname "$0")/lib.sh"
[ -x "$ROMPELO" ] || { echo "no existe $ROMPELO"; exit 2; }
RAIZ_ROMPELO="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
export ROMPELO_HOME="$T/home"; mkdir -p "$ROMPELO_HOME/checks" "$ROMPELO_HOME/config"
cp "$RAIZ_ROMPELO/config/disparo.json" "$ROMPELO_HOME/config/disparo.json" || exit 2
printf '{"ok": {"argv": ["true"]}}' > "$ROMPELO_HOME/checks/registry.json"
unset GH_REPO GIT_DIR GIT_WORK_TREE
repo() { mkdir -p "$1/src" "$1/scripts"; git -C "$1" init -q -b main && git -C "$1" config user.email t@t && git -C "$1" config user.name t \
  && echo a > "$1/src/a" && printf '#!/bin/sh\necho desplegado\n' > "$1/scripts/desplegar.sh" && git -C "$1" add -A && git -C "$1" commit -qm base \
  && git -C "$1" remote add origin "$2"; }
A="$T/alistado"; N="$T/libre"; C="$T/cerrado"; W="$T/arbol-sin-alistar"; F="$T/fuera"; mkdir -p "$F"
repo "$A" git@github.com:acme/alistado.git || exit 2
repo "$N" https://github.com/acme/libre.git || exit 2
repo "$C" https://github.com/acme/cerrado.git || exit 2
( cd "$A" && "$ROMPELO" init --id DEST-A --scope 'src/**' --check ok >/dev/null ) || exit 2
echo b > "$A/src/a"   # contrato abierto y sin cumplir
( cd "$C" && "$ROMPELO" init --id DEST-C --scope 'src/**' --check ok >/dev/null && "$ROMPELO" check >/dev/null && "$ROMPELO" close >/dev/null ) || exit 2
git -C "$A" worktree add -q -b otra "$W" >/dev/null 2>&1 || exit 2   # checkout de acme/alistado que NO está en la allowlist

# hook <cwd> <orden> [VAR=valor…] → salida del PreToolUse (env extra solo para el binario)
hook() { local cwd="$1" orden="$2"; shift 2
  python3 -c 'import json,sys;print(json.dumps({"session_id":"d","cwd":sys.argv[1],"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":sys.argv[2]},"tool_use_id":"t"}))' "$cwd" "$orden" \
    | env "$@" python3 "$LIB_DIR/invocar.py" "$ROMPELO" hook claude "$ROMPELO_HOOK_TIMEOUT"; }
es_deny() { python3 - "$1" "$2" <<'PY'
import json, sys
try:
    d = json.loads(sys.argv[1])
except ValueError:
    sys.exit(1)
h = d.get("hookSpecificOutput") if isinstance(d, dict) else None
sys.exit(0 if isinstance(h, dict) and h.get("permissionDecision") == "deny" and sys.argv[2] in str(h.get("permissionDecisionReason", "")) else 1)
PY
}
niega()  { local out; out="$(hook "$2" "$3" "${@:5}")"; if es_deny "$out" "$4"; then ok "$1"; else bad "$1 (esperaba deny con «$4»)" "$out"; fi; }
pasa()   { local out; out="$(hook "$2" "$3" "${@:4}")"; if [ -z "$out" ]; then ok "$1"; else bad "$1 (esperaba silencio)" "$out"; fi; }
FUERA='no corre en ningún checkout suyo'; SIN='este árbol no lo está'; DESTINO='es el repositorio de destino'; NOSE='no sé a qué repositorio entrega'

echo "── el defecto del 27-11: fuera de cualquier checkout, el destino lo nombra la orden"
niega "gh pr merge -R owner/repo desde fuera" "$F" "gh pr merge 384 -R acme/alistado" "$FUERA"
niega "  y el motivo dice desde dónde lanzarla" "$F" "gh pr merge 384 -R acme/alistado" "lánzala desde el worktree que tiene el contrato cerrado"
niega "--repo owner/repo" "$F" "gh pr merge 3 --repo acme/alistado" "$FUERA"
niega "--repo=owner/repo" "$F" "gh pr merge 3 --repo=acme/alistado" "$FUERA"
niega "-Rowner/repo pegado" "$F" "gh pr merge 3 -Racme/alistado" "$FUERA"
niega "-R HOST/OWNER/REPO" "$F" "gh pr merge 3 -R github.com/acme/alistado" "$FUERA"
niega "-R con URL y mayúsculas" "$F" "gh pr merge 3 -R https://github.com/Acme/Alistado.git" "$FUERA"
niega "URL del pull request como argumento" "$F" "gh pr merge https://github.com/acme/alistado/pull/3 --squash" "$FUERA"
niega "GH_REPO en la orden" "$F" "GH_REPO=acme/alistado gh pr merge 3" "$FUERA"
niega "export GH_REPO y después gh" "$F" "export GH_REPO=acme/alistado && gh pr merge 3" "$FUERA"
niega "GH_REPO en el entorno de la sesión" "$F" "gh pr merge 3" "$FUERA" GH_REPO=acme/alistado
niega "env GH_REPO=… gh" "$F" "env GH_REPO=acme/alistado gh pr merge 3" "$FUERA"
niega "una variable de la propia orden en el -R" "$F" 'R=acme/alistado; gh pr merge 3 -R "$R"' "$FUERA"

echo "── gh api: las rutas que publican"
niega "PUT pulls/N/merge" "$F" "gh api -X PUT repos/acme/alistado/pulls/3/merge" "$FUERA"
niega "--method=PUT con barra delante" "$F" "gh api --method=PUT /repos/acme/alistado/pulls/3/merge" "$FUERA"
niega "la ruta entre comillas" "$F" "gh api -X PUT 'repos/acme/alistado/pulls/3/merge'" "$FUERA"
niega "POST merges (rama a la base)" "$F" "gh api repos/acme/alistado/merges -f base=main -f head=x" "$FUERA"
niega "PATCH git/refs/heads/main" "$F" "gh api -X PATCH repos/acme/alistado/git/refs/heads/main -f sha=abc" "$FUERA"
niega "PUT contents/ (commit por la API)" "$F" "gh api -X PUT repos/acme/alistado/contents/a.txt -f message=x -f content=eA==" "$FUERA"
niega "graphql mergePullRequest: el repo no sale de la orden, se niega" "$F" "gh api graphql -f query='mutation{mergePullRequest(input:{pullRequestId:\"X\"}){clientMutationId}}'" "graphql"
pasa  "GET pulls/N/merge (solo lee si está fusionado)" "$F" "gh api repos/acme/alistado/pulls/3/merge"
pasa  "PATCH de una rama que no es main" "$F" "gh api -X PATCH repos/acme/alistado/git/refs/heads/otra -f sha=abc"

echo "── git push: el destino es el árbol que empuja y el remoto"
niega "git -C dir push origin main" "$F" "git -C $A push origin main" "$DESTINO"
niega "cd dir && git push" "$F" "cd $A && git push origin main" "$DESTINO"
niega "subshell (cd dir && git push)" "$F" "(cd $A && git push origin main)" "$DESTINO"
niega "cd relativo" "$T" "cd alistado && git push origin main" "$DESTINO"
niega "GIT_DIR=… git push" "$F" "GIT_DIR=$A/.git git push origin main" "$DESTINO"
niega "export GIT_DIR y push" "$F" "export GIT_DIR=$A/.git; git push origin main" "$DESTINO"
niega "--git-dir y --work-tree" "$F" "git --git-dir=$A/.git --work-tree=$A push origin main" "$DESTINO"
niega "-c antes del subcomando" "$F" "git -C $A -c core.pager=cat push origin main" "$DESTINO"
niega "push sin argumentos desde main (remoto por defecto)" "$F" "git -C $A push origin HEAD:main" "$DESTINO"
niega "push a la URL de un repo alistado desde otro repo" "$N" "git push git@github.com:acme/alistado.git HEAD:main" "$FUERA"
niega "remoto con variable" "$F" 'git -C '"$A"' push "$REMOTO" main' "$NOSE"
niega "cd con variable" "$F" 'cd "$DIR" && git push origin main' "$NOSE"
niega "remoto que no está en el config" "$F" "git -C $N push fantasma main" "$NOSE"
pasa  "push --dry-run" "$F" "git -C $A push --dry-run origin main"
pasa  "push a una rama (no publica)" "$F" "git -C $A push origin otra"

echo "── envoltorios y shells anidadas"
niega "bash -c '…'" "$F" "bash -c 'gh pr merge 3 -R acme/alistado'" "$FUERA"
niega "bash -lc '…'" "$F" "bash -lc 'cd $A && git push origin main'" "$DESTINO"
niega "eval" "$F" "eval \"gh pr merge 3 -R acme/alistado\"" "$FUERA"
niega "\$(…)" "$F" "X=\$(gh pr merge 3 -R acme/alistado)" "$FUERA"
niega "time" "$F" "time gh pr merge 3 -R acme/alistado" "$FUERA"
niega "sudo -u" "$F" "sudo -u otro gh pr merge 3 -R acme/alistado" "$FUERA"
niega "xargs" "$F" "echo 3 | xargs gh pr merge -R acme/alistado" "$FUERA"
niega "heredoc a bash" "$F" "bash <<'EOF'
gh pr merge 3 -R acme/alistado
EOF" "$FUERA"
niega "ssh host 'gh … -R'" "$F" "ssh lab 'gh pr merge 3 -R acme/alistado'" "$FUERA"
niega "guion de despliegue por su ruta, desde fuera" "$F" "bash $A/scripts/desplegar.sh" "$DESTINO"

echo "── checkout sin alistar de un repo alistado"
niega "gh pr merge desde un worktree sin alistar" "$W" "gh pr merge 3" "$SIN"
niega "  y el motivo dice qué hacer" "$W" "gh pr merge 3" "rompelo init"
niega "git push origin main desde un worktree sin alistar" "$W" "git push origin main" "$SIN"
niega "-R a un repo alistado desde un repo sin alistar" "$N" "gh pr merge 3 -R acme/alistado" "$FUERA"

echo "── lo que sigue pasando (controles)"
pasa "repo sin alistar: -R desde fuera" "$F" "gh pr merge 3 -R acme/libre"
pasa "repo sin alistar: gh dentro" "$N" "gh pr merge 3"
pasa "repo sin alistar: push a main dentro" "$N" "git push origin main"
pasa "repo sin alistar: git -C desde fuera" "$F" "git -C $N push origin main"
pasa "contrato cerrado: gh dentro" "$C" "gh pr merge 3"
pasa "contrato cerrado: -R a sí mismo" "$C" "gh pr merge 3 -R acme/cerrado"
pasa "contrato cerrado: cd dir && push desde fuera" "$F" "cd $C && git push origin main"
pasa "una orden corriente" "$F" "ls -la"
pasa "git status desde fuera" "$F" "git -C $A status"
pasa "mención sin destino fuera de un repo" "$F" "grep -rn 'gh pr merge' ."
niega "contrato cerrado pero lanzado desde fuera: no adivina, niega" "$F" "gh pr merge 3 -R acme/cerrado" "$FUERA"

echo "── lo que hoy se niega se sigue negando (cwd en el repo alistado)"
niega "gh pr merge dentro" "$A" "gh pr merge 3" "DEST-A"
niega "-R a otro repo desde el alistado (el juicio del cwd se queda)" "$A" "gh pr merge 3 -R acme/libre" "DEST-A"
niega "mención en un echo (falla cerrado, como hoy)" "$A" "echo 'gh pr merge 3'" "DEST-A"
niega "cd src && git push" "$A" "cd src && git push origin main" "DEST-A"
echo "── consecuencia aceptada (28-11, Lead): una mención con destino alistado explícito, desde fuera, se niega"
niega "echo 'gh pr merge -R alistado' desde fuera" "$F" "echo 'gh pr merge 3 -R acme/alistado'" "$FUERA"

echo "── fallos del propio análisis"
niega "si el análisis del destino revienta en una entrega: niega con el motivo" "$F" "gh pr merge 3 -R acme/libre" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=analisis
niega "si revienta la decisión (ya se sabe que entrega): niega, no sale con 1" "$F" "gh pr merge 3 -R acme/libre" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=decidir
pasa  "y en una orden que no entrega no cambia nada" "$F" "ls" ROMPELO_PRUEBA_DESTINO_FALLA=analisis

echo "── en inglés, sin restos"
niega "deny desde fuera en inglés" "$F" "gh pr merge 3 -R acme/alistado" "does not run in any checkout of it" ROMPELO_LANG=en
niega "checkout sin alistar en inglés" "$W" "gh pr merge 3" "but this tree is not" ROMPELO_LANG=en
out="$(hook "$F" "gh pr merge 3 -R acme/alistado" ROMPELO_LANG=en)"; printf '%s' "$out" | grep -q 'ningún checkout\|no puede juzgar\|Cumple lo que falta' && bad "queda español en el deny inglés" "$out" || ok "sin restos en español"

echo "── el analizador solo ve las variables que cambian el destino"
python3 - "$ROMPELO" <<'PY' && ok "ejecuciones() recibe solo GH_REPO, GIT_DIR, GIT_WORK_TREE y HOME" || bad "el analizador copia más entorno que la lista blanca"
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rompelo_bin", sys.argv[1])
s = importlib.util.spec_from_loader("rompelo_bin", l); m = importlib.util.module_from_spec(s); l.exec_module(m)
env = {"CANARIO_SECRETO": "no-debe-viajar", "GH_REPO": "acme/x", "HOME": "/h", "PATH": "/bin"}
e = m.ejecuciones("gh pr merge 3", "/", env=env)["ejecs"][0]
vistas = set(e["env"])
sys.exit(0 if vistas <= set(m.ENV_DE_DESTINO) and "CANARIO_SECRETO" not in vistas and e["env"].get("GH_REPO") == "acme/x" else 1)
PY

git -C "$A" worktree remove --force "$W" >/dev/null 2>&1
cd / && rm -rf "$T"
resumen
