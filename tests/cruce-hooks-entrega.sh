#!/bin/bash
# Cruce de la junta hooks ↔ adaptador ↔ binario para el disparo `entrega`: ejecuta el ADAPTADOR de PreToolUse tal cual
# está en adapters/claude/rompelo-hook.sh (que llama a $HOME/rompelo/bin/rompelo) con un payload PreToolUse real de
# Claude Code (`git push origin main`; `git commit` dejó de ser entrega el 28-10-2026 y esta prueba siguió pidiéndolo,
# roja en main hasta el 28-11) sobre un repo alistado con el contrato sin cumplir, y exige un deny con motivo; el mismo
# deny lanzado DESDE FUERA del repo con `gh pr merge -R` (INC-2026-0052); después,
# un UserPromptSubmit de cierre tiene que dejar contexto y un Stop tiene que bloquear. Se cruza el árbol de rompelo
# donde está esta prueba, o el de ROMPELO_CRUCE_HOME=<dir>, y siempre una COPIA suya (bin, adapters, config, checks)
# montada como $HOME/rompelo de un HOME falso: el `rompelo init` de la prueba escribe en la allowlist y en state/ de
# la copia, nunca en el ~/rompelo vivo (hasta el 29-11-2026 lo cruzaba por defecto y escribía en él; Calidad).
# Exit 0 = la junta responde · 1 = no responde · 2 = no se pudo evaluar.
set -u
ORIGEN="${ROMPELO_CRUCE_HOME:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -x "$ORIGEN/bin/rompelo" ] || { echo "no existe $ORIGEN/bin/rompelo"; exit 2; }
T=$(mktemp -d); export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR" "$T/home/rompelo"
for d in bin adapters config checks; do cp -R "$ORIGEN/$d" "$T/home/rompelo/$d" || { echo "no pude copiar $ORIGEN/$d"; exit 2; }; done
export HOME="$T/home"; unset ROMPELO_HOME ROMPELO_BIN   # el adaptador resuelve $HOME/rompelo → la copia
ARBOL="$HOME/rompelo"
ADAPT="$ARBOL/adapters/claude/rompelo-hook.sh"; STOP="$ARBOL/adapters/claude/rompelo-stop.sh"
[ -x "$ADAPT" ] && [ -x "$STOP" ] || { echo "faltan adaptadores ejecutables en $ARBOL/adapters/claude"; exit 2; }
R="$T/repo"; mkdir -p "$R"
git -C "$R" init -q && git -C "$R" config user.email t@t && git -C "$R" config user.name t
echo a > "$R/a" && git -C "$R" add -A && git -C "$R" commit -qm base
git -C "$R" remote add origin git@github.com:cruce/entrega-$$.git
mkdir -p "$T/fuera"
( cd "$R" && "$ARBOL/bin/rompelo" init --id CRUCE-ENTREGA --check rompelo.tests >/dev/null ) || { echo "init falló"; exit 2; }
echo b > "$R/a"
limpiar() { rm -rf "$T"; }   # la allowlist y las marcas son de la copia: se van con ella
fallo() { echo "junta ROTA: $1"; echo "salida: $2"; limpiar; exit 1; }
# 1) PreToolUse Bash `git push origin main` → deny
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git push origin main"},"tool_use_id":"t1"}' "$$" "$R" | "$ADAPT")
printf '%s' "$OUT" | grep -q '"permissionDecision": *"deny"' && printf '%s' "$OUT" | grep -q 'sin ejecutar' || fallo "PreToolUse push a main no denegó" "$OUT"
# 1b) desde fuera del repo, `gh pr merge -R <el repo>` → deny (el defecto del 27-11-2026)
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"gh pr merge 1 -R cruce/entrega-%s"},"tool_use_id":"t1b"}' "$$" "$T/fuera" "$$" | "$ADAPT")
printf '%s' "$OUT" | grep -q '"permissionDecision": *"deny"' && printf '%s' "$OUT" | grep -q 'ningún checkout' || fallo "gh pr merge -R desde fuera no denegó" "$OUT"
# 2) PreToolUse Bash `ls` → silencio
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"ls"},"tool_use_id":"t2"}' "$$" "$R" | "$ADAPT")
[ -z "$OUT" ] || fallo "PreToolUse ls no fue silencio" "$OUT"
# 3) Stop sin cierre declarado → silencio (entrega)
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","stop_hook_active":false,"hook_event_name":"Stop"}' "$$" "$R" | "$STOP")
[ -z "$OUT" ] || fallo "Stop sin cierre declarado no fue silencio (¿disparo turno?)" "$OUT"
# 4) UserPromptSubmit «termina» → contexto; 5) Stop → bloquea
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","hook_event_name":"UserPromptSubmit","prompt":"despliega esto a producción"}' "$$" "$R" | "$ADAPT")   # «termina» dejó de ser cierre el 28-10-2026
printf '%s' "$OUT" | grep -q '"additionalContext"' && printf '%s' "$OUT" | grep -q 'CRUCE-ENTREGA' || fallo "UserPromptSubmit de cierre sin contexto" "$OUT"
OUT=$(printf '{"session_id":"cruce-%s","cwd":"%s","stop_hook_active":false,"hook_event_name":"Stop"}' "$$" "$R" | "$STOP")
printf '%s' "$OUT" | grep -q '"decision": *"block"' && printf '%s' "$OUT" | grep -q 'sin ejecutar' || fallo "Stop tras el cierre declarado no bloqueó" "$OUT"
limpiar
echo "junta OK (copia de $ORIGEN): adaptador → binario: deny al push a main y al merge -R desde fuera, silencio en ls y en Stop sin cierre, contexto al pedir cierre, bloqueo en Stop después"
exit 0
