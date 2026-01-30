# appscore - Déploiement Kubernetes k3s

## Environnement cible

| Composant    | Configuration           | Notes                                          |
| ------------ | ----------------------- | ---------------------------------------------- |
| Distribution | k3s                     | Déploiement en mode Single Node pour un POC    |
| CNI          | Flannel                 | NetworkPolicy déclaré mais non appliqué        |
| Ingress      | Traefik (natif K3s)     | Ports 80/443 exposés via le contrôleur intégré |
| StorageClass | local-path (par défaut) | Stockage sous /var/lib/rancher/k3s/storage     |
| Namespace    | appscore                | Créé automatiquement à l’installation          |

## Déploiement AUTOMATIQUE (1 script)

```sh
cd appscore/scripts
chmod +x scripts/deploy-appscore.sh
sudo ./scripts/deploy-appscore.sh
```

## ACCÈS DIRECT (après déploiement)

```text
Grafana     : http://IP_SERVEUR:32000 (admin/admin123)
Prometheus  : http://IP_SERVEUR:32001
Web App     : https://webmvc.appscore.local
Logs        : https://dashboard.appscore.local (admin/OpenSearch-P@ssw0rd-Complex-2024!)
Erreurs     : https://dashboard.appscore.local/app/data-explorer/discover#?_q=(query:'level:ERROR OR http.status:5*')
```

## /etc/hosts local requis :

```sh
echo "127.0.0.1 webmvc.appscore.local dashboard.appscore.local" | sudo tee -a /etc/hosts
```

## Tests de Charge

```sh
chmod +x test-load-k6.sh
./test-load-k6.sh
```

## Nettoyage Total

```sh
chmod +x ./cleanup.sh
./cleanup.sh
```

**Environnement :**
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
└── scripts/                   # Script de déploiement général + tests de charge
└── docs/                      # Documentation technique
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

### Stack de logs (Logging)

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

### logging ensuite (EFO Stack)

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
kubectl get pods -n appscore                                                    # Vérifie que les services applicatifs (core + apps) sont bien déployés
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

#### Règles sécurité déclarées :

```text
sqldata(1433) ← jobsapi + applicantsapi SEULEMENT
userdata(6379) ← identityapi SEUL
identityapi(80) ← webmvc SEUL
apis(80) ← webmvc + APIs ↔ APIs
```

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

Ce document explique la mise en place d'une pile de gestion de logs centralisée sur le cluster Kubernetes (K3s) pour le projet AppScore.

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


### Guide d'Installation

#### 1. Préparation de l'environnement

Ajout des dépôts Helm nécessaires :

```sh
helm repo add opensearch https://opensearch-project.github.io/helm-charts/
helm repo add fluent https://fluent.github.io/helm-charts
helm repo update
```

#### Création du namespace dédié :

```sh
kubectl create namespace logging
```
 
#### Arborescence cible

```yaml
appscore/
├── app/
├── core/
├── frontend/
└── logging/
    ├── dashboards-values.yaml
    ├── ingress-dashboard.yaml
    ├── fluent-bit-values.yaml
    └── opensearch-values.yaml
```

#### 2. Installation d’OpenSearch (Core)

Mode : singleNode (adapté à un cluster K3s de test).

```sh
cd ../logging
```

```sh
helm install opensearch opensearch/opensearch -n logging -f opensearch-values.yaml
```

#### Vérification du déploiement :

```sh
kubectl get pods -n logging -l app.kubernetes.io/name=opensearch
```

#### 3. Installation d’OpenSearch Dashboards

L’interface est exposée en HTTPS via Traefik (Ingress de K3s).

```sh
helm install opensearch-dashboards opensearch/opensearch-dashboards -n logging -f dashboards-values.yaml
kubectl apply -f ingress-dashboard.yaml
```

#### Accès local :

```sh
echo "127.0.0.1 dashboard.appscore.local" | sudo tee -a /etc/hosts
```

#### Connexion : https://dashboard.appscore.local

#### 4. Installation de Fluent Bit (Collecteur)

Déployé en DaemonSet, il collecte automatiquement les logs de tous les pods et les envoie à OpenSearch.

```sh
helm upgrade --install fluent-bit fluent/fluent-bit -n logging -f fluent-bit-values.yaml
```

#### Vérification du déploiement :

```sh
kubectl get pods -n logging -l app.kubernetes.io/name=fluent-bit
```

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

- CPU/Mémoire pods
- Latence HTTP APIs  
- Taux erreurs 5xx
- Logs centralisés OpenSearch

### Grafana

![dashboard](/appscore/docs/images/grafana.png)


### Prometheus

![dashboard](/appscore/docs/images/prom.png)

## 13. Troubleshotting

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