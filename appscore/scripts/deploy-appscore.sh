#!/usr/bin/env bash
set -euo pipefail

### Script COMPLET AppScore + LOG automatique
LOG_FILE="../logs/appscore-deploy-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "${LOG_FILE}")
exec 2> >(tee -a "${LOG_FILE}" >&2)

### Paramètres
PROM_STACK_RELEASE="prom-stack"
PROM_NAMESPACE="monitoring"
APPSCORE_NAMESPACE="appscore"
LOGGING_NAMESPACE="logging"

echo "Déploiement COMPLET AppScore + Monitoring + Logging"
echo "Log sauvegardé : ${LOG_FILE}"
echo "======================================================"
echo "Date: $(date)"
echo "Hôte: $(hostname)"
echo "Utilisateur: $(whoami)"
echo ""

### 1. Prérequis (k3s + Helm + Monitoring)
echo "[1/6] Prérequis + Monitoring... ($(date))"
if ! systemctl is-active --quiet k3s >/dev/null 2>&1; then
  echo "Installation k3s..."
  curl -sfL https://get.k3s.io | sh -
else
  echo "k3s déjà actif"
fi
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

if ! command -v helm >/dev/null 2>&1; then
  echo "Installation Helm..."
  curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  sleep 2
else
  echo "Helm OK ($(helm version --short))"
fi

# Monitoring
echo "Déploiement Monitoring..."
kubectl create namespace ${PROM_NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts || true
helm repo update

cat > /tmp/prom-values.yaml << 'EOF'
grafana:
  service: 
    type: NodePort
    nodePort: 32000
  adminPassword: "admin123"
prometheus:
  service:
    type: NodePort
    nodePort: 32001
EOF

helm upgrade --install ${PROM_STACK_RELEASE} prometheus-community/kube-prometheus-stack \
  --namespace ${PROM_NAMESPACE} -f /tmp/prom-values.yaml --timeout 10m

echo "Monitoring déployé"

### 2. DRY-RUN AppScore
echo "[2/6] Dry-run AppScore... ($(date))"
cd ../core
echo "Core dry-run..."
helm install appscore-core . -n ${APPSCORE_NAMESPACE} --create-namespace --dry-run --debug

cd ../frontend
echo "Frontend dry-run..."
helm install appscore-apps . -n ${APPSCORE_NAMESPACE} --dry-run --debug
echo "Dry-runs OK"

### 3. DÉPLOIEMENT RÉEL AppScore
echo "[3/6] Déploiement réel... ($(date))"
cd ../core
echo "Core réel..."
helm install appscore-core . -n ${APPSCORE_NAMESPACE} --create-namespace

cd ../frontend
echo "Attente core (60s)..."
sleep 60
echo "Apps réel..."
helm install appscore-apps . -n ${APPSCORE_NAMESPACE}
echo "AppScore déployé"

### 4. Stack Logging
echo "[4/6] Stack Logging... ($(date))"
helm repo add opensearch https://opensearch-project.github.io/helm-charts || true
helm repo add fluent https://fluent.github.io/helm-charts || true
helm repo update

kubectl create namespace ${LOGGING_NAMESPACE} || true

cd ../logging
echo "OpenSearch..."
helm install opensearch opensearch/opensearch -n ${LOGGING_NAMESPACE} -f opensearch-values.yaml

echo "Dashboards..."
helm install opensearch-dashboards opensearch/opensearch-dashboards -n ${LOGGING_NAMESPACE} -f dashboards-values.yaml

echo "Ingress..."
kubectl apply -f ingress-dashboard.yaml

echo "Fluent Bit..."
helm upgrade --install fluent-bit fluent/fluent-bit -n ${LOGGING_NAMESPACE} -f fluent-bit-values.yaml
echo "Logging déployé"

### 5. STATUS COMPLÈT
echo "[5/6] STATUS FINAL... ($(date))"
echo "==================== APPSCORE ===================="
helm status appscore-core -n ${APPSCORE_NAMESPACE}
helm status appscore-apps -n ${APPSCORE_NAMESPACE}
kubectl get pods,svc,pvc,secrets,ingress -n ${APPSCORE_NAMESPACE} --no-headers

echo ""
echo "==================== LOGGING ===================="
helm status opensearch -n ${LOGGING_NAMESPACE}
helm status opensearch-dashboards -n ${LOGGING_NAMESPACE}
helm status fluent-bit -n ${LOGGING_NAMESPACE}
kubectl get pods,svc,pvc,secrets,ingress -n ${LOGGING_NAMESPACE} --no-headers

echo ""
echo "=================== MONITORING ==================="
kubectl get pods -n ${PROM_NAMESPACE} -l "release=${PROM_STACK_RELEASE}" --no-headers

### 6. ACCÈS FINAL
echo "[6/6] ACCÈS & RÉSUMÉ... ($(date))"
NODE_IP=$(hostname -I | awk '{print $1}')
echo ""
echo "DÉPLOIEMENT TERMINÉ !"
echo "=========================="
echo "Grafana     : http://${NODE_IP}:32000"
echo "admin/admin123"
echo ""
echo "Prometheus  : http://${NODE_IP}:32001"
echo ""
echo "WebMVC      : https://webmvc.appscore.local/"
echo ""
echo "FILTRE ERREURS PRÊT : https://dashboard.appscore.local/app/data-explorer/discover#?_q=(filters:!(),query:(language:kuery,query:'error%20OR%20fatal'))"
echo "Dashboard   : https://dashboard.appscore.local"
echo "admin / OpenSearch-P@ssw0rd-Complex-2024!"
echo ""
echo "Logs :"
echo "kubectl logs -f deployment/webmvc -n appscore"
echo ""
echo "Log complet : ${LOG_FILE}"
echo "Cleanup :"
echo "helm uninstall appscore-core appscore-apps -n appscore"
echo "helm uninstall opensearch opensearch-dashboards fluent-bit -n logging"
echo "helm uninstall ${PROM_STACK_RELEASE} -n ${PROM_NAMESPACE}"

echo ""
echo "Déploiement terminé : $(date)"
