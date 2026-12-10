variable "aws_region" {
  description = "Região AWS"
  type        = string
  default     = "us-east-1"
}

variable "aws_profile" {
  description = "AWS profile (SSO/credentials). Vazio = env vars padrão"
  type        = string
  default     = ""
}

variable "project" {
  description = "Prefixo de nomes/tags"
  type        = string
  default     = "lab"
}

variable "vpc_cidr" {
  description = "CIDR da VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "ssh_public_key" {
  description = "Chave pública SSH p/ instâncias Linux"
  type        = string
  default     = ""
}

variable "key_name" {
  description = "Nome da key pair já existente na AWS (EC2 Key Pair)"
  type        = string
  default     = ""
}

variable "use_nat_gateway" {
  description = "Usar NAT Gateway (custa ~$32/mês) em vez de NAT instance"
  type        = bool
  default     = false
}

variable "nat_instance_type" {
  description = "Tipo da instância NAT (CHR/filtro) quando use_nat_gateway=false"
  type        = string
  default     = "t3.nano"
}

variable "enable_deletion_protection" {
  description = "Proteção contra deleção acidental"
  type        = bool
  default     = false
}

variable "allowed_ssh_source" {
  description = "CIDR de origem permitido p/ SSH no bastion (ex: seu IP /32). '*' p/ lab"
  type        = string
  default     = "*"
}

variable "bastion_instance_type" {
  description = "Tipo da instância bastion"
  type        = string
  default     = "t3.nano"
}

# Segmentos do ambiente empresarial simulado (equivalente às VLANs)
variable "segments" {
  description = "Mapeamento nome->CIDR dos subnets privados"
  type        = map(string)
  default = {
    management = "10.10.0.0/24" # mgmt
    servers    = "10.20.0.0/24" # servidores linux
    databases  = "10.30.0.0/24" # postgres
    windows    = "10.40.0.0/24" # AD/DFS
    monitor    = "10.50.0.0/24" # prometheus/grafana/zabbix/wazuh
  }
}

variable "public_subnet_cidr" {
  description = "CIDR do subnet público (NAT/IGW)"
  type        = string
  default     = "10.99.0.0/24"
}
