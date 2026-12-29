# Capa de observación · diseño (05-09-2026)

Texto común para José, Claude Code y Codex. Se escribe antes de tocar código y se cambia
aquí primero. Todo lo que diga «hay que medir» está sin medir.

## 1. Para qué

La puerta (`rompelo hook`) ya impide cerrar sin evidencia. Pero comprobar a fondo cada tarea
no se sostiene, y esperar a ver errores para empezar a comprobar deja pasar justo los fallos
silenciosos, que en el corpus son mayoría (clase I: 8 de 28; S: 6; T: 3). La capa de
observación decide **cuándo subir la intensidad**, con tres disparadores, y **avisa antes**
de subirla. Lo decide código a partir de eventos, no el modelo opinando sobre sí mismo.

## 2. De dónde salen los datos

Los dos agentes ya emiten el evento que hace falta: `PostToolUse`, con `tool_name`,
`tool_input` y `tool_response` (docs oficiales leídas el 04-09-2026: code.claude.com/docs/en/hooks.md
y developers.openai.com/codex/hooks.md). Un hook `rompelo observe <agente>` lee cada evento y
escribe una línea en un libro por sesión, **fuera del repo**:

```
~/rompelo/state/sesiones/<agente>-<session_id>.jsonl      (append-only)
```

Cada línea guarda solo lo necesario para reconocer patrones, nunca contenido:

| Campo | Qué es | Qué NO se guarda |
|---|---|---|
| `t` | instante UTC | |
| `repo` | raíz git real (realpath) o `null` | |
| `tool` | `Bash`, `Edit`, `Write`, `apply_patch`, MCP… | |
| `prog` | primer token del comando y subcomando (`git commit`, `pnpm test`) | el comando entero: puede llevar secretos (`curl -H "Key: $(pass show …)"`) |
| `cmd_sha` | sha256 corto del comando normalizado | |
| `codigo` | estado verificado por el adaptador del agente; en Codex 0.154.0, evento de ejecución correlacionado; si falta evidencia, `null` | |
| `stderr_lineas` | recuento | el texto |
| `firma` | ver §3 | la línea de error |
| `ficheros` | rutas relativas tocadas por Edit/Write/apply_patch | el contenido |

Retención: 30 días, borrado por `rompelo state prune`. Tamaño esperado: unas decenas de KB por sesión.

## 3. Firma de error

`firma` = sha256 corto de la **última línea no vacía de stderr**, normalizada: minúsculas,
números → `#`, hex largo → `#`, rutas absolutas → `/…/`, comillas fuera, espacios
colapsados. Dos fallos con la misma firma son «el mismo error» aunque cambien líneas,
ficheros o ids. Si no hay stderr y `codigo ≠ 0`, la firma es `prog:codigo`.

Control positivo de la firma (obligatorio en la batería): dos stderr reales distintos en
texto pero iguales en causa producen la misma firma; dos causas distintas, firmas distintas.

## 4. Los tres disparadores

### D1 · riesgo de la tarea (no espera a ningún error)

> Ajuste del 05-09-2026 tras el control negativo real: D1 sube el nivel al **segundo** toque de
> escritura al mismo perfil (`toques_perfil` en `config/observacion.json`); `exterior` a uno.
> Las lecturas (`grep`, `cat`, `git log`… sin redirección) no cuentan como toque.

`~/rompelo/config/riesgo.json` mapea patrones de ruta y de comando a un perfil:

| Perfil | Señal | Ejemplo |
|---|---|---|
| `auth` | rutas con `auth`, `session`, `login`, `token`, `oauth` | INC-0004 |
| `secretos` | `.env*`, `secrets`, `vault`, `pass show` en comando | INC-0001 |
| `datos` | `migrations/`, `*.sql`, `psql`, `supabase` | INC-0008 |
| `despliegue` | `deploy`, `wrangler`, `docker compose up`, `systemctl` | INC-0012 |
| `junta` | `functions/api/`, `webhook`, `n8n`, `workflows/`, variables de entorno en dos sitios | INC-0004, 0014, 0027 |
| `exterior` | `pnpm add`, `pip install`, cambio en `dependencies` de `package.json`, `pyproject` | criterio de rootml-de |

