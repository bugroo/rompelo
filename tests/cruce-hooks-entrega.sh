#!/bin/bash
# Cruce de la junta hooks ↔ adaptador ↔ binario para el disparo `entrega`: ejecuta el ADAPTADOR de PreToolUse tal cual
# está en adapters/claude/rompelo-hook.sh (que llama a $HOME/rompelo/bin/rompelo) con payloads reales de Claude Code
# sobre un repo alistado con el contrato sin cumplir, y lo mismo con UserPromptSubmit y Stop. Sigue a
# config/disparo.json (28-10-2026: entregar es publicar, no hacer commit; pedir cierre es pedir despliegue):
#   1) fusionar un PR → deny   2) subir a main → deny   3) commit → silencio   4) una CITA de una entrega → silencio
#   5) ls → silencio   6) Stop sin cierre declarado → silencio   6b) «termina y sube esto» → silencio
#   7) «despliega…» → contexto   8) Stop después → bloquea
# Hasta el 23-12-2026 este guion esperaba un deny para `git commit` y salía «junta ROTA», también contra main, desde
# el cambio del 28-10. Con ROMPELO_CRUCE_HOME=<dir> se cruza otro árbol de rompelo (un worktree) montando un HOME falso
# donde `rompelo` es un enlace a ese árbol.
# Exit 0 = la junta responde · 1 = no responde · 2 = no se pudo evaluar.
set -u
ARBOL="${ROMPELO_CRUCE_HOME:-$HOME/rompelo}"
[ -x "$ARBOL/bin/rompelo" ] || { echo "no existe $ARBOL/bin/rompelo"; exit 2; }
T=$(mktemp -d); export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
if [ "$ARBOL" != "$HOME/rompelo" ]; then
  mkdir -p "$T/home"; ln -s "$ARBOL" "$T/home/rompelo"; export HOME="$T/home"   # el adaptador resuelve $HOME/rompelo → el árbol pedido
fi
ADAPT="$ARBOL/adapters/claude/rompelo-hook.sh"; STOP="$ARBOL/adapters/claude/rompelo-stop.sh"
[ -x "$ADAPT" ] && [ -x "$STOP" ] || { echo "faltan adaptadores ejecutables en $ARBOL/adapters/claude"; exit 2; }
R="$T/repo"; mkdir -p "$R"
git -C "$R" init -q && git -C "$R" config user.email t@t && git -C "$R" config user.name t
echo a > "$R/a" && git -C "$R" add -A && git -C "$R" commit -qm base
( cd "$R" && "$ARBOL/bin/rompelo" init --id CRUCE-ENTREGA --check rompelo.tests >/dev/null ) || { echo "init falló"; exit 2; }
echo b > "$R/a"
limpiar() { python3 - "$ARBOL/config/repos.json" "$R" <<'PY'
import json,os,sys
f,t=sys.argv[1],os.path.realpath(sys.argv[2])
try:
    d=json.load(open(f)); d["repos"]=[r for r in d["repos"] if os.path.realpath(r)!=t]
    json.dump(d,open(f,"w"),indent=2); open(f,"a").write("\n")
except FileNotFoundError:
    pass
PY
rm -f "$ARBOL/state/marcas/cerrando-$(python3 -c 'import hashlib,os,sys;print(hashlib.sha256(os.path.realpath(sys.argv[1]).encode()).hexdigest()[:16])' "$R")"
rm -rf "$T"; }
fallo() { echo "junta ROTA: $1"; echo "salida: $2"; limpiar; exit 1; }
pre() { python3 -c 'import json,sys; print(json.dumps({"session_id":sys.argv[1],"cwd":sys.argv[2],"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":sys.argv[3]},"tool_use_id":"t"}))' "cruce-$$" "$R" "$1" | "$ADAPT"; }
deniega() { printf '%s' "$1" | grep -q '"permissionDecision": *"deny"' && printf '%s' "$1" | grep -q 'sin ejecutar'; }
VISTO=""
# 1) fusionar un PR → deny
OUT=$(pre 'gh pr merge 1 --squash'); deniega "$OUT" || fallo "fusionar un PR no se denegó" "$OUT"; VISTO="$VISTO deny(fusionar)"
# 2) subir a main → deny
OUT=$(pre 'git push origin main'); deniega "$OUT" || fallo "subir a main no se denegó" "$OUT"; VISTO="$VISTO deny(subir a main)"
# 3) commit → silencio (28-10-2026: la puerta no salta al hacer commit)
OUT=$(pre 'git commit -am x'); [ -z "$OUT" ] || fallo "un commit no fue silencio" "$OUT"; VISTO="$VISTO silencio(commit)"
# 4) una cita de una entrega dentro de una orden que solo lee → silencio
OUT=$(pre "grep -n 'gh pr merge' notas.md"); [ -z "$OUT" ] || fallo "una cita de una entrega se denegó" "$OUT"; VISTO="$VISTO silencio(cita)"
# 5) ls → silencio
OUT=$(pre 'ls'); [ -z "$OUT" ] || fallo "PreToolUse ls no fue silencio" "$OUT"; VISTO="$VISTO silencio(ls)"
# 6) Stop sin cierre declarado → silencio (entrega)
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","stop_hook_active":false,"hook_event_name":"Stop"}' "$$" "$R" | "$STOP")
[ -z "$OUT" ] || fallo "Stop sin cierre declarado no fue silencio (¿disparo turno?)" "$OUT"; VISTO="$VISTO silencio(Stop)"
# 6b) «termina y sube esto» no es pedir despliegue → silencio
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","hook_event_name":"UserPromptSubmit","prompt":"termina y sube esto"}' "$$" "$R" | "$ADAPT")
[ -z "$OUT" ] || fallo "«termina y sube esto» se tomó por una petición de despliegue" "$OUT"; VISTO="$VISTO silencio(termina)"
# 7) UserPromptSubmit «despliega…» → contexto; 8) Stop → bloquea
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","hook_event_name":"UserPromptSubmit","prompt":"despliega esto a producción"}' "$$" "$R" | "$ADAPT")
printf '%s' "$OUT" | grep -q '"additionalContext"' && printf '%s' "$OUT" | grep -q 'CRUCE-ENTREGA' || fallo "UserPromptSubmit de cierre sin contexto" "$OUT"; VISTO="$VISTO contexto(cierre)"
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","stop_hook_active":false,"hook_event_name":"Stop"}' "$$" "$R" | "$STOP")
printf '%s' "$OUT" | grep -q '"decision": *"block"' && printf '%s' "$OUT" | grep -q 'sin ejecutar' || fallo "Stop tras el cierre declarado no bloqueó" "$OUT"; VISTO="$VISTO bloqueo(Stop)"
limpiar
echo "junta OK: adaptador $ADAPT → binario $ARBOL/bin/rompelo · visto:$VISTO"
exit 0
