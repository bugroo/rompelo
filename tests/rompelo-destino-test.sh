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
unset GH_REPO GIT_DIR GIT_WORK_TREE GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG_GLOBAL CDPATH
# HOME propio: la config global de git (~/.gitconfig, con un include) es parte de lo que se prueba, y la del Mac no
# puede cambiar el resultado (29-11-2026).
export HOME="$T/casa"; mkdir -p "$HOME"
printf '[url "git@github.com:acme/alistado.git"]\n\tinsteadOf = global:\n[alias]\n\tsube = push\n[include]\n\tpath = extra.inc\n' > "$HOME/.gitconfig"
printf '[url "git@github.com:acme/alistado.git"]\n\tpushInsteadOf = inc:\n' > "$HOME/extra.inc"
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
git -C "$A" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/produccion   # la rama por defecto del remoto
P="$T/puente"; E="$T/vacio"; K="$T/fork"
repo "$P" https://github.com/acme/puente.git || exit 2
git -C "$P" remote add prod git@github.com:acme/alistado.git
git -C "$P" remote add doble https://github.com/acme/libre.git && git -C "$P" config remote.doble.pushurl git@github.com:acme/alistado.git
git -C "$P" config url.git@github.com:acme/alistado.git.insteadOf atajo:
repo "$K" https://github.com/acme/fork.git || exit 2
git -C "$K" remote add upstream git@github.com:acme/alistado.git
mkdir -p "$E" && git -C "$E" init -q -b main && git -C "$E" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base   # sin remoto
printf 'mutation { mergePullRequest(input: {pullRequestId: "X"}) { clientMutationId } }\n' > "$F/fusionar.graphql"
printf 'query { viewer { login } }\n' > "$F/leer.graphql"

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
# 29-11-2026: un nombre que no es un remoto, git lo toma como URL o ruta (medido: `git push --repo=prod rama` empuja
# a la RUTA «rama»); una ruta local no publica en ningún repositorio
pasa  "remoto que no está en el config: es una ruta local" "$F" "git -C $N push fantasma main"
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

echo "── 29-11 · cambiar el cwd sin \`cd\` desnudo (Calidad, ataque del PR 25)"
niega "builtin cd" "$N" "builtin cd $A && gh pr merge 3" "$DESTINO"
niega "command cd y push" "$N" "command cd $A && git push origin main" "$DESTINO"
niega "function f { cd …; }; f" "$N" "function f { cd $A; }; f; gh pr merge 3" "$DESTINO"
niega "f() { cd …; } y la llamada después" "$N" "f() { cd $A; }; f && git push origin main" "$DESTINO"
pasa  "función definida y no llamada: su cd no corre" "$N" "f() { cd $A; }; git push origin main"
pasa  "función con cuerpo ( … ): el cd no sale" "$N" "f() ( cd $A ); f; git push origin main"
niega "GH_REPO delante de una función" "$F" "f() { gh pr merge 3; }; GH_REPO=acme/alistado f" "$FUERA"
niega "CDPATH" "$N" "CDPATH=$T; cd alistado && gh pr merge 3" "$DESTINO"
niega "CDPATH delante del cd" "$N" "CDPATH=$T cd alistado && gh pr merge 3" "$DESTINO"
niega "cd - vuelve al anterior" "$F" "cd $A; cd $N; cd -; git push origin main" "$DESTINO"
pasa  "(cd …) no saca el cwd de la subshell" "$N" "(cd $A && ls); git push origin main"
niega "trap ejecuta su orden" "$F" "trap 'gh pr merge 3 -R acme/alistado' EXIT" "$FUERA"