El perfil se calcula en cada Edit/Write/Bash. Cuando **sube** (de ninguno a uno, o entra uno
nuevo), se avisa una vez (§6). El perfil activo se guarda en el estado de la sesión y la
puerta lo lee: `junta` obliga a `toca_junta: true` en el contrato aunque el agente no lo
haya puesto; `exterior` obliga a al menos una afirmación con estado sobre la dependencia
(licencia, versión, límite); `secretos` y `datos` obligan al control positivo de todos los
checks. **El perfil manda sobre el contrato**, porque el contrato lo escribe el agente.

### D2 · patrón repetido (el disparador de José)

Se calcula sobre el libro de la sesión, y también sobre las últimas 24 h del mismo repo
(un patrón que cruza sesiones es peor, no mejor):

| Patrón | Umbral inicial | Por qué ese número |
|---|---|---|
| misma `firma` de error | 2 | José: «una más de dos veces» |
| mismo check de rompelo en rojo (`check-<id>.json` con código ≠ 0 dos veces seguidas) | 2 | igual |
| mismo fichero editado sin que ningún check pase entre medias («thrashing») | 4 ediciones | a partir de la 4ª el agente está adivinando; hay que medirlo con sesiones reales antes de fijarlo |
| verde ambiguo repetido (código 0 con salida vacía o `stderr_lineas > 0`) sobre el mismo `prog` | 2 | clase I, INC-0018/0019 |

Los umbrales viven en `~/rompelo/config/observacion.json`, no en el código, y la batería los
muta (umbral 1 → salta a la primera; umbral 99 → no salta) para ver que se leen de verdad.

### D3 · afirmación sobre el mundo exterior

No se puede leer del flujo de herramientas con fiabilidad, así que se apoya en dos cosas:
el perfil `exterior` de D1 (dependencia nueva) y el campo `toca_exterior` del contrato. Al
activarse, la puerta exige afirmaciones con estado (ya implementado) y la escalada (§5)
autoriza búsquedas con la regla de rootml-de: pregunta que decide, fuente de primera mano,
cita textual. Una búsqueda sin cita no cuenta.

## 5. Niveles de intensidad

| Nivel | Nombre | Qué exige la puerta | Cuándo |
|---|---|---|---|
| 0 | suelo | contrato + evidencia sobre la huella (lo de hoy) | siempre; cuesta ~1 s |
| 1 | vigilancia | igual, más aviso al agente y al usuario de qué patrón se vio | al primer disparo |
| 2 | exigencia | control positivo en todos los checks; cruce de junta si el perfil lo incluye; afirmaciones con estado si `exterior`; una segunda pasada explícita antes de cerrar | tras el aviso (§6) |
| 3 | externo | además, herramientas externas del perfil: mutation testing (Stryker/PIT) en `lógica`, Strix o semgrep en `expuesto`, búsqueda en internet con cita | solo con permiso de José, recordado por patrón |

El nivel se guarda en `~/rompelo/state/sesiones/…` y en `~/rompelo/state/repos/<sha-de-la-ruta>.json`
(nivel del repo, con fecha). Baja solo de forma explícita (`rompelo nivel bajar --motivo`) o
al cerrar una tarea con todo en verde en nivel 2. Al subir a 2 queda escrito `nivel_desde`, y los
motivos del gate lo citan: «el repo está en nivel 2 desde 04-09-2026 (perfiles auth, junta, secretos;
patrones firma-repetida, verde-ambiguo): hace falta segunda pasada…», «el repo tiene perfil `junta`
desde 04-09-2026: hace falta cruce real…». El nivel es del repo, no de la tarea que lo sufre: una
tarea que solo toca README.md hereda el cruce que exigió otra (17-09-2026). Un estado de formato
anterior, sin fecha, dice «desde una tarea anterior». `nivel_desde` viaja también en
`obligaciones_efectivas` para que CI diga lo mismo.

## 6. Aviso y permiso

**Desde el 29-10-2026 el aviso del punto 1 es una nota de una línea** (`"aviso": "nota"` en `config/observacion.json`,
idea de José: «en vez de parar al modelo, que le haga saber que vio algo»): «[rompelo · nota] visto: `x.ts` editado 4
veces sin un check en verde. Sigue con lo tuyo; lo tendré en cuenta al desplegar». No exige nada ni pide parar; el
estado del repo (nivel, perfiles, patrones) se escribe igual y se juzga al entregar, en los motivos de la puerta («el
repo está en nivel 2 desde <fecha> (perfiles …; patrones …)»). `"aviso": "entrega"` = silencio total hasta la entrega;
`"aviso": "turno"` = el aviso largo de antes, que leía como una orden de parar («rompelo se mete en el medio de cada
tarea: demasiada fricción»). Lo que sigue describe ese modo antiguo.

