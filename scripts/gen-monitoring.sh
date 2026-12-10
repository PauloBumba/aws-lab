#!/usr/bin/env bash
# Gera monitoring/prometheus/prometheus.yml a partir de ansible/inventory/hosts.ini.
# Rode antes de `make monitor-deploy` (ou use make monitor-up, que já depende disso).
# Uso: ./scripts/gen-monitoring.sh
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INVENTORY="${LAB_DIR}/ansible/inventory/hosts.ini"
TMPL="${LAB_DIR}/monitoring/prometheus/prometheus.yml.tmpl"
OUT="${LAB_DIR}/monitoring/prometheus/prometheus.yml"

[[ -f "$INVENTORY" ]] || { echo "ERRO: rode ./scripts/gen-inventory.sh antes"; exit 1; }
[[ -f "$TMPL" ]] || { echo "ERRO: template não encontrado: $TMPL"; exit 1; }

NODE_TARGETS=""
PG_TARGETS=""
SECTION=""
while read -r name rest; do
  if [[ "$name" =~ ^\[.*\] ]]; then
    SECTION="${name//[\[\]]/}"
    continue
  fi
  [[ "$SECTION" == "windows_servers" ]] && continue
  [[ "$name" =~ ^#.*$ || -z "$name" ]] && continue
  ip="$(echo "$rest" | grep -o 'ansible_host=[^ ]*' | cut -d= -f2)"
  [[ -z "$ip" ]] && continue
  NODE_TARGETS+=$'          - "'"$ip"$':9100"\n'
  if [[ "$name" == db-* ]]; then
    PG_TARGETS+=$'          - "'"$ip"$':9187"\n'
  fi
done < "$INVENTORY"

[[ -n "$NODE_TARGETS" ]] || { echo "AVISO: nenhum host com IP encontrado em $INVENTORY"; }

export NODE_TARGETS PG_TARGETS
python3 - "$TMPL" "$OUT" <<'PY'
import os, sys
tmpl = open(sys.argv[1]).read()
tmpl = tmpl.replace("__NODE_TARGETS__", os.environ["NODE_TARGETS"].rstrip("\n"))
tmpl = tmpl.replace("__PG_TARGETS__", os.environ["PG_TARGETS"].rstrip("\n") or "          - \"localhost:9187\"")
open(sys.argv[2], "w").write(tmpl)
PY

echo "prometheus.yml gerado em $OUT"
grep -A20 "node-linux" "$OUT" | head -12
