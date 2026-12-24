# Disparo, obliga, afecta y revisar · el diff dicta el contrato y la puerta salta al entregar

Cuatro cambios del 16-09-2026, todos con su batería vista en rojo y su control positivo. Nacen de dos
quejas reales: la puerta saltaba al final de **cada turno** mientras se trabajaba (fricción: escape,
teclear, esperar), y el contrato lo escribía el propio agente (`--scope`, `--check`, `--junta`), así que
una obligación que no declaraba no existía. Ideas tomadas de alibaba/open-code-review (reglas por
ruta deterministas, cobertura obligatoria por fichero, filtro que no descarta de memoria) y de la
literatura de 2026 sobre «done» falso (un juez LLM no distingue un cierre falso de uno real, AUROC ≈ 0,65;
la señal tiene que ser un hecho, no una frase).

## 1. Disparo: cuándo juzga la puerta

`config/disparo.json` (`defecto`, `entrega`, `cierre`, `por_repo`), `config/disparo.local.json` (sin
versionar, pisa clave a clave) y el campo `disparo` del contrato (`rompelo init --disparo`), que manda.

| Modo | PreToolUse (Bash) | UserPromptSubmit | Stop |
|---|---|---|---|
| `entrega` (defecto) | deniega los comandos que **publican** (`gh pr merge`, `git push` a main/master, `wrangler deploy`, `scripts/desplegar`, deploy…) si el contrato no está cumplido; lo demás pasa sin mirar nada. Hasta el 28-10-2026 también commit, push a una rama y `gh pr create`: José («utiliza rompelo solamente a la hora de desplegar, no cada vez que haces una tarea») los sacó de la lista | si el prompt del usuario pide desplegar o publicar («despliega», «a producción», «ship it», «release»…), declara el cierre y le dice al agente qué falta antes de que empiece | juzga **solo** con el cierre declarado (marca en `state/marcas/cerrando-<repo>`), o si `rompelo close` falló; con todo cumplido retira la marca y calla |
| `turno` | igual | igual | juzga al final de cada turno (comportamiento hasta el 16-09-2026) |

- El deny de PreToolUse no cuenta para el tope de 3 bloqueos: denegar un commit no atrapa al agente en un
  bucle, solo le impide guardar sin evidencia. Trae la misma lista de motivos y la línea `Siguiente:`.
- `rompelo close` en rojo declara el cierre (el agente intentó terminar: desde ahí Stop juzga hasta que cierre
  de verdad). `rompelo close` en verde y `rompelo init --force` retiran la marca. Una marca de más de un día
  es de otra jornada y se ignora.
- La marca solo vale si es de hoy, de **esta** tarea y el contrato está **abierto**. Una marca a nombre de otra tarea
  (init --force desde otra sesión, `git checkout` de `task.json`) o sobre un contrato `cerrada` se retira en silencio:
  lo cerrado ya se entregó y lo que cambie después lo frena el deny al entregar. Por lo mismo, el prompt de cierre
  sobre un contrato cerrado no declara nada: dice que está cerrada, qué falta y que el camino es un contrato nuevo (o
  repetir `check` y `close` si el cambio es de esa tarea). Incidente 17-09-2026: una marca de una prueba en otra sesión
  bloqueó cada turno de una sesión distinta sobre un contrato ajeno y cerrado en otro árbol.
- Con la config ilegible o un `disparo` inválido la puerta no adivina: PreToolUse deniega la entrega y Stop
  bloquea (fail-closed) diciendo qué arreglar.
- El comando se juzga **por tramos** (partido por `&&`, `||`, `;`, `|`, salto de línea, paréntesis y comillas),
  no por el texto entero (17-09-2026). Así `git push --dry-run && git push` entrega (el `--dry-run` solo exime a su
  tramo) y `bash -c 'git commit …'` o `eval "git push"` también (hasta entonces pasaban: el patrón exigía un
  separador de shell delante). Los patrones siguen siendo expresiones regulares (sin mayúsculas), ahora sobre
  cada tramo; `git -C dir commit` casa igual.
