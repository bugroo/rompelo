#!/usr/bin/env python3
"""Cada regla de la puerta ante texto citado, vista fallar (23-12-2026).

`partes_ejecutables` (bin/rompelo) decide qué parte de una orden se mira. Cada entrada de MUT rompe UNA de sus reglas
(cambia un trozo del fuente por otro) y la batería de casos (`puerta-citas-casos.json`) tiene que verla: al menos un
caso deja de dar lo esperado. Una regla que ninguna orden de la batería ve fallar no está probada, y sale aquí como
NO VISTA. Si el trozo a cambiar ya no está en el fuente, también falla: quien cambia una regla cambia su mutación.

Se juzga en el mismo proceso (el módulo mutado, `es_entrega` con las dos configuraciones de la batería), no por el
gancho: que sin mutar el gancho real da lo mismo es lo que corre `puerta-citas-test.py`. Dos controles del
instrumento: sin mutar, todos los casos dan lo esperado; y una mutación que no cambia nada NO se ve.

Uso: puerta-citas-mutaciones.py [índices…]   (con índices, enseña cada caso que falla)
Salida: 0 todas vistas · 1 alguna no vista, sin aplicar o que no carga · 2 el instrumento no sirve
"""
import json, os, shutil, sys, tempfile, types

AQUI = os.path.dirname(os.path.abspath(__file__))
ARBOL = os.path.dirname(AQUI)
FUENTE = os.path.join(ARBOL, "bin", "rompelo")
solo = [int(x) for x in sys.argv[1:]]
orig = open(FUENTE, encoding="utf-8").read()
casos = [c for c in json.load(open(os.path.join(AQUI, "puerta-citas-casos.json"), encoding="utf-8")) if "c" in c]