1. **Aviso, siempre y una vez por patrón y sesión.** El hook devuelve `additionalContext`
   (los dos agentes lo admiten en PostToolUse) con un texto fijo: qué patrón, con qué
   evidencia (dos firmas iguales, cuatro ediciones…), a qué nivel se sube y qué va a exigir.
   El agente tiene que decírselo al usuario en su siguiente mensaje, en dos líneas, y seguir.
2. **Subir a nivel 2 no pide permiso.** Son comprobaciones locales, sin coste externo, y es
   lo que evita el fallo silencioso.
3. **Subir a nivel 3 sí pide permiso**, porque gasta (búsquedas, herramientas externas,
   tiempo). El agente pregunta; la respuesta se registra con
   `rompelo permiso <patron> si|no [--recordar]`. Con `--recordar` queda en
   `~/rompelo/config/permisos.json` y no se vuelve a preguntar por ese patrón: eso es el
   aprendizaje de Hermes, pero como regla ejecutable y aprobada por una persona.
4. Límite conocido: `rompelo permiso` lo ejecuta el agente, así que podría registrar un «sí»
   inventado. No es un control de seguridad, es de experiencia; el informe de cierre (§8)
   enseña cada permiso con su hora para que el usuario lo vea.

## 7. Adaptadores

- Claude Code: `PostToolUse` sin matcher → `~/rompelo/adapters/claude/rompelo-observe.sh` → `rompelo observe claude`.
  Convive con `werixo-medir-de-verdad.sh` (mismo evento, otro propósito); a medio plazo la
  regla del «cero ambiguo» de ese hook pasa aquí.
- Codex: entrada `PostToolUse` en `~/rompelo/adapters/codex/hooks.json` → `rompelo observe codex`.
  Mismo libro, mismos patrones: la paridad se prueba con el mismo flujo de eventos por los
  dos adaptadores.
- Los hooks de observación **nunca bloquean** (PostToolUse no puede deshacer nada) y fallan
  en silencio hacia un fichero de error, para no romper la sesión.

## 8. Informe de cierre en llano

Al cerrar la tarea, `rompelo close` imprime tres bloques para el usuario que no lee código:
**qué se comprobó y se vio fallar** (checks con control positivo), **qué no se pudo comprobar**
(afirmaciones `no_verificado` y checks sin control positivo), **qué patrones saltaron y qué
permisos diste** (con hora). Es lo que convierte la herramienta en algo que enseña.

## 9. Cómo se verifica este diseño (antes de darlo por bueno)

1. Batería con flujos de eventos sintéticos por fixture: cada disparador visto en rojo (salta)
   y en verde (no salta), umbrales mutados, paridad Claude/Codex sobre el mismo flujo.
2. Control negativo con sesiones reales: reproducir el libro de al menos 5 sesiones sanas
   (los transcripts de `~/.claude/projects/` sirven como fuente, leídos solo para extraer
   `prog`, códigos y rutas) y exigir cero alarmas. Es la tasa de falsos bloqueos.
3. Contra el corpus: para cada uno de los 28 incidentes, decir qué disparador lo habría
   subido de nivel y a qué altura de la tarea. Se anota en el YAML (`disparador`) y la tabla
   lo cuenta. Sin inventar: un incidente que ningún disparador ve se marca así.
4. Junta cruzada: sesión real con un error provocado dos veces y ver llegar el aviso.
5. Control positivo del observador en vivo: **abarca dos llamadas de herramienta separadas**,
   nunca una sola. El hook `PostToolUse` corre después de que la llamada termina, así que un
   comando que cuenta las líneas del libro no puede ver la suya. Medido el 06-09-2026 desde otra
   sesión: el libro pasó de 80 a 81 líneas entre una llamada Bash y la siguiente; dentro de la
   misma llamada el recuento no cambia y da un falso «observador muerto».