- **Texto citado (23-12-2026).** Hasta ese día, si la entrega solo aparecía citada (un `grep 'gh pr merge'`, un
  `sed -n '1,40p' scripts/desplegar.sh`, un heredoc con el relevo) la puerta denegaba igual. Medido sobre 30 días de
  uso (839 transcripciones): 48 de 75 denegaciones (64 %) eran citas. Ahora la puerta deja de mirar **solo cuando
  entiende la orden entera, y solo entiende una cosa: una orden que lee**. Cada frase (hasta `;`, `&&`, `||`, `&` o
  salto de línea) tiene que ser, tramo a tramo de su tubería, una de dos cosas:
  - un **lector** que no ejecuta lo que recibe: `grep`, `cat`, `head`, `sort`, `echo`, `find` sin `-exec`, `sed -n
    '…p'` o `sed 's/a/b/'` (sin `-i`, `-e`, ni las banderas `e` y `w`), `rg` sin `--pre`, `git log|show|diff|grep|fetch…`
    (sin `-O`, tampoco agrupada como `-nO…`, ni `--upload-pack`, ni un remoto `ayudante::`), `gh pr
    view|list|checks|diff`, `gh api` sin método ni campos (tampoco pegados: `-iXPOST`), `rompelo
    afirmar|revisar|hallazgo`;
  - un **`gh` que no solo lee** (`gh pr merge`, `gh pr comment`, una extensión). Su frase SÍ se mira, con sus heredocs.
  Y **ningún tramo puede escribir en un fichero**: una redirección que no vaya a `/dev/null` ni a otro descriptor,
  `sort -o`, `git … --output`, `find -fprintf`, `uniq entrada salida`.
  En cuanto aparece **cualquier otra cosa** se mira la orden ENTERA como antes, comillas incluidas:
  - un programa que no está en esas listas (`bash`, `ssh`, `make`, `./x.sh`, `xargs`, `awk`, `tee`, `cp`, `curl`,
    `mkdir`, `touch`, `chmod`, `[`, `test`, `printf`), un intérprete (`python3`, `node`), una palabra de shell (`{`,
    `if`, `for`, `exec`), un paréntesis suelto, un programa con ruta que no es del sistema (`./grep`,
    `/usr/bin/../../tmp/cat`);
  - una **asignación** (`X=…`, también `n=$(grep -c … f)`), o una variable de entorno delante de un lector
    (`GIT_EXTERNAL_DIFF=… git diff`);
  - una sustitución que no es de solo lectura: `$(…)` con algo que no es un lector, o con otra expansión, un
    paréntesis, un salto de línea o un `#` dentro; comillas invertidas; `<(…)`. O una **expansión que no sea
    `$NOMBRE`, `${NOMBRE}`, una posicional o una especial** (`$1`, `$@`, `$?`): `${X:-…}`, `${X:1}`, `${a[i]}`,
    `${X@P}`, `$[…]`, `$'…'` y, en zsh, `$=X`, `$~X`, `${(e)X}` o una sencilla con un índice detrás (`$X[…]`,
    `$#X[…]`);
  - un `<<` que no es un heredoc limpio, o un heredoc sin comillas en el delimitador con una sustitución, con una de
    esas expansiones o con una línea acabada en `\`.
  Así, lo que un lector imprime o guarda no puede acabar en algo que lo ejecute sin que se mire: `{ echo '…'; } |
  ssh host bash`, `echo '…' > x.sh; bash x.sh`, `X='…'; $X`, `printf '[core]…' >> .git/config; git status`, un `grep`
  escrito delante en el `PATH`.
  Una cosa más hace que una orden de lectores **tampoco se entienda**: algo que el shell **expande** dentro de un
  lector que lo es **según sus argumentos** (`rg sed sort find git gh rompelo`): una variable, una sustitución,
  unas llaves con coma o con `..`, o un comodín. La opción que lo vuelve ejecutor puede salir de ahí (`git fetch
  $OPT="$X"`, `find . {-exec,sh,-c,'…',\;}`, `find . -e* …` con un fichero que se llame `-exec`). En `grep "$P"
  docs/*.md` o `cat "$F"` no importa: no ejecutan nada. `@{u}` y `HEAD^{tree}` no se expanden y se entienden.
  **Por qué no se entienden las asignaciones ni las expansiones que calculan.** bash evalúa como aritmética el
  desplazamiento de `${S:…}`, un índice, `$[…]`, el nombre que recibe `test -v` o `printf -v` y el valor que se
  asigna a `OPTIND` (en bash 5, también a `RANDOM`); y si lo evaluado lleva `a[$(orden)]`, ejecuta la orden. Con
  asignaciones, ese valor se arma por piezas en una orden que solo tiene lectores (`A='a[$'; B='(gh pr merge 5)]';
  E="$A$B"; echo "${S:$E}"`), sin que `$(` aparezca escrito en ninguna parte. Sin ellas queda `$_` (el último
  argumento de la orden anterior), que arma lo mismo: por eso tampoco se entiende ninguna expansión que calcule, ni
  `test`: en bash ≥ 4.3 `test -v 'a[$''(orden)]'` ejecuta la orden aunque el índice venga entre comillas simples y
  sin un `$(` escrito de una pieza.
  **zsh calcula más que bash.** Evalúa como aritmética el argumento de un formato numérico de `printf` (`%d`, `%x`,
  `%f`, un ancho con `*`) y el índice que sigue a una expansión sencilla (`$HOME[…]`, `$@[…]`, `$#HOME[…]`); y al
  calcular el índice de un parámetro que EXISTE ejecuta la sustitución que lleve, aunque venga entre comillas
  simples: `printf '%d' 'path[$(orden)]'` y `echo $HOME['$(orden)']` ejecutan la orden (con un nombre sin definir,
  no: por eso la primera medida no lo vio). También ejecutan `printf -v` y `${(e)X}`. Por eso `printf` no se
  entiende con ningún formato, ni una expansión sencilla con un `[` detrás. Los demás lectores que el shell trae
  dentro (`echo`, `cd`, `pwd`, `true`, `:`, `which`) no evalúan lo que reciben (medido).
  Todo comprobado ejecutándolo en bash 3.2, bash 5.2, bash 5.3 y zsh 5.9, con un fichero como marca (un mensaje de
  error que repite el argumento no lo crea).
  La orden se lee como la lee el shell: una barra y un salto de línea desaparecen (`-ex\<salto>ec` es `-exec`), un
  carácter escapado es texto (tras `a\ ` un `#` no empieza un comentario, y `\>&` no es una redirección), y un
  heredoc se cierra con su delimitador y nada más (un espacio detrás, o un tabulador delante sin `<<-`, y el cuerpo
  sigue). Un `#` empieza un comentario donde empieza una palabra, mirando lo que QUEDA delante: `x \<salto># …` es
  `x # …`, un comentario. Y dentro de una `$(…)` las comillas empiezan de cero, aunque ella vaya entre comillas
  dobles (`"$(echo "'")"` es una palabra): por eso la sustitución se lee aparte, y solo se entiende la de una línea
  sin comentarios, donde una comilla es siempre una comilla.
  Es una lista de lo que se ENTIENDE, no de lo que es peligroso, y salió en siete vueltas el mismo día; lo que cada
  una entendía de más se midió sobre el mes antes de quitarlo:
  1. enumeraba lo peligroso (un lector que escribe, un ejecutor en la misma orden): el revisor independiente,
     corrido sobre ese cambio, le encontró siete entregas que se escapaban;
  2. entendía también `python3 -c`, `node -e` y las órdenes que escriben: hacía falta saber qué código no lanza nada
     y qué programa carga lo que otro escribió, y el revisor volvió a encontrarle escapes (el código por una tubería,
     un `#` tras un espacio escapado). Libraba 12 órdenes más (77 frente a 65);
  3. lectores, asignaciones y `gh`: releída, dejaba pasar formas de zsh (`$=X` parte el valor en palabras), opciones
     cortas agrupadas (`git grep -nO<orden>`, `gh api -iXPOST`) y un `touch -- -exec` recogido después por un comodín
     (`mkdir`, `touch`, `mktemp` y `chmod` dejaron de contar como lectores);
  4. seguía entendiendo las asignaciones y cualquier expansión: lo de arriba. Entender las asignaciones libraba 2
     órdenes más (65 frente a 63);
  5. sin asignaciones. Dos reglas que con la quinta ya no se podían ver fallar (las comillas `$'…'` y el `#` dentro
     de `${…}`) se quitaron: las cubre la de las expansiones. Releída y pasada otra vez por el revisor, tenía dos
     clases de escape: `test -v` evalúa lo que recibe aunque venga entre comillas simples, y el lector de shell de la
     puerta no leía como el shell una sustitución con comillas dentro, un heredoc o un comentario dentro de ella, ni
     un comentario tras una continuación de línea (la orden se partía por donde no era);
  6. `test` fuera (no libraba ninguna orden) y cada `$(…)` leída con sus propias comillas. Cada escape
     encontrado es un caso de la batería. Como estos fallos salían de leer el shell «a mano», la sexta se contrastó
     además con los shells de verdad: órdenes generadas con las piezas que confunden a un lector (comillas, barras,
     comentarios, heredocs, sustituciones), las que la puerta anterior deniega y esta deja pasar, EJECUTADAS en zsh
     5.9, bash 3.2 y bash 5.3 en un cajón con un `gh` falso que apunta si lo llaman con `pr merge`. El revisor,
     corrido otra vez, encontró lo que ni la relectura ni ese contraste veían: zsh calcula donde bash no;
  7. la de ahora: `printf` fuera y una expansión sencilla con índice, tampoco. Entender `printf` no libraba ninguna
     orden del mes (las mismas 66 con él y sin él). El contraste con los shells genera ya esas formas: de 28.819
     órdenes que la puerta anterior deniega y esta deja pasar, ninguna llama al `gh` falso; sobre la sexta vuelta
     encuentra 416, todas en zsh, y sobre la versión de antes de la sexta, 5 en 9.965. Ese contraste encontró además
     `\gh pr merge 5` tras un comentario: la puerta decidía que el tramo era un `gh` con las comillas quitadas y
     buscaba la entrega en el texto escrito, donde `\gh` no casa (ver «Comillas en la orden», abajo).
  Reproducido sobre las 128.599 órdenes distintas de esas transcripciones: de las 458 que la puerta juzgaba, 66 dejan
  de juzgarse (64 citas y 2 `rompelo init` con un guion en `--scope`) y **0 entregas de verdad dejan de verse**. Otras
  8 que no se juzgaban pasan a juzgarse, y ninguna es una entrega de verdad: 3 se ejecutaron y casan con un patrón
  (un `git -C "<ruta>" push origin main` de prueba sobre un repo temporal y, dos veces, un guion de solo lectura
  cuyo nombre casa con `…deploy`, con una variable delante) y 5 son citas dentro de órdenes que ya se miraban enteras
  (un fichero escrito con un heredoc y cuatro heredocs de `python3`), donde ahora se reconocen más formas de escribir
  la entrega. De las 48 citas denegadas en su día, 21 ya no se denegarían. Las 27 que quedan van en órdenes que
  escriben (un heredoc a un fichero) o con algo que la puerta no entiende (un heredoc de python, `bash -c`, `ssh`, un
  bucle): ahí la búsqueda sigue yendo aparte, o el texto se escribe con la herramienta de escribir ficheros. Dos
  baterías:
  `tests/puerta-citas-test.py` (352 órdenes, 697 casos por el gancho real) y `tests/puerta-citas-mutaciones.py` (105
  mutaciones, una por regla; el arnés de la reproducción y el del contraste con los shells no viven en este repo).
  Lo que la puerta no ve, ni antes ni ahora: un guion escrito con otra herramienta y lanzado en otra orden por su
  nombre, y una entrega escrita de forma que el patrón no la reconoce (`gh $(echo pr) merge`, `G=gh; $G pr merge`, un
  alias de git o de gh, un texto codificado). Medido con el mismo contraste sin la puerta anterior de referencia («si
  un shell ejecuta la entrega, la puerta la deniega»): de 15.911 órdenes que la puerta deja pasar, 3 la ejecutan, las
  tres solo en bash ≥ 5.2 y por lo mismo: un heredoc dentro de una `$(…)` con una línea que empieza por el delimitador
  y lleva un `)` (bash corta ahí el heredoc y ejecuta el resto de la línea). La puerta anterior tampoco las denegaba.
  La puerta frena a quien entrega sin haber cerrado, no a quien se propone rodearla.
- **Lo que va delante de la orden (23-12-2026).** Los patrones exigen la orden al principio del tramo, así que
  `for n in 1 2; do gh pr merge $n; done`, `CI=1 gh pr merge 5`, `time bash scripts/deploy.sh` o
  `/opt/homebrew/bin/gh pr merge 5` PASABAN sin mirar. Ahora cada tramo se prueba también sin lo que puede llevar
  delante: palabra de shell (`do`, `then`, `else`, `if`, `while`, `!`, `{`), `time|command|exec|nohup|rtk`, variables
  (`VAR=x`), `env`, `sudo`, `nice|timeout|xargs` con sus opciones, y la ruta del programa. En los 30 días medidos
  ninguna entrega con los patrones vigentes pasó por ahí (con los de antes del 28-10, 70 commits y pushes sí).
- **Comillas en la orden (23-12-2026).** Los patrones miran el texto escrito, y el shell quita las comillas y las
  barras antes de lanzar nada: `git -C "$D/r" push origin main` (las comillas de la ruta partían el tramo; en el mes
  medido, una orden real, de prueba), `'git' push origin main`, `\gh pr merge 5`, `gh 'pr' merge 5` y
  `'/opt/homebrew/bin/gh' pr merge 5` PASABAN. Ahora cada tramo se mira también como lo recibe el programa (sus
  palabras con las comillas y las barras quitadas; una palabra con espacios sigue siendo una), se entienda la orden
  o se mire entera. Un argumento citado sigue siendo un argumento: `echo 'gh' pr merge 5 > notas.txt` no entrega
  nada (la orden es `echo`). Y en una orden que no se puede leer (un heredoc sin cerrar, unas comillas sin pareja)
  toda comilla invertida cuenta como viva: no se sabe qué es comilla y qué es cuerpo de un heredoc.
- Sigue sin verse, y no se arregla con expresiones regulares: una entrega con la orden calculada (`$(which gh) pr
  merge`), una lista de argumentos en un lenguaje (`subprocess.run(['gh','pr','merge'])`), un guion escrito con otra
  herramienta y lanzado después por su nombre, y **cualquier guion de entrega que los patrones no nombren**: la
  puerta solo conoce lo que `entrega` lista (ver `por_repo` en `config/disparo.json`).
- Un comando compuesto (`pnpm test && git add -A && git commit`) se deniega **entero**: la puerta no deja pasar
  la mitad, y el motivo dice qué tramo entrega y que la preparación vaya en un comando aparte.
- Hooks: `adapters/claude/settings-fragment.json` (PreToolUse con matcher `Bash`, UserPromptSubmit, Stop,
  PostToolUse, PostToolUseFailure) y `adapters/codex/hooks.json` (PreToolUse, UserPromptSubmit, Stop,
  PostToolUse). Los dos clientes aceptan el mismo JSON de respuesta
  (`hookSpecificOutput.permissionDecision: deny` / `additionalContext`; docs oficiales leídas el 16-09-2026).
  `rompelo doctor` avisa si faltan PreToolUse o UserPromptSubmit.

Y el observador (PostToolUse) tampoco interrumpe mientras se trabaja: con `"aviso": "nota"` (defecto desde el
29-10-2026, `config/observacion.json`) deja como mucho una nota de una línea que no obliga a nada, y lo que vio aparece
en los motivos de la puerta al desplegar (`entrega` = ni nota). Antes de producción, rompelo no se mete en medio de nada.

Lo que NO hace: leer el último mensaje del agente para adivinar si «dijo hecho». Claude Code lo da
(`last_assistant_message`), pero esa señal es exactamente la que un cierre falso imita mejor. La señal es
el comando que entrega o la frase del usuario.

## 2. Obliga: las rutas cambiadas añaden obligaciones

`config/obliga.json` (versionado; las reglas del propio rompelo), `config/obliga.local.json` (sin versionar,
esta máquina), `.rompelo/obliga.json` del repo (versionado: CI lo ve). Formato:

```json
{"reglas": {"functions/api/**": {"junta": true},
            "*.sh": {"checks": ["claveon.shellcheck"]},
            "src/**": {"checks": ["claveon.typecheck", "claveon.test"], "prueba": true}},
 "por_repo": {"/ruta/real/del/repo": {"reglas": {…}}}}
```

Si alguna ruta cambiada casa con un glob, sus `checks` entran en el contrato efectivo (`rompelo check` los
ejecuta, Stop/PreToolUse los exigen, `close` los deja en `obligaciones_efectivas`, CI los repite), `junta`
exige cruce real y `prueba` exige un test cambiado en el diff. El contrato escrito no cambia; el motivo dice
de dónde viene: ``(obliga: *.sh) check `claveon.shellcheck` sin ejecutar``. Un check obligado que no está en
el registro bloquea sin ejecutar nada; un `obliga.json` corrupto o malformado bloquea.

### Qué cuenta como prueba (16-11-2026)

`prueba` (y `--prueba` en `init`, y la regresión de un hallazgo `confirmado`) busca un fichero cambiado que case con
`tests/**`, `test/**`, `**/*.test.*`, `**/*.spec.*`, `**/*_test.*` o `**/test_*.py`. Si las pruebas de un repo viven
en otro sitio, el repo lo declara en `.rompelo/pruebas.json` (versionado: CI lo ve), y se SUMA a lo de siempre:

```json
{"pruebas_glob": ["scripts/qa/ui/*-e2e.mjs"]}
```

`pruebas_glob` escrito en el contrato sigue sustituyendo a todo. Un `pruebas.json` corrupto o malformado bloquea.
Borrar una prueba no cuenta como cubrir.

## 3. Afecta: un check solo aplica y solo caduca por sus rutas

En el registro, por check: `"afecta": ["*.sh", "scripts/**"]`. Si ninguna ruta cambiada casa, el check **no
aplica**: ni se exige ni se ejecuta (`rompelo check` lo dice, `verify --ci` lo marca `N/A`). Si aplica, su
huella solo mira esas rutas: editar un `.ts` no caduca la evidencia del check de shell. `no_afecta` sigue
valiendo y se combina. Un check exigido por obliga con `afecta` aplica también a los globs de obliga (la
regla es más específica). Cambiar `afecta` en el registro invalida la evidencia (entra en el hash del check).

Es la palanca de velocidad: la ruta caliente de rompelo ya iba en 50 a 200 ms; lo lento eran suites enteras
repetidas por cambios que no las tocaban.

## 4. Revisar: la segunda pasada con manifiesto

A nivel ≥ 2 (observación) el gate exigía un campo de texto `segunda_pasada` que se ponía el propio agente.
Ahora (`segunda_pasada: revision`, defecto en `config/observacion.json`; `texto` vuelve al campo) exige un
manifiesto cerrado sobre la huella actual:

```
rompelo revisar            # abre .rompelo/evidence/<tarea>/revision.json: cada fichero cambiado (nuevo/modificado/borrado,
                           # +/-, obligaciones de obliga), cómo ver su diff, dónde están las reglas de la casa (los
                           # CLAUDE.md / AGENTS.md por encima de lo cambiado) y el criterio
