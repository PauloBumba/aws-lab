# Infra Lab — AWS + Automação

Versão AWS do [proxmox-lab](https://github.com/PauloBumba/proxmox-lab) e do
[vmware-lab](https://github.com/PauloBumba/vmware-lab). Mesma stack
(Terraform + Ansible + Prometheus/Grafana + AD) rodando em EC2.

## Arquitetura

```
AWS Account
└── VPC 10.0.0.0/16
    ├── Subnet público 10.99.0.0/24
    │   └── NAT instance (t3.nano) ou NAT Gateway
    ├── Subnet mgmt       10.10.0.0/24
    ├── Subnet servers    10.20.0.0/24   <- srv-linux-01/02
    ├── Subnet databases  10.30.0.0/24   <- db-postgres-01/02
    ├── Subnet windows    10.40.0.0/24   <- win-dc-01/02, win-dfs-01 (Fase 6)
    └── Subnet monitor    10.50.0.0/24   <- mon-prometheus/zabbix/wazuh
```

> **Atenção — custo**: o lab completo fica na casa de **~US$90–125/mês**
> ligado 24/7 (ver `docs/network-design.md`). Use `terraform destroy` ou
> `aws ec2 stop-instances` quando não estiver usando.

## Componentes

| Camada       | Ferramenta                          | Localização      |
|--------------|-------------------------------------|------------------|
| Cloud        | AWS EC2 + VPC                       | `terraform/`     |
| Rede         | Subnets por segmento + SGs + NAT    | `docs/network-design.md` |
| Provisionamento | Terraform `hashicorp/aws`         | `terraform/`     |
| Configuração | Ansible                             | `ansible/`       |
| Identidade   | AD DS + DNS + DHCP (failover)       | win-dc-01/02     |
| Arquivos     | DFS Namespace + DFS Replication     | win-dfs-01       |
| SIEM         | Wazuh (indexer + manager + dashboard) | mon-wazuh      |
| Observabilidade | Prometheus, Grafana, Zabbix      | mon-prometheus / mon-zabbix |
| CLI/automação| Makefile + scripts                  | `Makefile`       |

## Quickstart

```bash
# 1. Credenciais AWS (SSO ou profile) — ver docs/aws-setup.md
export AWS_PROFILE=lab

# 2. Terraform
cd terraform
cp terraform.tfvars.example terraform.tfvars   # ajuste profile/key
terraform init && terraform plan && terraform apply

# 3. Inventário + Ansible
cd ..
./scripts/gen-inventory.sh                     # gera ansible/inventory/hosts.ini
cd ansible && ansible-playbook -i inventory/hosts.ini playbooks/site.yml

# 4. Monitoramento
make monitor-up                                # MON_VM=<ip-do-prometheus>
```

## Roadmap

1. **Fase 1** — VPC + subnets + 6 VMs Linux no ar via Terraform
2. **Fase 2** — Ansible: hardening base, PostgreSQL primário + réplica streaming
3. **Fase 3** — Rede: DHCP options, DNS interno, segmentação fina (NACLs)
4. **Fase 4** — Backup: AWS Backup / snapshots agendados
5. **Fase 5** — Monitoring: Prometheus exporters + Grafana + Zabbix + Wazuh
6. **Fase 6** — Windows: AMI Server 2022 + AD DS via user_data/Ansible

## Diferenças dos outros labs

- Sem hypervisor local — EC2 é o ambiente final.
- "VLANs" viram subnets privados com route tables e SGs próprios.
- CHR/roteador vira NAT instance t3.nano (ou NAT Gateway opcional).
- Custo real em USD — planeje `terraform destroy` ou instâncias paradas.
