#!/bin/bash
# Adaptador Claude Code · hooks PreToolUse (Bash) y UserPromptSubmit. Contrato oficial (code.claude.com/docs/en/hooks,
# leído 16-09-2026 y 29-11-2026): stdin JSON con hook_event_name; rompelo decide por el evento:
#   PreToolUse       → {"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":…}} o nada
#   UserPromptSubmit → {"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":…}} o nada
#   Stop             → {"decision":"block","reason":…} o nada (rompelo-stop.sh sigue valiendo para Stop)
#
# Si el binario no responde (no arranca, python3 no está, sale con otro código), Claude Code tomaría la salida como
# error que no bloquea y la orden pasaría. Por eso, solo en PreToolUse: una orden que podría entregar se bloquea con
# la salida 2 («Exit code 2 behavior per event»: PreToolUse bloquea la herramienta) y lo demás sigue. En
# UserPromptSubmit no se bloquea nunca: la salida 2 borraría el mensaje del usuario. Lo que este guion no puede
# cubrir (que no arranque, que pase de plazo) lo cubre `onFailure: "block"` en settings-fragment.json.
ent="$(cat)"
out="$(printf '%s' "$ent" | "$HOME/rompelo/bin/rompelo" hook claude)"
rc=$?
if [ "$rc" -eq 0 ]; then
  printf '%s' "$out"
  exit 0
fi
case "$ent" in
  *'"PreToolUse"'*) ;;
  *) printf '%s' "$out"; exit 1 ;;
esac
# Detector grueso, el mismo de parece_entrega_cruda en bin/rompelo: sin comillas ni barras, ¿nombra algo que publica?
if printf '%s' "$ent" | tr -d "\\\\'\"\`" | grep -Eiq 'push|merge|deploy|publish|release|apply|restart|reload|despleg|desplieg|dispatch|graphql|workflow|compose|[^a-z]api[^a-z]'; then
  echo "[rompelo] la puerta no respondió (código $rc) y esta orden puede entregar: no pasa hasta que la puerta funcione. Arregla rompelo (\`rompelo doctor\`) y vuelve a lanzarla." >&2
  exit 2
fi
exit 0
