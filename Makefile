# Makefile for Kubernetes infrastructure
# Usage: make <command>
# Help: make help

SHELL=/bin/bash
NAMESPACE ?= production
CONTROL_IP ?= 192.168.1.10
WORKER_IP ?= 192.168.1.20
INGRESS_PORT ?= 30635
KUBECONFIG ?= $(HOME)/.kube/config

.PHONY: help check deploy-ingress deploy-monitoring deploy-workloads \
        grafana-password grafana-port-forward ingress-test health-check \
        backup-etcd clean-all smoke-tests deploy-loki deploy-jaeger \
        import-dashboards alertmanager-status runbook-help \
        fix-grafana-pvc fix-grafana-password clean-duplicate-certs generate-postgres-password

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-25s\033[0m %s\n", $$1, $$2}'

check: ## Verify kubectl is working
	kubectl cluster-info
	kubectl get nodes -o wide

deploy-workloads: ## Deploy workloads (namespace, nginx, postgres, ingress)
	kubectl apply -f kubernetes/namespace.yaml
	kubectl apply -f kubernetes/deployments/nginx-deployment.yaml
	kubectl apply -f kubernetes/postgres-statefulset.yaml
	kubectl apply -f kubernetes/configmap-app.yaml
	kubectl apply -f kubernetes/networkpolicy-allow-ingress.yaml
	kubectl apply -f kubernetes/ingress.yaml
	kubectl get all -n production

deploy-monitoring: ## Deploy Prometheus + Grafana + Alertmanager + Loki + Jaeger stack
	helm upgrade --install kps prometheus-community/kube-prometheus-stack \
	  --namespace monitoring --create-namespace \
	  --values .helm-values/prometheus-values.yaml
	kubectl apply -f monitoring/prometheus-rules.yaml
	kubectl apply -f monitoring/podmonitor-data-generator.yaml
	kubectl apply -f monitoring/servicemonitor-cert-manager.yaml
	kubectl create secret generic grafana-admin-secret \
	  -n monitoring \
	  --from-literal=admin-user=admin \
	  --from-literal=admin-password=$$(openssl rand -base64 18) || true
	helm upgrade --install grafana grafana/grafana \
	  --namespace monitoring \
	  --values .helm-values/grafana-values.yaml
	kubectl apply -f .helm-values/alertmanager-config.yaml
	kubectl apply -f monitoring/loki-stack.yaml
	kubectl apply -f monitoring/jaeger.yaml
	kubectl apply -f monitoring/networkpolicy-allow-ingress.yaml

deploy-ingress: ## Deploy NGINX Ingress controller
	helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
	  -n ingress-nginx --create-namespace
	kubectl patch svc -n ingress-nginx ingress-nginx-controller -p \
	  '{"spec":{"type":"NodePort"}}'

grafana-password: ## Show Grafana admin password
	kubectl get secret grafana-admin-secret -n monitoring \
	  -o jsonpath='{.data.admin-password}' | base64 -d; echo

grafana-port-forward: ## Port-forward to Grafana (http://localhost:3000)
	kubectl port-forward -n monitoring svc/grafana 3000:80

prometheus-port-forward: ## Port-forward to Prometheus (http://localhost:9090)
	kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-prometheus 9090:9090

ingress-test: ## Test NGINX Ingress
	curl -k https://$(CONTROL_IP):$(INGRESS_PORT)/ -H "Host: k8s.local"

health-check: ## Run health check script
	./scripts/health-check.sh

backup-etcd: ## Backup etcd (run on control node)
	@echo "Executer sur le nœud de controle : sudo ./scripts/backup-etcd.sh"

smoke-tests: ## Run validation smoke tests (15 tests, 21 assertions)
	./scripts/smoke-tests.sh --verbose

deploy-loki: ## Deploy Loki only (logs, via YAML manifest)
	kubectl apply -f monitoring/loki-stack.yaml

deploy-jaeger: ## Deploy Jaeger only (traces, via YAML manifest)
	kubectl apply -f monitoring/jaeger.yaml

import-dashboards: ## Import the 5 Grafana dashboards
	@echo "Ensure Grafana port-forward is active (make grafana-port-forward)"
	@echo "WARNING: If the password was reset via CLI, use 'admin' instead of the secret"
	@GRAFANA_PWD=$$(kubectl get secret grafana-admin-secret -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d); \
	if [ -z "$$GRAFANA_PWD" ] || [ "$$GRAFANA_PWD" = "" ]; then \
	  echo "Secret vide — mot de passe probablement reinitialise via CLI. Essayer 'admin'"; \
	  GRAFANA_PWD="admin"; \
	fi; \
	for dashboard in monitoring/grafana-dashboards/*.json; do \
	  echo "Importing $$dashboard..."; \
	  curl -s -X POST "http://admin:$$GRAFANA_PWD@localhost:3000/api/dashboards/db" \
	    -H "Content-Type: application/json" \
	    -d "{\"dashboard\": $$(cat $$dashboard), \"overwrite\": true}"; \
	done

alertmanager-status: ## Check AlertManager status
	@kubectl get pods -n monitoring -l app.kubernetes.io/name=alertmanager
	@kubectl get configmap -n monitoring -l app.kubernetes.io/name=alertmanager

runbook-help: ## Show available runbooks
	@echo "Available runbooks:"
	@for f in scripts/runbooks/*.md; do \
	  echo "  - $$f ($$(head -1 $$f | cut -d'-' -f2- | sed 's/#//'))"; \
	done

clean-all: ## Delete all Kubernetes resources (caution!)
	helm uninstall grafana -n monitoring || true
	helm uninstall kps -n monitoring || true
	helm uninstall ingress-nginx -n ingress-nginx || true
	helm uninstall loki -n logging || true
	helm uninstall jaeger -n tracing || true
	kubectl delete ns production monitoring ingress-nginx logging tracing || true

fix-grafana-pvc: ## Fix Grafana PVC permissions (init container chown fail)
	kubectl run fix-grafana-perms --image=busybox --namespace=monitoring \
	  --overrides='{"spec":{"restartPolicy":"Never","securityContext":{"runAsUser":0},"volumes":[{"name":"storage","persistentVolumeClaim":{"claimName":"grafana"}}],"containers":[{"name":"fix","image":"busybox","command":["chmod","-R","777","/var/lib/grafana"],"volumeMounts":[{"name":"storage","mountPath":"/var/lib/grafana"}]}]}}' 2>/dev/null; \
	sleep 10; kubectl logs -n monitoring fix-grafana-perms 2>/dev/null; kubectl delete pod -n monitoring fix-grafana-perms --force --grace-period=0 2>/dev/null

fix-grafana-password: ## Reset Grafana password to "admin"
	kubectl exec -n monitoring deploy/grafana -- grafana-cli admin reset-admin-password admin

clean-duplicate-certs: ## Delete duplicate certificates (README=False)
	kubectl delete certificate -n monitoring grafana-selfsigned-tls || true
	kubectl delete certificate -n production k8s-local-selfsigned-tls || true

generate-postgres-password: ## Generate a new PostgreSQL password
	@NEW_PASS=$$(openssl rand -base64 18); \
	echo "Generating new postgres password..."; \
	kubectl delete secret -n production postgres-secret 2>/dev/null; \
	kubectl create secret generic postgres-secret -n production --from-literal=POSTGRES_PASSWORD=$$NEW_PASS; \
	echo "New password: $$NEW_PASS"; \
	echo "Restarting postgres to apply the new password..."; \
	kubectl rollout restart -n production statefulset postgres