# (qué deja de valer, trozo del fuente, por qué se cambia)
MUT = [
 # ── la estructura
 ("lo desconocido ya no obliga a mirar todo", '        if "desconocido" in clases or any(_escribe(p) for p in tramos):', '        if any(_escribe(p) for p in tramos):'),
 ("escribir ya no obliga a mirar todo", '        if "desconocido" in clases or any(_escribe(p) for p in tramos):', '        if "desconocido" in clases:'),
 ('lo de dentro de una sustitución no se comprueba', 'not all(_solo_lee(x) for x in sust) or _calcula(limpio)', '_calcula(limpio)'),
 ('unas comillas invertidas ya no obligan a mirar todo', 'if ("`" in limpio or "(" in _sin_comillas(limpio)', 'if ("(" in _sin_comillas(limpio)'),
 ('un heredoc que se expande con una sustitución dentro ya no obliga', 'SUSTITUCION.search(c) or _calcula(c, True) for c', '_calcula(c, True) for c'),
 ("la variable de entorno delante da igual", '        if not all(x in ENTORNO_NEUTRO for x in nombres):', '        if False:'),
 ("el paréntesis suelto da igual", 'if ("`" in limpio or "(" in _sin_comillas(limpio) or not all(', 'if ("`" in limpio or not all('),
 ("lo de dentro de una sustitución puede no ser lector", '_clase(p) == "inerte" and not _escribe(p)', 'not _escribe(p)'),
 ("lo de dentro de una sustitución puede escribir", '_clase(p) == "inerte" and not _escribe(p)', '_clase(p) == "inerte"'),
 ('las asignaciones se entienden', '        return "desconocido"  # nada que leer, o solo asignaciones (`X=…`): no se entienden (ver arriba)', '        return "inerte" if w == "" and nombres else "desconocido"'),
 ("un gh que no solo lee obliga a mirar todo", 'return "se_mira" if w == "gh" and not _expande(parte) else "desconocido"', 'return "desconocido"'),
 ("gh con algo que se expande: solo se mira su frase", 'return "se_mira" if w == "gh" and not _expande(parte) else "desconocido"', 'return "se_mira" if w == "gh" else "desconocido"'),
 ("cp corre sin obligar a mirar todo, como gh", 'return "se_mira" if w == "gh" and not _expande(parte) else "desconocido"', 'return "se_mira" if w in ("gh", "cp") and not _expande(parte) else "desconocido"'),
 ("la frase de gh no se mira", '        if "se_mira" in clases:\n            out.append(', '        if "se_mira" in clases and False:\n            out.append('),
 ("los heredocs de la frase de gh no se miran", '            out.extend(c for c, _literal in cuerpos)\n', ''),
 ("las invertidas vivas no se sacan", "    entero = [cmd] + [x for t, cs, _s in frases", "    entero = [cmd] + [x for t, cs, _s in [] "),
 ('un programa con ruta propia es un lector', '        if not w.startswith(RUTAS_DEL_SISTEMA) or ".." in w.split("/"):\n            return False', '        if False:\n            return False'),
 ("bash es un lector", 'comm paste fold expr dig".split())', 'comm paste fold expr dig bash sh".split())'),
 ("tee es un lector", 'comm paste fold expr dig".split())', 'comm paste fold expr dig tee".split())'),
 ("python es un lector", 'comm paste fold expr dig".split())', 'comm paste fold expr dig python3 python".split())'),
 ("node es un lector", 'comm paste fold expr dig".split())', 'comm paste fold expr dig node".split())'),
 # ── la lectura de frases
 ("el here-string no se lee entero", '        if cmd.startswith("<<<", i):', '        if False and cmd.startswith("<<<", i):'),
 ("un << raro se toma por heredoc", '\\2(?=[\\s;|&<>)]|$)")', '\\2")'),
 ("un << que no es heredoc se deja pasar", "            if not m:\n                return None\n", "            if not m:\n                buf.append(ch)\n                i += 1\n                continue\n"),
 ("un # tras un espacio escapado es comentario", 'if ch == "#" and (not buf or buf[-1] in (" ", "\\t")):', 'if ch == "#" and (not buf or buf[-1][-1:] in (" ", "\\t")):'),
 ("una barra y un salto de línea ante un # lo vuelven texto", 'if ch == "#" and (not buf or buf[-1] in (" ", "\\t")):', 'if ch == "#" and (not buf or buf[-1] in (" ", "\\t")) and esc != i - 1:'),
 ("un # pegado a una palabra es comentario", 'if ch == "#" and (not buf or buf[-1] in (" ", "\\t")):', 'if ch == "#":'),
 ("un & tras un > o un | escapado no parte la frase", 'cmd[i - 1] in "<>|" and esc != i - 1)', 'cmd[i - 1] in "<>|")'),
 ("barra y salto de línea se quedan en el texto", '            if cmd[i + 1] != "\\n":\n                buf.append(cmd[i:i + 2])\n            esc = i + 1', '            buf.append(cmd[i:i + 2])\n            esc = i + 1'),
 ("barra y salto de línea se quedan entre comillas dobles", '                if cmd[i + 1] != "\\n":  # barra y salto de línea: el shell quita los dos, también entre comillas dobles\n                    buf.append(cmd[i:i + 2])', '                buf.append(cmd[i:i + 2])'),
 ("el final de un heredoc admite espacios detrás", 're.escape(delim) + "$", re.M)', 're.escape(delim) + "[ \\\\t]*$", re.M)'),
 ("el final de un heredoc admite tabuladores delante sin <<-", '("^\\\\t*" if tabs else "^")', '"^\\\\t*"'),
 ("con <<- el final no admite tabuladores", '("^\\\\t*" if tabs else "^")', '"^"'),
 ("una barra al final de línea en un heredoc que se expande da igual", '                if not literal and re.search(r"\\\\$", cuerpo, re.M):\n                    return None\n', ''),
 ("el prefijo de redirección no se quita", "    | \\d*(?:>>?|<)\\s*[^\\s<>]+\\s+\n", ""),
 ("coproc no es prefijo", "|rtk|coproc|noglob|nocorrect)", "|rtk|noglob|nocorrect)"),
 # ── los lectores condicionales
 ("rg --pre vale", 'x.startswith(("--pre", "--hostname-bin"))', 'x.startswith(("--hostname-bin",))'),
 ("rg --hostname-bin vale", 'x.startswith(("--pre", "--hostname-bin"))', 'x.startswith(("--pre",))'),
 ("sed: la bandera e vale", "\\1[gIip0-9]*\\s*", "\\1[gIipe0-9]*\\s*"),
 ("sed: la bandera w vale", "\\1[gIip0-9]*\\s*", "\\1(?:[gIip0-9]*|w .*)\\s*"),
 ("sed: cualquier opción vale", 'if not guion or not all(re.fullmatch(r"-[nEr]+", x) for x in opciones):', 'if not guion:'),
 ("sort --compress-program vale", 'return not any(x.startswith("--co") for x in a)', 'return True'),
 ("sort: solo la opción entera", 'x.startswith("--co") for x in a', 'x.startswith("--compress-program") for x in a'),
 ("find -exec vale", 'return not any(x in ("-exec", "-execdir", "-ok", "-okdir") for x in a)', 'return True'),
 ("git: --upload-pack vale", 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--upl", "--exe")) or "::" in x', 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--exe")) or "::" in x'),
 ("git: solo la opción entera", 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--upl", "--exe")) or "::" in x', 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--upload-pack", "--exe")) or "::" in x'),
 ("git: el ayudante de remoto vale", 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--upl", "--exe")) or "::" in x', 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--upl", "--exe"))'),
 ("git grep -O vale", 're.match(r"-[^-]*O", x) or x.startswith(("--op", "--upl", "--exe")) or "::" in x', 'x.startswith(("--upl", "--exe")) or "::" in x'),
 ("git grep: -O solo si va sola", 're.match(r"-[^-]*O", x)', 'x.startswith("-O")'),
 ("git: cualquier subcomando vale", 'return bool(a) and a[0] in GIT_INERTES and not any(', 'return bool(a) and not any('),
 ("gh api: solo cuentan las opciones sueltas", 'return not any(GH_API_ESCRIBE.match(x) for x in a)', 'return not any(GH_API_ESCRIBE.fullmatch(x) for x in a)'),
 ("gh api siempre lee", 'return not any(GH_API_ESCRIBE.match(x) for x in a)', 'return True'),
 ("gh api: el método solo si va al principio", 'GH_API_ESCRIBE = re.compile(r"-[^-]*[XfF]|', 'GH_API_ESCRIBE = re.compile(r"-[XfF]|'),
 ("gh: cualquier subcomando de pr vale", "return len(a) > 1 and a[1] in GH_INERTES[a[0]]", "return True"),
 ("rompelo: cualquier subcomando vale", "return bool(a) and a[0] in ROMPELO_INERTES", "return True"),
 # ── lo que el shell expande
 ("un lector condicional con algo que se expande vale", 'if os.path.basename(w) not in CONDICIONALES or not _expande(parte):', 'if True:'),
 ('la sustitución ya no cuenta como expansión', '(ch == "\\ue000" or EXPANSION_SIMPLE.match(parte, i))', 'EXPANSION_SIMPLE.match(parte, i)'),
 ('una variable simple no cuenta como expansión', '(ch == "\\ue000" or EXPANSION_SIMPLE.match(parte, i))', 'ch == "\\ue000"'),
 ('cualquier expansión se entiende', 'for x in sust) or _calcula(limpio)\n', 'for x in sust)\n'),
 ('las expansiones de un heredoc no se miran', 'SUSTITUCION.search(c) or _calcula(c, True) for c', 'SUSTITUCION.search(c) for c'),
 ('un $ ante unas comillas dobles cuenta', 'if sig and not sig.isspace() and sig != \'"\':', 'if sig and not sig.isspace():'),
 ('un $ ante un espacio cuenta', 'if sig and not sig.isspace() and sig != \'"\':', 'if sig and sig != \'"\':'),
 ('un $ al final cuenta', 'if sig and not sig.isspace() and sig != \'"\':', 'if not sig.isspace() and sig != \'"\':'),
 ('${NOMBRE} no es simple', 'EXPANSION_SIMPLE = re.compile(r"\\$(?:[A-Za-z_][A-Za-z0-9_]*|\\{(?:[A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])\\}|[0-9@*#?$!-])")', 'EXPANSION_SIMPLE = re.compile(r"\\$(?:[A-Za-z_][A-Za-z0-9_]*|[0-9@*#?$!-])")'),
 ('$? no es simple', 'EXPANSION_SIMPLE = re.compile(r"\\$(?:[A-Za-z_][A-Za-z0-9_]*|\\{(?:[A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])\\}|[0-9@*#?$!-])")', 'EXPANSION_SIMPLE = re.compile(r"\\$(?:[A-Za-z_][A-Za-z0-9_]*|\\{(?:[A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*#?$!-])\\}|[0-9])")'),
 ('las comillas simples no protegen del cálculo', '        elif ch == "$" and q != "\'":\n            m = EXPANSION_SIMPLE.match(texto, i)', '        elif ch == "$":\n            m = EXPANSION_SIMPLE.match(texto, i)'),
 ('en un heredoc las comillas protegen', '        if not heredoc and ch in "\'\\"" and q in (None, ch):\n            q = None if q else ch\n        elif ch == "$" and q != "\'":', '        if ch in "\'\\"" and q in (None, ch):\n            q = None if q else ch\n        elif ch == "$" and q != "\'":'),
 ('test vuelve a ser lector', 'cmp jq echo "', 'cmp jq echo test "'),
 ('[ vuelve a ser lector', 'cmp jq echo "', 'cmp jq echo [ "'),
 ('printf vuelve a ser lector', 'cmp jq echo "', 'cmp jq echo printf "'),
 # ── una sustitución se lee con sus propias comillas
 ('una sustitución entre comillas dobles no se lee', 'if ch == "$" and q != "\'" and cmd.startswith("$(", i):', 'if ch == "$" and q is None and cmd.startswith("$(", i):'),
 ('un $( entre comillas simples se lee como sustitución', 'if ch == "$" and q != "\'" and cmd.startswith("$(", i):', 'if ch == "$" and cmd.startswith("$(", i):'),
 ('unas comillas invertidas dentro de una sustitución se entienden', '        if ch in "$`(\\n#":\n            return -1', '        if ch in "$(\\n#":\n            return -1'),
 ('otra expansión dentro de una sustitución se entiende', '        if ch in "$`(\\n#":\n            return -1', '        if ch in "`(\\n#":\n            return -1'),
 ('un paréntesis dentro de una sustitución se entiende', '        if ch in "$`(\\n#":\n            return -1', '        if ch in "$`\\n#":\n            return -1'),
 ('un salto de línea dentro de una sustitución se entiende (un heredoc)', '        if ch in "$`(\\n#":\n            return -1', '        if ch in "$`(#":\n            return -1'),
 ('un # dentro de una sustitución se entiende (un comentario)', '        if ch in "$`(\\n#":\n            return -1', '        if ch in "$`(\\n":\n            return -1'),
 ('las comillas de dentro de una sustitución no cuentan', '            q = None if q else ch\n        elif ch == ")" and not q:', '            q = None\n        elif ch == ")" and not q:'),
 ('la barra invertida de dentro de una sustitución no escapa', '        if ch == "\\\\" and q != "\'":\n            j += 2\n            continue\n', ''),
 ("un gh con comillas en sus palabras no se mira como lo recibe el programa", '            out.extend(_como_las_recibe([p for p, c in zip(tramos, clases) if c == "se_mira"]))\n', ''),
 ("al mirar entero no se miran los tramos como los recibe el programa", '    entero += _como_las_recibe([p for t, _cs, _s in frases for p in _tuberia(t)])\n', ''),
 ("una palabra con espacios se parte al mirarla como la recibe el programa", 're.sub(r"\\s", "_", x) for x in [w] + a', 'x for x in [w] + a'),
 ("en una orden que no se puede leer, una comilla tapa las invertidas", 'return [cmd] + _invertidas_vivas(cmd, heredoc=True)', 'return [cmd] + _invertidas_vivas(cmd)'),
 ('un índice tras una expansión sencilla se entiende', '                if texto.startswith("[", m.end()):\n                    return True\n', ''),
 ('$# seguido de un nombre se entiende', '''                if m.group(0) == "$#" and texto[m.end():m.end() + 1] not in ("", " ", "\\t", "\\n", '"', "'"):\n                    return True\n''', ''),
 ('$# no se entiende ni suelto', '''m.group(0) == "$#" and texto[m.end():m.end() + 1] not in ("", " ", "\\t", "\\n", '"', "'")''', 'm.group(0) == "$#"'),
 ('una ruta con .. vale', ' or ".." in w.split("/")', ''),
 ("los que crean ficheros vuelven a ser lectores", '"date sleep which ps pgrep', '"mkdir touch mktemp chmod date sleep which ps pgrep'),
 ("unas llaves con coma no se expanden", '(ch == "," or parte.startswith("..", i))', '(parte.startswith("..", i))'),
 ("unas llaves con .. no se expanden", '(ch == "," or parte.startswith("..", i))', '(ch == ",")'),
 ("el comodín * no se expande", 'if ch in "*?[":', 'if ch in "?[":'),
 ("el comodín ? no se expande", 'if ch in "*?[":', 'if ch in "*[":'),
 ("el comodín [ no se expande", 'if ch in "*?[":', 'if ch in "*?":'),
 ("unas llaves sin coma se expanden", 'elif llaves and (ch == "," or parte.startswith("..", i)):', 'elif llaves:'),
 # ── escribir
 ("la redirección pegada no cuenta", 'REDIRIGE_FUERA = re.compile(r">>?\\|?\\s*(&?[^\\s;|&<>]*)")', 'REDIRIGE_FUERA = re.compile(r"(?<=\\s)>>?\\|?\\s*(&?[^\\s;|&<>]*)")'),
 ("ninguna redirección cuenta", '    return any(m.group(1) != "/dev/null" and not re.fullmatch(r"&(?:\\d+|-)", m.group(1))\n               for m in REDIRIGE_FUERA.finditer(_sin_comillas(parte)))', '    return False'),
 ("una redirección a otro descriptor cuenta como escribir", ' and not re.fullmatch(r"&(?:\\d+|-)", m.group(1))', ''),
 ("una redirección a /dev/null cuenta como escribir", 'm.group(1) != "/dev/null" and not', 'not'),
 ("find -fprintf no escribe", '            or (w == "find" and any(x.startswith("-fprint") or x == "-fls" for x in arg))\n', ''),
 ("uniq con salida no escribe", 'len([x for x in arg if not x.startswith("-") or x == "-"]) > 1 or _expande(parte)', '_expande(parte)'),
 ("uniq con una variable no escribe", 'len([x for x in arg if not x.startswith("-") or x == "-"]) > 1 or _expande(parte)', 'len([x for x in arg if not x.startswith("-") or x == "-"]) > 1'),
 ("sort -o no escribe", '(w == "sort" and any(x.startswith("--o") or re.match(r"-[^-]*o", x) for x in arg))', '(False)'),
 ("sort -uo no escribe", 're.match(r"-[^-]*o", x) for x in arg', 'x.startswith("-o") for x in arg'),
 ("sort --output no escribe", 'x.startswith("--o") or re.match(r"-[^-]*o", x) for x in arg', 're.match(r"-[^-]*o", x) for x in arg'),
 ("git --output no escribe", '(w == "git" and any(x.startswith("--output") for x in arg))', '(False)'),
]

