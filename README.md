# M2 - Rendu Projet Conteneurisation et Orchestration


## mssql statefulset

### Bon à savoir
Statefulset
- les noms de pods sont prévisibles et ordonnés
- lorsqu'elle meurt la même db sera crée avec les même caractérisriques et les même données

clusterIP: None
- permet à notre db d'avoir une identité réseau stable 
Créer un composant secret pour stocker le mot de passe d'accès à la base de donnée

volumeClaimTemplate
- Permet de créer un template de création de volume
- Chaque pod aura son disque privé et non partagé comme dans un déploiement standard

### Commande pour créer un secret
```kubectl create secret generic mssql-secret --from-literal=SA_PASSWORD="YourStrong!Passw0rd"```

securityContext:
        fsGroup: 10001 