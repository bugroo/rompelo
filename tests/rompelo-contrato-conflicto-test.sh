#!/bin/bash
# El contrato en conflicto de git (24-12-2026).
#
# El contrato viaja en la rama. Dos ramas que lo abren y lo commitean chocan al juntarse, y git deja las dos
# versiones dentro de `.rompelo/task.json`. Medido en un repositorio real: 17 de las 27 fusiones con conflicto de
# 14 días eran de ese fichero. Hasta hoy rompelo contestaba «Expecting property name enclosed in double quotes:
# line 3 column 1», el gancho de parada bloqueaba el turno con ese texto, y la salida era editar el fichero a mano.
# Ahora lo reconoce, lo dice con su salida, y `rompelo contrato --mio` deja el contrato de la rama y lo marca resuelto.
. "$(dirname "$0")/lib.sh"
[ -x "$ROMPELO" ] || { echo "no existe $ROMPELO"; exit 2; }
T="$(mktemp -d)"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
export ROMPELO_HOME="$T/home"; mkdir -p "$ROMPELO_HOME/checks" "$ROMPELO_HOME/config"
printf '{"defecto":"turno"}' > "$ROMPELO_HOME/config/disparo.json"
printf '{"ok": {"argv": ["true"]}}' > "$ROMPELO_HOME/checks/registry.json"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
C=.rompelo/task.json

R="$T/repo"; mkdir -p "$R"; cd "$R" || exit 2
git init -q && git config user.email t@t && git config user.name t && git checkout -q -b main
mkdir -p src && echo a > src/a.py && echo 'assert True' > src/test_a.py && git add -A && git commit -qm base
BASE="$(git rev-parse HEAD)"

# rama <nombre> [desde]: una rama con su trabajo y su contrato cerrado y commiteado. El contrato se guarda con otro
# sangrado que el que escribe rompelo: así «recuperar los mismos bytes» se distingue de «volver a escribir el JSON».
rama() { git checkout -q -b "$1" "${2:-$BASE}" && echo "$1" > "src/$1.py" && git add -A && git commit -qm "trabajo $1" \
  && "$ROMPELO" init --id "T-$1" --check ok >/dev/null 2>&1 && "$ROMPELO" check >/dev/null 2>&1 && "$ROMPELO" close >/dev/null 2>&1 \
  && python3 -c "import json;c=json.load(open('$C'));json.dump(c,open('$C','w'),indent=1,ensure_ascii=False)" \
  && git add -A && git commit -qm "contrato $1"; }
en_conflicto() { [ -n "$(git ls-files -u -- "$C")" ]; }
tarea() { python3 -c "import json;print(json.load(open('$C'))['id'])" 2>/dev/null; }

rama uno || exit 2
rama dos || exit 2
git checkout -q main && git merge -q --no-ff uno -m "fusiona uno" >/dev/null 2>&1 || exit 2
git checkout -q dos
MIO="$(git rev-parse "HEAD:$C")"; SUYO="$(git rev-parse "main:$C")"

echo "── dos ramas con contrato: al traer la otra, el fichero choca"
git merge main >/dev/null 2>&1
en_conflicto && grep -q '^<<<<<<< ' "$C" && [ "$MIO" != "$SUYO" ] \
  && ok "precondición: el contrato está en conflicto, con marcas, y los dos lados son distintos" \
  || bad "precondición: no hay conflicto en $C; lo de abajo no probaría nada" "$(git status --porcelain)"

