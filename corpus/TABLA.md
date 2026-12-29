# Corpus de fallos reales · tabla generada

Generado desde `incidents/` (53 incidentes). No editar a mano: `python3 bin/rompelo-corpus.py`. «Declarada» es una etiqueta del YAML; «demostrada» exige un campo `regresion` con la prueba que lo caza.

## Lo que decide

Clases: **S** señal disponible al Stop · **T** en el momento de la herramienta (PreToolUse) · **C** contexto o ámbito · **A** auditoría/adjudicación · **R** runtime, después de desplegar · **I** instrumento: la comprobación no podía fallar · **M** mixto.

| Pregunta | Recuento |
|---|---|
| Reparto por clase | **A**: 2 · **C**: 8 · **I**: 28 · **M**: 3 · **R**: 2 · **S**: 6 · **T**: 4 (de 53) |
| Cobertura DECLARADA del Stop gate sobre la clase S (`spike_cubre: sí`, anotado a mano) | **5 de 6** |
| Cobertura declarada sobre TODOS (no es la métrica, se deja por honestidad) | sí: 15 · parcial: 8 · no: 30 |
| Cobertura DEMOSTRADA (incidentes con `regresion` que nombra una prueba reproducible) | **14 de 53** |
| ¿Cuántos tienen ya un control hoy? | sí: 22 · parcial: 11 · **no: 20** |

## Por tipo de gate que lo habría cazado

| Gate | Incidentes | Existe hoy |
|---|---|---|
| `instrumento-control-positivo` | 20 (0006, 0013, 0016, 0017, 0018, 0019, 0020, 0022, 0023, 0025, 0029, 0030, 0031, 0032, 0033, 0035, 0036, 0037, 0038, 0046) | no, parcial, sí |
| `deriva-generada` | 4 (0002, 0003, 0012, 0026) | parcial, sí |
| `pretooluse-destructivo` | 3 (0001, 0007, 0008) | no, sí |
| `stop-junta` | 3 (0004, 0014, 0027) | no, parcial |
| `stop-checks` | 3 (0005, 0021, 0028) | parcial, sí |
| `stop-prueba-toca-diff` | 2 (0011, 0024) | no |
| `plausibilidad-fisica` | 2 (0039, 0043) | no |
| `stop-hallazgos` | 1 (0009) | no |
| `alerta-operacional` | 1 (0010) | sí |
| `ledger-auditoria` | 1 (0015) | no |
| `stop-check-registrado` | 1 (0034) | parcial |
| `control-obligatorio` | 1 (0040) | no |
| `control-en-dos-direcciones` | 1 (0041) | no |
| `verificar-la-pagina-antes-de-medirla` | 1 (0042) | no |
| `leer-el-contenido-antes-de-medirlo` | 1 (0044) | no |
| `correr-el-detector-sobre-codigo-real` | 1 (0045) | sí |
| `contraste-sobre-imagen` | 1 (0047) | no |
| `contrato-por-sesion` | 1 (0048) | no |
| `observador-escritura` | 1 (0049) | sí |
| `check-sin-repetir` | 1 (0050) | sí |
| `cruce-sin-argv` | 1 (0051) | sí |
| `contrato-en-conflicto` | 1 (0053) | sí |
| `copia-de-trabajo-alistada` | 1 (0054) | sí |

## Qué lo habría visto (observación + gate)

Anotado en cada incidente (`disparador`, docs/observacion.md §9.3). Sin disparador ni gate: **7 de 53** (0006, 0007, 0009, 0010, 0015, 0026, 0037): clases R, T y A, que viven fuera del cierre de una tarea.