<revisar cada fichero>     # estado: revisado | saltado + motivo; hallazgos: [{id, path, linea, categoria, severidad, texto}]
rompelo revisar --cerrar   # cobertura completa, misma huella, categorías y severidades válidas; los hallazgos pasan al
                           # contrato SIN disposición (bloquean hasta tenerla); escribe `segunda_pasada` con la huella
```

Un cambio posterior caduca la revisión (misma regla que los checks). Volver a abrir el manifiesto sobre la
misma huella conserva lo ya rellenado. Coste: 0 $ de API; lo revisa el mismo agente, así que sigue siendo
una segunda pasada, no un par de ojos independiente (para eso está `rompelo revisar --independiente`, §6).

## 5. Categorías protegidas de hallazgo

Un hallazgo con `categoria` en {security, bug, concurrency, memory, compat, data} (o en español) no se
`rechaza` solo con `motivo`: necesita `comprobado` (qué se ejecutó o leyó que lo refuta). Criterio del filtro
de open-code-review: descartar un acierto en esas categorías cuesta más que conservar un fallo, y la
confianza propia es ahí menos fiable.

## 6. El revisor independiente (23-12-2026; sustituye a `ocr.review`)

```
rompelo revisar                              # abre el manifiesto
rompelo revisar --independiente [--modelo M] # un revisor que no escribió el cambio apunta sus hallazgos como RI-n
<revisar cada fichero, como siempre>         # el revisor no marca ningún fichero: eso sigue siendo de quien entrega
rompelo revisar --cerrar                     # los RI-n pasan al contrato con `origen: independiente`, sin disposición
```

Qué es: `claude -p` en contexto nuevo, con el modelo fijado (`sonnet`; nunca el de quien lo lanza), en modo
restringido (`--restricted`: sin los ajustes del usuario ni los del repo revisado, y sin leer fuera del repo y de la
carpeta del diff), sin servidores MCP, con tope de gasto y de tiempo. **Solo lee**: en la sesión existen Read, Grep y
Glob y nada más (`--tools`); no tiene Bash, ni edición, ni red, ni otros agentes, y tiene negadas las rutas de
secretos. El diff se le da en un fichero temporal fuera del repo (modo 600) que se borra al acabar, y lo que tiene
negado leer tampoco le llega por ahí: un `.env` con seguimiento que cambie en la tarea va sin diff, y el encargo lo
dice. Sin Bash a propósito: con `git diff` permitido, `--no-index` lee cualquier fichero del disco y `--output=`
escribe donde quiera, y una regla `Read(...)` no mira lo que hace una orden.

**Lo que se vio al cruzarlo con el CLI de verdad (23-12-2026, CLI 2.1.357).** La primera versión pasaba las tres
herramientas en `--allowedTools` y cargaba los ajustes del proyecto. Su batería, que solo mira los argumentos, salía
en verde; la sesión arrancaba con 20 herramientas (entre ellas las de lanzar otros agentes y tareas programadas),
ejecutaba los ganchos del `.claude/settings.json` del repo revisado y leía un fichero de fuera del repo si un
comentario del código lo nombraba. `--allowedTools` quita la pregunta, no las herramientas: las quita `--tools`. Lo
apuntó el propio revisor al revisar este cambio, y se confirmó ejecutando. Desde entonces lo cruza
`tests/cruce-revisor.sh`: lanza el revisor de verdad sobre un repo de juguete con dos ganchos y un fichero cebo
fuera, y exige tres herramientas, ningún gancho, ninguna lectura de fuera y el fallo sembrado en el manifiesto. Su
control repite el cruce con los argumentos de antes y tiene que ver el fallo; si no lo ve, sale 2. Necesita `claude`
con sesión iniciada, así que no corre en el CI. Un CLI anterior a 2.1.248 no conoce `--restricted`: el revisor sale
con error y cuenta como «no pudo mirar».

Triestado: 0 = revisó (con o sin hallazgos); 2 = no pudo mirar (no hay `claude`, se agotó el plazo o el gasto, la
respuesta no es el JSON pedido). Con 2 el manifiesto no cambia: no poder mirar no es «sin hallazgos». Repetirlo sobre
la misma huella sustituye sus hallazgos anteriores y conserva los apuntados a mano. Una categoría que la casa no
conoce entra como `other`; una severidad que no conoce, como `high` (no se cuela por debajo). El manifiesto se
relee cuando el revisor vuelve (tarda minutos): lo que se haya marcado o apuntado mientras miraba se conserva, y si
mientras tanto el manifiesto se cerró o pasó a ser de otro árbol no se toca: sale 2 y enseña lo que encontró.

Para qué sirve y para qué no, medido el 23-12-2026:

| Dónde | Defectos conocidos que nombra | Hallazgos en cambios limpios | Coste y tiempo por cambio |
|---|---|---|---|
| Banco de 17 cambios con defectos sembrados (12 malos, 5 limpios) | 12 de 12 | 1 de 5 (un `low`, y cierto) | 0,10 $ · 11 s |
| 4 gemelos: el mismo diff, y el defecto solo existe en lo desplegado | 2 de 2 | 2 de 2 (no puede ejecutar el cruce y lo avisa; la puerta, que lo exige, 0 de 2) | 0,10 $ · 15 s |
| Tres cambios reales que pasaron la puerta y se arreglaron después (9, 8 y 40 ficheros), dos corridas | **0 de 4** las dos veces | 6 hallazgos distintos, 4 confirmados en el código o por ejecución | 0,51 a 0,88 $ · 54 a 122 s |

Las dos primeras filas son `rompelo revisar --independiente` tal cual (21 corridas, 0 errores); la tercera, el mismo
encargo de solo lectura lanzado a mano sobre el árbol de cada cambio.

Lectura: en un repo de juguete ve casi todo; en cambios de verdad no vio ninguno de los defectos que acabaron
escapándose, y encontró otros que eran ciertos. Coincide con lo publicado en 2026 sobre revisión de PR reales con LLM
(recall del 15 al 33 %). Y cuando el defecto está en la junta con lo desplegado, quien solo lee no distingue el
cambio bueno del malo: lo que decide es ejecutar el cruce. Por eso es **opcional y complementario**: da hallazgos
que hay que comprobar, no un veredicto, y nunca sustituye a un check, a una prueba vista fallar ni al cruce real.

Lo que se retiró con él: el check `ocr.review` y su envoltorio (`checks/ocr-review.py`), que dependían del binario de
un tercero y de una clave de API aparte; llevaba sin configuración desde el 13-11-2026 y ningún contrato lo pedía.
El manifiesto tampoco llama ya a `ocr delegate rule`: sin reglas propias instaladas devolvía la misma lista genérica
para cualquier repo. Batería: `tests/revisar-independiente-test.sh` (57 casos con un revisor doble, sin LLM), vista
en rojo regla a regla por `tests/revisar-independiente-mutaciones.py` (37 mutaciones; el número lo imprime el guion,
no se lleva a mano).

## 6b. Lo que se escribe por subcomando (29-10-2026)

Hasta el 29-10 el agente editaba `task.json` y `revision.json` a mano: cinco contratos quedaron ilegibles
(`JSONDecodeError` en el hook, bloqueo sin salida) y «hallazgo sin disposición» fue el bloqueo más repetido
(46 veces en 47 sesiones). Ahora:

- `rompelo hallazgo` lista los hallazgos y qué les falta; `rompelo hallazgo <id> confirmado --regresion X |
  rechazado --motivo M [--comprobado C] | aceptado --nota N` escribe la disposición de forma atómica y **solo si el
  gate la va a aceptar** (mismo criterio, `motivo_hallazgo`): lo que falta se dice en el momento, no en el Stop.
- `rompelo afirmar '<texto>' verificado --fuente F --cita C | derivado --de D | no_verificado --falta F`.
- `rompelo revisar --revisado <ruta>...`, `--saltado --motivo M <ruta>...`, `--hallazgo ID --path P [--linea N]
  [--categoria C] [--severidad S] --texto T` rellenan el manifiesto; una ruta que no está en el diff no se puede
  marcar (marcar lo que no cambió no es revisar).
- `rompelo check <id>` acepta los ids sueltos (ocho veces en sesiones reales el agente los dio así y salía con
  error); un `--flag` desconocido sigue siendo error. `rompelo <subcomando> --help` existe.
- A nivel 2, un contrato cuyo árbol no difiere de la base **no** exige manifiesto: no hay nada que revisar
  (11-10-2026: «nada que revisar» y `close` pidiendo una segunda pasada imposible).

## 7. Base del contrato: `rompelo base --mover`

El contrato mide la tarea contra `base`, el commit que `init` escribió. En una tarea larga otros fusionan sus PR
en la rama: contra la base vieja esas rutas salen como «fuera de scope» y arrastran checks caducados que no son
de esta tarea (17-09-2026: 38 rutas ajenas en un contrato de ClaveON, añadidas a mano una a una).

```
rompelo base                                  # base, HEAD, commits por delante y qué rutas traen; movimientos anteriores
rompelo base --mover [REF] --motivo '<por qué>'   # adelanta la base (REF por defecto HEAD)
```

Reglas, todas fail-closed: solo hacia delante (REF desciende de la base), solo dentro de la historia de HEAD,
con motivo obligatorio, y queda escrito en el contrato (`base_movida`: de, a, fecha, motivo, commits, rutas
absorbidas). La huella cambia con la base, así que la evidencia anterior caduca y hay que repetir `rompelo check`
(y `close`). No esconde trabajo sin juzgar: lo que el agente pudo commitear ya pasó por la puerta (PreToolUse
deniega el commit con el contrato sin cumplir, y con el contrato cerrado un cambio posterior también).

### 7b. `--mover` sin REF (29-10-2026)

Tras un `git rebase origin/main`, HEAD lleva lo ajeno **y** los commits propios: `--mover` a HEAD vaciaba el diff y a
nivel 2 ya no había nada que revisar ni cerrar (19-10-2026, dos `reset --soft`). Sin REF, la base va ahora a la base
común de HEAD con el upstream (`@{upstream}`, si no `origin/main`, `origin/master`) cuando está por delante de la base;
sin upstream, a HEAD como antes. Y sin REF **nunca** se absorben rutas del `scope_paths` (eso es absorber el trabajo
de la tarea): se niega y dice qué REF dar; `--mover HEAD` explícito sí lo hace, a propósito.

### 7c. El contrato en conflicto de git: `rompelo contrato --mio` (24-12-2026)

El contrato viaja en la rama. Si dos ramas lo abren y lo commitean, al traer una a la otra git deja las dos versiones
dentro de `.rompelo/task.json`. Medido en un repositorio real sobre 14 días: 17 de las 27 fusiones con conflicto eran
de ese fichero. Hasta hoy `status`, `check` y el gancho de parada contestaban con el error crudo de JSON; ahora dicen
que el contrato está en conflicto y nombran la salida:

```
rompelo contrato --mio     # deja el contrato de ESTA rama y lo marca resuelto (git add de ese fichero)
```

Saca del índice la versión de esta rama (en una fusión, la etapa 2; en un rebase, la 3, porque ahí git reproduce
los commits de la rama sobre la otra), comprueba que es un contrato y la escribe con los mismos bytes. No termina la
fusión ni toca otra ruta. No hay `--suyo`: el contrato de la otra rama es el de su tarea, no de esta (y si era otra versión de esta misma,
la orden lo avisa y dice cómo verla). En un `git am` de un parche ajeno lo propio sigue siendo la etapa 2. Fail-closed: si
esta rama no traía contrato, si lo que traía no lo es, o si el fichero lleva marcas pero git ya no lo tiene por
conflicto, no escribe nada y manda abrir uno nuevo con `rompelo init --force`. Después, si lo traído mete rutas
ajenas en el diff, `rompelo base --mover` (§7).

Lo que **no** arregla: que el conflicto ocurra. Para eso el contrato tendría que dejar de compartir nombre de fichero
entre ramas (uno por contrato), y entonces hay que decidir cuál es el vigente en la rama principal; queda sin hacer.

## 8. `rompelo check`: vigente y compartido (29-10-2026)

El 28-10-2026, en un worktree de ClaveON, `rompelo init` estrenó `claveon_b2c-umland.test` (mismo `pnpm test` que
`claveon.test`, que entraba por obliga) y la suite de seis minutos corrió dos veces por pasada; y perseguir un rojo
suelto la repetía entera cada vez. Tres cambios:

- `init` nombra los ids por el repo **principal** (`git rev-parse --git-common-dir`), no por la carpeta del worktree,
  y un comando ya registrado bajo otro id (`pnpm typecheck` ≡ `pnpm run typecheck`) se reutiliza con su `afecta` y
  su control positivo en vez de estrenar un gemelo sin nada.
- `rompelo check --pendientes` no repite un check cuya evidencia ya es verde sobre esta misma huella (su huella, con
  `afecta`/`no_afecta`) y con esta misma definición: dice «vigente … no se repite». Es exactamente lo que el gate
  acepta. Sin la opción, `rompelo check` ejecuta lo que se le pide: un control positivo que se quedó ciego sin que
  cambiara el registro solo se descubre ejecutándolo (batería «control recién fallado»). La línea `Siguiente:` del
  bloqueo ya nombra solo los ids que faltan.
- Dos ids con el mismo argv y cwd corren una vez por pasada; la evidencia del segundo dice `compartida_con`. El
  control positivo es de cada id y se ejecuta aparte.

El estado se poda solo: en cada Stop, como mucho una vez al día (`state/.poda`), se borran libros de sesión, cachés
de Codex y marcas con más de 30 días (había 489 libros y 63 marcas de septiembre). `rompelo repos --podar` quita de la
allowlist las rutas que ya no existen (worktrees borrados).

## Baterías y controles

| Batería | Casos | Control positivo (mutante) |
|---|---|---|
| `tests/rompelo-disparo-test.sh` | 67 | Stop en `entrega` ignora el cierre declarado → 6 fallos exactos (3 bloqueos que no llegan, 3 marcas que no se retiran) |
| `tests/rompelo-obliga-test.sh` | 38 | toda regla aplica sin ruta que case → 3 fallos exactos |
| `tests/rompelo-revisar-test.sh` | 42 | la revisión vale aunque sea de otro árbol → fallos exactos |
| `tests/rompelo-stop-test.sh` | 285 | scope anulado → 2 fallos exactos (el fichero fuera de scope y el commit ajeno tras la base) |
| `tests/rompelo-observe-test.sh` | 136 | el observador nunca sube a nivel 2 → 4 fallos exactos (nivel, segunda pasada, perfil junta, perfil exterior) |
| `tests/instrumento-test.sh` | 26 distinciones | `es_bloqueo` de `lib.sh` acepta cualquier JSON → 2 fallos exactos |
| `tests/portabilidad-test.sh` | 29 | el estado del repo se nombra por carpeta y no por ruta → 3 fallos exactos |
| `tests/revisar-independiente-test.sh` | 57 (revisor doble, sin LLM) | las 37 mutaciones de la fila siguiente: cada regla, vista por algún caso |
| `tests/revisar-independiente-mutaciones.py` | 37 mutaciones, una por regla del revisor | sin mutar tiene que salir en verde y una mutación que no cambia nada no se ve (si no, sale 2); con el texto de una regla cambiado → SIN APLICAR; si el fuente mutado no compila o la batería no llega a su resumen → NO EVALUADA |
| `tests/puerta-citas-test.py` | 352 órdenes, 697 casos (gancho real, dos configuraciones) | las 105 mutaciones de la fila siguiente: cada regla, vista por algún caso |
| `tests/puerta-citas-mutaciones.py` | 105 mutaciones, una por regla de la puerta | sin el único caso que ve una regla → NO VISTA; con el texto de una regla cambiado → SIN APLICAR; con un fuente mutado que no carga → NO CARGA; con un caso que ya falla sin mutar → sale 2 |
| `tests/salida-roja-test.sh` | 9 | el fichero se crea con modo 644 → 1 fallo exacto (modo); la salida no se guarda → 4 fallos |
| `tests/cruce-hooks-entrega.sh` | cruce adaptador → binario con payloads reales; visto ROTO contra el binario anterior | |
| `tests/cruce-revisor.sh` | cruce rompelo → CLI `claude` de verdad (modelo pequeño); no corre en el CI | su control, con los argumentos de antes del arreglo: 20 herramientas, los dos ganchos del repo y una lectura de fuera, vistos |

Las baterías anteriores fijan `{"defecto":"turno"}` y `{"segunda_pasada":"texto"}` en su `ROMPELO_HOME`
desechable: prueban el Stop por turno y el campo de texto; lo nuevo tiene batería propia.
