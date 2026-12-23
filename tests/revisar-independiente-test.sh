#!/bin/bash
# `rompelo revisar --independiente`: un revisor en contexto nuevo apunta hallazgos en el manifiesto. Aquí el revisor es
# un doble (ROMPELO_REVISOR_BIN) que guarda cómo lo llamaron y contesta lo que el caso le diga: no hay LLM en la batería.
# Lo que se prueba es la junta: qué se le pide, con qué permisos, y qué se hace con lo que contesta (también si contesta mal).
# Exit 0 = todo OK · 1 = hay fallos · 2 = no se pudo ejecutar.
. "$(dirname "$0")/lib.sh"
[ -x "$ROMPELO" ] || { echo "no existe $ROMPELO"; exit 2; }
T="$(mktemp -d)"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
export ROMPELO_HOME="$T/home"; mkdir -p "$ROMPELO_HOME/checks" "$ROMPELO_HOME/config"
printf '{"ok": {"argv": ["true"]}}' > "$ROMPELO_HOME/checks/registry.json"
R="$T/repo"; mkdir -p "$R/src"; cd "$R" || exit 2
git init -q && git config user.email t@t && git config user.name t
echo a > src/a.txt && echo b > src/b.txt && git add -A && git commit -qm base
echo a2 > src/a.txt && echo nuevo > src/c.txt
"$ROMPELO" init --force --id RI --desc "cambio de prueba" --check ok >/dev/null || exit 2
MAN=".rompelo/evidence/RI/revision.json"

# El doble: guarda sus argumentos (uno por línea, con los saltos del encargo tal cual tras una marca), el directorio y
# una copia del diff que le señala el encargo (con su modo); imprime $DOBLE_SALIDA y sale con $DOBLE_RC. Si el caso deja
# órdenes en $DOBLE_MIENTRAS, las corre antes de contestar: es lo que pasa MIENTRAS el revisor mira (tarda minutos).
cat > "$T/doble" <<'D'
#!/bin/bash
{ for a in "$@"; do printf '⟦arg⟧%s\n' "$a"; done; } > "$DOBLE_ARGV"
pwd > "$DOBLE_CWD"
d="$(printf '%s' "$2" | grep -o '/[^ ]*CAMBIO\.diff' | head -1)"
printf '%s' "$d" > "$DOBLE_DIFF.ruta"; cp "$d" "$DOBLE_DIFF" 2>/dev/null
python3 -c "import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))" "$d" > "$DOBLE_DIFF.modo" 2>/dev/null
[ -n "${DOBLE_MIENTRAS:-}" ] && [ -f "$DOBLE_MIENTRAS" ] && bash "$DOBLE_MIENTRAS"
cat "$DOBLE_SALIDA"
exit "${DOBLE_RC:-0}"
D
chmod +x "$T/doble"
export ROMPELO_REVISOR_BIN="$T/doble" DOBLE_ARGV="$T/argv" DOBLE_CWD="$T/cwd" DOBLE_SALIDA="$T/salida.json" DOBLE_RC=0 DOBLE_DIFF="$T/diff"
campo() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))" "$1" "$2" 2>&1; }
respuesta() { python3 - "$T/salida.json" "$1" <<'PY'
import json,sys
json.dump({"type": "result", "subtype": "success", "is_error": False, "total_cost_usd": 0.42, "num_turns": 7,
           "structured_output": json.loads(sys.argv[2])}, open(sys.argv[1], "w"))
PY
}

echo "== sin manifiesto no hay a quién apuntar"
respuesta '{"hallazgos": []}'
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 2 ] && echo "$out" | grep -q "rompelo revisar" && ok "sin manifiesto: sale 2 y dice que se abra" || bad "sin manifiesto no sale 2" "$rc $out"
[ ! -e "$T/argv" ] && ok "sin manifiesto no se lanza el revisor" || bad "lanzó el revisor sin manifiesto"

"$ROMPELO" revisar >/dev/null || exit 2