# No cambia nada de lo que la puerta hace: si esto «se viera», el instrumento diría «vista» de cualquier cosa.
NEUTRA = ('comm paste fold expr dig".split())', 'comm paste fold expr dig".split())  # nada')

t = tempfile.mkdtemp(prefix="rompelo-mutaciones-")
homes = {}
for nombre in ("versionada", "defecto"):
    h = os.path.join(t, "home-" + nombre)
    os.makedirs(os.path.join(h, "config"))
    os.makedirs(os.path.join(h, "checks"))
    if nombre == "versionada":
        shutil.copy(os.path.join(ARBOL, "config", "disparo.json"), os.path.join(h, "config", "disparo.json"))
    homes[nombre] = h
repo = os.path.join(t, "repo")
os.makedirs(repo)


def cargar(fuente, nombre):
    # Compilado desde el texto, sin fichero: con un fichero, Python reutiliza el .pyc de la mutación anterior cuando
    # la fuente mide lo mismo y se escribió en el mismo segundo (pasó: dos mutaciones dieron los fallos de la de antes).
    m = types.ModuleType("rompelo_" + nombre)
    m.__file__ = FUENTE
    exec(compile(fuente, FUENTE, "exec"), m.__dict__)
    return m


def fallos(fuente):
    """[(configuración, caso, esperado, salió)] de los casos que no dan lo esperado con este fuente."""
    out = []
    for nombre, h in homes.items():
        os.environ["ROMPELO_HOME"] = h  # como en la batería: la configuración sale de aquí
        try:
            m = cargar(fuente, nombre)
            conf = m.config_disparo(repo)
        except Exception as exc:
            return [(nombre, "no carga: " + repr(exc)[:120], "", "")]
        for c in casos:
            if c.get("conf", nombre) != nombre:
                continue
            try:
                que = "deny" if m.es_entrega(c["c"], conf) else "pasa"
            except Exception as exc:
                que = "excepción " + exc.__class__.__name__
            if que != c["e"]:
                out.append((nombre, c["n"], c["e"], que))
    return out