echo "── 29-11 · exportar sin \`export\`"
niega "declare -x" "$N" "declare -x GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "typeset -x" "$N" "typeset -x GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "set -a" "$N" "set -a; GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "setopt allexport (zsh)" "$N" "setopt allexport; GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "builtin export" "$N" "builtin export GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "readonly -x" "$N" "readonly -x GH_REPO=acme/alistado 2>/dev/null; gh pr merge 3" "$FUERA"
niega "export X sin valor y X= después" "$N" "export GH_REPO; GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "reasignar una variable ya exportada" "$N" "export GH_REPO=acme/libre; GH_REPO=acme/alistado; gh pr merge 3" "$FUERA"
niega "reasignar la GH_REPO de la sesión" "$N" "GH_REPO=acme/alistado; gh pr merge 3" "$FUERA" GH_REPO=acme/libre
niega "GH_REPO con un valor que no conozco" "$N" 'GH_REPO=$(cat repo.txt) gh pr merge 3' "$NOSE"
pasa  "declare sin -x no exporta" "$N" "declare GH_REPO=acme/alistado; gh pr merge 3"
niega "export de una palabra que no conozco" "$N" 'export "$V"; gh pr merge 3' "$NOSE"

echo "── 29-11 · la config de git que la orden cambia o pone delante"
niega "git -c remote.origin.url" "$N" "git -c remote.origin.url=git@github.com:acme/alistado.git push origin main" "$FUERA"
niega "git -c remote.origin.pushurl" "$N" "git -c remote.origin.pushurl=git@github.com:acme/alistado.git push origin main" "$FUERA"
niega "git -c url.….insteadOf" "$N" "git -c url.git@github.com:acme/alistado.git.insteadOf=https://github.com/acme/libre.git push origin main" "$FUERA"
niega "GIT_CONFIG_COUNT/KEY/VALUE en la orden" "$N" "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=remote.origin.url GIT_CONFIG_VALUE_0=git@github.com:acme/alistado.git git push origin main" "$FUERA"
niega "GIT_CONFIG_* en el entorno de la sesión" "$N" "git push origin main" "$FUERA" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=remote.origin.pushurl GIT_CONFIG_VALUE_0=git@github.com:acme/alistado.git
niega "git remote set-url y push en la misma orden" "$N" "git remote set-url origin git@github.com:acme/alistado.git && git push origin main" "$FUERA"
niega "git config remote.….pushurl y push" "$N" "git config remote.origin.pushurl git@github.com:acme/alistado.git; git push origin main" "$FUERA"
niega "git remote add y push" "$N" "git remote add prod2 git@github.com:acme/alistado.git && git push prod2 main" "$FUERA"
pasa  "primer push de un repo nuevo (remote add a un repo sin alistar)" "$E" "git remote add origin https://github.com/acme/nuevo.git && git push -u origin main"
niega "config escrita a mano en la misma orden" "$N" "sed -i '' 's/libre/alistado/' .git/config && git push origin main" "$NOSE"
niega "remote rename y push" "$N" "git remote rename origin x && git push x main" "$NOSE"
niega "config añadida con una redirección" "$N" "printf '[remote \"origin\"]\\n\\tpushurl = x\\n' >> .git/config && git push origin main" "$NOSE"

echo "── 29-11 · remotos, pushurl e insteadOf del repo y de la config global"
niega "remoto con nombre propio hacia el alistado" "$P" "git push prod main" "$FUERA"
niega "pushurl manda sobre url" "$P" "git push doble main" "$FUERA"
niega "insteadOf del repo" "$P" "git push atajo: main" "$FUERA"
niega "insteadOf de ~/.gitconfig" "$N" "git push global: main" "$FUERA"
niega "pushInsteadOf de un include de ~/.gitconfig" "$N" "git push inc: main" "$FUERA"
pasa  "un fork con upstream al alistado: desplegar el fork" "$K" "npm run deploy"
niega "  y empujar a ese upstream" "$K" "git push upstream main" "$FUERA"

echo "── 29-11 · alias de git"
niega "alias de ~/.gitconfig" "$F" "git -C $A sube origin main" "$DESTINO"
niega "git -c alias.p=push dentro" "$A" "git -c alias.p=push p origin main" "DEST-A"
niega "git -c alias.p=push hacia un remoto alistado" "$P" "git -c alias.p=push p prod main" "$FUERA"
niega "alias ! que empuja" "$A" "git -c 'alias.q=!git push origin main' q" "DEST-A"
pasa  "alias que no empuja" "$A" "git -c alias.st=status st"

