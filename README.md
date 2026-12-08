# nixos-chatgpt-remote

Un serveur Codex Remote dans un conteneur LXC NixOS pour Proxmox VE. ChatGPT Desktop tourne sous le compte `codex` dans un bureau Xfce persistant. L’application gère elle-même la connexion sortante aux relais ChatGPT et fournit le navigateur intégré `@Browser`. Un client VNC permet de reprendre la main sur ce même bureau depuis le réseau privé.

L’hébergement Remote sous Linux utilise l’adaptation communautaire du client officiel. Le fonctionnement de `@Browser` dans un nouveau chat distant dépend aussi de la version de Desktop et du service ChatGPT. [Desktop pour Linux](https://learn.chatgpt.com/docs/linux/linux-app) · [Module Remote utilisé](https://github.com/ilysenko/codex-desktop-linux/blob/9d701dc6e26545de0395300a27ddaff3587bf8e3/linux-features/remote-mobile-control/README.md)

## Installer depuis Proxmox

Depuis le **Shell** du nœud Proxmox `amd64`, lance l’assistant en tant que `root`.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-chatgpt-remote/main/install.sh)"
```

L’assistant propose le prochain CTID libre et **32 Gio de disque**. Si le nœud dispose de `/dev/kvm`, tu peux installer l’émulateur Android. La RAM proposée est de **6 144 Mio avec Android**, ou **2 048 Mio pour le bureau seul**. Choisis le stockage du conteneur, puis une IPv4 statique ou le DHCP. En statique, pour un CTID de 100 à 254, l’adresse proposée est `192.168.1.<CTID>/24` et la passerelle `192.168.1.1`. Dans le récapitulatif, tu peux aussi modifier les cœurs, le pont réseau et le sous-réseau source d’un VPN existant.

Choisis **Installer**, puis **Créer**. L’assistant télécharge le modèle LXC officiel de NixOS 26.11 pour Proxmox `amd64` (environ 193 Mio) dans `/var/lib/vz/template/cache/`. Il vérifie son SHA-256 avant chaque création. Tu peux aussi indiquer le chemin d’une copie du même modèle dans **Archive**. [Modèle NixOS et empreinte SHA-256](https://hydra.nixos.org/build/355858381)

Au premier démarrage, le LXC doit avoir accès à Internet pour récupérer les paquets du bureau. L’assistant active la configuration NixOS `devbox` du tag de sa release. Cette étape crée le compte `codex` et installe le bureau et la commande `update`. L’assistant exécute ensuite `update` pour ce même tag afin de synchroniser les consignes, les skills et les scripts Bash avant d’afficher les accès au bureau. [Versions publiées](https://github.com/lpoirothattermann/nixos-chatgpt-remote/releases)

## Mettre à jour le conteneur

Dans le terminal du bureau, lance cette commande avec le compte `codex`. Elle fonctionne sans mot de passe.

```sh
update
```

La commande compare le conteneur à la dernière version publiée sur GitHub. Si tout correspond, elle affiche « Déjà à jour ». Elle applique indépendamment les changements de `AGENTS.md` et des skills. Les nouveaux chats chargent les consignes mises à jour.

Si la configuration NixOS a changé, `update` la construit à partir du commit publié, vérifie le chemin système attendu et l’active dans le LXC. Une mise à jour des services du bureau peut interrompre brièvement la connexion Remote.

## Ouvrir Desktop et appairer un appareil

1. À la fin de l’installation, relève **l’hôte VNC**, le **port** et le **mot de passe VNC** affichés dans le Shell Proxmox.
2. Depuis le LAN ou ton VPN, ouvre un client compatible **TLSVnc** tel que TigerVNC Viewer. Renseigne l’hôte et le port `5901`. Dans le champ unique de TigerVNC, par exemple pour le CT 102, saisis `192.168.1.102::5901`. [Syntaxe du client TigerVNC](https://tigervnc.org/doc/vncviewer.html)
3. Connecte-toi à ton compte dans **ChatGPT Desktop**. Ouvre **Paramètres → Connexions**, autorise les autres appareils à se connecter et lance l’appairage. Sur le client distant, utilise le même compte et le même espace de travail. [Guide des connexions Remote](https://learn.chatgpt.com/docs/remote-connections#set-up-remote)
4. Ouvre le dossier de ton projet. Depuis un chat connecté à cet hôte, demande par exemple à `@Browser` d’ouvrir `http://localhost:3000` et de tester ton formulaire. Tu peux fermer le client VNC. Le bureau et Desktop continuent de fonctionner et redémarrent avec le LXC. [Navigateur intégré](https://learn.chatgpt.com/docs/browser)