| Id | Clase | Disparador |
|---|---|---|
| 0001 | T | D1 secretos (el comando lleva `pass show`/`.env`); T: PreToolUse existente |
| 0002 | M | D1 despliegue + gate cruce de junta (el guion desplegado no era el versionado) |
| 0003 | C | D3 afirmaciones con estado y fuente |
| 0004 | S | gate toca_junta: cruce real después del último cambio |
| 0005 | S | gate check registrado de humo en navegador con min_lineas; ningún patrón D2 |
| 0006 | M | ninguno (R: se ve en ejecución, semanas después) |
| 0007 | T | ninguno (T: solo un PreToolUse lo para) |
| 0008 | T | D1 datos (psql/migración) → cruce y segunda pasada; no impide la escritura |
| 0009 | A | ninguno (A: adjudicación) |
| 0010 | R | ninguno (R: alerta de ejecución, fuera del gate) |
| 0011 | S | gate exige_prueba_en_diff |
| 0012 | C | D1 despliegue → cruce real; D3 para la afirmación «sale sobre main» |
| 0013 | C | D3 afirmación «no existe copia» con fuente y ámbito |
| 0014 | R | D1 junta (n8n/credencial) → cruce real tras el cambio |
| 0015 | A | ninguno (A: revisión humana) |
| 0016 | I | control positivo del check (Parte 2 de PROMPT-CODEX) |
| 0017 | I | triestado en el registro (2 = no pude mirar) |
| 0018 | I | min_lineas + triestado (un 0 sin salida no es verde) |
| 0019 | I | min_lineas («no tests» sin salida útil) |
| 0020 | I | D2 check-en-rojo (el mismo check rojo dos veces) |
| 0021 | S | D2 firma-repetida (el mismo error tres veces en el día) |
| 0022 | I | control positivo de la mutación (la batería exige ver la mutación aplicada) |
| 0023 | I | control positivo de la mutación (ver rojo, no solo ver cambio) |
| 0024 | S | control positivo tras refactor de la prueba |
| 0025 | I | control positivo con el caso malo real (&mdash;) |
| 0026 | C | ninguno (C: la regla existía; solo el gate la hace ejecutable) |
| 0027 | M | D1 junta (workflow n8n) → cruce real; D3 sobre el canon |
| 0028 | S | gate check registrado (shellcheck instalado y no usado) |
| 0029 | I | batería en rojo primero (huella sobre contenido) |
| 0030 | I | batería en rojo primero (hash del contrato en el cierre) |
| 0031 | I | cruce en vivo del observador (un ls fallido sin línea en el libro) |
| 0032 | I | control negativo con sesiones reales (libro con códigos imposibles) |
| 0033 | I | control positivo contando lo que el guardián VIO (7 secciones), visto en rojo con una etiqueta quitada |
| 0034 | I | gate con check registrado que mira lo que sale (render), no la presencia; el observador no lo ve |
| 0035 | I | control positivo por mutación (quitar el prefijo CSS) visto en rojo; sin él, la cobertura del requisito es cero y nadie lo sabe |
| 0036 | I | Control negativo real por agente con fallos conocidos: contar resultados y procedencia; una distribución sin fallos solo es indicio, no prueba por sí sola. |
| 0037 | I | ninguno del observador; lo caza el diseño del CLI (argumento desconocido = error) y el caso en rojo |
| 0038 | I | candidato: código distinto de 0 con la última línea de stdout coincidiendo con el resumen de verde del propio check (`todos en verde`) |
| 0039 | I | medición de tiempo con más de una fuente de reloj en el mismo experimento |
| 0040 | I | prueba de comportamiento dependiente de una posición de scroll |
| 0041 | I | medir una animación escalonada o con retardo leyendo un único elemento |
| 0042 | I | extraer datos de una URL externa sin comprobar que la página es la buena |
| 0043 | I | medir el estado visible de una página con animación de entrada |
| 0044 | I | extracción automatizada sobre sitios con detección de bots |
| 0045 | I | añadir una regla de detección estática |
| 0046 | I | medir color computado cuando la hoja usa oklch, lab, color-mix o hsl |
| 0047 | I | texto posicionado sobre una imagen o un canvas |
| 0048 | C | candidato: dos `session_id` distintos con Stop sobre la misma raíz y el mismo id de tarea en menos de una hora |
| 0049 | I | varios Read del mismo fichero seguidos (leer un fichero largo por trozos) |
| 0050 | C | dos ids del contrato efectivo con el mismo argv y cwd; evidencia verde con la huella actual al lanzar check |
| 0051 | T | un cruce con `bash -c` y una variable de entorno expandida en el argumento |
| 0053 | C | dos ramas que abren contrato y lo commitean; una trae a la otra |
| 0054 | C | orden de entrega cuya carpeta es una copia de trabajo de un repo alistado que no está en la allowlist |

## Los incidentes