6. Cobertura: solo repos git, y la allowlist va por raíz de árbol. `rompelo init` no puede
   alistar un directorio sin `.git` (`~/WERIXO` no lo es, medido el 06-09-2026 con
   `git rev-parse`). Un worktree cuenta como raíz aparte: `~/ClaveON_B2C-rediseno` es un
   worktree de `~/ClaveON_B2C` (`git worktree list`; una auditoría del 06-09 lo dio por «no
   git» porque buscaba un directorio `.git`, y en un worktree `.git` es un fichero). Alistar
   `~/ClaveON_B2C` no cubre al worktree ni al revés para el observador (nivel y perfiles por raíz). Para la
   puerta sí lo cubre desde el 29-12-2026 (INC-2026-0054).

## 10. Fuera de este diseño

Detección de patrones por LLM, resúmenes de transcript, dashboard, servidor, MCP, y cualquier
lectura del contenido de comandos o salidas más allá de recuentos y hashes.

## 11. Orden de trabajo

1. Codex termina el módulo de control positivo (`PROMPT-CODEX.md`), que es lo que el nivel 2 exige.
2. `rompelo observe` + libro + firma + D1 y D2, con la batería del §9.1.
3. Aviso, niveles y `rompelo permiso`.
4. Informe en llano.
5. D3 y nivel 3 (externo), con Strix o Stryker como primer check registrado de perfil.

## 12. Cruce en vivo (05-09-2026)

Implementados §2, §3, §4 (D1 y D2), §5 (niveles 0, 2 y 3), §6 (aviso una vez por patrón y
sesión; `rompelo permiso`) y §7 (adaptadores Claude y Codex). Batería propia:
`tests/rompelo-observe-test.sh`.

El primer cruce real lo hizo el propio observador sin provocarlo: conectado el hook
`PostToolUse` en Claude Code, la sesión que estaba escribiendo esta documentación en
`~/rompelo` recibió el aviso de nivel 2 con los perfiles `junta`, `auth`, `despliegue` y
`secretos`. Dos cosas verificadas a la vez: el camino settings.json → hook → `rompelo observe`
→ `additionalContext` funciona, y D1 tenía un falso positivo: leía las palabras de riesgo en el
**cuerpo de un heredoc** que escribía prosa, no en un comando. Arreglado quitando los cuerpos de
heredoc antes de evaluar D1, con caso en rojo primero.

### 12.1 · Segundo cruce y control negativo con sesiones reales (05-09, mañana)

> 29-10-2026: los cinco transcripts de septiembre ya no existían en el Mac (Claude Code los borra pasados unos 30
> días) y el check llevaba semanas saliendo con 2. Ids fijados de nuevo a cinco sesiones TERMINADAS (`04faba5d,
> 3cb7c6ef, 460c9a22, 7ac1d17a, d2c3609d`) con 8 alarmas medidas, visto fallar con 7. Cuando vuelvan a caducar, el
> guion lo dice y explica cómo refijarlos (`--sesiones 5` sin `--ids`, sobre sesiones terminadas, y el recuento al
> registro). Es un check de esta máquina: `solo_local`.

**El observador nunca había visto fallar un comando en Claude Code.** Un `ls` a una ruta
inexistente, ejecutado a propósito, no dejó línea en el libro. La doc oficial lo dice: `PostToolUse`
«fires after a tool has already executed successfully»; el fallo llega por `PostToolUseFailure`,
con `error` = «Exit code N» y la salida detrás. Sin ese evento, dos de los cuatro patrones de D2
(firma repetida, check en rojo) eran incapaces de saltar en vivo, y los 30 casos de la batería
estaban en verde porque los eventos sintéticos llevaban `exit_code` dentro de `tool_response`,
cosa que Claude Code no manda. Es [INC-2026-0031](../incidents/INC-2026-0031.yaml). Arreglado
(hook `PostToolUseFailure` en el fragmento y en `settings.json`, caso con la forma real visto en
rojo 31/37) y cruzado en vivo: el siguiente `ls` fallido quedó en el libro con código 1 y firma.

Al mirar el libro real salió lo segundo, [INC-2026-0032](../incidents/INC-2026-0032.yaml): el
código de salida se buscaba con una expresión sobre stdout, y un `curl` que imprimía «exit
code: 200» o un `sed` que leía documentación con «Exit code 1» dentro quedaban anotados con
esos códigos; y el aviso del harness «Shell cwd was reset to …», que viene en stderr de todo
comando con `cd`, generaba la misma firma de error en tres comandos correctos seguidos. Cuatro
casos en rojo, arreglo: el código solo de la primera línea y solo con la forma `Exit code N`;
sin firma para un comando que salió bien; avisos del harness fuera de stderr antes de contar.

