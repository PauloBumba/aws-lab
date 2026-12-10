locals {
  name = "${var.project}-lab"

  # VMs do ambiente empresarial simulado.
  # AMIs resolvidas via data "aws_ami" (Debian 12 / Windows Server 2022).
  vms = {
    "srv-linux-01" = {
      segment       = "servers"
      os            = "linux"
      instance_type = "t3.small"
      description   = "Servidor Linux app-01"
    }
    "srv-linux-02" = {
      segment       = "servers"
      os            = "linux"
      instance_type = "t3.small"
      description   = "Servidor Linux app-02"
    }
    "db-postgres-01" = {
      segment       = "databases"
      os            = "linux"
      instance_type = "t3.medium"
      description   = "PostgreSQL primario"
    }
    "db-postgres-02" = {
      segment       = "databases"
      os            = "linux"
      instance_type = "t3.small"
      description   = "PostgreSQL replica streaming"
    }
    "mon-prometheus" = {
      segment       = "monitor"
      os            = "linux"
      instance_type = "t3.small"
      description   = "Prometheus + Grafana"
    }
    "mon-zabbix" = {
      segment       = "monitor"
      os            = "linux"
      instance_type = "t3.small"
      description   = "Zabbix server"
    }
    "mon-wazuh" = {
      segment       = "monitor"
      os            = "linux"
      instance_type = "t3.medium"
      description   = "Wazuh manager + indexer (SIEM)"
    }
    # --- Fase 6: Windows ---
    # "win-dc-01" = { segment = "windows", os = "windows", instance_type = "t3.large",
    #                 description = "AD DS + DNS + DHCP (primario)" }
    # "win-dc-02" = { segment = "windows", os = "windows", instance_type = "t3.large",
    #                 description = "AD DS replica + DNS + DHCP failover" }
    # "win-dfs-01" = { segment = "windows", os = "windows", instance_type = "t3.large",
    #                  description = "DFS Namespace + Replication" }
  }
}

# --- Rede ------------------------------------------------------------------

data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "${local.name}-vpc" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "${local.name}-igw" }
}

# Subnets privados por segmento (equivalente às VLANs)
resource "aws_subnet" "private" {
  for_each = var.segments

  vpc_id                  = aws_vpc.lab.id
  cidr_block              = each.value
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false

  tags = { Name = "${local.name}-${each.key}" }
}

# Subnet público p/ NAT instance/gateway
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = { Name = "${local.name}-public" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab.id
  }

  tags = { Name = "${local.name}-public-rt" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# --- Egress das subnets privadas --------------------------------------------

resource "aws_eip" "nat" {
  count  = var.use_nat_gateway ? 1 : 0
  domain = "vpc"
  tags   = { Name = "${local.name}-nat-eip" }
}

resource "aws_nat_gateway" "lab" {
  count         = var.use_nat_gateway ? 1 : 0
  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public.id

  tags = { Name = "${local.name}-nat" }

  depends_on = [aws_internet_gateway.lab]
}

# NAT instance (CHR ou amazon-linux com iptables) quando NAT GW desligado
resource "aws_instance" "nat" {
  count = var.use_nat_gateway ? 0 : 1

  ami                    = data.aws_ami.nat.id
  instance_type          = var.nat_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.nat.id]

  source_dest_check = false

  user_data = <<-EOF
    #!/bin/bash
    # NAT instance single-NIC: source_dest_check=false + MASQUERADE na eth0
    yum install -y iptables-services
    sysctl -w net.ipv4.ip_forward=1
    echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-nat.conf
    iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE
    iptables -A FORWARD -m state --state RELATED,ESTABLISHED -j ACCEPT
    iptables -A FORWARD -j ACCEPT
    service iptables save
    systemctl enable --now iptables
  EOF

  tags = { Name = "${local.name}-nat" }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_route_table" "private" {
  for_each = var.segments

  vpc_id = aws_vpc.lab.id

  route {
    cidr_block           = "0.0.0.0/0"
    nat_gateway_id       = var.use_nat_gateway ? aws_nat_gateway.lab[0].id : null
    network_interface_id = var.use_nat_gateway ? null : aws_instance.nat[0].primary_network_interface_id
  }

  tags = { Name = "${local.name}-${each.key}-rt" }
}

resource "aws_route_table_association" "private" {
  for_each = var.segments

  subnet_id      = aws_subnet.private[each.key].id
  route_table_id = aws_route_table.private[each.key].id
}

# --- Security groups ---------------------------------------------------------

resource "aws_security_group" "nat" {
  name        = "${local.name}-nat"
  description = "NAT instance: ingress das privadas, egress tudo"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "tráfego das subnets privadas"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = values(var.segments)
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name}-nat" }
}

