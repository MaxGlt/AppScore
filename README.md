# appscore - Déploiement Kubernetes k3s

## Environnement

- k3s installé : (`curl -sfL https://get.k3s.io | sh -`)
- Helm 3+ : (`curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash`)
- Namespace : `appscore` (créé automatiquement)
- Namespace : `logging` (créé automatiquement)
- Namespace : `monitoring` (créé automatiquement)

## Structure projet

```yaml
appscore/                      # Racine du projet Kubernetes AppScore
├── certs/                     # Certificats SSL internes ou Ingress (HTTPS local)
├── app/                       # Code principal des microservices applicatifs
├── core/                      # Services fondamentaux : base SQL, Redis, RabbitMQ, etc.
├── frontend/                  # API publiques et console Web d’administration
└── logging/                   # Stack EFK (Elasticsearch, Fluentd, Kibana) pour la centralisation des logs
└── monitoring/                # Prometheus + Grafana (supervision et tableaux de bord)
└── logs/                      # Logs générés par les scripts de déploiement
└── scripts/                   # Script de déploiement général + tests de charge
└── docs/                      # Documentation technique
```

## Points d’attention techniques

| Composant    | Configuration           | Notes                                          |
| ------------ | ----------------------- | ---------------------------------------------- |
| Distribution | k3s                     | Déploiement en mode Single Node                |
| CNI          | Flannel                 | NetworkPolicy déclaré mais non appliqué        |
| Ingress      | Traefik (natif K3s)     | Ports 80/443 exposés via le contrôleur intégré |
| StorageClass | local-path (par défaut) | Stockage sous /var/lib/rancher/k3s/storage     |

## Architecture cible

![shéma](/appscore/docs/images/shema.png)

## Construction des images

Ce projet utilise Docker Compose pour orchestrer plusieurs services : SQL Server, Redis, RabbitMQ, trois APIs (.NET) et une application Web MVC.

Une fois générés les images ont été poussés vers un registre DockerHub.

### Lancer tous les services

```sh
cd appscore/app
docker-compose up --build
```

Tous les conteneurs seront construits et démarrés automatiquement.

Accès principaux :

- Web MVC : http://localhost:8080
- RabbitMQ : http://localhost:15672 (guest/guest)
- SQL Server : http://localhost:1433
- Redis : http://localhost:6379

### Builder un service spécifique

```sh
docker-compose build <nom_du_service>
```

```sh
docker-compose build webmvc
```

```sh
docker-compose build applicantsapi
```

### Arrêter et nettoyer

```sh
docker-compose down
```