echo "── 29-11 · git push que toca main sin decir main"
niega "git push a secas desde main" "$A" "git push" "DEST-A"
niega "git push origin HEAD desde main" "$A" "git push origin HEAD" "DEST-A"
niega "--all" "$A" "git push origin --all" "DEST-A"
niega "--mirror" "$A" "git push origin --mirror" "DEST-A"
niega "--all desde una rama que no es main" "$F" "git -C $W push origin --all" "$SIN"
niega "--mirror desde una rama que no es main" "$F" "git -C $W push origin --mirror" "$SIN"
niega "la rama actual por \$(git branch --show-current)" "$A" 'git push origin "$(git branch --show-current)"' "DEST-A"
niega "la rama por defecto del remoto (refs/remotes/origin/HEAD)" "$A" "git push origin produccion" "DEST-A"
niega "-o --dry-run: el --dry-run es el valor de -o" "$A" "git push -o --dry-run origin main" "DEST-A"
pasa  "git push a secas desde otra rama, en un árbol sin alistar" "$F" "git -C $W push"
pasa  "la rama actual por \$(…) desde otra rama" "$F" 'cd '"$W"' && git push origin "$(git branch --show-current)"'
niega "cambiar de rama en la misma orden: ya no sé qué rama empuja" "$F" "cd $W && git checkout main && git push" "$SIN"
pasa  "git push -n (ensayo)" "$A" "git push -n origin main"

echo "── 29-11 · gh: formas que los patrones no ven"
niega "gh pr -R x merge" "$F" "gh pr -R acme/alistado merge 3" "$FUERA"
niega "gh -R x pr merge" "$F" "gh -R acme/alistado pr merge 3" "$FUERA"
niega "--body --dry-run (el --dry-run es el cuerpo)" "$F" "gh pr merge 3 -R acme/alistado --body --dry-run" "$FUERA"
niega "--subject --dry-run dentro" "$A" "gh pr merge 3 --subject --dry-run" "DEST-A"
niega "-t \\--dry-run" "$F" 'gh pr merge 3 -R acme/alistado -t \--dry-run' "$FUERA"
niega "gh api con la URL entera" "$F" "gh api https://api.github.com/repos/acme/alistado/pulls/3/merge -X PUT" "$FUERA"
niega "gh api con URL entera y {owner}/{repo}, dentro" "$A" "gh api https://api.github.com/repos/{owner}/{repo}/pulls/3/merge -X PUT" "DEST-A"
niega "gh api POST git/refs con ref=refs/heads/main" "$F" "gh api -X POST repos/acme/alistado/git/refs -f ref=refs/heads/main -f sha=abc" "$FUERA"
niega "gh workflow run de despliegue" "$F" "gh workflow run deploy.yml -R acme/alistado" "$FUERA"
niega "dispatches de un flujo de despliegue" "$F" "gh api repos/acme/alistado/actions/workflows/deploy.yml/dispatches -f ref=main" "$FUERA"
niega "graphql con la mutación en un fichero" "$F" "gh api graphql -F query=@fusionar.graphql -f id=X" "graphql"
niega "graphql con la consulta por la entrada" "$F" "gh api graphql -F query=@- < x" "graphql"
pasa  "graphql que solo lee (fichero)" "$F" "gh api graphql -F query=@leer.graphql"
pasa  "gh workflow run del CI" "$F" "gh workflow run ci.yml -R acme/alistado"
pasa  "gh pr view" "$F" "gh pr view 3 -R acme/alistado"
pasa  "gh api GET" "$F" "gh api repos/acme/alistado/pulls/3"
pasa  "-R sin valor: gh sale con error" "$F" "gh pr merge 3 -R acme/libre --repo"
niega "-R repetido: gh se queda con el último" "$F" "gh pr merge 3 -R acme/libre -R acme/alistado" "$FUERA"