**Control negativo con sesiones reales (§9.2).** `tests/control-negativo-sesiones.py` reproduce,
desde los transcripts locales de `~/.claude/projects/`, los eventos que el hook habría recibido
(éxito → `PostToolUse` con `{stdout, stderr, interrupted, isImage}`; fallo → `PostToolUseFailure`
con `error`) contra un `ROMPELO_HOME` desechable cuya allowlist contiene los repos de esas
sesiones. No imprime ni guarda texto de comandos ni de salidas. Seis sesiones, unos 2.500 eventos
reproducidos, 38 de ellos fallos:

| Pasada | Alarmas de patrón (D2) | Cuáles |
|---|---|---|
| antes | 7 | `cd` «salió con 0 sin salida» ×3; una captura `.png` escrita 4 veces; un `.md` en Downloads editado 4 veces; `docs/PROBLEMAS.md` ×4; `index.astro` ×4 |
| después | 2 | dos `grep` vacíos seguidos; `index.astro` editado 4 veces sin check |

Las dos que quedan son verdaderas por diseño: una búsqueda que no encuentra nada dos veces es
justo el «limpio que no se distingue de no miré», y cuatro ediciones de código sin un check
entre medias es el patrón de José. Las cinco falsas y su arreglo, cada una con caso en rojo:

- `cd repo && pnpm test` se anotaba como `cd` → `programa()` salta el `cd … &&` inicial.
- «verde ambiguo» contaba cualquier programa callado (`git add`, `mkdir`) → solo buscadores
  (`grep`, `rg`, `find`, `curl`, `git diff`…) y checks.
- «ediciones sin verde» contaba documentación, imágenes y ficheros fuera del repo → solo código
  dentro del repo; `.md`, `.txt`, imágenes y PDF no cuentan.
- La lista de checks verdes era literal (`pnpm test`) y no reconocía `pnpm run check`,
  `astro check`, `scripts/comprobar-*.sh` → expresiones en `CHECKS_VERDES`.
- D1 disparaba `auth` por `grep -rn token src` → los programas de solo lectura (sin redirección,
  `-i`, `tee` ni `xargs`) no cuentan para D1.

Lo que el control negativo enseña sobre D1: salta mucho en sesiones reales (en una sesión con
seis repos, 14 avisos de perfil; `auth` y `secretos` salen en las cinco sesiones, porque en esta
casa `pass show`, `.env` y `session` están en todas partes). Cada aviso sube el repo a nivel 2 y
el gate exige segunda pasada. Es lo diseñado en §4 D1, pero en uso real puede ser el «guardián
que grita siempre» de §1.

**Decisión de José (05-09): un perfil sube el nivel al segundo toque de escritura, no al
primero.** Aplicado: `toques_perfil` en `config/observacion.json` (`_defecto: 2`; `exterior: 1`,
porque una dependencia se añade en un solo comando y es D3). La batería muta el umbral a 1 y a 3
para demostrar que se lee. Medido en las mismas cinco sesiones: avisos de perfil **38 → 32**.
Reduce poco, y conviene saberlo: el ruido no viene de toques sueltos sino de trabajo real que
toca `auth` y `secretos` una y otra vez en varios repos. La siguiente palanca, si sigue
molestando, son perfiles por repo en `config/riesgo.json` (un repo de documentación no tiene
`auth`), o subir el umbral solo para `auth` y `secretos`.

El check `rompelo.control-negativo-sesiones` (solo local; en CI no hay transcripts) exige
**exactamente** las dos alarmas legítimas: un observador que dejara de mirar daría cero y pasaría
un simple «no más de dos». Y si una sesión reproduce fallos y el libro no tiene ningún código
distinto de 0, falla con «el observador no ve los fallos»: visto en rojo con una copia mutada
de `bin/rompelo` que no lee códigos.

### 12.2 · Tarde del 05-09: informe, nivel 3, inglés, disparadores

- §8: el informe de cierre lleva una sección «Qué observó el observador»: nivel, perfiles
  tocados, patrones vistos, permisos pedidos (con fecha y si se recordaron) y si el nivel se bajó a
  mano y por qué. Caso en rojo primero (el informe no los listaba).
- §5 nivel 3: el contrato admite `checks_nivel3` (ids del registro). A nivel 0 y 2 no se exigen ni
  se ejecutan; el aviso de nivel 2 los nombra como disponibles; con `rompelo permiso <patron> si`
  el repo pasa a nivel 3, `rompelo check` los ejecuta y el gate los exige con el prefijo
  «nivel 3:». Siete casos, vistos en rojo.
