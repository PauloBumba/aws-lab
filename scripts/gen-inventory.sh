#!/usr/bin/env bash
# Gera ansible/inventory/hosts.ini a partir das instâncias EC2 do lab.
# Uso: AWS_PROFILE=xxx ./scripts/gen-inventory.sh
#      BASTION_IP=x.x.x.x ./scripts/gen-inventory.sh   # adiciona ProxyJump p/ SSH
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${LAB_DIR}/ansible/inventory/hosts.ini"
REGION="${AWS_REGION:-us-east-1}"
PROJECT="${PROJECT:-lab}"
PREFIX="${PROJECT}-"

command -v aws >/dev/null || { echo "AWS CLI não encontrado"; exit 1; }

TMP="$(mktemp)"
aws ec2 describe-instances \
  --region "$REGION" \
  --filters "Name=tag:Project,Values=${PROJECT}" "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].{Name:Tags[?Key==`Name`]|[0].Value,IP:PrivateIpAddress,PubIP:PublicIpAddress,Id:InstanceId}' \
  --output json | PREFIX="$PREFIX" python3 -c '
import json, os, sys
prefix = os.environ["PREFIX"]

def group(name):
    if name.startswith("srv-"): return "linux_servers"
    if name.startswith("db-"):  return "databases"
    if name.startswith("mon-"): return "monitoring"
    if name.startswith("win-"): return "windows_servers"
    return None

for r in json.load(sys.stdin):
    name = r["Name"] or ""
    short = name[len(prefix):] if name.startswith(prefix) else name
    grp = group(short)
    ip = r.get("PubIP") or r.get("IP")
    if not grp or not ip:
        continue
    print(f"{grp}|{short}|{ip}|{r[\"Id\"]}")
' > "$TMP"

{
  echo "# Gerado por gen-inventory.sh em $(date -Is) — região $REGION"
  echo ""
  for grp in linux_servers databases monitoring windows_servers; do
    echo "[$grp]"
    grep "^$grp|" "$TMP" | while IFS='|' read -r _ h ip id; do
      echo "$h ansible_host=$ip ansible_user=root # $id"
    done
    echo ""
  done
  echo "[all:vars]"
  echo "ansible_user=root"
  echo "ansible_ssh_private_key_file=~/.ssh/id_ed25519"
  if [[ -n "${BASTION_IP:-}" ]]; then
    echo "ansible_ssh_common_args=-o ProxyJump=ec2-user@${BASTION_IP}"
  fi
} > "$OUT"

rm -f "$TMP"
echo "hosts.ini gerado em $OUT"
cat "$OUT"
