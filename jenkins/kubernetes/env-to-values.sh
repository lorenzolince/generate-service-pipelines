#!/bin/sh
# Convierte el .env del proyecto generado en valores de Helm (clave "env" del chart de ejemplo).
# Uso: env-to-values.sh .env > k8s-values.yaml
# Ejemplo sencillo: todas las variables van en claro. En un ambiente real, guarda las
# contraseñas en un Secret de Kubernetes (o en tu gestor de secretos) y no en los valores.
awk '
/^[ \t]*#/ { next }
!/=/ { next }
{
  key = substr($0, 1, index($0, "=") - 1)
  val = substr($0, index($0, "=") + 1)
  gsub(/^[ \t]+|[ \t\r]+$/, "", key)
  sub(/\r$/, "", val)
  if (key == "") next
  q = sprintf("%c", 39)
  if (length(val) >= 2 && substr(val, 1, 1) == q && substr(val, length(val), 1) == q) val = substr(val, 2, length(val) - 2)
  else if (length(val) >= 2 && substr(val, 1, 1) == "\"" && substr(val, length(val), 1) == "\"") val = substr(val, 2, length(val) - 2)
  gsub(/\\/, "\\\\", val); gsub(/"/, "\\\"", val)
  v[key] = val; n++
}
END {
  if (n) { print "env:"; for (k in v) printf "  %s: \"%s\"\n", k, v[k] }
}' "$1"
