## B - Installation

### b.1 - K3s

Nous utiliserons une version extrêmement légère de kubernetes appelé k3s dans ce projet. K3s est une distribution Kubernetes développée par Rancher.

En tant que version allégée de Kubernetes, K3s consomme moins de ressources que les distributions traditionnelles, ce qui lui permet de bien fonctionner sur de petites machines individuelles telles que des ordinateurs portables ou des ordinateurs de bureau. K3s est également plus facile que les autres distributions Kubernetes à configurer et à gérer à bien des égards.

Cela dit, K3s n'est pas seulement destiné aux tests et à l'expérimentation. Il peut également servir de distribution Kubernetes prête pour la production qui peut évoluer pour fonctionner sur de grands réseaux d'appareils. Rancher promeut K3s en tant qu'option Kubernetes pour les infrastructures IoT et de périphérie en raison de ses faibles besoins en ressources, ainsi que de sa prise en charge des appareils ARM64 et ARMv7.

Nous pouvons tout installer avec la commande suivante :

```shell
curl -sfL https://get.k3s.io | sh -s - --write-kubeconfig-mode 644
```

### b.2 - Configuration du fichier kubeconfig

Après l'installation de K3s, il est important de configurer correctement le fichier kubeconfig pour que kubectl puisse accéder à votre cluster Kubernetes. Par défaut, K3s génère un fichier de configuration dans /etc/rancher/k3s/k3s.yaml, mais vous devez vous assurer qu'il est accessible et que kubectl peut l'utiliser.

Il est conseillé de copier ce fichier dans le répertoire ~/.kube/config de votre utilisateur pour le rendre facilement accessible.

Exécutez ces commandes pour copier le fichier et modifier les permissions :

```shell
mkdir ~/.kube 2> /dev/null
sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
sudo chown -R $USER:$USER ~/.kube/config
export KUBECONFIG=~/.kube/config
chmod 600 "$KUBECONFIG"
```

Configurer la variable d'environnement KUBECONFIG :

```shell
echo "export KUBECONFIG=~/.kube/config" >> ~/.bashrc && source ~/.bashrc
```

Nous pouvons à présent vérifier l’installation de Kubernetes :

```shell
kubectl version
```

Affichage en sortie :

```shell
Client Version: v1.33.6+k3s1
Kustomize Version: v5.6.0
Server Version: v1.33.6+k3s1
```

Nous pouvons remarquer que nous avons la version de Kubernetes : **Server Version : v1.33.6+k3s1**, la version du client Kubectl : **Client Version : v1.33.6+k3s1**.

K3s nous fournit un nœud sur lequel nous avons l’ensemble des composants d’un cluster, c’est une installation "tout en un" sur laquelle nous avons un master et worker en une seule instance.

Pour effectuer cette vérification, nous pouvons exécuter la commande suivante :

```shell
k3s kubectl get nodes
```

### b.3 - Helm

Helm est un gestionnaire de packages pour Kubernetes, souvent comparé à apt ou yum pour les distributions Linux. Helm simplifie le déploiement et la gestion des applications sur Kubernetes en utilisant des charts, qui sont des packages préconfigurés contenant tous les fichiers nécessaires à l'installation d'une application Kubernetes.

Helm nous permet de déployer, mettre à jour, ou supprimer des applications Kubernetes de manière simple et rapide, tout en offrant la possibilité de versionner les déploiements et de personnaliser les configurations des applications via des values files.

Nous pouvons installer Helm avec la commande suivante :

```shell
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

Vous pouvez vérifier que Helm est installé correctement avec la commande suivante :

```shell
helm version
```

Affichage en sortie :

```shell
version.BuildInfo{Version:"v3.19.2", GitCommit:"8766e718a0119851f10ddbe4577593a45fadf544", GitTreeState:"clean", GoVersion:"go1.24.9"}
```