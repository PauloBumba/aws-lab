# make help
AWS_REGION ?= us-east-1
AWS_PROFILE ?=
MON_VM ?= root@10.50.0.10

AWS_ARGS = --region $(AWS_REGION) $(if $(AWS_PROFILE),--profile $(AWS_PROFILE),)

.PHONY: help ec2 tf-init tf-plan tf-apply ansible monitor-deploy monitor-up monitor-down monitor-status status costs

help: ## Mostra esta ajuda
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-15s %s\n", $$1, $$2}'

ec2: ## Lista instâncias EC2 do lab
	aws ec2 describe-instances $(AWS_ARGS) \
	  --filters "Name=tag:Project,Values=lab" \
	  --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value,State.Name,PrivateIpAddress]' \
	  --output table

eips: ## Mostra EIPs/NAT
	aws ec2 describe-addresses $(AWS_ARGS) --output table

tf-init: ## terraform init
	cd terraform && terraform init

tf-plan: ## terraform plan
	cd terraform && terraform plan

tf-apply: ## terraform apply
	cd terraform && terraform apply

ansible: ## Roda playbook principal (gera hosts.ini antes)
	./scripts/gen-inventory.sh
	cd ansible && ansible-playbook -i inventory/hosts.ini playbooks/site.yml

monitor-deploy: ## Copia monitoring/ para mon-prometheus e sobe a stack
	rsync -az --delete monitoring/ $(MON_VM):/opt/monitoring/
	ssh $(MON_VM) 'cd /opt/monitoring && docker compose up -d'

monitor-up: monitor-deploy ## Publica e sobe Prometheus + Grafana na VM

monitor-down: ## Derruba Prometheus + Grafana na VM
	ssh $(MON_VM) 'cd /opt/monitoring && docker compose down'

monitor-status: ## Estado dos containers de monitoramento
	ssh $(MON_VM) 'cd /opt/monitoring && docker compose ps'

status: ## Estado das instâncias
	$(MAKE) ec2

costs: ## Estimativa de custo mensal (Cost Explorer, últimos 30d)
	aws ce get-cost-and-usage $(AWS_ARGS) \
	  --time-period Start=$(shell date -d '-30 days' +%F),End=$(shell date +%F) \
	  --granularity MONTHLY --metrics UnblendedCost \
	  --group-by Type=TAG,Key=Project \
	  --query 'ResultsByTime[0].Groups[?Metrics.UnblendedCost.Amount!=`0`]' \
	  --output table 2>/dev/null || echo "Cost Explorer requer habilitar no console Billing"