def fin(codigo):
    shutil.rmtree(t, ignore_errors=True)
    sys.exit(codigo)


base = fallos(orig)
if base:
    print(f"ROTO: sin mutar ya fallan {len(base)} casos (corre antes puerta-citas-test.py):", base[:5])
    fin(2)
if orig.count(NEUTRA[0]) != 1 or fallos(orig.replace(*NEUTRA)):
    print("ROTO: una mutación que no cambia nada se ve (o su trozo ya no está): el instrumento no distingue")
    fin(2)
print(f"control: sin mutar, {len(casos)} órdenes con las dos configuraciones dan lo esperado; una mutación que no cambia nada no se ve")
mal = 0
for k, (nombre, viejo, nuevo) in enumerate(MUT):
    if solo and k not in solo:
        continue
    if orig.count(viejo) != 1:
        print(f"{k:2} SIN APLICAR {nombre}: el trozo a cambiar aparece {orig.count(viejo)} veces en bin/rompelo")
        mal += 1
        continue
    f = fallos(orig.replace(viejo, nuevo))
    if f and f[0][1].startswith("no carga: "):
        # Un fuente mutado que no compila o no carga no ha pasado por ningún caso: la regla sigue sin probar.
        mal += 1
        print(f"{k:2} NO CARGA    {nombre}: {f[0][1]}")
    elif f:
        deny = sum(1 for x in f if x[2] == "deny")
        print(f"{k:2} vista       {nombre}: {len(f)} fallos ({deny} entregas que pasan, {len(f) - deny} citas que se deniegan) · p. ej. «{f[0][1]}»")
        if solo:
            for x in f:
                print("      ", x)
    else:
        mal += 1
        print(f"{k:2} NO VISTA    {nombre}")
n = len(solo) if solo else len(MUT)
print(f"PASS={n - mal} FAIL={mal}  (mutaciones: {n} · no vistas, sin aplicar o que no cargan: {mal})")
fin(1 if mal else 0)
