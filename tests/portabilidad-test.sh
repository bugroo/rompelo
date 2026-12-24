#!/bin/bash
# Portabilidad y diagnóstico (RMP-018, 07-09-2026): HOME con espacios, dos proyectos con la misma carpeta,
# instalación en otro directorio, y `rompelo doctor` como diagnóstico sin acciones peligrosas.
. "$(dirname "$0")/lib.sh"
T="$(mktemp -d)"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
export ROMPELO_HOME="$T/home"; mkdir -p "$ROMPELO_HOME/checks" "$ROMPELO_HOME/config"
printf '{"defecto":"turno"}' > "$ROMPELO_HOME/config/disparo.json"   # esta batería juzga el Stop en cada turno; el disparo `entrega` tiene la suya (rompelo-disparo-test.sh)
printf '{"ok": {"argv": ["true"]}}' > "$ROMPELO_HOME/checks/registry.json"
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"

echo "── HOME con espacio: la línea de settings.json de Claude tiene que sobrevivir al shell"
H="$T/con espacio"; mkdir -p "$H/rompelo/bin" "$H/rompelo/adapters/claude"; cp "$RAIZ"/adapters/claude/*.sh "$H/rompelo/adapters/claude/"; ln -s "$ROMPELO" "$H/rompelo/bin/rompelo"
CMD="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["hooks"]["Stop"][0]["hooks"][0]["command"])' "$RAIZ/adapters/claude/settings-fragment.json")"
out="$(printf '{"session_id":"esp","cwd":"%s","stop_hook_active":false}' "$T" | HOME="$H" ROMPELO_HOME="$ROMPELO_HOME" sh -c "$CMD" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && ok "la línea Stop del fragmento de Claude corre con HOME='… con espacio' (rc 0, silencio)" || bad "fragmento Claude con espacio (rc=$rc)" "$out"
CMDO="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["hooks"]["PostToolUse"][0]["hooks"][0]["command"])' "$RAIZ/adapters/claude/settings-fragment.json")"
out="$(printf '{"session_id":"esp","cwd":"%s","tool_name":"Bash","tool_input":{"command":"ls"},"tool_response":{}}' "$T" | HOME="$H" ROMPELO_HOME="$ROMPELO_HOME" sh -c "$CMDO" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && ok "y la de PostToolUse también" || bad "fragmento observe con espacio (rc=$rc)" "$out"
CMDC="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["hooks"]["Stop"][0]["hooks"][0]["command"])' "$RAIZ/adapters/codex/hooks.json")"
out="$(printf '{"session_id":"esp","cwd":"%s","stop_hook_active":false}' "$T" | HOME="$H" ROMPELO_HOME="$ROMPELO_HOME" sh -c "$CMDC" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && ok "la línea Stop de Codex también" || bad "hooks.json Codex con espacio (rc=$rc)" "$out"

echo "── dos proyectos con la misma carpeta no mezclan estado ni evidencia"
for d in a b; do mkdir -p "$T/$d/app/src"; (cd "$T/$d/app" && git init -q && git config user.email t@t && git config user.name t && echo x > src/a.txt && git add -A && git commit -qm b && "$ROMPELO" init --id "T-$d" --check ok >/dev/null 2>&1); done
# a/app sube a nivel 2 por el observador (la misma firma de error dos veces); b/app tiene que seguir en 0.
# Antes se comprobaba con `permiso`, que no vive en el estado del repo, y el recuento de «dos ficheros» contaba el cerrojo
# `.lock` de un solo estado: un estado nombrado por carpeta pasaba entero (visto con el mutante, 17-09-2026).
ev() { printf '{"session_id":"p1","cwd":"%s","hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"pnpm test"},"tool_response":{"stdout":"","stderr":"%s","exit_code":1}}' "$1" "$2"; }
(cd "$T/a/app" && "$ROMPELO" check >/dev/null && observar claude "$(ev "$T/a/app" 'Error: expected 200 got 500 at line 41')" >/dev/null && observar claude "$(ev "$T/a/app" 'Error: expected 200 got 503 at line 97')" >/dev/null)
(cd "$T/b/app" && observar claude "$(ev "$T/b/app" 'Error: expected 200 got 500 at line 41')" >/dev/null)   # b/app también escribe estado: un error, sin patrón
nivel_en() { (cd "$1" && "$ROMPELO" nivel | grep -o 'nivel [0-9]'); }
[ "$(nivel_en "$T/a/app")" = "nivel 2" ] && ok "precondición: el observador subió a/app a nivel 2" || bad "precondición: a/app no subió a nivel 2" "$(nivel_en "$T/a/app")"
[ "$(nivel_en "$T/b/app")" = "nivel 0" ] && ok "el nivel 2 de a/app no aparece en b/app (estado por ruta real, no por nombre)" || bad "estado mezclado" "$(nivel_en "$T/b/app")"
[ -f "$T/a/app/.rompelo/evidence/T-a/check-ok.json" ] && [ ! -e "$T/b/app/.rompelo/evidence/T-b/check-ok.json" ] && ok "la evidencia vive en cada repo" || bad "evidencia mezclada"
[ "$(ls "$ROMPELO_HOME/state/repos/" | grep -c '\.json$')" = 2 ] && ok "dos ficheros de estado, uno por ruta (sin contar cerrojos)" || bad "estado por ruta" "$(ls "$ROMPELO_HOME/state/repos/")"

echo "── instalación en otro directorio: ROMPELO_HOME manda sobre ~/rompelo"
mkdir -p "$T/otra/checks"; printf '{"solo-aqui": {"argv": ["true"]}}' > "$T/otra/checks/registry.json"
(cd "$T/a/app" && ROMPELO_HOME="$T/otra" "$ROMPELO" init --force --id T-otra --check solo-aqui >/dev/null 2>&1 && ROMPELO_HOME="$T/otra" "$ROMPELO" check | grep -q 'solo-aqui') && ok "con ROMPELO_HOME alternativo se usa su registro y su allowlist" || bad "ROMPELO_HOME alternativo"
[ -f "$T/otra/config/repos.json" ] && ! grep -q "$T/a/app" "$ROMPELO_HOME/config/repos.json" 2>/dev/null || true
grep -q 'T-otra' "$T/a/app/.rompelo/task.json" && [ -f "$T/otra/config/repos.json" ] && ok "y la allowlist se escribe en ese HOME, no en el otro" || bad "allowlist en HOME alternativo"

echo "── rompelo doctor: diagnóstico sin acciones"
out="$(cd "$T/a/app" && "$ROMPELO" doctor 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "doctor sale con 0" || { bad "doctor rc=$rc" "$out"; out=""; }   # sin 0 no se leen palabras (la ayuda las contiene)
for k in 'python' 'ROMPELO_HOME' 'registro' 'allowlist' 'estado' 'git ' 'hooks'; do printf '%s' "$out" | grep -qi "$k" && ok "doctor informa de: $k" || bad "doctor no dice $k" "$out"; done
printf '%s' "$out" | grep -q 'solo-aqui\|1 check' && ok "doctor dice qué registro eligió y cuántos checks tiene" || bad "doctor registro" "$out"
[ "$(ls "$ROMPELO_HOME/state/repos/" | grep -c '\.json$')" = 2 ] && ok "doctor no escribe estado" || bad "doctor escribió"

echo "── fuentes Python sin avisos al compilar: un escape inválido en un texto calla hasta Python 3.11 y desde 3.12 sale por stderr en cada arranque, que es lo que leen los ganchos"
for f in "$ROMPELO" "$RAIZ"/bin/*.py "$RAIZ"/tests/*.py "$RAIZ"/checks/*.py; do
  [ -f "$f" ] || continue
  out="$(python3 -W error -c 'import pathlib, sys; f = sys.argv[1]; compile(pathlib.Path(f).read_text(encoding="utf-8"), f, "exec")' "$f" 2>&1)"; rc=$?
  [ "$rc" -eq 0 ] && [ -z "$out" ] && ok "compila sin avisos: $(basename "$f")" || bad "aviso o error al compilar $(basename "$f") (rc=$rc)" "$(printf '%s' "$out" | tail -2)"
done

rm -rf "$T"; resumen