# Um SG por segmento; libera tráfego interno entre todos os segmentos do lab
resource "aws_security_group" "tier" {
  for_each = var.segments

  name        = "${local.name}-${each.key}"
  description = "Tier ${each.key}"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "todo o tráfego interno do lab"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  ingress {
    description = "SSH da subnet pública/admin"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.public_subnet_cidr]
  }

  ingress {
    description     = "SSH via bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name}-${each.key}" }
}

# SG extra p/ Windows: RDP entre segmentos + da subnet pública
resource "aws_security_group" "windows_rdp" {
  count = contains(keys(local.vms), "win-dc-01") ? 1 : 0

  name        = "${local.name}-windows-rdp"
  description = "RDP p/ VMs Windows"
  vpc_id      = aws_vpc.lab.id

  ingress {
    from_port   = 3389
    to_port     = 3389
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr, var.public_subnet_cidr]
  }

  tags = { Name = "${local.name}-windows-rdp" }
}

# --- AMIs -------------------------------------------------------------------

data "aws_ami" "debian12" {
  most_recent = true
  owners      = ["136693071363"] # Debian official

  filter {
    name   = "name"
    values = ["debian-12-amd64-*"]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

data "aws_ami" "windows2022" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }
}

data "aws_ami" "nat" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# --- IAM / SSM (acesso via plataforma: Session Manager) ----------------------

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lab" {
  name               = "${local.name}-instance-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json

  tags = { Name = "${local.name}-instance-role" }
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.lab.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "lab" {
  name = "${local.name}-instance-profile"
  role = aws_iam_role.lab.name
}

# --- Bastion (salto SSH p/ as VMs privadas) ------------------------------------

resource "aws_security_group" "bastion" {
  name        = "${local.name}-bastion"
  description = "Bastion: SSH de allowed_ssh_source, resto egress"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "SSH do admin"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_source]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name}-bastion" }
}

resource "aws_instance" "bastion" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.bastion_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.bastion.id]
  key_name               = var.key_name != "" ? var.key_name : null
  iam_instance_profile   = aws_iam_instance_profile.lab.name

  # Injeta a mesma chave pública das VMs para SSH direto no bastion
  user_data = var.ssh_public_key == "" ? "" : join("\n", [
    "#!/bin/bash",
    "mkdir -p /home/ec2-user/.ssh",
    "echo \"${trimspace(var.ssh_public_key)}\" > /home/ec2-user/.ssh/authorized_keys",
    "chown -R ec2-user:ec2-user /home/ec2-user/.ssh",
    "chmod 700 /home/ec2-user/.ssh && chmod 600 /home/ec2-user/.ssh/authorized_keys",
  ])

  tags = {
    Name    = "${local.name}-bastion"
    Project = var.project
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

# --- Instâncias ---------------------------------------------------------------

resource "aws_instance" "vm" {
  for_each = local.vms

  ami                    = each.value.os == "windows" ? data.aws_ami.windows2022.id : data.aws_ami.debian12.id
  instance_type          = each.value.instance_type
  subnet_id              = aws_subnet.private[each.value.segment].id
  vpc_security_group_ids = concat([aws_security_group.tier[each.value.segment].id], contains(keys(local.vms), "win-dc-01") && each.value.os == "windows" ? [aws_security_group.windows_rdp[0].id] : [])
  key_name               = var.key_name != "" ? var.key_name : null
  iam_instance_profile   = aws_iam_instance_profile.lab.name

  # root SSH key injetada via user_data (independe de key pair)
  user_data = each.value.os == "linux" ? templatefile("${path.module}/cloud-init.yaml.tftpl", {
    hostname    = each.key
    ssh_pub_key = var.ssh_public_key
    vm_password = "Vm@Lab123"
  }) : ""

  # Windows: user_data PowerShell para prep inicial (ver docs/aws-setup.md)
  user_data_base64 = each.value.os == "windows" ? base64encode(templatefile("${path.module}/win-userdata.ps1.tftpl", {
    hostname = each.key
  })) : null

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required" # IMDSv2
  }

  tags = {
    Name        = "${local.name}-${each.key}"
    Description = each.value.description
    Segment     = each.value.segment
    Project     = var.project
  }

  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

output "instance_ips" {
  description = "IPs privados das VMs (para o inventory do Ansible)"
  value       = { for k, v in aws_instance.vm : k => v.private_ip }
}

output "nat_instance_public_ip" {
  value = var.use_nat_gateway ? aws_eip.nat[0].public_ip : try(aws_instance.nat[0].public_ip, null)
}

output "bastion_public_ip" {
  description = "IP público do bastion (SSH admin)"
  value       = aws_instance.bastion.public_ip
}

output "bastion_instance_id" {
  description = "ID do bastion (SSM start-session)"
  value       = aws_instance.bastion.id
}
