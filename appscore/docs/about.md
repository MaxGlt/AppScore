# I - Présentation de Kubernetes

Kubernetes, ou k8s en abrégé, est un orchestrateur de conteneurs open source. Il s'agit d'un dérivé de l’outil BORG développé par les ingénieurs de Google. Ce dernier a donc confié le projet Kubernetes à la Cloud Native Computing Foundation (projet de la Linux Foundation) qui a été fondée en 2015 pour aider à faire progresser la technologie des conteneurs.

Kubernetes résout de nombreux problèmes liés à l'exécution d'une architecture de microservices en production. Kubernetes s'occupe automatiquement de la mise à l'échelle, de l'auto réparation, de l'équilibrage de charge, des mises à jour progressives et d'autres tâches qui étaient auparavant effectuées manuellement par les ingénieurs DevOps.

## A - De Docker à Kubernetes

Docker et Kubernetes sont des technologies complémentaires. Lorsque Kubernetes orchestre un nouveau déploiement d'un conteneur, il demandera à Docker (ou à un autre moteur d'exécution de conteneur) de lancer les conteneurs spécifiés.

Le principal avantage de Kubernetes est qu'il déterminera automatiquement comment planifier et distribuer les Pods (nous reviendrons sur la terminologie sous peu), plutôt que d'avoir un ingénieur DevOps demandant manuellement à Docker d'effectuer ces tâches.

En résumé, Kubernetes est l'orchestrateur et Docker est le moteur d'exécution (runtime) des conteneurs.

## B - Kubernetes & Swarm

Avec Docker supportant désormais nativement Kubernetes, le débat entre Kubernetes et Docker Swarm a maintenant été largement réduit. Cependant, si nous partons de zéro, nous voudrons peut-être savoir en quoi chacune de ces solutions d'orchestration de conteneurs diffère et comment elles fonctionnent les unes avec les autres.

### b.1 - Docker Swarm

Docker est surtout connu pour avoir standardisé le format de conteneur, ce qui a permit de simplifier la gestion des dépendances et binaires dans de nombreux environnements applicatifs. Avec une sémantique de type git, les images Docker fonctionnent de manière intuitive et ont fini par influencer la Cloud Native Computing Foundation (CNCF) et l'Open Container Initiative (OCI).

Alors que de plus en plus de membres de la communauté adoptaient Docker, le besoin d'une solution d'orchestration de conteneurs est naturellement apparu. Avant l'introduction de Docker Swarm, Mesos et Kubernetes étaient en fait recommandés par Docker comme solution de gestion de conteneurs en production.

Depuis lors, Docker est devenu plus qu'un simple fournisseur de format de fichier Docker. Un hub Docker, un registre, un cloud et d'autres services ont été ajoutés pour devenir une véritable plate-forme de service. L'un des principaux atouts de Docker Swarm est que si nous utilisons déjà des fichiers docker-compose, il est très facile de le configurer et de commencer à l'utiliser.

Cependant, si nous ne voulons pas dépendre de l'ensemble de la suite d'outils Docker, alors Docker Swarm n'est pas aussi interoperable que Kubernetes ou Mesos.

### b.2 - Kubernetes

Aucune autre entreprise ne peut égaler la vaste expérience de Google dans la gestion de milliards de conteneurs. Ainsi, lorsque Google a décidé de faire don de Kubernetes, basé sur son outil propriétaire appelé Borg, à la Cloud Native Computing Foundation (CNCF) en 2014, Kubernetes est rapidement devenu l'interface standard pour faire abstraction de l'infrastructure sous-jacente.

La principale force de Kubernetes est la communauté open source florissante dirigée par Google, Red Hat et CoreOS. Kubernetes est l'un des meilleurs projets open source sur GitHub. Le riche ensemble de fonctionnalités fournies par l'API principale de Kubernetes, ainsi que les outils intégrés, tels que Helm, Istio et Spinnaker et beaucoup d'autres, permettent aux développeurs d'applications de se concentrer sur le code plutôt que sur l'infrastructure.

Étant donné que Kubernetes est né de Borg pour intégrer les conteneurs et les runtimes de conteneurs (Docker, RKT, Podman) dans ses plans d'orchestration existants (par opposition à Docker Swarm, qui s'est appuyé sur son expérience de conteneur Docker pour créer une orchestration), la stratégie de Kubernetes est orienté sur la fiabilité et la portabilité plutôt que le "zéro à dev" comme l'est Docker Swarm.

