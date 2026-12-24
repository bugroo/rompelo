---
name: rompelo
description: La puerta antes de desplegar. Abre un contrato con rompelo (scope, checks del registro, junta) sobre TODO lo que va a salir a producción y no lo da por entregable hasta que `rompelo close` cierra en verde. Úsala solo cuando el usuario escriba /rompelo o $rompelo, o cuando vayas a desplegar, publicar o fusionar en main. NO al empezar una tarea, ni por sección, ni por commit (José, 28-10-2026: rompelo roba demasiado tiempo; por tarea basta la prueba vista fallar y el CI).
---

# rompelo · la puerta antes de desplegar

**Cuándo.** Una vez por despliegue, sobre todo lo que sale: antes de `desplegar.sh`, `wrangler deploy`, `gh pr merge` o
un push a `main`. Mientras se trabaja (secciones, commits, PR a una rama) rompelo no interviene: el observador, como mucho,
deja una nota de una línea («visto: …; sigue») que no obliga a nada; lo que vio se juzga aquí, al final. Lo que viene después de `/rompelo` (o `$rompelo`) es lo que se va a
desplegar. Antes de desplegar:

1. **Mira qué hay.** `rompelo doctor` dice si el repo está alistado, qué contrato hay abierto, qué ids de check
   existen en el registro (`~/rompelo/checks/registry.json` y `registry.local.json`) y qué hooks faltan. Los ids
   llevan prefijo de repo: `claveon.test`, `mi-app.typecheck`. Si no hay ninguno para este repo, `rompelo init`
   sin `--check` los detecta de `package.json`, `pyproject`, `Makefile`…
2. **Si hay un contrato abierto de otra sesión**, no lo pises: abre el tuyo con `--force` o trabaja en un
   worktree (dos sesiones sobre la misma raíz comparten `.rompelo/task.json`, INC-0048). Si durante tu tarea
   otros fusionan PR en la rama y salen rutas ajenas como «fuera de scope», no las metas en el scope: `rompelo base`
   te dice qué entró y `rompelo base --mover --motivo '<qué PR se fusionó>'` adelanta la base (después, `rompelo
   check` otra vez). Sin REF va a la base común con el upstream (`origin/main`), nunca absorbe rutas de tu scope
   (eso vaciaría tu diff): tras un `git rebase`, es justo lo que hace falta. Un scope con corchetes literales
   (`src/pages/[...slug].astro`) se escribe tal cual. Y si al traer otra rama el contrato sale en conflicto de git (las
   dos ramas lo abrieron), no edites el fichero: `rompelo contrato --mio` deja el tuyo y lo marca resuelto.
3. **Abre el contrato** con lo que la tarea de verdad necesita:

   ```
   rompelo init --force --id <ID-CORTO> --desc "<la tarea en una línea>" \
     --scope '<rutas que vas a tocar>' [--scope ...] \
     --check <id> [--check ...] [--junta] [--prueba]
   ```

   - `--scope`: solo las rutas que la tarea toca. Cambiar fuera bloquea; eso es lo que se quiere.
   - `--check`: los checks que juzgan este repo (typecheck, test, build, humo). Sin ninguno, la puerta
     no comprueba nada. **Las rutas que cambies pueden añadir más por su cuenta** (`config/obliga.json`,
     `.rompelo/obliga.json`): un `functions/api/**` exige junta, un `*.sh` exige el check de shell. El motivo
     del bloqueo dice `(obliga: <glob>)`; no se discute, se cumple.
   - `--junta`: si tocas algo que solo se prueba cruzando dos lados desplegados aparte (webhook,
     variable de entorno, DNS, cola, contrato de API, `functions/api/`). Obliga a un cruce real.
   - `--prueba`: si cambias código, obliga a que el diff traiga un test cambiado.

4. **Trabaja sin fricción.** Con el disparo `entrega` (defecto) la puerta calla mientras trabajas: no salta al final
   de cada turno ni al hacer commit, push a una rama o abrir un PR (José, 28-10-2026: rompelo entero se pasa **una vez,
   antes de desplegar**). Salta cuando PUBLICAS: `gh pr merge`, `git push` a `main`/`master`, `wrangler deploy`,
   `scripts/desplegar.sh` o un guion de despliegue se deniega si el contrato no está cumplido, con los motivos y la
   línea `Siguiente:`. Y cuando el usuario pide desplegar o publicar («despliega», «a producción», «ship it»…) la
   puerta juzga al acabar ese turno, y te adelanta lo que falta al empezar. No intentes rodear el deny (otro comando,
   `--no-verify`, editar la evidencia): cumple lo que pide y vuelve a lanzar el comando. El comando que publica va
   **solo**: un `pnpm test && gh pr merge` se deniega entero. Leer o buscar el texto de una entrega ya no se deniega
   (`grep 'gh pr merge'`, `sed -n '1,40p' scripts/desplegar.sh`, un `cat <<'EOF'` que solo imprime) cuando la puerta
   entiende la orden ENTERA, y solo entiende una orden que LEE: lectores y `gh`. Si en la misma orden hay algo que no
   conoce (`bash`, `ssh`, `python3`, `test`, `printf`, un guion, un bucle, una asignación `X=…`, un `$(…)` que no solo
   lee o que no cabe en una línea, un `${X:-…}`) o un tramo escribe en un fichero (`> relevo.md`), la mira entera,
   comillas incluidas, como antes del 23-12-2026: pon las búsquedas en una orden aparte, sin variables, y escribe
   los textos que citan una entrega con la herramienta de escribir ficheros. Si el contrato ya
   está cerrado y has cambiado algo después, la puerta no lo juzga por turnos: abre un contrato nuevo para ese cambio
   (`rompelo init --force`). El observador (`PostToolUse`) mira solo (y solo cuenta lo que ESCRIBE: leer un fichero
   no es editarlo); a nivel 2 exigirá una segunda pasada con manifiesto (punto 5) y, según el perfil, cruce o
   afirmaciones con fuente. En un worktree, `rompelo init` sin `--check` reutiliza los ids del repo principal
   (`claveon.test`, no `claveon_b2c-umland.test`): no registres un id gemelo para el mismo comando.