- Idioma: `ROMPELO_LANG=en` o `"idioma": "en"` en `config/observacion.json` traduce los mensajes
  del gate y del observador (tabla `EN` en `bin/rompelo`; el informe sigue en español). La
  batería comprueba que un bloqueo inglés no lleva restos en español y que sin la variable sigue
  en español.
- §9.3: cada incidente lleva `disparador`; `corpus/TABLA.md` tiene la sección «Qué lo habría
  visto». Seis de 36 no tienen disparador ni gate (clases R, T y A: viven fuera del cierre).

### 12.3 · Codex en vivo (05-09, mediodía, con `codex exec` desde esta sesión)

Codex había fusionado los hooks y dejado el cruce como NO VERIFICADO. Se cruzó desde aquí con
`codex exec` (no interactivo) sobre repos desechables alistados con `rompelo init`:

- **Stop.** Con el contrato sin cumplir, el hook devolvió el bloqueo literal
  «`[rompelo] La tarea CRUCE-CODEX NO puede darse por terminada (1/3)`: check sin ejecutar; junta
  sin cruce real». Codex cumplió el contrato por su cuenta (`rompelo check`, `rompelo cruce`,
  `rompelo close`) y el siguiente Stop fue silencio. Con un modelo instruido para insistir: tres
  bloqueos y a la cuarta el aviso al usuario (`systemMessage`), sin bloquear.
- **La marca del tope no se escribía bajo Codex.** Iba a `tempfile.gettempdir()`, que dentro del
  sandbox de Codex no era escribible (el hook lo tragaba en silencio y cada intento contaba como
  el primero: el tope nunca llegaba). Ahora vive en `state/marcas/stop-<agente>-<sesión>-<tarea>`.
  Medido después: la marca marcó 4 y el cuarto intento no bloqueó.
- **Observador.** `PostToolUse` de Codex llega para cada herramienta (226 comandos Bash de cinco
  sesiones de Codex en el libro antes de este cruce). Todos con código 0, y eso era la pista:
  **Codex no manda código de salida en `tool_response` de Bash.** Corrección de diagnóstico
  (16-09-2026): ese campo es salida del proceso, independientemente de lo que imprima el modelo;
  el código sí existe en eventos estructurados del rollout de 0.154.0. Un `ls /no-existe` quedó anotado como 0
  ([INC-2026-0036](../incidents/INC-2026-0036.yaml)). En aquella implementación quedaba desconocido (`null`) y
  la firma de error salía de la última línea por heurística (`parece_error`: «No such file»,
  «Error», «FAILED», «Traceback»…), documentada como tal. En Codex, «firma repetida» funciona
  por texto; «check en rojo» y «verde ambiguo» **no pueden saltar** porque exigen código. En
  Claude Code sí, por `PostToolUseFailure`. Ese límite histórico queda corregido para el formato
  0.154.0 mediante correlación estructurada, según la sección siguiente.
- Bajo `ROMPELO_DEBUG_FORMA=1`, `rompelo observe` guarda en `state/forma.jsonl` la forma del
  payload (tipo, claves y longitud), identificadores técnicos y procedencia, sin guardar texto.

### INC-0036 · Estado con procedencia (16-09-2026)