| Id | Fecha | Clase | Señal disponible al Stop | Gate | Existe hoy | Spike |
|---|---|---|---|---|---|---|
| 0001 | 2026-08-13 | T | ninguna al Stop: el secreto ya estaba impreso al ejecutar el comando | `pretooluse-destructivo` | sí | no |
| 0002 | 2026-08-13 | M | solo si un check compara lo desplegado con origin/main (no existía); la prueba unitaria daba verde | `deriva-generada` | sí | parcial |
| 0003 | 2026-08-13 | C | ninguna: el error vive en documentos leídos como verdad | `deriva-generada` | parcial | no |
| 0004 | 2026-08-31 | S | una petición real al endpoint desplegado devolvía 403 desde el primer día | `stop-junta` | parcial | sí |
| 0005 | 2026-09-04 | S | abrir la página en un navegador lanzaba el ReferenceError | `stop-checks` | parcial | sí |
| 0006 | 2026-08-31 | M | un control positivo del vigilante (VENTANA=1) lo habría delatado al escribirlo | `instrumento-control-positivo` | sí | parcial |
| 0007 | 2026-08-31 | T | ninguna al Stop: el borrado ocurre al ejecutar el comando | `pretooluse-destructivo` | no | no |
| 0008 | 2026-08-24 | T | ninguna al Stop: la escritura ocurre al ejecutar el comando | `pretooluse-destructivo` | no | no |
| 0009 | 2026-08-27 | A | el hallazgo existía por escrito desde el 22-08 sin disposición | `stop-hallazgos` | no | sí |
| 0010 | 2026-08-27 | R | ninguna al Stop: los fallos ocurren días después en producción | `alerta-operacional` | sí | no |
| 0011 | 2026-09-03 | S | el diff añadía código y ningún fichero de prueba cambiaba | `stop-prueba-toca-diff` | no | sí |
| 0012 | 2026-09-03 | C | ninguna medible en el árbol: la afirmación era sobre otro ámbito (el despliegue) | `deriva-generada` | parcial | no |
| 0013 | 2026-08-14 | C | ninguna: búsqueda en un ámbito y afirmación sobre otro | `instrumento-control-positivo` | parcial | no |
| 0014 | 2026-08-27 | R | el ciclo de verificación pasó; el token caducó 15 minutos después | `stop-junta` | no | no |
| 0015 | 2026-09-03 | A | mismo commit, dos conclusiones; sin ledger no hay señal comparable | `ledger-auditoria` | no | parcial |
| 0016 | 2026-09-04 | I | sí: el validador rechazaba código correcto, bastaba un control positivo | `instrumento-control-positivo` | no | no |
| 0017 | 2026-09-04 | I | sí: stderr no vacío junto a un código de hallazgo | `instrumento-control-positivo` | parcial | no |
| 0018 | 2026-09-04 | I | sí: salida vacía en una orden que siempre imprime | `instrumento-control-positivo` | sí | sí |
| 0019 | 2026-09-04 | I | sí: 0 pruebas ejecutadas | `instrumento-control-positivo` | sí | sí |
| 0020 | 2026-09-04 | I | sí: el mensaje decía timed out | `instrumento-control-positivo` | no | no |
| 0021 | 2026-09-04 | S | sí: el patrón es grepeable | `stop-checks` | sí | sí |
| 0022 | 2026-09-04 | I | sí: hash igual antes y después | `instrumento-control-positivo` | sí | sí |
| 0023 | 2026-09-04 | I | sí: el patrón que se busca no casaba con el mutante | `instrumento-control-positivo` | sí | sí |
| 0024 | 2026-09-04 | S | sí: el diff toca ficheros de prueba | `stop-prueba-toca-diff` | no | parcial |
| 0025 | 2026-09-04 | I | sí: la entidad estaba en el fichero | `instrumento-control-positivo` | no | no |
| 0026 | 2026-09-04 | C | no: la señal es la ausencia de un check | `deriva-generada` | parcial | no |
| 0027 | 2026-09-04 | M | no del todo: la señal está en el sistema, no en el árbol | `stop-junta` | no | parcial |
| 0028 | 2026-09-04 | S | sí: ShellCheck instalado y no ejecutado | `stop-checks` | sí | sí |
| 0029 | 2026-09-05 | I | sí: el propio hook bloqueó con «cambios posteriores al cierre» sobre un árbol limpio | `instrumento-control-positivo` | sí | no |
| 0030 | 2026-09-05 | I | sí: el contrato y la evidencia de cierre no coincidían y nadie lo comparaba | `instrumento-control-positivo` | sí | no |
| 0031 | 2026-09-05 | I | no: el libro se llenaba de líneas con código 0 y nada parecía incoherente | `instrumento-control-positivo` | sí | no |
| 0032 | 2026-09-05 | I | sí: la firma repetida sobre comandos con código 0 era contradictoria, pero nadie comparaba firma con código | `instrumento-control-positivo` | sí | no |
| 0033 | 2026-09-05 | I | no: el guardián pasaba y nada parecía incoherente; solo se vio mutando (quitar una etiqueta) y viendo que seguía verde | `instrumento-control-positivo` | parcial | no |
| 0034 | 2026-09-05 | I | no: las pruebas eran del tipo equivocado para el fallo que perseguían | `stop-check-registrado` | parcial | parcial |
| 0035 | 2026-09-05 | I | no | `instrumento-control-positivo` | parcial | no |
| 0036 | 2026-09-05 | I | sí: 226 comandos sin un solo fallo es una distribución imposible, pero nadie la miraba | `instrumento-control-positivo` | parcial | parcial |
| 0037 | 2026-09-06 | I | no: el gate lee la evidencia por check y la evidencia era real; el engaño estaba en lo que el operador creía haber pedido | `instrumento-control-positivo` | sí | sí |
| 0038 | 2026-09-06 | I | no: el gate no lee envoltorios; lee la evidencia de cada check | `instrumento-control-positivo` | no | parcial |
| 0039 | 2026-09-07 | I | ninguna: el número tenía buena pinta y la conclusión era coherente | `plausibilidad-fisica` | no | no |
| 0040 | 2026-09-07 | I | ninguna: cuatro fallos consistentes parecen un hallazgo sólido | `control-obligatorio` | no | no |
| 0041 | 2026-09-07 | I | ninguna: los dos casos coincidían, que es justo lo que se quería descartar | `control-en-dos-direcciones` | no | no |
| 0042 | 2026-09-07 | I | ninguna: todos los campos venían rellenos y con valores razonables | `verificar-la-pagina-antes-de-medirla` | no | no |
| 0043 | 2026-09-07 | I | ninguna: siete sitios coincidían, lo que refuerza la confianza en el error | `plausibilidad-fisica` | no | no |
| 0044 | 2026-09-07 | I | ninguna: los números eran plausibles en aislamiento | `leer-el-contenido-antes-de-medirlo` | no | no |
| 0045 | 2026-09-07 | I | el hallazgo era correcto en forma y falso en contenido | `correr-el-detector-sobre-codigo-real` | sí | no |
| 0046 | 2026-09-07 | I | ninguna: trece fallos coherentes parecen un diseño malo, no un medidor roto | `instrumento-control-positivo` | sí | no |
| 0047 | 2026-09-07 | I | ninguna: el verificador ya tenía control positivo y lo pasaba | `contraste-sobre-imagen` | no | no |
| 0048 | 2026-09-07 | C | sí, pero de la tarea equivocada: el bloqueo es legítimo para el contrato que hay, no para el trabajo de quien lo recibe | `contrato-por-sesion` | no | no |
| 0049 | 2026-10-29 | I | ninguna: es ruido del propio observador, no de la tarea | `observador-escritura` | sí | sí |
| 0050 | 2026-10-28 | C | ninguna: todo verde, solo más lento | `check-sin-repetir` | sí | sí |
| 0051 | 2026-09-18 | T | ninguna | `cruce-sin-argv` | sí | sí |
| 0053 | 2026-12-24 | C | sí, pero ilegible: el bloqueo era legítimo (no hay contrato que leer) y su texto no decía ni qué pasaba ni qué hacer | `contrato-en-conflicto` | sí | no |
| 0054 | 2026-12-29 | C | ninguna | `copia-de-trabajo-alistada` | sí | sí |