echo "── rompelo lo reconoce y dice la salida"
out="$("$ROMPELO" status 2>&1)"; rc=$?
[ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'conflicto de git' && ok "status: dice que el contrato está en conflicto de git" || bad "status no lo dice (rc=$rc)" "$out"
printf '%s' "$out" | grep -q 'rompelo contrato --mio' && ok "y nombra la orden que lo arregla" || bad "no nombra la orden" "$out"
printf '%s' "$out" | grep -q 'Expecting' && bad "sigue saliendo el error crudo de JSON" "$out" || ok "sin el error crudo de JSON"
out="$(ROMPELO_LANG=en "$ROMPELO" status 2>&1)"
printf '%s' "$out" | grep -q 'is in a git conflict' && printf '%s' "$out" | grep -q 'rompelo contrato --mio' && ! printf '%s' "$out" | grep -q 'conflicto' \
  && ok "en inglés lo dice en inglés, sin restos" || bad "el aviso en inglés lleva restos o no sale" "$out"
espera_bloqueo "el gancho de parada bloquea diciendo lo mismo" c1 "rompelo contrato --mio"
out="$(hook_stop claude c1 "$R")"
[ "$(printf '%s' "$out" | grep -o 'conflicto de git' | wc -l | tr -d ' ')" = 1 ] && ok "y lo dice una vez, no dos" || bad "el gancho repite el aviso" "$out"
# La puerta de entrega (PreToolUse): sigue denegando (fail-closed) y lo dice igual, una vez. `motivo` saca la razón
# solo si la salida ENTERA es un JSON con permissionDecision=deny.
entrega() { python3 -c 'import json,sys; print(json.dumps({"session_id":"c1","cwd":sys.argv[1],"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":sys.argv[2]},"tool_use_id":"t"}))' "$R" "$1" | invocar hook claude; }
motivo() { python3 -c 'import json,sys
try: h = json.loads(sys.argv[1])["hookSpecificOutput"]
except Exception: sys.exit(1)
sys.exit(1) if h.get("hookEventName") != "PreToolUse" or h.get("permissionDecision") != "deny" else print(h.get("permissionDecisionReason", ""))' "$1"; }
out="$(entrega "gh pr merge 7 --merge")"; razon="$(motivo "$out")"
printf '%s' "$razon" | grep -q 'rompelo contrato --mio' && ok "la puerta de entrega deniega y nombra la orden" || bad "la puerta de entrega no deniega con la salida" "$out"
[ "$(printf '%s' "$razon" | grep -o 'conflicto de git' | wc -l | tr -d ' ')" = 1 ] && ! printf '%s' "$razon" | grep -q 'Expecting' && ok "una vez y sin el error crudo" || bad "la puerta de entrega repite el aviso o saca el error crudo" "$out"
[ -z "$(entrega "ls")" ] && ok "control: lo que no entrega pasa en silencio" || bad "la puerta de entrega habló ante un ls" "$(entrega "ls")"

echo "── rompelo contrato --mio: deja el de esta rama y lo marca resuelto"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok "sale con 0" || bad "rc=$rc" "$out"
[ "$(git hash-object "$C")" = "$MIO" ] && ok "el fichero es, byte a byte, el contrato de esta rama" || bad "no es el de esta rama (¿el de la otra?: $([ "$(git hash-object "$C")" = "$SUYO" ] && echo sí || echo no))"
en_conflicto && bad "git lo sigue teniendo por conflicto" "$(git status --porcelain)" || ok "git ya no lo tiene por conflicto"
[ "$(git status --porcelain)" = "A  src/uno.py" ] && ok "y no toca nada más: lo que trajo la fusión sigue igual y la fusión sin terminar" || bad "tocó otra cosa" "$(git status --porcelain)"
printf '%s' "$out" | grep -q 'tarea T-dos' && printf '%s' "$out" | tail -1 | grep -q '^Siguiente: ' && ok "dice qué tarea recuperó y acaba en «Siguiente:»" || bad "salida inesperada" "$out"
printf '%s' "$out" | grep -q 'se descarta el de la otra rama: tarea T-uno' && ok "y dice cuál descarta, con su nombre" || bad "no dice qué contrato descarta" "$out"
"$ROMPELO" status 2>&1 | grep -q 'tarea T-dos' && ok "rompelo vuelve a leer el contrato" || bad "status sigue sin leerlo" "$("$ROMPELO" status 2>&1)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 'no está en conflicto' && ok "otra vez: nada que resolver, sale con 0" || bad "la segunda vez (rc=$rc)" "$out"
git commit -qm "trae main" && [ "$(git rev-parse "HEAD:$C")" = "$MIO" ] && ok "la fusión se termina con el contrato de la rama dentro" || bad "no se pudo terminar la fusión"

echo "── la orden solo admite --mio"
for a in "" "--suyo" "--mio --otro"; do
  # shellcheck disable=SC2086
  out="$("$ROMPELO" contrato $a 2>&1)"; rc=$?
  [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'rompelo contrato --mio' && ok "contrato ${a:-(sin argumentos)}: error con el uso" || bad "contrato ${a:-(sin argumentos)}: no se rechazó (rc=$rc)" "$out"
done

echo "── un JSON roto que NO es un conflicto se sigue diciendo como antes"
cp "$C" "$T/bueno.json"; printf '{"id": [' > "$C"
out="$("$ROMPELO" status 2>&1)"
printf '%s' "$out" | grep -q 'conflicto de git' && bad "llama conflicto a un JSON roto sin marcas" "$out" || ok "sin marcas no habla de conflicto"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -ne 0 ] && [ "$(cat "$C")" = '{"id": [' ] && ok "y contrato --mio no lo toca" || bad "contrato --mio tocó un fichero que no estaba en conflicto (rc=$rc)" "$out"
cp "$T/bueno.json" "$C"

echo "── marcas en el fichero, pero git ya no lo tiene por conflicto (alguien hizo git add con las marcas)"
printf '<<<<<<< HEAD\n{"id":"A"}\n=======\n{"id":"B"}\n>>>>>>> main\n' > "$C"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'rompelo init --force' && grep -q '^<<<<<<< ' "$C" && ok "no adivina: lo dice y manda abrir uno nuevo, sin tocar el fichero" || bad "rc=$rc" "$out"
git checkout -q -- "$C"

echo "── esta rama no traía contrato (lo borró) y la otra lo cambió"
git checkout -q -b sin-contrato main && git rm -q "$C" && git commit -qm "sin contrato"
git checkout -q main && "$ROMPELO" init --force --id T-main --check ok >/dev/null 2>&1 && git add -A && git commit -qm "contrato main"
git checkout -q sin-contrato && git merge main >/dev/null 2>&1
en_conflicto && ok "precondición: conflicto de borrado contra cambio" || bad "precondición: no hay conflicto" "$(git status --porcelain)"
antes="$(git status --porcelain)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'no traía contrato' && [ "$(git status --porcelain)" = "$antes" ] && ok "no inventa uno: lo dice y deja todo como estaba" || bad "rc=$rc" "$out"
git merge --abort

echo "── la versión de esta rama no es un contrato"
git checkout -q -b roto "$BASE" && mkdir -p .rompelo && printf '{"id":"T-roto"}' > "$C" && git add -A && git commit -qm "contrato sin claves"
git merge main >/dev/null 2>&1
en_conflicto && ok "precondición: conflicto" || bad "precondición: no hay conflicto" "$(git status --porcelain)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'no es un contrato' && en_conflicto && grep -q '^<<<<<<< ' "$C" && ok "no se escribe y el conflicto sigue a la vista" || bad "rc=$rc" "$out"
git merge --abort

echo "── en un rebase lo de esta rama es el otro lado del índice"
rama cuatro || exit 2
MIO4="$(git rev-parse "HEAD:$C")"
git rebase main >/dev/null 2>&1
en_conflicto && ok "precondición: el rebase para en el contrato" || bad "precondición: el rebase no chocó" "$(git status --porcelain | head -3)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(git hash-object "$C")" = "$MIO4" ] && [ "$(tarea)" = T-cuatro ] && ok "recupera el de la rama que se reorganiza, no el de la rama sobre la que va" || bad "rc=$rc, tarea $(tarea)" "$out"
git rebase --abort >/dev/null 2>&1

echo "── un rebase por parches (--apply) es un rebase: también el otro lado"
git rebase --apply main >/dev/null 2>&1
en_conflicto && ok "precondición: el rebase por parches para en el contrato" || bad "precondición: el rebase por parches no chocó" "$(git status --porcelain | head -3)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(git hash-object "$C")" = "$MIO4" ] && [ "$(tarea)" = T-cuatro ] && ok "recupera el de la rama que se reorganiza" || bad "rc=$rc, tarea $(tarea)" "$out"
git rebase --abort >/dev/null 2>&1