Codex y Claude se normalizan por separado. En Codex Bash, ni `Exit code 0` ni un JSON impreso
con `exit_code` son evidencia de estado. El lector acepta únicamente eventos
`event_msg/item_completed/CommandExecution` con sesión, turno e identificador completo exactos,
estado terminal coherente y código entero 0–255. Se comprobó el formato local **0.154.0**;
una versión nueva queda desconocida hasta validar su compatibilidad. Fuente:
[código de Codex](https://github.com/openai/codex/blob/rust-v0.154.0/codex-rs/core/src/tools/context.rs).

El hook lee exclusivamente el `transcript_path` recibido bajo `CODEX_HOME/sessions` o
`archived_sessions`, valida cabecera, propietario, archivo regular y ausencia de enlaces.
Cachea solo metadatos; nunca copia comandos, respuestas o conversación. El libro añade
`fuente_codigo`, `estado_ejecucion`, `motivo_desconocido`, `session_id`, `turn_id` y `tool_use_id`.
Hashes de firma permiten reconciliar sin retener texto. Un código desconocido no reinicia
el contador de ediciones ni cuenta como check verde.

La lectura es incremental, con 4 MiB, 10.000 registros y un presupuesto de 100 ms por pasada
(no es un límite de tiempo real para una llamada al sistema). Líneas autoritativas mayores de
1 MiB se rechazan; registros grandes de conversación/compactación con envelope reconocido se
saltan por bloques. Hay un límite de 10.000 ejecuciones cacheadas y 8 MiB por libro. Superar
un límite degrada cobertura; no fabrica un resultado. El cerrojo del libro espera hasta 0,5 s;
el del estado compartido del repo hasta 5 s, para conservar las actualizaciones concurrentes.
Truncamiento, rotación, duplicados contradictorios y JSON incompleto están cubiertos.

Los resultados pendientes se reconcilian al observar otras herramientas y antes de Stop,
actualizando la entrada original y su orden, sin duplicar patrones. Stop avisa si quedan códigos
no verificados; el gate mantiene sus checks propios y puede exigir segunda pasada por los
patrones recuperados. Los libros anteriores sin procedencia no se reinterpretan.

La [documentación oficial](https://learn.chatgpt.com/docs/hooks) advierte que el transcript no
es una API estable. No se presupone cobertura de subagentes, sesiones remotas ni versiones
distintas. Si falta una identidad exacta, el resultado es desconocido. La corrección nativa
de Codex que entregue el estado directamente permitiría sustituir este lector.

Pruebas: `python3 tests/codex-status-test.py` (también incluida en la batería del observador).
Prueba nativa optativa, con clientes ya autenticados y hooks existentes:
`python3 tests/codex-native-test.py --evidence <directorio-nuevo>`.
Esta última usa sesiones desechables y consumo de los clientes; no se ejecuta en la batería ordinaria.

### 12.4 · Uso real sobre ClaveON y nivel 3 con herramientas de verdad (05-09, tarde)

Sobre un worktree desechable de `ClaveON_B2C` (`main`, `aee38da`), para no ensuciar el árbol que
comparten dos sesiones. Contrato `CLAVEON-USO-01` con los checks reales del registro local
(`claveon.typecheck`, `claveon.build`, `claveon.test`) y dos de nivel 3 registrados hoy:
`claveon.gitleaks` (gitleaks 8.30, `dir . --redact`) y `claveon.shellcheck` (0.11, los 22
guiones de `scripts/`).

- Gate antes de nada: bloqueo con los dos checks sin ejecutar. Después de `rompelo check`
  (tres verdes, 19 s): silencio.
- `pnpm test` en rojo la primera vez: siete pruebas leen `dist/`, y el worktree no tenía build.
  Fallan en voz alta, no en silencio, así que está bien; pero el orden importa y el contrato lo
  fija: `build` antes de `test`.
- `rompelo permiso herramientas-externas si --recordar` → nivel 3 → el gate exige los dos
  checks externos → `rompelo check` los ejecuta. **Los dos en rojo con hallazgos reales:**
  gitleaks, 5 (cuatro son marcadores de posición en documentación, `TU_VERIFY_TOKEN` y
  similares, y uno es la clave **publicable** de Stripe, pública por diseño); ShellCheck, 12
  avisos en 8 guiones (`SC2155` ×5, `SC1090` ×5, `SC2034` ×2).
- Lección de diseño que sale de aquí: un hallazgo de una herramienta se adjudica **en la
  configuración de la herramienta** (`.gitleaks.toml` con allowlist, directivas de ShellCheck),
  no en el contrato. `hallazgos` con `rechazado` no pone en verde un check rojo, y no debe:
  «rojo es rojo». Lo que sí queda a cargo de ClaveON: la allowlist de gitleaks y los 12 avisos.
- El motivo del gate a nivel 3 por permiso decía «nivel 2 ()»; ahora dice el nivel real y «por
  permiso, sin patrones». Caso en rojo primero.
- Los motivos que salen del estado del repo decían «observación: nivel 2 (…)» y «la tarea tocó rutas
  de junta», y no era la tarea: el 17-09 una tarea que solo tocaba README.md los recibió por un estado
  del 16-09. Ahora dicen «el repo está en nivel 2 desde <fecha> (perfiles …; patrones …)» y «el repo
  tiene perfil `junta` desde <fecha>»; la fecha es `nivel_desde` (escrita al subir), la del permiso
  activo a nivel 3, o «desde una tarea anterior». Cinco casos en rojo primero en la batería del Stop,
  dos en la del observador.
- Perfiles por repo, implementados: `por_repo` en `config/riesgo.json` o en
  `config/riesgo.local.json` (sin versionar) apaga o cambia un perfil para una ruta. Tres casos.

Limpieza: nivel bajado con motivo, worktree quitado, allowlist y ruta confiada del shim de git
restauradas. Los dos checks de nivel 3 quedan en `checks/registry.local.json`.

Pendiente de este diseño: §4 D3 más allá del perfil `exterior`. NO VERIFICADO: nada de esta
sección; lo de ClaveON (allowlist de gitleaks, avisos de ShellCheck) es trabajo suyo.


### 12.5 · Codex `apply_patch` medido y permisos con alcance (07-09-2026)

**apply_patch.** Las sesiones reales de Codex guardadas en `state/sesiones/` tenían 64 eventos
`apply_patch` con `ficheros` vacío: el observador no veía ninguna edición de Codex (RMP-019 de la
auditoría). La doc oficial (developers.openai.com/codex/hooks, leída el 07-09) dice: «`Bash` and
`apply_patch` use `tool_input.command`». Medido con **codex-cli 0.153.4** en un repo desechable con
`.codex/hooks.json` de proyecto apuntando al binario de desarrollo (`codex exec -s workspace-write
--dangerously-bypass-hook-trust`, sin tocar `~/.codex/`): `tool_input` solo trae `command` (el
parche); `tool_response` es texto y su primera línea es «Exit code 0». Un `ls` fallido llegó, como
en 12.3, como texto sin línea de código (código desconocido, firma por heurística). Ahora
`evento_desde_hook` extrae las rutas de `*** Add|Update|Delete File:` y `*** Move to:`, las hace
absolutas y reales respecto al `cwd` del evento, y el cuerpo del parche no entra en `riesgo_texto`
(un parche a `docs/nota.md` que habla de `functions/api` no toca la junta). Se guarda solo la forma
del payload, nunca el texto. NO VERIFICADO: la Parte 3 del adaptador Codex con el binario nuevo en
la instalación real de José (`~/.codex/hooks.json` apunta a `~/rompelo`, que no cambia hasta el
merge).

**hookEventName.** La respuesta del observador lleva el evento que llegó (`PostToolUse` o
`PostToolUseFailure`), como documenta Claude Code para la salida de `PostToolUseFailure` (RMP-011).
NO VERIFICADO en cliente real: que Claude Code acepte la respuesta con ese nombre (antes devolvía
`PostToolUse` a ambos y el aviso llegaba; el cambio sigue la doc, no una medición).

**Permisos (RMP-009).** `state/repos/<hash>.json` guarda `permisos` como lista de
`{patron, tarea, recordar, fecha, revocado}`. Activo = no revocado y (recordado o de la tarea
actual). Un permiso cuyo patrón es un id de `checks_nivel3` autoriza solo ese check; un patrón
general, todos. `permiso <x> no` marca `revocado` y el check queda **pendiente** (motivo propio en
el gate) hasta `permiso <x> si` o una `excepciones` en el contrato. El nivel 3 ya no se guarda: se
calcula (`nivel_efectivo`), y un `nivel: 3` de formato anterior no vale por sí solo. `nivel bajar`
también vacía los permisos. `obligaciones_efectivas` (que escribe `close`) incluye `permisos`.

### 12.6 · Ventana entre sesiones y retención (07-09-2026, RMP-013)

§2 hablaba de «las últimas 24 h del repo» y el código miraba solo el libro de la sesión actual. Ahora
`otras_sesiones()` suma los eventos de los demás libros de `state/sesiones/` con el mismo `repo` y `t` dentro
de `ventana_horas` (config/observacion.json, 24 por defecto, 0 apaga). Un worktree es otra raíz y no se mezcla;
otro repo tampoco. `rompelo state prune --dias N [--dry-run]` existe y borra libros y marcas por mtime; nunca
`state/repos/` (nivel, perfiles, permisos), `forma.jsonl`, `observe.err` ni la evidencia. Batería: firma
repartida entre Claude y Codex salta; un fallo de hace 30 h no; otro proyecto no contamina; `ventana_horas: 0`
apaga; prune previsualiza, borra lo viejo, conserva lo reciente y rechaza `--dias 0`.