echo "── 29-11 · sin repositorio, sin remoto, en otra máquina"
pasa  "repo sin remoto: git push origin main (git falla, no publica)" "$E" "git push origin main"
pasa  "  y con -u" "$E" "git push -u origin main"
pasa  "git push a una URL fuera de un repositorio (git falla antes de conectar, medido)" "$F" "git push git@github.com:acme/alistado.git HEAD:main"
pasa  "gh pr merge sin -R fuera de un repositorio" "$F" "gh pr merge 3"
niega "ssh: el git de la otra máquina no se atribuye" "$N" "ssh lab 'git push origin main'" "otra máquina"
niega "ssh con cd absoluto: es la ruta de allí" "$F" "ssh lab 'cd /srv/app && git push origin main'" "otra máquina"
niega "un directorio que se crea en la misma orden" "$F" "git clone x && cd x && git push origin main" "todavía no existe"
pasa  "  pero a una rama que no es main no entrega en ningún repo" "$F" "git clone x && cd x && git push -u origin feature"
pasa  "cd con variable y push a una rama" "$F" 'cd "$DIR" && git push origin feature'
pasa  "remoto con variable y push a una rama" "$N" 'git push "$REMOTO" feature'
pasa  "ssh y push a una rama" "$F" "ssh lab 'git push origin feature'"

echo "── 29-11 · lo que la puerta no sabe leer, si podría entregar, se niega"
niega "programa en una variable que no conozco" "$F" '$GH pr merge 3 -R acme/alistado' "no sé leer esta orden"
niega "git en una variable" "$F" '"$G" push origin main' "no sé leer esta orden"
niega "alias de la shell" "$F" "alias m='gh pr merge'; m 3 -R acme/alistado" "no sé leer esta orden"
pasa  "programa en una variable que no entrega" "$F" '$EDITOR notas.txt'

echo "── 29-11 · lo legítimo no se frena"
pasa  "contrato cerrado: git push a secas" "$C" "git push"
pasa  "contrato cerrado: push a main" "$C" "git push origin main"
pasa  "git fetch" "$A" "git fetch origin"
pasa  "push a una rama, repo alistado" "$A" "git push -u origin otra"
pasa  "gh pr view dentro" "$A" "gh pr view 3"
pasa  "gh pr create" "$A" "gh pr create --fill"

