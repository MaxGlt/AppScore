# appscore - Déploiement Kubernetes k3s

## Environnement cible

| Composant    | Configuration       | Notes                                |
| ------------ | ------------------- | ------------------------------------ |
| Distribution | k3s                 | Single node POC                      |
| CNI          | Flannel             | NetworkPolicy déclaré (non appliqué) |
| Ingress      | Traefik (natif)     | Ports 80/443 exposés                 |
| StorageClass | local-path (défaut) | /var/lib/rancher/k3s/storage         |
| Namespace    | appscore            | Créé automatiquement                 |               |


**Prérequis :**
- k3s installé : (`curl -sfL https://get.k3s.io | sh -`)
- Helm 3+ : (`curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash`)
- Namespace : `appscore` (créé automatiquement)

## Structure projet

```tree
appscore/
├── core/ # sqldata, userdata, rabbitmq
└── frontend/ # webmvc + 3 APIs
```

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
cd ../core
```

```sh
helm install appscore-core . -n appscore --create-namespace
```

### APPS ensuite (applications)
```sh
cd ../frontend
```

### Attendre 1min pour que core soit disponible
```sh
helm install appscore-apps . -n appscore
```

## 4. Vérifier le statut

```sh
helm status appscore-core -n appscore
helm status appscore-apps -n appscore
```

## 5. Vérificaton

### Tous les pods
```sh
kubectl get pods -n appscore
```

### Services exposés
```sh
kubectl get svc -n appscore
```

### Tous les volumes (PVC, PV)
```sh
kubectl get pvc -n appscore
kubectl get pvc -n appscore
```

### Logs webmvc (frontend)
```sh
kubectl logs -f deployment/webmvc -n appscore
```

### Port-forward webmvc
```sh
kubectl port-forward svc/webmvc 8080:80 -n appscore
```

#### Accéder: http://localhost:8080

## 6. Commandes utiles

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

## 7. Ordre de démarrage attendu

```sh
1. sqldata (StatefulSet)
2. userdata (StatefulSet - Redis)
3. rabbitmq (StatefulSet)
4. applicantsapi (Deployment - 2 pods)
5. jobsapi (Deployment - 2 pods)
6. identityapi (Deployment - 2 pods)
7. webmvc (Deployment + 2-4 pods HPA)
```

## 8. Sécurité et permissions (RBAC)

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

## 9. NetworkPolicies (Firewall microservices)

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

## 10. HTTPS Ingress + SSL auto-signé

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

### Test HTTPS (auto-signé)

```sh
curl -k https://webmvc.appscore.local/
```

### Accès HTTPS local (obligatoire)

```sh
echo "127.0.0.1 webmvc.appscore.local" | sudo tee -a /etc/hosts
```

### Test HTTPS (ignore warning certificat auto-signé)

```sh
curl -k https://webmvc.appscore.local/
```

#### Accéder: https://webmvc.appscore.local/ (accepter exception)

## 11. Troubleshotting

```sh
kubectl get events -n appscore --sort-by=.lastTimestamp
kubectl describe pod <pod_name> -n appscore
kubectl get pods -n appscore -o wide
```


# Centralisation des Logs (Stack EFK) avec OpenSearch et Fluent Bit

 Ce document explique la mise en place d'une pile de gestion de logs centralisée sur le cluster Kubernetes (K3s) pour le projet AppScore.
Objectif

Collecter, stocker et visualiser les journaux (logs) de tous les micro-services (webmvc, apis, bases de données) déployés dans le namespace appscore. Cela permet un dépannage rapide et un suivi de l'infrastructure.
Architecture Choix Technologiques

Pour répondre au besoin de centralisation de manière simple et performante, nous avons adopté une pile EFK modifiée :

    OpenSearch (Moteur de recherche)
        Rôle : Base de données NoSQL stockant tous les logs.
        Choix : Fork Open-Source d'Elasticsearch, 100% compatible, mais sans changement de licence restrictif. Idéal pour les projets open-source.
    OpenSearch Dashboards (Interface Visuelle)
        Rôle : Interface Web pour rechercher, filtrer et visualiser les logs.
        Choix : Équivalent de Kibana.
    Fluent Bit (Collecteur)
        Rôle : Agent installé sur chaque nœud qui lit la sortie standard (stdout) des pods et envoie les données vers OpenSearch.
        Choix : Ultra-léger (~1MB de RAM), très performant pour le K8s logging, remplace avantageusement Logstash ou Fluentd pour ce cas d'usage.

Prérequis

    Cluster K3s en cours d'exécution.
    Helm 3+ installé.
    kubectl configuré pour accéder au cluster.

# Guide d'Installation
1. Préparation de l'environnement

Ajout des dépôts Helm nécessaires :

helm repo add opensearch https://opensearch-project.github.io/helm-charts/helm repo add fluent https://fluent.github.io/helm-chartshelm repo update


# Création du namespace dédié aux logs :
kubectl create namespace logging
 
# Résumé de l'arborescence cible
M2-K8SPROJECT
└── appscore
    ├── app (tes sources Docker)
    ├── core (Infra : SQL, Redis, RabbitMQ)
    ├── frontend (Tes APIs et ton Web)
    └── logging  <-- À CRÉER
        ├── dashboard-values.yaml
        └── fluent-bit-values.yaml
        ├── ingress-dashboard-values.yaml
        └── opensearch-values.yaml


# 2. Déploiement d'OpenSearch (Core) 

OpenSearch est installé en mode singleNode pour s'adapter à notre cluster K3s à 1 nœud (POC). 

Fichier de configuration : opensearch-values.yaml 

# Installation
```sh
helm install opensearch opensearch/opensearch -n logging -f opensearch-values.yaml