echo "== un argumento que no conoce no lanza el revisor (de pago) con el modelo por defecto"
for mal in "--modelo=opus" "--modelos opus" "--modelo" "--cerrar" "--modelo sonnet --cerrar" "--modelo --cerrar"; do
  out="$("$ROMPELO" revisar --independiente $mal 2>&1)"; rc=$?
  [ "$rc" != 0 ] && echo "$out" | grep -q "no reconocido" && [ ! -e "$T/argv" ] && ok "\`--independiente $mal\`: error de uso, sin lanzar el revisor" || bad "\`--independiente $mal\` lanzó el revisor o no dio error" "$rc $out"
done

echo "== con hallazgos"
respuesta '{"hallazgos": [{"path": "src/a.txt", "linea": 1, "categoria": "bug", "severidad": "medium", "texto": "el valor no cuadra"}, {"path": "src/otro.txt", "categoria": "rara", "severidad": "enorme", "texto": "lo llama y no se actualizó"}]}'
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 0 ] && ok "revisó: sale 0" || bad "con hallazgos no sale 0" "$rc $out"
[ "$(campo "$MAN" "[h['id'] for h in d['hallazgos']]")" = "['RI-1', 'RI-2']" ] && ok "los hallazgos entran como RI-1 y RI-2" || bad "ids" "$(campo "$MAN" "d['hallazgos']")"
[ "$(campo "$MAN" "sorted(set(h.get('origen') for h in d['hallazgos']))")" = "['independiente']" ] && ok "llevan su origen" || bad "sin origen"
[ "$(campo "$MAN" "(d['hallazgos'][1]['categoria'], d['hallazgos'][1]['severidad'])")" = "('other', 'high')" ] && ok "categoría desconocida → other; severidad desconocida → la alta, no la baja" || bad "normalización" "$(campo "$MAN" "d['hallazgos'][1]")"
[ "$(campo "$MAN" "sorted(set(x['estado'] for x in d['ficheros']))")" = "['']" ] && ok "no marca ningún fichero como revisado" || bad "marcó ficheros" "$(campo "$MAN" "d['ficheros']")"
[ "$(campo ".rompelo/evidence/RI/revisor.json" "(d['modelo'], d['n_hallazgos'], d['coste_usd'])")" = "('sonnet', 2, 0.42)" ] && ok "la evidencia dice modelo, hallazgos y coste" || bad "evidencia" "$(cat .rompelo/evidence/RI/revisor.json 2>&1)"
echo "$out" | grep -q "RI-2" && echo "$out" | grep -q "No sustituye tu revisión" && ok "lo enseña y recuerda que no sustituye la revisión propia" || bad "salida" "$out"

