# 1. Aller dans le dossier du chart

```sh
cd appscore/
```

# 2. Dry-run (simulation)

```sh
# TEST CORE (DB + Cache + Queue)
cd templates/core
helm install appscore-core . -n appscore --create-namespace --dry-run --debug

# TEST APPS (Frontend + APIs)  
cd ../frontend
helm install appscore-apps . -n appscore --dry-run --debug
```

# 3. Déploiement réel

```sh
cd ../core
helm install appscore-core . -n appscore --create-namespace --wait --timeout=5m

# 2. APPS ensuite (applications)
cd ../frontend
helm install appscore-apps . -n appscore --wait --timeout=3m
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
helm upgrade appscore . -n appscore
```

```sh
# Rollback
helm rollback appscore 1 -n appscore
```

```sh
# Désinstaller
helm uninstall appscore -n appscore
```

```sh
# Historique
helm history appscore -n appscore
```

7. Ordre de démarrage attendu

```sh
1. sql_data (StatefulSet)
2. user_data (Redis)
3. rabbitmq (StatefulSet)
4. applicants_api (3 pods)
5. jobs_api (3 pods)
6. identity_api (3 pods)
7. webmvc (3-6 pods HPA)
```

8. Troubleshotting

```sh
kubectl get events -n appscore --sort-by=.lastTimestamp
```