À ce jour, Kubernetes est l'une des principales solutions permettant d'activer la fédération de clusters et les modèles de cloud hybride pour éviter la dépendance vis-à-vis d'un cloud Provider.

Très peu d'entreprises fonctionnent à l'échelle de Google, Netflix et Spotify, qui utilisent des millions de conteneurs. Mais même pour des entreprises à taille plus modeste, alors que nous faisons passer le nombre de conteneurs d'une poignée à plusieurs dizaines ou centaines de conteneurs, le besoin d'un orchestrateur de conteneurs devient évident.

Couplé à l'essor continu du cloud computing, Kubernetes sert d'interface unique à travers laquelle demander des ressources de centre de données. La valeur tangible de Kubernetes s'est manifestée par des économies de coûts pour l'exécution de charges de production sur des machines ponctuelles tout en réduisant les coûts opérationnels des ressources DevOps dédiées.

# II - Concepts Kubernetes

À un niveau élevé, Kubernetes fonctionne de la même manière que de nombreuses architectures de cluster. Il se compose d'un ou plusieurs maîtres (master) et de plusieurs nœuds esclaves, appelés Worker, qu'ils contrôlent.

Les nœuds Masters orchestrent les applications exécutées sur les nœuds Workers et les surveillent en permanence pour s'assurer qu'elles correspondent à l'état souhaité déclaré par l'administrateur.

## A - Composants Kubernetes

Comme mentionné précédemment, Kubernetes peut être divisé en Masters et Workers. Il existe également des modules complémentaires tels que l'interface utilisateur Web et le DNS qui sont fournis en tant que service par les offres Kubernetes gérées par des fournisseurs Clouds (par exemple, GKE, AKS, EKS).

### a.1 - Composants de nœuds Masters

Les composants maîtres surveillent globalement le cluster et répondent aux événements du cluster. Ceux-ci peuvent inclure la planification, la mise à l'échelle ou le redémarrage d'un Pod non sain. Cinq composants constituent les composants maîtres : kube-apiserver, etcd, kube-scheduler, kube-controller-manager et cloud-controller-manager.

- **kube-apiserver** : point de terminaison de l'API REST vers le serveur en tant qu'interface pour le plan de contrôle Kubernetes.
- **etcd** : magasin de clés valeurs pour les données du cluster (considéré comme la source unique de vérité).
- **kube-scheduler** : surveille les nouvelles charges de travail (Pods) et les affecte à un nœud en fonction de plusieurs facteurs de planification.
- **kube-controller-manager** : contrôleur central qui surveille le nœud, l'ensemble de réplication, les points de terminaison (services) et les comptes de service.
- **cloud-controller-manager** : interagit avec le fournisseur de cloud sous-jacent.

### a.2 - Composants de nœuds workers

Contrairement aux composants des nœuds Masters qui s'exécutent généralement sur un seul master, les composants de nœud workers s'exécutent sur l'ensemble des nœuds workers :

- **kubelet** : il s'agit de l'agent s'exécutant sur le nœud worker afin d'inspecter la santé des conteneurs et faire rapport aux masters.
- **kube-proxy** : il s'agit du composant chargé de gérer le trafic du réseau.
- **conteneur runtime** : Il s'agit de la couche qui permet d'exécuter les conteneurs (Docker, rkt, runc).

La haute disponibilité de Kubernetes (HA pour High Availability) consiste à configurer Kubernetes, ainsi que ses composants, de manière à ce qu'il n'y ait pas de point de défaillance unique (SPOF pour Single Point Of Failure).

Un seul Master peut facilement être dans un état d'erreur, tandis qu'un cluster multi-master utilise plusieurs nœuds masters, chacun ayant accès aux mêmes informations sur le cluster.

Dans un cluster à master unique, les composants importants comme le Kube Api Server, le controller manager, ETCD, se trouvent uniquement sur le nœud master unique et s'il est en erreur, nous n'aurons plus de cluster Kubernetes fonctionnel.

Cependant, dans le cas de l'environnement Kubernetes HA, ces composants essentiels sont répliqués sur plusieurs masters (généralement trois masters) et si l'un des maîtres tombe en panne, les autres masters maintiennent le cluster opérationnel.