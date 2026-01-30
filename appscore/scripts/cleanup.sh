#!/usr/bin/env bash
set -euo pipefail

LOG_FILE="../logs/appscore-cleanup-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "${LOG_FILE}")
exec 2> >(tee -a "${LOG_FILE}" >&2)

echo "CLEANUP AppScore COMPLET"
echo "Log: ${LOG_FILE}"
echo "========================"

# K3s kubeconfig
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo "[1/4] Suppression Helm releases..."
helm uninstall appscore-core appscore-apps -n appscore || true
helm uninstall opensearch opensearch-dashboards fluent-bit -n logging || true
helm uninstall prom-stack -n monitoring || true

echo "[2/4] Suppression namespaces..."
kubectl delete namespace appscore logging monitoring --ignore-not-found=true || true

echo "[3/4] Suppression PVC persistants..."
kubectl patch pvc -n appscore -p '{"metadata":{"finalizers":null}}' || true
kubectl patch pvc -n logging -p '{"metadata":{"finalizers":null}}' || true
kubectl delete pvc --all -n appscore --ignore-not-found=true || true
kubectl delete pvc --all -n logging --ignore-not-found=true || true

echo "[4/4] Nettoyage terminé !"
echo ""
echo "Vérification :"
helm list -A | grep -E "(appscore|logging|monitoring)" || echo "Aucune release"
kubectl get ns | grep -E "(appscore|logging|monitoring)" || echo "Namespaces supprimés"
kubectl get pvc --all-namespaces | grep -E "(appscore|logging)" || echo "PVC supprimés"
echo ""
echo "Relancer déploiement : ./deploy-appscore.sh"
echo "Log cleanup : ${LOG_FILE}"