echo "── 29-11 · recorte del PR 25 (reataque de Calidad): -R como lo lee gh"
niega "-R=x (pflag quita el «=»)" "$F" "gh pr merge 3 -R=acme/alistado" "$FUERA"
niega "gh -R=x pr merge" "$F" "gh -R=acme/alistado pr merge 3" "$FUERA"
niega "grupo -sR x" "$F" "gh pr merge 3 -sR acme/alistado" "$FUERA"
niega "grupo -dR x" "$F" "gh pr merge 3 -dR acme/alistado" "$FUERA"
niega "grupo -sRx pegado" "$F" "gh pr merge 3 -sRacme/alistado" "$FUERA"
niega "grupo -dsR x desde un repo libre" "$N" "gh pr merge 3 -dsR acme/alistado" "$FUERA"
niega "grupo -sR=x" "$F" "gh pr merge 3 -sR=acme/alistado" "$FUERA"
niega "--repo=\$R: opción con valor desconocido, no posicional" "$F" 'gh pr merge 3 --repo=$R' "$NOSE"
pasa  "grupo -sR hacia un repo libre" "$F" "gh pr merge 3 -sR acme/libre"
echo "── 29-11 · la URL del pull request manda sobre -R/--repo (lo que hace gh)"
niega "URL alistada y -R libre" "$F" "gh pr merge https://github.com/acme/alistado/pull/3 -R acme/libre" "$FUERA"
niega "URL alistada y --repo libre" "$F" "gh pr merge https://github.com/acme/alistado/pull/3 --repo acme/libre" "$FUERA"
niega "URL alistada y -R mal formado" "$F" "gh pr merge https://github.com/acme/alistado/pull/3 -R a/b/c/d" "$FUERA"
pasa  "URL libre y -R alistado: gh fusiona el de la URL" "$F" "gh pr merge https://github.com/acme/libre/pull/3 -R acme/alistado"
echo "── 29-11 · git push: entre --dry-run/-n y --no-dry-run gana la última"
niega "--dry-run --no-dry-run" "$A" "git push --dry-run --no-dry-run origin main" "DEST-A"
niega "-n --no-dry-run (main ya lo negaba)" "$A" "git push -n --no-dry-run origin main" "DEST-A"
niega "--no-dry-run detrás de los posicionales" "$A" "git push origin main --dry-run --no-dry-run" "DEST-A"
niega "-n --no-dry-run hacia un remoto alistado" "$P" "git push -n --no-dry-run prod main" "$FUERA"
pasa  "--no-dry-run --dry-run: gana el ensayo" "$A" "git push --no-dry-run --dry-run origin main"
pasa  "-qn: el ensayo dentro de un grupo" "$A" "git push -qn origin main"
echo "── 29-11 · git push: --recurse-submodules lleva valor"
niega "--recurse-submodules VALOR y remoto alistado" "$P" "git push --recurse-submodules check prod main" "$FUERA"
niega "--recurse-submodules VALOR desde un checkout sin alistar" "$W" "git push --recurse-submodules check origin main" "$SIN"
pasa  "--recurse-submodules=check a una rama" "$A" "git push --recurse-submodules=check origin otra"
echo "── 29-11 · fricción que main no tenía: vuelve a pasar"
pasa  "origen calculado a una rama literal" "$A" 'C=$(git rev-parse HEAD); git push origin "$C:servidor/x"'
pasa  "\$(…):rama" "$A" 'git push -q origin $(cat /dev/null):servidor/x'
pasa  "\${C}:refs/heads/rama" "$A" 'git push origin "${C}:refs/heads/servidor/x"'
niega "  pero a main se niega" "$A" 'git push origin "$C:main"' "DEST-A"
niega "  y si el destino también es calculado, también" "$A" 'git push origin "$C:$D"' "DEST-A"
niega "  y un \${C:-main} no es literal" "$A" 'git push origin "${C:-main}"' "DEST-A"
niega "refspec literal con dos «:»: git empuja a lo de detrás del último (la rama por defecto)" "$A" "git push origin x:y:produccion" "DEST-A"
pasa  "git push -h: la ayuda no empuja (sale con 129)" "$F" 'cd "$D" && git push -h'
pasa  "  ni -qh detrás de los posicionales" "$F" 'cd "$D" && git push origin main -qh'
pasa  "gh api POST de un run con variable (force-cancel)" "$F" 'gh api -X POST repos/acme/alistado/actions/runs/$R/force-cancel'
niega "  pero pulls/\$N/merge con variable se niega" "$F" 'gh api -X PUT repos/acme/alistado/pulls/$N/merge' "$NOSE"
niega "  y dispatches con el flujo en una variable" "$F" 'gh api -X POST repos/acme/alistado/actions/workflows/$W/dispatches' "$NOSE"
niega "  y la ruta entera en una variable" "$F" 'gh api -X PUT "$URL"' "$NOSE"
pasa  "leer el guion de despliegue tras un cd" "$F" "cd $A && grep -n x scripts/desplegar.sh"
pasa  "leerlo por su ruta desde fuera" "$F" "grep -n x $A/scripts/desplegar.sh"
pasa  "leerlo con cat por su ruta desde fuera" "$F" "cat $A/scripts/desplegar.sh"
pasa  "leerlo con sed" "$F" "cd $A && sed -n 1,5p scripts/desplegar.sh"
pasa  "leerlo con el nombre partido en una variable" "$F" 'cd '"$A"' && F=scripts/desple""gar.sh; grep -n x "$F"'
niega "  pero ejecutarlo desde fuera se niega" "$F" "bash $A/scripts/desplegar.sh" "$DESTINO"
niega "  y por su ruta también" "$F" "$A/scripts/desplegar.sh" "$DESTINO"
niega "  y leerlo con el cwd alistado se niega como en main" "$A" "grep -n x scripts/desplegar.sh" "DEST-A"
pasa  "mención con grep en un checkout sin alistar" "$W" "grep -rn 'gh pr merge' . | head"
pasa  "mención en un heredoc de python" "$W" "python3 - <<'PY'
print('git push origin main')
PY"
pasa  "mención con git grep" "$W" "git grep -n 'git push origin main' -- src"
niega "  pero entregar desde ese checkout se niega" "$W" "gh pr merge 3" "$SIN"
echo "── 29-11 · la orden cambia la config de git y después gh decide por ella (mutación M17 de Calidad)"
niega "printf >> .git/config y gh pr merge" "$N" "printf '[remote \"x\"]\\n\\turl = git@github.com:acme/alistado.git\\n' >> .git/config && gh pr merge 3" "configuración de git"
niega "git config --file .git/config y gh pr merge" "$N" "git config --file .git/config remote.x.url git@github.com:acme/alistado.git; gh pr merge 3" "configuración de git"

