#!/usr/bin/env bash
# Gera ansible/inventory/hosts.ini a partir dos IPs privados das instâncias EC2.
# Uso: AWS_PROFILE=xxx ./scripts/gen-inventory.sh
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${LAB_DIR}/ansible/inventory/hosts.ini"
REGION="${AWS_REGION:-us-east-1}"

command -v aws >/dev/null || { echo "AWS CLI não encontrado"; exit 1; }

echo "# Gerado por gen-inventory.sh em $(date -Is) — região $REGION" > "$OUT"
echo "" >> "$OUT"

aws ec2 describe-instances \
  --region "$REGION" \
  --filters "Name=tag:Project,Values=lab" "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].{Name:Tags[?Key==`Name`]|[0].Value,IP:PrivateIpAddress,Id:InstanceId}' \
  --output json | python3 -c '
import json, sys
for r in json.load(sys.stdin):
    if r["IP"]:
        print(f"{r[\"Name\"].split(\"-\")[-1]} ansible_host={r[\"IP\"]} ansible_user=root # {r[\"Id\"]}")
' >> "$OUT"

echo "hosts.ini gerado em $OUT"
cat "$OUT"