5. **Cierra de verdad**, en este orden y después del último cambio:
   - `rompelo check` (la suite entera puede pasar de 120 s: en Claude Code lánzala con timeout ≥ 300000
     o itera con `rompelo check <id>`, o `rompelo check --pendientes` para saltar lo que ya tiene evidencia verde
     sobre esta misma huella («vigente»)); dos ids con el mismo comando corren una vez. Un check cuyas rutas
     (`afecta`) no cambiaron dice «no aplica» y no se ejecuta: no lo fuerces.
   - Si el bloqueo pide segunda pasada: `rompelo revisar` abre el manifiesto (cada fichero cambiado, cómo ver su
     diff, las reglas, el criterio). Revisa cada fichero de verdad (lee el diff; el fichero entero si hace falta;
     quién lo llama) y márcalo **por subcomando, no editando el JSON**: `rompelo revisar --revisado <ruta>...`,
     `rompelo revisar --saltado --motivo '<por qué>' <ruta>...`, `rompelo revisar --hallazgo <id> --path <ruta>
     --linea <n> --categoria <bug|security|…> --severidad <critical|high|medium|low> --texto '<qué falla>'`; después
     `rompelo revisar --cerrar`. Los hallazgos pasan al contrato sin disposición: dales una con `rompelo hallazgo`.
     Opcional, antes de cerrar y cuando el cambio lo merezca (junta, auth, datos, muchos ficheros): `rompelo revisar
     --independiente` lanza un revisor de solo lectura en contexto nuevo y apunta lo que ve como `RI-n`. No revisa
     por ti ni marca ficheros; cada `RI-n` se comprueba en el código antes de confirmarlo o rechazarlo.
   - Si hay junta: `rompelo cruce --nota '<qué cruzas>' -- <comando real>` o `--id <check del registro>`.
     Una petición real por el camino real, no un mock.
   - `rompelo close`. Imprime el informe: qué se comprobó, qué no se pudo, qué queda a cargo del usuario.
     Un `close` en rojo declara el cierre: desde ahí la puerta juzga cada turno hasta que cierre en verde.
6. **Si la puerta deniega o bloquea**, lee los motivos y resuélvelos con lo que piden (`check`, `revisar`, `cruce`,
   disposición del hallazgo). Lo que no puedas cumplir se declara, no se maquilla:
   - una afirmación sobre el mundo exterior se apunta con `rompelo afirmar '<texto>' verificado --fuente '…'
     --cita '…'` | `derivado --de '…'` | `no_verificado --falta '…'`;
   - un hallazgo se cierra con `rompelo hallazgo <id> confirmado --regresion <check del registro | prueba cambiada
     en el diff>`, `rompelo hallazgo <id> rechazado --motivo '…' [--comprobado '…']` (obligatorio en `security`, `bug`,
     `concurrency`, `memory`, `compat` y `data`: qué ejecutaste o leíste que lo refuta) o `rompelo hallazgo <id> aceptado
     --nota '…'` (qué riesgo se asume y hasta cuándo); el subcomando solo escribe lo que el gate va a aceptar;
     `rompelo hallazgo` a secas lista lo que falta. «pendiente» no desbloquea;
   - algo que no se puede comprobar aquí va en `excepciones: [{que, motivo, quien}]`, con nombre
     del responsable;
   - un motivo que empieza por «el repo está en nivel 2 desde <fecha>» o «el repo tiene perfil `junta` desde
     <fecha>» viene del estado del observador del REPO (`rompelo nivel` lo enseña), no de tu diff: se cumple igual
     (segunda pasada, cruce). El nivel solo se baja con `rompelo nivel bajar --motivo '<por qué>'` cuando el patrón
     que lo subió está resuelto de verdad y el usuario lo decide en ese turno; nunca para conseguir verde.

Prohibido para conseguir verde: editar `.rompelo/evidence/`, quitar checks del contrato, ampliar el
scope a `**` porque sí, bajar `min_lineas`, borrar tests, cambiar el disparo a mitad de tarea, marcar
`revisado` sin haber leído el diff, escribir `segunda_pasada` a mano, o bajar el nivel del repo (`rompelo nivel
bajar`) para que deje de pedir segunda pasada o cruce. Un verde que no has visto rojo no es
información.

Al terminar, di qué se comprobó, qué quedó como NO VERIFICADO y por qué, y pega el informe de
`rompelo close`.
