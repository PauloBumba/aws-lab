# Desenho de Rede — Lab Empresarial (AWS)

## Topologia

```
Internet
   │
   ├── IGW
   │    └── Subnet público (10.99.0.0/24)
   │         └── NAT instance (t3.nano) ou NAT Gateway
   │              │
   ├── Subnet mgmt       10.10.0.0/24  (privado)
   ├── Subnet servers    10.20.0.0/24  (privado)  <- srv-linux-01/02
   ├── Subnet databases  10.30.0.0/24  (privado)  <- db-postgres-01/02
   ├── Subnet windows    10.40.0.0/24  (privado)  <- win-dc-01/02, win-dfs-01
   └── Subnet monitor    10.50.0.0/24  (privado)  <- Prometheus/Grafana/Zabbix/Wazuh
```

Os "segmentos" fazem o papel das VLANs do desenho original: isolamento por
subnet + security groups por tier + rota tables separadas por segmento.

## Equivalências Proxmox/VMware → AWS

| Conceito        | Proxmox/VMware              | AWS                          |
|-----------------|-----------------------------|------------------------------|
| VLAN/segmento   | VLAN-aware bridge/port group| Subnet privado + RT própria  |
| Roteador/NAT    | CHR VM                      | NAT instance ou NAT Gateway  |
| Firewall        | CHR rules                   | Security Groups + NACLs      |
| DHCP            | dnsmasq/DC                  | VPC DHCP Options Sets        |
| IP fixo         | cloud-init estático         | Elastic IP ou user_data      |
| Template        | qm template / VM template   | AMI (Debian/Windows)         |
| Provisionamento | bpg/proxmox, vmware/vsphere | hashicorp/aws                |

## Plano de IPs (dentro da VPC 10.0.0.0/16)

| Segmento   | Subnet        | Uso                          |
|------------|---------------|------------------------------|
| mgmt       | 10.10.0.0/24  | acesso/administração         |
| servers    | 10.20.0.0/24  | srv-linux-01/02              |
| databases  | 10.30.0.0/24  | db-postgres-01/02            |
| windows    | 10.40.0.0/24  | AD DS, DNS, DHCP, DFS        |
| monitor    | 10.50.0.0/24  | Prometheus, Grafana, Zabbix, Wazuh |
| public     | 10.99.0.0/24  | NAT instance / bastion      |

IPs das instâncias são dinâmicos dentro do subnet — o `terraform output
instance_ips` e `scripts/gen-inventory.sh` resolvem para o Ansible.
Para IPs fixos: Elastic IPs (custo) ou DHCP options com reservas.

## Segurança

- **IMDSv2 obrigatório** (`http_tokens = "required"`).
- Egress liberado (lab precisa baixar pacotes); ingress só dentro da VPC
  + SSH/RDP do subnet público.
- Sem chaves no tfvars: use `aws configure sso` ou env vars.
- `enable_deletion_protection` disponível nas instâncias (default off p/ lab).

## Custos estimados (tudo ligado, us-east-1, sem Windows)

| Item                        | ~USD/mês |
|-----------------------------|----------|
| 6× t3.small + 2× t3.medium  | ~70      |
| EBS gp3 (~200 GB)           | ~16      |
| NAT instance t3.nano        | ~3       |
| NAT Gateway (se ativado)    | ~32+     |
| **Total**                   | **~90–125** |

Dica: `terraform destroy` ao terminar ou use `aws ec2 stop-instances`
(EBS continua custando; instâncias paradas não cobram compute).

## Windows na AWS

- AMI `Windows_Server-2022-English-Full-Base-*` (owner `amazon`).
- `user_data_base64` roda PowerShell no primeiro boot — habilita OpenSSH
  para o Ansible. Para AD DS use os mesmos scripts de `windows/`
  (prep-dc → promote-dc → seed-ad), adaptando IPs/DNS para os subnets.
- RDP liberado via SG `windows_rdp` quando win-dc-01 existir.
- Alternativa gerenciada: **AWS Managed AD** ou **AD Connector** se quiser
  pular a promoção de floresta.
