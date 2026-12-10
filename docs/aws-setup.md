# Setup AWS — autenticação, credenciais e primeiro apply

## 1. Credenciais (sem chaves no git)

```bash
# Opção A: SSO (recomendado)
aws configure sso --profile lab
export AWS_PROFILE=lab

# Opção B: chaves de acesso (IAM user com permissão de EC2/VPC)
export AWS_ACCESS_KEY_ID=...
export AWS_SECRET_ACCESS_KEY=...
export AWS_SESSION_TOKEN=...   # se temporário

# Opção C: profile nomeado
aws configure --profile lab
export AWS_PROFILE=lab
```

Nunca commite `terraform.tfvars` com credenciais — use
`terraform.tfvars.example` como modelo e `.gitignore` já cobre tfvars
com secrets (adicione `*.tfvars` exceto o example se preferir).

## 2. Key pair SSH (opcional, mas recomendado)

```bash
aws ec2 create-key-pair --key-name lab-key --query KeyMaterial --output text > ~/.ssh/lab-key.pem
chmod 400 ~/.ssh/lab-key.pem
```

E injete a chave pública no cloud-init via `ssh_public_key` no tfvars
(root login por chave; senha root vem do hash em cloud-init.yaml.tftpl).

## 3. Primeiro apply

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# edite: aws_profile, ssh_public_key
terraform init
terraform plan
terraform apply
```

## 4. Inventário Ansible

```bash
./scripts/gen-inventory.sh   # gera ansible/inventory/hosts.ini via EC2 API
cd ansible && ansible-playbook -i inventory/hosts.ini playbooks/site.yml
```

Ou `make ansible` (roda o gen-inventory antes).

## 5. Notas operacionais

- **NAT instance**: o user_data do `aws_instance.nat` habilita forwarding.
  Para CHR real como roteador, troque o AMI por uma AMI MikroTik CHR
  (AWS Marketplace) — o desenho atual usa NAT simples para economia.
- **Windows**: as VMs Windows estão comentadas em `terraform/main.tf`.
  Descomente e ajuste `user_data_base64` para o fluxo AD.
- **State**: o `terraform.tfstate` fica local e está no `.gitignore`.
  Para time/CI, configure `backend "s3"` em providers.tf.
- **Custos**: rode `make costs` para estimar gastos do último mês.