## Títulos

- **0001** · Tres credenciales impresas en el chat al trazar un guion con bash -x (`~/ClaveON_B2C/docs/incidente-2026-08-13-fuga-credenciales.md`)
- **0002** · El guion de copias versionado no era el desplegado, y su test llevaba meses en verde (`~/ClaveON_B2C/docs/PROBLEMAS.md#A7`)
- **0003** · Seis documentos canónicos decían cosas falsas y cada error de método del día salió de fiarse de uno (`~/ClaveON_B2C/docs/PROBLEMAS.md#A8 y`)
- **0004** · Newsletter desplegado cinco días sin dar de alta a nadie, doce altas rechazadas con 403 (`memoria feedback_el_fallo_vive_en_la_junta; PROBLEMAS.md N82`)
- **0005** · La página del QR rota con 964 pruebas en verde, build y astro check limpios (`memoria feedback_probar_ejecutando_no_leyendo`)
- **0006** · El reconciliador de leads gritaba en falso cada lunes y mandaba a mirar un DLQ vacío (`memoria project_claveon_reconciliador_falso_positivo`)
- **0007** · git stash -u con pathspec dijo «No local changes to save» y borró ficheros sin rastrear (`memoria feedback_git_stash_u_pathspec_borra`)
- **0008** · 47 filas de producción modificadas al probar un backfill «dentro de una transacción» mal atada (`memoria feedback_nunca_probar_escrituras_contra_produccion`)
- **0009** · El fallback del switch enviaba lo que no entendía a «descartado»; visto el 22-08, archivado sin responder, mordió el 27-08 (`~/ClaveON_B2C/docs/PROBLEMAS-RESUELTOS.md#N66; ERRORLOG P16`)
- **0010** · Catorce ejecuciones fallidas del asistente en catorce días y ningún aviso a nadie (`~/ClaveON_B2C/docs/PROBLEMAS-RESUELTOS.md#N41`)
- **0011** · Cierre automático de lead entregado con 575 pruebas en verde y ninguna tocaba la línea nueva (`memoria feedback_medir_antes_de_afirmar (caso 3)`)
- **0012** · «Estos commits salen sobre main sin depender del rediseño»: cierto para el código, falso para el despliegue (`memoria feedback_medir_antes_de_afirmar (caso 4)`)
- **0013** · «No existe copia de la clave GPG», medido solo en este Mac; había una en un disco externo desde hacía 42 días (`memoria feedback_medir_y_afirmar_mismo_ambito; PROBLEMAS.md C3`)
- **0014** · Cambio de servidor MCP de Zoho: URL cambiada en tres nodos y la credencial seguía apuntando al viejo; la reconexión duró quince minutos (`~/ClaveON_B2C/docs/PROBLEMAS-RESUELTOS.md#N72`)
- **0015** · La auditoría del 02-09 dio por revisadas las páginas de barrio; al día siguiente, sobre el mismo commit, compartían el 58 % del texto (`memoria feedback_medir_antes_de_afirmar (regla 6)`)
- **0016** · node -c validaba código de un nodo n8n que el runtime envuelve en una función: fallaba con código bueno y pasaba código malo (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0017** · un guardián de tres estados (0 coinciden, 1 no, 2 no pude mirar) murió por una variable sin definir y salió con 1: «producción se ha separado del repo» cuando no llegó a mirar (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0018** · pnpm audit salió con 0 tras un TimeoutError: nunca llegó al registro; un wc -l da 0 porque la orden falló (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0019** · vitest dijo «no tests» con el fichero roto de sintaxis y se leyó como 0 fallos (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0020** · una prueba que lanza 54 procesos tardaba 3 s sola y agotaba el plazo de 5 s bajo carga, saliendo como fallo con mensaje «timed out» que en el listado se ve igual que un rojo real (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0021** · variable pegada a carácter multibyte («$nombre») bajo set -u; arreglada tres veces en el mismo día, la tercera dentro de la biblioteca escrita para evitarlo. La misma sesión rompelo cayó en el mismo fallo con «$CMD» (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0022** · la mutación no se aplicó: el replace no casó, el fichero quedó intacto, la prueba siguió verde y se iba a anotar «la prueba lo caza». Dos veces. También en rompelo hoy (sed sobre - true que el YAML guardaba entrecomillado) (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0023** · la mutación se aplicó pero no creó el fallo: se escribió $VAR días con espacio para probar «variable pegada»; el fichero cambió, la prueba pasó y se concluyó «mi prueba es floja» (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0024** · un refactor de rendimiento de una prueba es donde deja de mirar sin que nadie lo note; se volvieron a aplicar las mutaciones y seguían cazándose (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0025** · el patrón buscaba el guion largo como carácter (—) y el escrito como entidad (&mdash;) sobrevivió (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0026** · cinco de los fallos del día estaban escritos en las reglas del proyecto antes de empezar; escribir la regla no es aplicarla (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0027** · se retiró el nodo que mandaba un SMS; el canon seguía diciendo que ese aviso sale por SMS, el workflow preparaba el texto y su guardián seguía en verde confirmando que los dos textos coincidían. Un guardián impecable vigilando algo que ya no ocurre (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0028** · se copió la convención de otro guardián del repo y se propagó su fallo con confianza; ShellCheck estaba instalado y no se había pasado (`relato de la sesión rootml-de (backend ClaveON), mensaje entre sesiones del 04-09-2026; no reproducido aquí`)
- **0029** · La huella de rompelo cambiaba al commitear un fichero nuevo con el mismo contenido: el gate reabría la tarea sin que nada hubiera cambiado (`propio; bloqueo en vivo del hook Stop de rompelo en ~/rompelo, commit c77ffcf`)
- **0030** · Una tarea cerrada aceptaba un check obligatorio nuevo sin ejecutarlo: el contrato no formaba parte de la huella de cierre (`hallazgo de Codex al revisar rompelo (bin/rompelo:217), reproducido aquí con un caso en la batería`)
- **0031** · El observador nunca veía un comando fallar en Claude Code: PostToolUse solo se dispara tras éxito y el fallo va por PostToolUseFailure (`cruce en vivo en la sesión 538801e8 (un `ls` a una ruta inexistente no dejó línea en el libro) + doc oficial code.claude.com/docs/en/hooks.md: «PostToolUse hooks fire after a tool has already executed successfully» y «For Bash and PowerShell, a command that ran and exited produces a first line Exit code N» (PostToolUseFailure)`)
- **0032** · Códigos de salida inventados desde el texto: «exit code: 200» en un stdout y «Exit code 1» dentro de un documento se leían como códigos, y el aviso «Shell cwd was reset» del harness se firmaba como error (`libro real de la sesión 7ae11a81 (código 200 en un comando que salió bien) y de la sesión 538801e8 (códigos 2 y 1 al leer documentación con sed; la misma firma de error en tres comandos correctos seguidos); transcript 7ae11a81: los 35 resultados correctos con stderr eran solo el aviso de cwd`)
- **0033** · El guardián legal de la «Anzeige» contaba rejillas con una cadena literal; una clase añadida delante le quitó una sección y habría dado verde con una etiqueta de menos (§ 5a Abs. 4 UWG) (`relato de la sesión redesign-status-compact (ClaveON_B2C-rediseno), mensaje entre sesiones del 05-09-2026 enviado por José; visto en rojo a propósito por esa sesión partiendo de verde; no reproducido aquí`)
- **0034** · Once pruebas de contenido en verde sobre un correo ilegible: los helpers escapaban el HTML que recibían y treinta líneas de <div style=…> salían como texto visible (`relato de la sesión redesign-status-compact (ClaveON_B2C-rediseno), mensaje entre sesiones del 05-09-2026 enviado por José; visto en rojo a propósito por esa sesión partiendo de verde; no reproducido aquí`)
- **0035** · Quitado el prefijo de especificidad de .rga-article .hw-ad-label y la suite siguió verde: la palabra «Anzeige» seguía en la página pero con tinta y márgenes de párrafo, cumplida en presencia e incumplida en forma (`relato de la sesión redesign-status-compact (ClaveON_B2C-rediseno), mensaje entre sesiones del 05-09-2026 enviado por José; visto en rojo a propósito por esa sesión partiendo de verde; no reproducido aquí`)
- **0036** · Codex omite el estado estructurado en el hook de Bash; interpretar stdout como código producía falsos éxitos (`Reproducción original 05-09: 226 comandos sin fallos registrados y un ls roto como 0. Diagnóstico corregido el 16-09: código oficial y sesiones nativas Codex 0.154.0 prueban que el hook entrega stdout independientemente de text(r.output); el rollout contiene CommandExecution con exit_code. Tres salidas engañosas reproducían falsos ceros.`)
- **0037** · `rompelo check no.existe.jamas` ejecutaba los cinco checks del contrato, imprimía «todos en verde» y salía 0: el argumento se descartaba en silencio y la salida decía «hice lo que pediste» habiendo hecho otra cosa (`auditoría de rompelo desde otra sesión de Claude Code el 06-09-2026 (mensaje entre sesiones); reproducido aquí en un ROMPELO_HOME desechable: `check no.existe.jamas` tocó el canario de otro check y salió 0`)
- **0038** · Suite de cinco checks en verde reportada como «failed with exit code 1»: el envoltorio `for … do …; [ $RC -ne 0 ] && echo …; done` terminaba con un test falso como última sentencia y el código del guion no era el del trabajo (`relato de la sesión que auditó rompelo el 06-09-2026 (mensaje entre sesiones): Claude Code notificó exit 1 con los cinco checks en verde; el `[ … ] &&` como última sentencia del bucle devolvía 1`)
- **0039** · Comparativa de rendimiento falsa: gsap.ticker entrega segundos y requestAnimationFrame milisegundos (`~/tails/skills/tails/references/08-collisions.md § 1`)
- **0040** · Prueba de position:sticky que nunca alcanzó el punto de pegado (`~/tails/skills/tails/references/08-collisions.md § 2`)
- **0041** · Prueba de prefers-reduced-motion leyendo el primer elemento de un stagger (`~/tails/skills/tails/references/08-collisions.md § 5`)
- **0042** · Tipografía de una página 404 medida como si fuera la home del estudio (`~/tails/docs/research/2026-09-07-landscape.md § 9`)
- **0043** · Cargador medido como si fuera el diseño: contrastes tipográficos por debajo de 1:1 (`~/tails/skills/tails/references/04-typography.md § Method note`)
- **0044** · Mensaje de navegador no soportado medido como diseño de un estudio (`~/tails/skills/tails/references/04-typography.md § Method note`)
- **0045** · Regla de detección sin excepción documentada: #fff bajo mix-blend-mode (`~/tails/checks/slop.mjs · regla pure-black-white`)
- **0046** · Verificador de contraste que parsea oklch() como si fuera rgb(): trece fallos imposibles (`~/tails/skills/tails/references/11-verify.md § 8`)
- **0047** · Contraste de texto sobre fotografía medido contra el fondo CSS: verde falso en el elemento más visible (`~/tails/skills/tails/references/11-verify.md § 9`)
- **0048** · Dos sesiones en el mismo repo comparten el contrato: una queda bloqueada por la tarea de la otra (`relato de la sesión rootml-0e (Opus 5) el 07-09-2026, mensaje entre sesiones; reproducido aquí mismo: la sesión que insertó el corpus recibió el bloqueo del contrato ROMPELO-CODEX-03, cerrado por Codex`)
- **0049** · El observador contó cuatro lecturas (Read) de un fichero como «editado 4 veces sin un check en verde» (`visto en vivo en esta sesión (Fable, ~/rompelo): cuatro Read paralelos de bin/rompelo para leerlo entero; el PostToolUse respondió con el aviso de nivel 2 y escribió `ediciones-sin-verde` en el estado del repo. Cinco repos del estado llevaban ese patrón sin que nadie supiera si era real`)
- **0050** · En un worktree, `rompelo init` estrenó ids gemelos y la suite de seis minutos corrió dos veces por check (`sesión de ClaveON del 28-10-2026 (worktree ClaveON_B2C-umland): evidencia de despliegue-preise-widerruf-rediseno con claveon.test (196,6 s, por obliga) y claveon_b2c-umland.test (161 s, del contrato), ambos `pnpm test`; José: «roba demasiado tiempo»`)
- **0051** · `rompelo cruce` reimprimía el argv entero: un token del vault expandido en el comando salió al chat (`ClaveON, 18-09-2026 (docs/PROBLEMAS.md N96.14): `rompelo cruce -- bash -c "curl -H 'X-Api-Token: $T' …"` respondió «cruce OK: bash -c curl -H 'X-Api-Token: yICe…'»; hubo que rotar el token admin de Invoice Ninja`)
- **0053** · El contrato en conflicto de git salía como un error crudo de JSON y bloqueaba el turno sin decir la salida (`medido el 24-12-2026 en un repositorio real con `git merge-tree` sobre los dos padres de cada fusión de 14 días: 144 fusiones, 27 con conflicto, 17 de ellas en `.rompelo/task.json` (15 solo en ese fichero); reproducido en un repositorio desechable: dos ramas abren contrato y lo commitean y, al traer una a la otra, `AA .rompelo/task.json``)
- **0054** · Una fusión hecha desde una copia de trabajo sin `init` pasó sin que la puerta dijera nada (`uso real, 29-12-2026: `gh pr merge` lanzado desde un `git worktree` nuevo de un repo alistado; un rato después, el mismo tipo de orden desde la carpeta principal sí se denegó`)