echo "── un parche ajeno con git am NO es un rebase: lo de esta rama es lo que había"
git checkout -q cuatro
git format-patch -1 --stdout "$(git rev-parse uno)" > "$T/ajeno.patch"
git am -3 "$T/ajeno.patch" >/dev/null 2>&1
en_conflicto && ok "precondición: el parche choca en el contrato" || bad "precondición: el parche no chocó" "$(git status --porcelain | head -3)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(git hash-object "$C")" = "$MIO4" ] && [ "$(tarea)" = T-cuatro ] && printf '%s' "$out" | grep -q 'se descarta el de la otra rama: tarea T-uno' \
  && ok "se queda el de la rama y descarta el del parche" || bad "rc=$rc, tarea $(tarea)" "$out"
git am --abort >/dev/null 2>&1

echo "── la otra rama traía otra versión de la MISMA tarea: se queda la de aquí y lo avisa"
version() { python3 -c "import json;c=json.load(open('$C'));c['descripcion']='$1';json.dump(c,open('$C','w'),indent=1,ensure_ascii=False)" && git commit -qam "contrato, $1"; }
git checkout -q -b alli cuatro && version "version de alli" || exit 2
git checkout -q -b aqui cuatro && version "version de aqui" || exit 2
MIO5="$(git rev-parse "HEAD:$C")"
git merge alli >/dev/null 2>&1
en_conflicto && ok "precondición: dos versiones del mismo contrato chocan" || bad "precondición: no chocan" "$(git status --porcelain | head -3)"
out="$("$ROMPELO" contrato --mio 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && [ "$(git hash-object "$C")" = "$MIO5" ] && printf '%s' "$out" | grep -q 'MISMA tarea' && ! printf '%s' "$out" | grep -q 'se descarta el de la otra rama' \
  && ok "se queda la de aquí y no la llama «de otra tarea»" || bad "rc=$rc" "$out"
otra="$(printf '%s' "$out" | sed -n 's/.*git cat-file -p \([0-9a-f]*\).*/\1/p' | head -1)"
[ -n "$otra" ] && git cat-file -p "$otra" 2>/dev/null | grep -q 'version de alli' && ok "y la orden que da para ver la otra enseña la otra" || bad "la orden para ver la otra versión no la enseña" "$out"
git merge --abort >/dev/null 2>&1

cd /; rm -rf "$T"
resumen