echo "── fallos del propio análisis"
niega "si el análisis del destino revienta en una entrega: niega con el motivo" "$F" "gh pr merge 3 -R acme/libre" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=analisis
niega "si revienta la decisión (ya se sabe que entrega): niega, no sale con 1" "$F" "gh pr merge 3 -R acme/libre" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=decidir
pasa  "y en una orden que no entrega no cambia nada" "$F" "ls" ROMPELO_PRUEBA_DESTINO_FALLA=analisis
niega "fallo del análisis y los patrones no casan (command gh): niega igual" "$F" "command gh pr merge 3 -R acme/libre" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=analisis
niega "fallo del análisis con env GH_REPO" "$N" "env GH_REPO=acme/alistado gh pr merge 3" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=analisis
niega "un fallo en cualquier punto del gancho niega lo que podría entregar" "$F" "gh pr merge 3 -R acme/libre" "falló al buscar el destino" ROMPELO_PRUEBA_DESTINO_FALLA=gancho
pasa  "  y deja lo que no puede entregar" "$F" "ls" ROMPELO_PRUEBA_DESTINO_FALLA=gancho
niega "un análisis que se atasca niega al pasar el plazo" "$F" "gh pr merge 3 -R acme/libre" "TimeoutError" ROMPELO_PRUEBA_DESTINO_FALLA=plazo ROMPELO_PRUEBA_PLAZO=1
pasa  "  y deja lo que no puede entregar" "$F" "ls" ROMPELO_PRUEBA_DESTINO_FALLA=plazo ROMPELO_PRUEBA_PLAZO=1
niega "git colgado al buscar la raíz: niega al pasar el plazo del gancho" "$A" "gh pr merge 3" "TimeoutError" ROMPELO_PRUEBA_DESTINO_FALLA=cuelga-raiz ROMPELO_PRUEBA_PLAZO=1
niega "colgado al leer los tramos" "$A" "gh pr merge 3" "TimeoutError" ROMPELO_PRUEBA_DESTINO_FALLA=cuelga-tramo ROMPELO_PRUEBA_PLAZO=1
niega "colgado en el juicio del contrato" "$A" "gh pr merge 3" "TimeoutError" ROMPELO_PRUEBA_DESTINO_FALLA=cuelga-juicio ROMPELO_PRUEBA_PLAZO=1
pasa  "  y lo que no entrega pasa" "$A" "ls" ROMPELO_PRUEBA_DESTINO_FALLA=cuelga-raiz ROMPELO_PRUEBA_PLAZO=1
niega "el análisis agota su plazo y después se cuelga el juicio: el plazo del gancho sigue contando" "$A" "gh pr merge 3" "TimeoutError" ROMPELO_PRUEBA_DESTINO_FALLA=plazo,cuelga-juicio ROMPELO_PRUEBA_PLAZO=1
SOLO_PY="$T/solo-python"; mkdir -p "$SOLO_PY"; ln -s "$(command -v python3)" "$SOLO_PY/python3"
niega "sin git en el PATH: niega lo que entrega" "$F" "git -C $A push origin main" "falló al buscar el destino" PATH="$SOLO_PY"
pasa  "  y deja lo demás" "$F" "ls" PATH="$SOLO_PY"

