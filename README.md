# 1. Aller dans le dossier du chart

```sh
cd appscore/
```

# 2. Installer NGINX Ingress Controller

```sh
# Ajoutez le repo Helm NGINX Ingress
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
```

```sh
# Installez NGINX Ingress
helm install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx \
  --create-namespace \
  --set controller.service.type=NodePort
```

```sh
kubectl create secret tls appscore-tls \
  --cert=./frontend/certs/web.appscore.local+1.pem \
  --key=./frontend/certs/web.appscore.local+1-key.pem \
  -n appscore
```

```sh
echo "127.0.0.1 web.appscore.local" | sudo tee -a /etc/hosts
```

# 2. Dry-run (simulation)

```sh
# TEST CORE (DB + Cache + Queue)
cd core/
helm install appscore-core . -n appscore --create-namespace --dry-run --debug

# TEST APPS (Frontend + APIs)  
cd ../frontend
helm install appscore-apps . -n appscore --dry-run --debug
```

# 3. Déploiement réel

```sh
cd ../core
helm install appscore-core . -n appscore --create-namespace

# 2. APPS ensuite (applications)
cd ../frontend

# Attendre 1min pour que core soit disponible
helm install appscore-apps . -n appscore
```

# 4. Vérifier le statut

```sh
helm status appscore-core -n appscore
helm status appscore-apps -n appscore
```

# 5. Vérificaton

```sh
# Tous les pods
kubectl get pods -n appscore
```

```sh
# Services exposés
kubectl get svc -n appscore
```

```sh
# Logs webmvc (frontend)
kubectl logs -f deployment/webmvc -n appscore
```

```sh
# Port-forward webmvc
kubectl port-forward svc/webmvc 8080:80 -n appscore
# Accéder: http://localhost:8080
```

# 6. Commandes utiles

```sh
# Mise à jour
helm upgrade appscore-core ./core -n appscore
helm upgrade appscore-apps ./frontend -n appscore
```

```sh
# Rollback
helm rollback appscore-core 1 -n appscore
helm rollback appscore-apps 1 -n appscore
```

```sh
# Désinstaller
helm uninstall appscore-core -n appscore
helm uninstall appscore-apps -n appscore
```

```sh
# Historique
helm history appscore-core -n appscore
helm history appscore-apps -n appscore
```

7. Ordre de démarrage attendu

```sh
1. sqldata (StatefulSet)
2. userdata (Redis)
3. rabbitmq (StatefulSet)
4. applicantsapi (3 pods)
5. jobsapi (3 pods)
6. identityapi (3 pods)
7. webmvc (3-6 pods HPA)
```

8. Troubleshotting

```sh
kubectl get events -n appscore --sort-by=.lastTimestamp
kubectl describe pod <pod_name> -n appscore
kubectl get pods -n appscore -o wide
```
