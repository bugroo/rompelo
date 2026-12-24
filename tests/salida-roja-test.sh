#!/bin/bash
# La cola de la salida de un check ROJO queda en un fichero local (state/salidas, modo 600), fuera del repo y de la
# evidencia; un check verde no deja nada; la evidencia sigue sin llevar la salida; y lo impreso no la enseña.
# La marca se compone al ejecutar (printf): `rompelo check` imprime el argv, y así la marca entera solo sale por la salida.
# Exit 0 = todo OK · 1 = hay fallos · 2 = no se pudo ejecutar.
. "$(dirname "$0")/lib.sh"
[ -x "$ROMPELO" ] || { echo "no existe $ROMPELO"; exit 2; }
T="$(mktemp -d)"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
export ROMPELO_HOME="$T/home"; mkdir -p "$ROMPELO_HOME/checks" "$ROMPELO_HOME/config"
cat > "$ROMPELO_HOME/checks/registry.json" <<'J'
{"ko": {"argv": ["bash", "-c", "echo linea-uno; printf 'MARCA-%s prueba-tal\\n' DE-LA-SALIDA; exit 1"]},
 "ok": {"argv": ["bash", "-c", "printf 'MARCA-%s\\n' DEL-VERDE"]}}
J
R="$T/repo"; mkdir -p "$R"; cd "$R" || exit 2
git init -q && git config user.email t@t && git config user.name t
echo a > a.txt && git add -A && git commit -qm base && echo b > a.txt
"$ROMPELO" init --force --id SR --check ko --check ok >/dev/null || exit 2

out="$("$ROMPELO" check 2>&1)"
f="$(find "$ROMPELO_HOME/state/salidas" -type f -name 'ko.log' 2>/dev/null | head -1)"
[ -n "$f" ] && ok "el check rojo deja su salida en state/salidas" || bad "no hay fichero de salida del check rojo" "$out"
[ -n "$f" ] && grep -q 'MARCA-DE-LA-SALIDA prueba-tal' "$f" && ok "el fichero lleva la cola de la salida" || bad "el fichero no lleva la salida"
# El modo, por python: `stat -f` es el formato en macOS y «el sistema de ficheros» en Linux, donde imprimía de más y
# la comparación fallaba siempre (habría salido en rojo en el CI, que corre en Linux).
[ -n "$f" ] && [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$f")" = "0o600" ] && ok "modo 600" || bad "el fichero no es 600"
case "$f" in "$R"/*) bad "el fichero está DENTRO del repo";; *) ok "el fichero está fuera del repo";; esac
echo "$out" | grep -q "la cola de su salida queda en" && ok "check dice dónde queda" || bad "check no dice dónde queda la salida" "$out"
echo "$out" | grep -q 'MARCA-DE-LA-SALIDA' && bad "check IMPRIME la salida del comando (puede llevar un secreto)" "$out" || ok "check no imprime la salida"
[ -z "$(find "$ROMPELO_HOME/state/salidas" -type f -name 'ok.log' 2>/dev/null)" ] && ok "el check verde no deja nada" || bad "el check verde dejó un fichero"
grep -rq 'MARCA-DE-LA-SALIDA\|MARCA-DEL-VERDE' .rompelo/ 2>/dev/null && bad "la evidencia del repo lleva la salida" || ok "la evidencia sigue sin llevar la salida"
[ "$(git status --porcelain | grep -c 'salidas')" = "0" ] && ok "git no ve el fichero" || bad "el fichero aparece en git status"

cd / && rm -rf "$T"
resumen