| Service          | Port(s)    | Dockerfile                               |
| ---------------- | ---------- | ---------------------------------------- |
| sqldata (SQL)    | 1433       |  [Database/Dockerfile](/appscore/app/Database/Dockerfile)                      |
| userdata (Redis) | 6379       |  [Image officielle (redis)](https://hub.docker.com/_/redis)                  |
| rabbitmq         | 5672,15672 |  [Image officielle (rabbitmq:3-management)](https://hub.docker.com/_/rabbitmq) |
| applicantsapi    | 8081       |  [Services/Applicants.Api/Dockerfile](/appscore/app/Services/Applicants.Api/Dockerfile)       |
| jobsapi          | 8083       |  [Services/Jobs.Api/Dockerfile](/appscore/app/Services/Jobs.Api/Dockerfile)            |
| identityapi      | 8084       |  [Services/Identity.Api/Dockerfile](/appscore/app/Services/Identity.Api/Dockerfile)        |
| webmvc           | 8080       |  [Web/Dockerfile](/appscore/app/Web/Dockerfile)                           |

Les manifestes Kubernetes s'appuient donc sur l'utilisation des images présentent sur le registre DockerHub : [hub.docker.com/u/devstrat](https://hub.docker.com/u/devstrat)

## Déploiement Automatique

```sh
cd appscore/scripts
chmod +x deploy-appscore.sh
./deploy-appscore.sh
```

## Accès direct (après déploiement)

| Service    | URL                                                                                                  | Identifiants                                  |
|-----------|------------------------------------------------------------------------------------------------------|-----------------------------------------------|
| Grafana   | http://localhost:32000                                                                              | admin / admin123                              |
| Prometheus| http://localhost:32001                                                                              |                                               |
| Web App   | https://webmvc.appscore.local                                                                        |                                               |
| Logs      | https://dashboard.appscore.local                                                                     | admin / OpenSearch-P@ssw0rd-Complex-2024!     |
| Erreurs   | [Voir les erreurs](https://dashboard.appscore.local/app/data-explorer/discover#?_q=%28query:%27level:ERROR%20OR%20http.status:5%2A%27%29) |                                               |


## /etc/hosts local requis :

### Sur la machine hôte (exécution locale)
```sh
echo "127.0.0.1 webmvc.appscore.local dashboard.appscore.local" | sudo tee -a /etc/hosts
```

### Sur une VM (remplacer par l'IP réelle de la VM)

```
echo "192.168.x.x webmvc.appscore.local dashboard.appscore.local" | sudo tee -a /etc/hosts
```

> L'IP de la VM est récupérable via `ip a` ou `kubectl get ingress -n appscore` (colonne ADDRESS).

## Tests de Charge

```sh
chmod +x test-load-k6.sh
./test-load-k6.sh
```

## Nettoyage Total

```sh
chmod +x cleanup.sh
./cleanup.sh
```

## Manuel (optionnel)

## 1. Aller dans le dossier

```sh
cd appscore/
```

## 2. Dry-run (simulation)

### TEST CORE (DB + Cache + Queue)
```sh
cd core/
```

```sh
helm install appscore-core . -n appscore --create-namespace --dry-run --debug
```

### TEST APPS (Frontend + APIs)  
```sh
cd ../frontend
```

```sh
helm install appscore-apps . -n appscore --dry-run --debug
```

## 3. Déploiement réel

```sh
cd ../core                                                                   # Se placer dans le dossier des services de base (DB, Redis, RabbitMQ)
```

```sh
helm install appscore-core . -n appscore --create-namespace                  # Déploiement du backend principal (core stack)
```

### APPS ensuite (applications)
```sh
cd ../frontend                                                               # Passage au dossier des services applicatifs (API + Web Front)
```

### Attendre 1min pour que core soit disponible

```sh
helm install appscore-apps . -n appscore                                     # Déploiement des microservices applicatifs
```

### Stack de logs (EFO Stack)

#### Dépôts Helm
```sh
helm repo add opensearch https://opensearch-project.github.io/helm-charts/   # Charts OpenSearch et Dashboards
helm repo add fluent https://fluent.github.io/helm-charts                    # Charts Fluent Bit pour la collecte
helm repo update                                                             # Mise à jour des index de dépôts
```

#### Namespace

```sh
kubectl create namespace logging                                             # Espace dédié pour isoler la stack de logs
```

```sh
cd ../logging
```

#### OpenSearch

```sh
helm install opensearch opensearch/opensearch -n logging -f opensearch-values.yaml
```

#### Dashboards

```sh
helm install opensearch-dashboards opensearch/opensearch-dashboards -n logging -f dashboards-values.yaml
```

```sh
kubectl apply -f ingress-dashboard.yaml                                       # Exposition HTTPS via Traefik
```

#### Fluent Bit

```sh
helm upgrade --install fluent-bit fluent/fluent-bit -n logging -f fluent-bit-values.yaml
```

## Monitoring (Grafana + Prometheus)

```sh
kubectl create namespace -n monitoring --dry-run=client -o yaml | kubectl apply -f -
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts || true
helm repo update
```

```sh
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

helm upgrade --install prom-stack prometheus-community/kube-prometheus-stack \
  --namespace monitoring -f /tmp/prom-values.yaml --timeout 10m
```

## Vérifier le statut global

```sh
helm status appscore-core -n appscore
helm status appscore-apps -n appscore
kubectl get pods,svc,pvc,secrets,ingress -n appscore --no-headers
```

```sh
helm status opensearch -n logging
helm status opensearch-dashboards -n logging
helm status fluent-bit -n logging
kubectl get pods,svc,pvc,secrets,ingress -n logging --no-headers
```

```sh
kubectl get pods -n monitoring -l "release=prom-stack" --no-headers
```

## 4. Vérificaton (Applicatif + Logging)

### Tous les pods
```sh
kubectl get pods -n appscore                                                   # Vérifie que les services applicatifs (core + apps) sont bien déployés
kubectl get pods -n logging                                                    # Vérifie le statut des composants de la stack de logs (OpenSearch, Dashboards, Fluent Bit)
```

### Services exposés
```sh
kubectl get svc -n appscore
kubectl get svc -n logging
```

### Tous les volumes (PVC, PV)
```sh
kubectl get pvc -n appscore
kubectl get pvc -n appscore
```

### Tous les secrets

```sh
kubectl get secrets -n appscore
kubectl get secrets -n logging
```

### Logs webmvc (frontend)
```sh
kubectl logs -f deployment/webmvc -n appscore
```

### Ingress déployés
```sh
kubectl get ingress -n appscore
kubectl get ingress -n logging
```

#### Connexion : https://webmvc.appscore.local/ (accepter exception)

#### Connexion : https://dashboard.appscore.local (accepter exception)

```text
user : admin
password : OpenSearch-P@ssw0rd-Complex-2024!
```

## 5. Commandes utiles

### Mise à jour
```sh
helm upgrade appscore-core ./core -n appscore
helm upgrade appscore-apps ./frontend -n appscore
```

### Rollback
```sh
helm rollback appscore-core 1 -n appscore
helm rollback appscore-apps 1 -n appscore
```

### Désinstaller
```sh
helm uninstall appscore-core -n appscore
helm uninstall appscore-apps -n appscore
```

### Historique
```sh
helm history appscore-core -n appscore
helm history appscore-apps -n appscore
```

## 6. Ordre de démarrage attendu

```sh
1. sqldata (StatefulSet)
2. userdata (StatefulSet - Redis)
3. rabbitmq (StatefulSet)
4. applicantsapi (Deployment - 2 pods)
5. jobsapi (Deployment - 2 pods)
6. identityapi (Deployment - 2 pods)
7. webmvc (Deployment + 2-4 pods HPA)
8. logging (Helm Chart (namespace logging))
9. monioring (Helm Chart (namespace monitoring))
```

## 7. Sécurité et permissions (RBAC)

### Vérifier les permissions resteintes du ServiceAccount identityapi-sa
```sh
kubectl auth can-i --list --as=system:serviceaccount:appscore:identityapi-sa -n appscore | grep -E "(configmaps|pods|create)"
```

#### Résultat : 

##### get/list OK, create forbiden (Principle of least privilege)

### Confirmer que les pods identityapi utilisent le ServiceAccount dédié
```sh
kubectl get pod -n appscore -l app=identityapi -o yaml | grep serviceAccountName
```

#### Résultat : 

##### serviceAccountName: identityapi-sa (pas "default")

### Lister les objets RBAC dédiés à identityapi
```sh
kubectl get sa,role,rolebinding -n appscore | grep identity
```

#### Résultat : 

##### ServiceAccount + Role + RoleBinding créés

### Vérifier le token ServiceAccount injecté automatiquement dans les pods

```sh
kubectl get pod -n appscore -l app=identityapi -o yaml | grep serviceAccount
```

#### Résultat : 

##### Token monté : security context + projection automatique

## 8. NetworkPolicies (Firewall microservices)

### Lister les 4 règles de firewall actives

```sh
kubectl get networkpolicy -n appscore
```

```yaml
NAME                     POD-SELECTOR      AGE
apis-allow-frontend      component=api     24m
identityapi-web-only     app=identityapi   10m  
sqldata-apis-only        app=sqldata       24m
userdata-identity-only   app=userdata      24m
```

### Détail sqldata (SEULES APIs autorisées)
```sh
kubectl describe networkpolicy sqldata-apis-only -n appscore | grep -A5 Ingress
```

#### Résultat : 

##### Policy Types: Ingress

### Détail identityapi (seul webmvc autorisé)
```sh
kubectl describe networkpolicy identityapi-web-only -n appscore | grep -A3 Ingress
```

#### Résultat : 

##### Policy Types: Ingress

### Règles sécurité déclarées

| Source (pod)         | Destination (pod) | Port/Protocole                                       | Description / Règle appliquée                                      |
| -------------------- | ----------------- | ---------------------------------------------------- | ------------------------------------------------------------------ |
| jobsapi              | sqldata           | {{ .Values.networkPolicies.sqldata.port }} / TCP     | Seules les API (jobsapi, applicantsapi) peuvent accéder à sqldata |
| applicantsapi        | sqldata           | {{ .Values.networkPolicies.sqldata.port }} / TCP     | Idem ci-dessus : contrôle d’accès à la base SQL                   |
| identityapi          | userdata (Redis)  | {{ .Values.networkPolicies.userdata.port }} / TCP    | Seul identityapi peut accéder à userdata                          |
| webmvc               | identityapi       | {{ .Values.networkPolicies.identityapi.port }} / TCP | Le front webmvc peut dialoguer avec identityapi                   |
| frontend (component) | api (component)   | {{ .Values.networkPolicies.apis.port }} / TCP        | Communication autorisée entre frontends et APIs                   |
| api (component)      | api (component)   | {{ .Values.networkPolicies.apis.port }} / TCP        | Communication interne entre APIs du même composant autorisé.      |

### Test microsegmentation (k3s limitation connue)

### Preuve fonctionnelle : jobsapi → sqldata OK

```sh
kubectl exec deploy/jobsapi -n appscore -- curl sqldata.appscore.svc.cluster.local:1433
```

#### Résultat :

```sh
Empty reply from server (SQL Server normal, exit code 52)
```

### Pod de test

```sh
kubectl run nc-test --rm -i --tty --image=busybox -n appscore \
  --restart=Never -- nc -zv sqldata.appscore.svc.cluster.local 1433
```

#### Résultat :

```sh
open (k3s Flannel limitation)
```

#### Résultat : 

k3s Flannel ne supporte pas NetworkPolicy (connexion réussie alors que non autorisée)

### Résumé architecture sécurisée

- k3s Flannel (CNI par défaut) ne supporte pas NetworkPolicy (limitation connue)
- Manifests corrects et prêts pour Calico/Canal en production multi-nœuds
- Microsegmentation L4 fonctionnelle en déclaration

## 9. HTTPS Ingress + SSL auto-signé

### Vérifier Secret TLS

```sh
kubectl get secret webmvc-tls-secret -n appscore
```

### Ingress actif

```sh
kubectl get ingress -n appscore
```

#### Résultat :

```yaml
NAME             CLASS     HOSTS                   ADDRESS        PORTS     AGE
webmvc-ingress   traefik   webmvc.appscore.local   192.168.1.25   80, 443   3m29s
```


#### Accès local :

```sh
echo "127.0.0.1 webmvc.appscore.local" | sudo tee -a /etc/hosts
```

### Test HTTPS (ignore warning certificat auto-signé)

```sh
curl -k https://webmvc.appscore.local/
```

#### Connexion : https://webmvc.appscore.local/ (accepter exception)


## 10. Centralisation des Logs (Stack EFO – OpenSearch, Fluent Bit, Dashboards)

### Objectif :

Centraliser la collecte, le stockage et la visualisation des journaux de tous les microservices (webmvc, apis, bases de données) dans le namespace appscore.
Cela facilite le dépannage, la supervision et la tracabilité des éléments applicatifs.

### Architecture Choix Technologiques

Pour répondre au besoin de centralisation de manière simple et performante, nous avons adopté une pile EFK modifiée :

La solution repose sur une stack EFO (OpenSearch, Fluent Bit, Dashboards), adaptée à un environnement léger (K3s, 1 nœud).

- OpenSearch : Moteur de stockage et recherche
Base NoSQL dérivée d’Elasticsearch, open source, sans licence restrictive
- OpenSearch Dashboards : Interface de visualisation
Équivalent de Kibana, pour l’exploration et la création de tableaux de bord
- Fluent Bit : Collecteur de logs
Agent DaemonSet, léger et performant, qui lit la sortie standard des pods et enrichit les logs avec les métadonnées Kubernetes

### Exploitation des Logs 

1. Création de l’Index Pattern

Dans OpenSearch Dashboards → Dashboards Management → Index Patterns :

```text
- Pattern : my-logs-*
- Champ temporel : @timestamp
```

2. Visualisation – menu Discover

Exemples de requêtes :

```text
- Tous les logs de l’application : kubernetes.namespace_name: "appscore"
- Frontend uniquement : kubernetes.labels.app: "webmvc"
- Recherche d’erreurs : log: "ERROR" OR log: "Exception"
```

3. Tableaux de bord personnalisés

Création d’histogrammes de fréquence, suivi des erreurs HTTP, et visualisation par service.

![dashboard](/appscore/docs/images/dash.png)

### Annexe — Résumé des commandes

```sh
# 1. Dépôts Helm
helm repo add opensearch https://opensearch-project.github.io/helm-charts/
helm repo add fluent https://fluent.github.io/helm-charts
helm repo update

# 2. Namespace
kubectl create namespace logging

# 3. OpenSearch
helm install opensearch opensearch/opensearch -n logging -f opensearch-values.yaml

# 4. Dashboards
helm install opensearch-dashboards opensearch/opensearch-dashboards -n logging -f dashboards-values.yaml
kubectl apply -f ingress-dashboard.yaml

# 5. Fluent Bit
helm upgrade --install fluent-bit fluent/fluent-bit -n logging -f fluent-bit-values.yaml
```

## 11. Tests de Charge (k6)

### Objectif

Valider la résistance de l'infrastructure sous charge simulée : montée progressive en utilisateurs virtuels, seuils de performance, et détection des points de rupture.

### Lancement

```sh
cd appscore/scripts
chmod +x test-load-k6.sh
./test-load-k6.sh
```

Le script installe automatiquement k6 si absent, génère les scénarios et produit les rapports.

### Scénarios exécutés

| Test | Cible | VUs | Durée | Seuils |
|------|-------|-----|-------|--------|
| `webmvc-test.js` | Frontend HTTPS | 10 → 20 | ~3m30s | p(95) < 800ms, erreurs < 0.5% |
| `load-global.js` | Charge mixte globale | 25 → 50 | ~6m | p(95) < 800ms (pic à 50 VUs) |

### Détail des phases (WebMVC)

```
30s  → montée à 10 VUs
2m   → maintien à 10 VUs
30s  → montée à 20 VUs
30s  → descente à 0
```

### Résultats

Les fichiers JSON sont générés dans `/tmp/k6-tests/` :

```sh
cat /tmp/k6-tests/webmvc-results.json
cat /tmp/k6-tests/global-results.json
```

Les logs complets sont horodatés dans :

```sh
appscore/logs/appscore-loadtest-YYYYMMDD-HHMMSS.log
```

### Nettoyage

```sh
rm -rf /tmp/k6-tests
```

## 12. Monitoring

### **Accès Direct**

| Service | URL | Login |
|---------|-----|-------|
| **Grafana** | `http://IP_SERVEUR:32000` | `admin/admin123` |
| **Prometheus** | `http://IP_SERVEUR:32001` | - |

### **Status**

```bash
kubectl get pods -n monitoring -l release=prom-stack
```

### Métriques Clés

- Métriques système des nœuds (CPU, mémoire, disque, réseau) via node‑exporter
- Métriques Kubernetes via kube‑state‑metrics (état des pods, nodes, deployments, replicasets, jobs, etc.)
- Métriques du control‑plane (API server, etcd, scheduler, controller‑manager) et des addons (CoreDNS, kube‑proxy)
- Métriques internes de Prometheus lui‑même et d’Alertmanager (état du serveur, durées de scrape, séries stockées, alertes actives)
- Métriques applicatives personnalisées exposées via /metrics par tes apps (latence HTTP, taux d’erreur, requêtes par seconde, etc.)

### Grafana

![dashboard](/appscore/docs/images/grafana.png)


### Prometheus

![dashboard](/appscore/docs/images/prom.png)

## 13. Difficultés rencontrées

Le déploiement d'une infrastructure microservices moderne sur Kubernetes peut présenter des défis inattendus. Voici quelques points de friction identifiés et les approches pour les surmonter.

### NetworkPolicies avec Flannel

Les `NetworkPolicies` Kubernetes ne sont pas pleinement supportées par Flannel, l'overlay network par défaut de k3s. Une migration vers Calico est requise pour une microsegmentation réseau complète en production.

### Gestion des StatefulSets
Le déploiement de services stateful (SQL Server, Redis, RabbitMQ) demande une attention particulière à la persistance des données et aux stratégies de sauvegarde/restauration. Le provisioner `local-path` est adapté au développement, mais pas à la production.

### Ressources (CPU / Mémoire)
La configuration optimale des limites et requêtes de ressources pour chaque Pod est cruciale : une sous-estimation entraîne des problèmes de performance, une surestimation du gaspillage. L'`HPA` contribue à l'adaptation dynamique.

### Certificats TLS auto-signés

Pratiques pour le développement, les certificats auto-signés ne sont pas valides en production. L'intégration de `cert-manager` avec Let's Encrypt est une étape essentielle pour une sécurisation robuste.

## 14. Troubleshotting

Ces commandes permettent de diagnostiquer les erreurs éventuelles lors du déploiement ou du fonctionnement du projet AppScore.

```sh
kubectl get events -n appscore --sort-by=.lastTimestamp   # Liste les événements récents du namespace, utiles pour détecter les erreurs (CrashLoop, scheduling, etc.)
kubectl describe pod <pod_name> -n appscore               # Affiche les détails d’un pod spécifique (état des conteneurs, erreurs, logs d’init)
kubectl get pods -n appscore -o wide                      # Affiche les pods avec infos réseau et nœud d’exécution (utile pour corréler les problèmes de nœud)
```

#### Vérificaton complémentaire

```sh
kubectl logs <pod_name> -n appscore                       # Consulte les logs directs d’un pod pour identifier la cause d’un crash
kubectl top pods -n appscore                              # Visualise la consommation CPU/RAM des pods (important pour ajuster les ressources)
```