echo "== qué se le pide y con qué permisos"
[ "$(cat "$T/cwd")" = "$(pwd -P)" ] || [ "$(cat "$T/cwd")" = "$PWD" ] && ok "corre en la raíz del repo" || bad "cwd" "$(cat "$T/cwd")"
grep -q '^⟦arg⟧--model$' "$T/argv" && grep -A1 '^⟦arg⟧--model$' "$T/argv" | grep -q '^⟦arg⟧sonnet$' && ok "modelo fijado: sonnet" || bad "modelo"
permitidas="$(awk '/^⟦arg⟧--allowedTools$/{f=1;next} /^⟦arg⟧--/{f=0} f' "$T/argv" | sed 's/^⟦arg⟧//' | tr '\n' ' ')"
[ "$permitidas" = "Read Grep Glob " ] && ok "herramientas: solo leer y buscar (sin Bash: \`git diff --no-index\` lee cualquier fichero y \`--output\` escribe)" || bad "herramientas permitidas" "$permitidas"
[ "$(grep -A1 '^⟦arg⟧--tools$' "$T/argv" | tail -1)" = "⟦arg⟧Read,Grep,Glob" ] && ok "y son las únicas que EXISTEN en la sesión (\`--tools\`): \`--allowedTools\` quita la pregunta, no las herramientas (medido: sin él arrancaba con 20)" || bad "sin lista cerrada de herramientas (--tools)" "$(grep -A1 '^⟦arg⟧--tools$' "$T/argv" | tail -1)"
neg="$(grep -A1 '^⟦arg⟧--settings$' "$T/argv" | tail -1)"
for n in '"Bash"' '"Edit"' '"Write"' '"WebFetch"' '.password-store' '.ssh' '.env'; do printf '%s' "$neg" | grep -qF -- "$n" || { bad "no niega $n" "$neg"; n=""; break; }; done; [ -n "$n" ] && ok "niega ejecutar, editar, la red y las rutas de secretos"
grep -q '^+a2$' "$T/diff" && ok "el diff que se le da trae el cambio" || bad "el diff no trae el cambio" "$(cat "$T/diff" 2>&1 | head -5)"
[ "$(cat "$T/diff.modo")" = "0o600" ] && ok "el diff es de solo el dueño (600)" || bad "modo del diff" "$(cat "$T/diff.modo")"
case "$(cat "$T/diff.ruta")" in "$R"/*|"$(pwd -P)"/*) bad "el diff está dentro del repo: cambiaría la huella" "$(cat "$T/diff.ruta")";; /*) ok "el diff está fuera del repo";; *) bad "el encargo no señala el diff" "$(cat "$T/diff.ruta")";; esac
[ ! -e "$(cat "$T/diff.ruta")" ] && ok "al terminar, la copia del diff se borra" || bad "la copia del diff se queda en el disco" "$(cat "$T/diff.ruta")"
grep -q "src/a.txt" "$T/argv" && grep -q "src/c.txt" "$T/argv" && grep -q "cambio de prueba" "$T/argv" && ok "el encargo lleva la tarea y los ficheros cambiados (también el nuevo sin seguimiento)" || bad "encargo"
grep -q '^⟦arg⟧--restricted$' "$T/argv" && ! grep -q '^⟦arg⟧--setting-sources$' "$T/argv" && ok "modo restringido y sin pedir los ajustes del proyecto: los ganchos y permisos del \`.claude/settings.json\` del repo revisado no entran (medido: con ellos, sus ganchos se ejecutaban)" || bad "carga los ajustes del repo revisado" "$(grep -A1 '^⟦arg⟧--setting-sources$' "$T/argv" | tr '\n' ' ')"
grep -q '^⟦arg⟧--strict-mcp-config$' "$T/argv" && ok "sin servidores MCP" || bad "aislamiento de MCP"
[ "$(grep -A1 '^⟦arg⟧--add-dir$' "$T/argv" | tail -1)" = "⟦arg⟧$(dirname "$(cat "$T/diff.ruta")")" ] && ok "fuera del repo solo se le añade la carpeta del diff (\`--add-dir\`)" || bad "la carpeta del diff no está añadida: en modo restringido no podría leerlo" "$(grep -A1 '^⟦arg⟧--add-dir$' "$T/argv" | tail -1)"
grep -q '^⟦arg⟧--max-budget-usd$' "$T/argv" && grep -q '^⟦arg⟧--no-session-persistence$' "$T/argv" && ok "con tope de gasto y sin guardar la sesión" || bad "sin tope de gasto o guardando la sesión"
"$ROMPELO" revisar --independiente --modelo haiku >/dev/null 2>&1; grep -A1 '^⟦arg⟧--model$' "$T/argv" | grep -q '^⟦arg⟧haiku$' && ok "--modelo se respeta" || bad "--modelo"

echo "== repetir no duplica, y lo apuntado a mano se conserva"
"$ROMPELO" revisar --hallazgo M1 --path src/a.txt --texto "visto por mí" >/dev/null
respuesta '{"hallazgos": [{"path": "src/a.txt", "texto": "otra cosa"}]}'
"$ROMPELO" revisar --independiente >/dev/null 2>&1
[ "$(campo "$MAN" "[h['id'] for h in d['hallazgos']]")" = "['M1', 'RI-1']" ] && ok "la segunda corrida sustituye los RI anteriores y deja M1" || bad "repetición" "$(campo "$MAN" "[h['id'] for h in d['hallazgos']]")"

echo "== no poder mirar no es «sin hallazgos»"
antes="$(shasum "$MAN" | cut -d' ' -f1)"
printf 'esto no es JSON' > "$T/salida.json"
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 2 ] && [ "$(shasum "$MAN" | cut -d' ' -f1)" = "$antes" ] && ok "respuesta que no es JSON: sale 2 y el manifiesto no cambia" || bad "JSON roto" "$rc $out"
python3 -c "import json,sys; json.dump({'is_error': True, 'result': 'se acabó el presupuesto'}, open(sys.argv[1],'w'))" "$T/salida.json"
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 2 ] && [ "$(shasum "$MAN" | cut -d' ' -f1)" = "$antes" ] && ok "el revisor contesta con error: sale 2" || bad "is_error" "$rc $out"
python3 -c "import json,sys; json.dump({'is_error': True, 'result': 'se acabó el presupuesto', 'structured_output': {'hallazgos': []}}, open(sys.argv[1],'w'))" "$T/salida.json"
"$ROMPELO" revisar --independiente >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && [ "$(shasum "$MAN" | cut -d' ' -f1)" = "$antes" ] && ok "un error que además trae una lista vacía bien formada: sale 2 (se quedó a medias, no es «sin hallazgos»)" || bad "un error con JSON bueno cuenta como revisado" "$rc"
respuesta '{"hallazgos": []}'
DOBLE_RC=1 "$ROMPELO" revisar --independiente >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && [ "$(shasum "$MAN" | cut -d' ' -f1)" = "$antes" ] && ok "el revisor sale con error aunque imprima un JSON bueno: sale 2" || bad "código del revisor" "$rc"
respuesta '{"hallazgos": [{"path": "src/a.txt"}]}'
"$ROMPELO" revisar --independiente >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && [ "$(shasum "$MAN" | cut -d' ' -f1)" = "$antes" ] && ok "un hallazgo sin texto: sale 2 (no se apunta medio hallazgo)" || bad "hallazgo sin texto" "$rc"
ROMPELO_REVISOR_BIN="$T/no-existe" "$ROMPELO" revisar --independiente >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && [ "$(shasum "$MAN" | cut -d' ' -f1)" = "$antes" ] && ok "sin revisor instalado: sale 2" || bad "sin binario" "$rc"

echo "== sin hallazgos, y el cierre lo cuenta"
"$ROMPELO" revisar >/dev/null   # el manifiesto se reabre igual (misma huella): conserva lo apuntado
respuesta '{"hallazgos": []}'
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 0 ] && [ "$(campo "$MAN" "[h['id'] for h in d['hallazgos']]")" = "['M1']" ] && ok "revisó y no encontró nada: sale 0 y quita los RI de antes" || bad "cero hallazgos" "$rc $(campo "$MAN" "[h['id'] for h in d['hallazgos']]")"
respuesta '{"hallazgos": [{"path": "src/c.txt", "linea": 1, "categoria": "bug", "severidad": "low", "texto": "falta el salto"}]}'
"$ROMPELO" revisar --independiente >/dev/null 2>&1
"$ROMPELO" revisar >/dev/null   # volver a abrir el manifiesto para releerlo no borra que el revisor ya miró
"$ROMPELO" revisar --revisado src/a.txt src/c.txt >/dev/null 2>&1
out="$("$ROMPELO" revisar --cerrar 2>&1)"; rc=$?
[ "$rc" = 0 ] && ok "el manifiesto cierra" || bad "no cierra" "$out"
[ "$(campo .rompelo/task.json "[(h['id'], h.get('origen')) for h in d['hallazgos']]")" = "[('M1', None), ('RI-1', 'independiente')]" ] && ok "RI-1 pasa al contrato con su origen, sin disposición" || bad "contrato" "$(campo .rompelo/task.json "d.get('hallazgos')")"
campo .rompelo/task.json "d['segunda_pasada']" | grep -q "revisor independiente (sonnet): 1 hallazgo" && ok "la segunda pasada del contrato dice que hubo revisor y cuánto encontró" || bad "segunda_pasada" "$(campo .rompelo/task.json "d['segunda_pasada']")"
rm -f "$T/argv"; out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 2 ] && ok "con el manifiesto cerrado no se añade nada" || bad "añade sobre un manifiesto cerrado" "$rc $out"
[ ! -e "$T/argv" ] && ok "ni se lanza el revisor (de pago) para nada" || bad "lanzó el revisor con el manifiesto cerrado"
out="$("$ROMPELO" hallazgo 2>&1)"; echo "$out" | grep -q "RI-1" && ok "\`rompelo hallazgo\` lo lista como pendiente" || bad "hallazgo no lo lista" "$out"

echo "== otra vuelta sobre un árbol nuevo: los RI no repiten un id que ya está en el contrato"
echo a3 > src/a.txt
"$ROMPELO" revisar >/dev/null || exit 2
respuesta '{"hallazgos": [{"path": "src/a.txt", "linea": 1, "categoria": "bug", "severidad": "high", "texto": "otro defecto distinto"}]}'
"$ROMPELO" revisar --independiente >/dev/null 2>&1
[ "$(campo "$MAN" "[h['id'] for h in d['hallazgos']]")" = "['RI-2']" ] && ok "el hallazgo nuevo es RI-2: RI-1 ya está en el contrato" || bad "repite un id del contrato" "$(campo "$MAN" "[h['id'] for h in d['hallazgos']]")"
"$ROMPELO" revisar --revisado src/a.txt src/c.txt >/dev/null 2>&1
out="$("$ROMPELO" revisar --cerrar 2>&1)"
[ "$(campo .rompelo/task.json "[h['id'] for h in d['hallazgos']]")" = "['M1', 'RI-1', 'RI-2']" ] && ok "al cerrar, el hallazgo nuevo llega al contrato" || bad "el hallazgo nuevo se pierde al cerrar" "$out $(campo .rompelo/task.json "[h['id'] for h in d['hallazgos']]")"
campo .rompelo/task.json "[h['texto'] for h in d['hallazgos']]" | grep -q "otro defecto distinto" && ok "con su texto" || bad "falta el texto del hallazgo nuevo"

echo "== un repo bajo una carpeta que el revisor tiene negada: no puede mirar, y lo dice"
CASA="$T/casa"; R2="$CASA/Documents/repo"; mkdir -p "$R2/src"; cd "$R2" || exit 2
git init -q && git config user.email t@t && git config user.name t
echo a > src/a.txt && git add -A && git commit -qm base && echo a2 > src/a.txt
HOME="$CASA" "$ROMPELO" init --force --id RI2 --desc "repo bajo Documents" --check ok >/dev/null || exit 2
HOME="$CASA" "$ROMPELO" revisar >/dev/null || exit 2
rm -f "$T/argv"; respuesta '{"hallazgos": []}'
antes="$(shasum .rompelo/evidence/RI2/revision.json | cut -d' ' -f1)"
out="$(HOME="$CASA" "$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 2 ] && echo "$out" | grep -q "~/Documents" && ok "bajo ~/Documents: sale 2 y dice por qué" || bad "bajo una carpeta negada no sale 2" "$rc $out"
[ ! -e "$T/argv" ] && ok "no lanza un revisor que no podría leer el árbol" || bad "lanzó el revisor bajo una carpeta negada"
[ "$(shasum .rompelo/evidence/RI2/revision.json | cut -d' ' -f1)" = "$antes" ] && ok "el manifiesto no cambia" || bad "tocó el manifiesto"

echo "== lo que tiene negado leer tampoco le llega por el diff"
R4="$T/repo4"; mkdir -p "$R4/src" "$R4/config"; cd "$R4" || exit 2
git init -q && git config user.email t@t && git config user.name t
echo a > src/a.txt && echo CLAVE=uno > .env && echo OTRA=uno > config/.env.production
git add -A && git add -f .env config/.env.production && git commit -qm base   # -f: un gitignore global puede ignorar los .env.*
echo a2 > src/a.txt && echo CLAVE=secreto-de-prueba > .env && echo OTRA=secreto-de-prueba > config/.env.production
"$ROMPELO" init --force --id RI4 --desc "con un .env en el cambio" --check ok >/dev/null || exit 2
"$ROMPELO" revisar >/dev/null || exit 2
respuesta '{"hallazgos": []}'
rm -f "$T/diff"; "$ROMPELO" revisar --independiente >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && grep -q '^+a2$' "$T/diff" && ! grep -q 'secreto-de-prueba' "$T/diff" && ok "un \`.env\` con seguimiento que cambió no viaja en el diff (lo demás sí)" || bad "el diff lleva el contenido de un .env" "$rc · líneas con el secreto: $(grep -c secreto-de-prueba "$T/diff" 2>&1)"
grep -q 'sin diff' "$T/argv" && grep -q 'config/.env.production' "$T/argv" && ok "y el encargo dice cuáles van sin diff" || bad "el encargo no dice qué ficheros van sin diff"
echo a > src/a.txt   # ahora SOLO cambian los .env: sin rutas, \`git diff\` daría el diff entero
"$ROMPELO" revisar >/dev/null || exit 2
rm -f "$T/diff"; "$ROMPELO" revisar --independiente >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && [ -e "$T/diff" ] && ! grep -q 'secreto-de-prueba' "$T/diff" && ok "si solo cambian ficheros negados, el diff va vacío (no el diff entero)" || bad "con solo .env en el cambio, el diff lleva su contenido" "$rc · líneas con el secreto: $(grep -c secreto-de-prueba "$T/diff" 2>&1)"

echo "== lo que se marca o se apunta mientras el revisor mira no se pierde (tarda minutos)"
R3="$T/repo3"; mkdir -p "$R3/src"; cd "$R3" || exit 2
git init -q && git config user.email t@t && git config user.name t
echo a > src/a.txt && echo b > src/b.txt && git add -A && git commit -qm base && echo a2 > src/a.txt && echo b2 > src/b.txt
"$ROMPELO" init --force --id RI3 --desc "mientras mira" --check ok >/dev/null || exit 2
"$ROMPELO" revisar >/dev/null || exit 2
MAN3=".rompelo/evidence/RI3/revision.json"
export DOBLE_MIENTRAS="$T/mientras.sh"
cat > "$DOBLE_MIENTRAS" <<M
"$ROMPELO" revisar --revisado src/a.txt >/dev/null 2>&1
"$ROMPELO" revisar --hallazgo M2 --path src/b.txt --texto "apuntado mientras tanto" >/dev/null 2>&1
M
respuesta '{"hallazgos": [{"path": "src/a.txt", "linea": 1, "categoria": "bug", "severidad": "low", "texto": "visto por el revisor"}]}'
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
[ "$rc" = 0 ] && [ "$(campo "$MAN3" "sorted(h['id'] for h in d['hallazgos'])")" = "['M2', 'RI-1']" ] && ok "el hallazgo apuntado a mano mientras tanto sigue, junto al del revisor" || bad "se pierde lo apuntado mientras el revisor miraba" "$rc $(campo "$MAN3" "[h['id'] for h in d['hallazgos']]")"
[ "$(campo "$MAN3" "[x['estado'] for x in d['ficheros'] if x['path'] == 'src/a.txt']")" = "['revisado']" ] && ok "y el fichero marcado mientras tanto sigue marcado" || bad "se pierde la marca hecha mientras el revisor miraba" "$(campo "$MAN3" "d['ficheros']")"

echo "== si el manifiesto se cierra mientras el revisor mira, no se reabre"
cat > "$DOBLE_MIENTRAS" <<M
"$ROMPELO" revisar --revisado src/a.txt src/b.txt >/dev/null 2>&1
"$ROMPELO" revisar --cerrar >/dev/null 2>&1
M
respuesta '{"hallazgos": [{"path": "src/b.txt", "texto": "esto llega tarde"}]}'
out="$("$ROMPELO" revisar --independiente 2>&1)"; rc=$?
unset DOBLE_MIENTRAS
[ "$(campo "$MAN3" "(d.get('cerrada'), sorted(h['id'] for h in d['hallazgos']))")" = "(True, ['M2', 'RI-1'])" ] && ok "el manifiesto sigue cerrado y con lo que tenía al cerrar" || bad "un manifiesto cerrado vuelve a abrirse o cambia" "$(campo "$MAN3" "(d.get('cerrada'), [h['id'] for h in d['hallazgos']])")"
[ "$rc" = 2 ] && echo "$out" | grep -q "esto llega tarde" && ok "sale 2 y enseña lo que encontró, para que no se pierda" || bad "cierre a mitad: no sale 2 o se traga el hallazgo" "$rc $out"

cd / && rm -rf "$T"
resumen