Si un nouveau chat distant indique « Local browser use is disabled » alors que l’option est activée, ouvre ce même chat dans Desktop via VNC, envoie un message et réessaie. Cette manipulation a rétabli l’accès dans un cas signalé sous Linux. [Signalement et reproduction](https://github.com/openai/codex/issues/58752)

### Accès au bureau privé

Sur `eth0`, le pare-feu du LXC autorise VNC sur IPv4 depuis le sous-réseau privé de cette interface. Il s’adapte aux changements d’adresse gérés par Proxmox et au DHCP. Si ton VPN route directement un autre préfixe source, renseigne **VPN pour VNC** dans le récapitulatif. Les plages prises en charge sont les réseaux privés RFC 1918 et `100.64.0.0/10`. Laisse le champ vide si ton client arrive avec une adresse du LAN. Le serveur SSH du LXC est désactivé.

Le mot de passe VNC est généré dans chaque conteneur au premier démarrage et reste valable après redémarrage. Le trousseau de Desktop se déverrouille automatiquement grâce à un secret propre au compte `codex`, conservé dans son répertoire privé. Pour relire le mot de passe VNC depuis le Shell Proxmox, remplace `102` par ton CTID.

```sh
pct exec 102 -- /bin/sh -lc 'cat /home/codex/.config/tigervnc/password'
```

### Ouvrir les applications du LXC sur le téléphone

À la fin de la création du LXC, le shell Proxmox affiche un lien et un QR code. Scanne le code avec ton téléphone ou ouvre le lien, puis autorise le LXC avec ton compte Tailscale. L’assistant attend la confirmation pendant deux minutes. Passé ce délai, il affiche la commande à relancer depuis Proxmox pour terminer plus tard.

Pour rattacher un LXC déjà créé, lance `tailscale up --qr` dans le terminal du bureau sous le compte `codex`.

1. Vérifie que **MagicDNS** est activé dans la page **DNS** de la console Tailscale. Le nom attribué au LXC figure dans **Machines**. [Console DNS](https://login.tailscale.com/admin/dns) · [MagicDNS](https://tailscale.com/docs/features/magicdns)
2. Connecte le téléphone au même réseau Tailscale. Si le LXC s’appelle `devbox-102` et que ton API écoute sur `127.0.0.1:3000`, ouvre `http://devbox-102:3000`. Pour une application sur le port `5173`, ouvre `http://devbox-102:5173`.

En mode `userspace-networking`, Tailscale relaie les connexions entrantes autorisées vers le même port sur `127.0.0.1` dans le LXC. Les règles d’accès Tailscale contrôlent aussi l’accès aux autres services locaux, dont VNC sur `5901`. Accorde aux appareils concernés les ports dont ils ont besoin. [Réseau en mode userspace](https://tailscale.com/docs/reference/faq/other-vpns#userspace-networking) · [Règles d’accès](https://tailscale.com/docs/features/access-control/grants)

## Environnement de développement

`codex` dispose de Git, ripgrep, Android Debug Bridge (`adb`), Docker Engine et Docker Compose. Pour surveiller les processus du LXC, lance `btop` ou `htop`. Les projets et la session Desktop persistent dans `/home/codex`. Dans un projet qui fournit un `compose.yaml`, lance `docker compose up -d`. Le groupe `docker` donne à `codex` des droits équivalents à root dans le conteneur. [Accès au moteur Docker](https://docs.docker.com/engine/install/linux-postinstall/#manage-docker-as-a-non-root-user)

Une clé SSH Ed25519 pour les dépôts Git est créée au premier démarrage. L’assistant affiche la clé publique, que tu peux aussi relire avec la commande suivante.

```sh
pct exec 102 -- /bin/sh -lc 'cat /home/codex/.ssh/id_ed25519.pub'
```

### Variables d’environnement et scripts Bash

Dans le terminal Xfce du compte `codex`, crée par exemple `~/.bashrc.d/user/api.sh` avec `nano ~/.bashrc.d/user/api.sh`. Le dossier `user/` est créé vide et privé. Écris une ligne comme `export MON_API_TOKEN='ton-jeton-ici'` dans ce fichier local. Les mises à jour préservent tes scripts et leurs sous-dossiers.

Bash charge récursivement les fichiers ordinaires lisibles de `~/.bashrc.d/`, y compris les fichiers cachés ou sans extension. Il lit d’abord `default/`, puis les autres fichiers et dossiers, puis `user/`, par ordre de chemin dans chaque groupe. Chaque script choisit ses exports. Un nouveau terminal les reçoit dès son ouverture. Pour les actions Codex Remote, relance Desktop depuis le terminal Xfce.

```sh
systemctl --user restart chatgpt-desktop.service
```

Le dossier `~/.bashrc.d/default/` reproduit les scripts de la configuration NixOS publiée. À chaque `update`, les fichiers manquants sont ajoutés, les fichiers modifiés sont restaurés et les fichiers absents de la publication sont supprimés. [Exemple versionné](.bashrc.d/default/00-variables.sh)

Le client Bitwarden `bw` peut se connecter au chargement de `~/.bashrc.d/default/01-setup-bitwarden.sh`, avant les scripts de `user/`. Si `BITWARDEN_ENDPOINT`, `BITWARDEN_EMAIL` et `BITWARDEN_PASSWORD` sont déjà renseignées et que le compte est déconnecté, le script configure le serveur puis tente la connexion. [Script Bitwarden](.bashrc.d/default/01-setup-bitwarden.sh)

### Consignes des chats Codex

`update` installe les consignes du dépôt dans `/home/codex/.codex/AGENTS.md` à la création du conteneur et à chaque mise à jour. Modifie le fichier dans Git pour faire évoluer les consignes de tous les projets du compte `codex`. [Fichier versionné](codex/AGENTS.md)

Ouvre ensuite un nouveau chat Codex connecté au conteneur pour charger les consignes. [Chargement des fichiers AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md)

### Skills Codex

Dans le LXC, crée tes skills personnels sous `~/.codex/skills/user/`, par exemple `~/.codex/skills/user/tester-interface/SKILL.md`. Indique `name` et `description` dans l’en-tête YAML et place les scripts et ressources du skill à côté. L’installeur crée `user/` vide et privé. Tu peux y ajouter ou modifier tes skills à tout moment. [Format d’un skill](https://learn.chatgpt.com/docs/build-skills#how-chatgpt-and-codex-use-skills)

`~/.codex/skills/default/` regroupe les skills gérés par l’installeur. À la création du LXC et à chaque `update`, le compte `codex` vérifie la dernière version de `chrome-devtools-mcp` sur npm et l’installe avec `npm install -g chrome-devtools-mcp@latest` si nécessaire. Le lien symbolique `default/chrome-devtools-cli` pointe sur le dossier du skill dans le paquet. Les commandes npm globales du compte sont disponibles dans `~/.local/bin/`. [Skill officiel Chrome DevTools CLI](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/docs/cli.md#agent-skill)

NixOS fournit Google Chrome stable dans le LXC. Depuis le terminal de `codex`, lance `chrome-devtools list_pages` pour ouvrir Chrome en arrière-plan et lister ses onglets. [Démarrage du navigateur par le CLI](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/docs/cli.md#how-it-works)

Pour distribuer un autre skill npm, modifie la liste à la fin de `update/install-skills.sh`. Chaque ligne indique le paquet, la commande qui affiche sa version avec `--version` et les noms des skills à lier dans `default/`. Utilise `''` à la place de la commande pour lire la version dans `package.json`. [Script d’installation des skills](update/install-skills.sh)

Pour distribuer un skill avec une release, ajoute `codex/skills/default/<nom>/SKILL.md` dans le dépôt et marque ses scripts exécutables dans Git. `update` synchronise ces skills avec le tag publié et retire ceux qui en ont disparu. Sur les LXC existants, il remplace l’ancien lien `nixos-chatgpt-remote/` par `default/` et préserve les skills personnels. Une publication limitée aux skills du dépôt ou aux consignes réutilise la même génération NixOS. [Skills versionnés](codex/skills/default/)

### Lancer un émulateur Android

L’option **Émulateur Android** installe Android Emulator et une image AOSP Android 16 (API 36, x86_64) dans le LXC. Le compte `codex` possède son propre appareil virtuel `codex-api36`. L’assistant utilise la transmission de périphérique de Proxmox VE 8.1 ou ultérieur pour lui donner accès à `/dev/kvm`. Le nœud doit disposer de la virtualisation matérielle Intel VT-x ou AMD-V. Les composants du SDK sont téléchargés lors de l’installation après acceptation de la licence. [Périphériques LXC dans Proxmox](https://pve.proxmox.com/pve-docs/pct.1.html) · [Accélération Android](https://developer.android.com/studio/run/emulator-acceleration) · [Licence du SDK](https://developer.android.com/studio/terms)

Pour ajouter l’émulateur à un LXC existant, lance cette commande dans le shell Proxmox en remplaçant `102` par son CTID. L’assistant affiche les changements de RAM et de périphérique avant de les appliquer.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-chatgpt-remote/main/install.sh)" -- --android 102
```

Dans le terminal Xfce de `codex`, lance l’émulateur pour afficher Android dans le bureau VNC. Ajoute `-no-window` pour une session sans fenêtre. Les données de l’AVD persistent dans `~/.android/avd/`.

```sh
emulator @codex-api36 -accel on -gpu software -no-audio
```

Dans un deuxième terminal, `adb devices` liste l’émulateur et `adb -e shell getprop sys.boot_completed` affiche `1` une fois Android démarré. [Commandes Android Emulator](https://developer.android.com/studio/run/emulator-commandline)

## Construire le système

Le fichier `flake.lock` fixe les versions de NixOS et du paquet Desktop. Pour construire la configuration que le LXC activera, lance cette commande sur une machine Nix `x86_64-linux`.

```sh
nix --extra-experimental-features 'nix-command flakes' build
```

L’option Android installe séparément le paquet `.#android-emulator` du tag de l’assistant dans le LXC.

### Publier une version

Dans `installer-proxmox`, fixe `RELEASE_VERSION` au nouveau tag. Pousse le commit et le tag, puis prépare les trois fichiers depuis ce tag.

```sh
TAG=$(git describe --tags --exact-match HEAD)
assets=$(mktemp -d)
git show "$TAG:installer-proxmox" > "$assets/installer-proxmox"
nix --extra-experimental-features 'nix-command flakes' build --no-update-lock-file \
    "github:lpoirothattermann/nixos-chatgpt-remote/$TAG#skills" -o result-skills
cp -L result-skills "$assets/skills.tar.gz"
python3 scripts/release-update.py "$TAG" > "$assets/update.json"
```

`update.json` contient le tag, son commit Git, le chemin système Nix calculé à cette révision, le texte de `AGENTS.md` et les empreintes SHA-256 des consignes et du tar des skills avant compression.

Pour changer le modèle amont, relève le numéro du build Hydra et le SHA-256 de son archive `.tar.xz` et reporte-les dans `HYDRA_BUILD` et `TEMPLATE_SHA256` avant de taguer la release. L’archive est distribuée par NixOS. [Builds Proxmox LXC de NixOS](https://hydra.nixos.org/job/nixos/release-26.11/nixos.proxmoxLXC.x86_64-linux)

Publie la version après le transfert de tous ses fichiers.

```sh
gh release create "$TAG" --verify-tag --generate-notes --draft "$assets"/*
gh release edit "$TAG" --draft=false --latest
```