# Vérification du démarrage (Peut prendre quelques minutes)
kubectl get pods -n logging -l app.kubernetes.io/name=opensearch
```



# 3. Déploiement d'OpenSearch Dashboards 

L'interface est exposée via l'Ingress Controller (Traefik) de K3s en HTTPS. 

Fichier de configuration : dashboards-values.yaml 

# Installation 
```sh
helm install opensearch-dashboards opensearch/opensearch-dashboards -n logging -f dashboards-values.yaml
kubectl apply -f ingress-dashboard.yaml
```
Accès :
Ajouter 127.0.0.1 dashboard.appscore.local dans /etc/hosts et se connecter sur ``https://dashboard.appscore.local`. 



# 4. Déploiement de Fluent Bit 

Fluent Bit est déployé en tant que DaemonSet, garantissant un pod de collecteur sur chaque nœud du cluster. Il automatiquement l'ajout des métadonnées Kubernetes (namespace, pod, labels). 

# Fichier de configuration : fluent-bit-values.yaml 

# Installation
```sh
helm upgrade --install fluent-bit fluent/fluent-bit -n logging -f fluent-bit-values.yaml
kubectl get pods -n logging -l app.kubernetes.io/name=fluent-bit
```

# Exploitation des Logs 

Une fois la stack déployée, voici comment visualiser les logs de l'application appscore. 
1. Configuration de l'Index Pattern 

Dans OpenSearch Dashboards > Stack Management > Index Patterns : 

    Créer un pattern : my-logs-* 
    Sélectionner le champ temporel : @timestamp

2. Visualisation des Logs (Discover) 

Aller dans le menu Discover. 

     Voir tout le projet : kubernetes.namespace_name: "appscore"
     Voir uniquement le Frontend : kubernetes.labels.app: "webmvc"
     Rechercher des erreurs : log: "ERROR" OR log: "Exception"
     

3. Exemples de Dashboards 

Il est possible de créer des graphiques (Histogrammes) montrant l'activité des services par heure, ou des tables de fréquence des erreurs HTTP. 

![alt text](<Screenshot From 2026-01-29 00-54-34.png>)











Création du namespace dédié aux logs : 

# 1. Add repo
helm repo add opensearch https://opensearch-project.github.io/helm-charts/
helm repo update

# 2. Namespace
kubectl create namespace logging

# 3. Install OpenSearch (Core)
cd appscore/logging
helm install opensearch opensearch/opensearch -n logging -f opensearch-values.yaml

# 4. Install Dashboards
helm install opensearch-dashboards opensearch/opensearch-dashboards -n logging -f dashboards-values.yaml

# 5. Install Fluent Bit (Collector)
helm install fluent-bit opensearch-project/fluent-bit -n logging -f fluent-bit-values.yaml