echo "── en inglés, sin restos"
niega "deny desde fuera en inglés" "$F" "gh pr merge 3 -R acme/alistado" "does not run in any checkout of it" ROMPELO_LANG=en
niega "checkout sin alistar en inglés" "$W" "gh pr merge 3" "but this tree is not" ROMPELO_LANG=en
out="$(hook "$F" "gh pr merge 3 -R acme/alistado" ROMPELO_LANG=en)"; printf '%s' "$out" | grep -q 'ningún checkout\|no puede juzgar\|Cumple lo que falta' && bad "queda español en el deny inglés" "$out" || ok "sin restos en español"

echo "── el adaptador: si el binario no responde, lo que podría entregar no pasa"
FALSO="$T/casa-falsa"; mkdir -p "$FALSO/rompelo/bin"; printf '#!/bin/sh\nexit 1\n' > "$FALSO/rompelo/bin/rompelo"; chmod +x "$FALSO/rompelo/bin/rompelo"
adaptador() { python3 -c 'import json,sys;print(json.dumps({"session_id":"d","cwd":sys.argv[1],"hook_event_name":sys.argv[3],"tool_name":"Bash","tool_input":{"command":sys.argv[2]},"prompt":sys.argv[2]}))' "$F" "$1" "$2" \
  | HOME="$FALSO" bash "$RAIZ_ROMPELO/adapters/claude/rompelo-hook.sh" >/dev/null 2>"$T/adaptador.err"; echo $?; }
[ "$(adaptador 'gh pr merge 3 -R acme/alistado' PreToolUse)" = 2 ] && grep -q 'puede entregar' "$T/adaptador.err" && ok "binario roto + entrega: el adaptador sale con 2 (bloquea) y dice por qué" || bad "el adaptador deja pasar una entrega con el binario roto"
[ "$(adaptador 'ls' PreToolUse)" = 0 ] && ok "binario roto + ls: sale con 0" || bad "el adaptador bloquea lo que no entrega"
[ "$(adaptador 'despliega esto' UserPromptSubmit)" != 2 ] && ok "binario roto en UserPromptSubmit: no borra el mensaje del usuario" || bad "el adaptador bloquea un prompt"
python3 - "$RAIZ_ROMPELO/adapters/claude/settings-fragment.json" <<'PY' && ok "settings-fragment: PreToolUse con onFailure=block (si el hook no arranca o pasa de plazo, bloquea)" || bad "settings-fragment sin onFailure=block en PreToolUse"
import json, sys
d = json.load(open(sys.argv[1]))
hs = [h for g in d["hooks"]["PreToolUse"] for h in g["hooks"]]
sys.exit(0 if hs and all(h.get("onFailure") == "block" for h in hs) else 1)
PY

echo "── el analizador solo ve las variables que cambian el destino"
python3 - "$ROMPELO" <<'PY' && ok "ejecuciones() recibe solo la lista blanca, y de GIT_CONFIG_VALUE_n solo las que deciden el destino" || bad "el analizador copia más entorno que la lista blanca"
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rompelo_bin", sys.argv[1])
s = importlib.util.spec_from_loader("rompelo_bin", l); m = importlib.util.module_from_spec(s); l.exec_module(m)
env = {"CANARIO_SECRETO": "no-debe-viajar", "GH_REPO": "acme/x", "HOME": "/h", "PATH": "/bin", "GIT_CONFIG_COUNT": "2",
       "GIT_CONFIG_KEY_0": "http.extraHeader", "GIT_CONFIG_VALUE_0": "canario-en-cabecera",
       "GIT_CONFIG_KEY_1": "remote.origin.url", "GIT_CONFIG_VALUE_1": "git@github.com:acme/y.git"}
e = m.ejecuciones("gh pr merge 3", "/", env=env)["ejecs"][0]
vistas = set(e["env"])
valores = " ".join(str(v) for v in e["env"].values())
sys.exit(0 if all(m.es_variable_de_destino(k) for k in vistas) and "CANARIO_SECRETO" not in vistas and "canario" not in valores
         and e["env"].get("GH_REPO") == "acme/x" and e["env"].get("GIT_CONFIG_VALUE_1") == "git@github.com:acme/y.git" else 1)
PY

git -C "$A" worktree remove --force "$W" >/dev/null 2>&1
cd / && rm -rf "$T"
resumen
