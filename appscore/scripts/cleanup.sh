#!/usr/bin/env bash
set -euo pipefail
mkdir -p "../logs"
LOG_FILE="../logs/appscore-cleanup-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "${LOG_FILE}")
exec 2> >(tee -a "${LOG_FILE}" >&2)
echo "CLEANUP AppScore COMPLET"
echo "Log: ${LOG_FILE}"
echo "========================"
# K3s kubeconfig
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo "[1/6] Suppression Helm releases..."
helm uninstall appscore-core appscore-apps -n appscore || true
helm uninstall opensearch opensearch-dashboards fluent-bit -n logging || true
helm uninstall prom-stack -n monitoring || true

echo "[2/6] Suppression namespaces..."
kubectl delete namespace appscore logging monitoring --ignore-not-found=true || true

echo "[3/6] Suppression PVC persistants..."
kubectl patch pvc -n appscore -p '{"metadata":{"finalizers":null}}' || true
kubectl patch pvc -n logging -p '{"metadata":{"finalizers":null}}' || true
kubectl delete pvc --all -n appscore --ignore-not-found=true || true
kubectl delete pvc --all -n logging --ignore-not-found=true || true

echo "[4/6] Désinstallation Helm..."
if command -v helm >/dev/null 2>&1; then
  sudo rm -f /usr/local/bin/helm
  echo "Helm désinstallé"
else
  echo "Helm déjà absent"
fi

echo "[5/6] Désinstallation k3s..."
if command -v k3s >/dev/null 2>&1; then
  /usr/local/bin/k3s-uninstall.sh || true
  echo "k3s désinstallé"
else
  echo "k3s déjà absent"
fi

echo "[6/6] Nettoyage terminé !"
echo ""
echo "Vérification :"
helm list -A 2>/dev/null | grep -E "(appscore|logging|monitoring)" || echo "Aucune release"
kubectl get ns 2>/dev/null | grep -E "(appscore|logging|monitoring)" || echo "Namespaces supprimés"
kubectl get pvc --all-namespaces 2>/dev/null | grep -E "(appscore|logging)" || echo "PVC supprimés"
command -v helm >/dev/null 2>&1 && echo "Helm encore présent" || echo "Helm supprimé"
command -v k3s  >/dev/null 2>&1 && echo "k3s encore présent"  || echo "k3s supprimé"
echo ""
echo "Log cleanup : ${LOG_FILE}"