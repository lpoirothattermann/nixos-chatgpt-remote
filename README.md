# nixos-chatgpt-remote

Pilote Codex depuis ton téléphone dans un conteneur LXC NixOS sur Proxmox VE. Au démarrage, un service lance Codex CLI sous le compte `codex`. L’accès depuis ChatGPT utilise la fonction expérimentale Remote Control du CLI. Le LXC fonctionne sans bureau graphique. Codex pilote Chrome en mode headless avec `chrome-devtools-cli` et, si tu installes l’émulateur Android, il le pilote avec `adb`. [Codex Remote Control](https://learn.chatgpt.com/docs/developer-commands#codex-remote-control) · [Chrome DevTools CLI](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/docs/cli.md)

## Installer depuis Proxmox

Depuis le **Shell** du nœud Proxmox `amd64`, lance l’assistant en tant que `root`.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-chatgpt-remote/main/install.sh)"
```

L’assistant propose le prochain CTID libre, **64 Gio de disque** et **8 Gio de RAM** (8 192 Mio). Tu peux modifier ces valeurs. Si le nœud dispose de `/dev/kvm`, tu peux installer l’émulateur Android. Choisis le stockage du conteneur, puis une IPv4 statique ou le DHCP. En statique, pour un CTID de 100 à 254, l’adresse proposée est `192.168.1.<CTID>/24` et la passerelle `192.168.1.1`. Dans le récapitulatif, tu peux aussi modifier les cœurs et le pont réseau.

Choisis **Installer**, puis **Créer**. L’assistant télécharge le modèle LXC officiel de NixOS 26.11 pour Proxmox `amd64` (environ 193 Mio) dans `/var/lib/vz/template/cache/`. Il vérifie son SHA-256 avant chaque création. Tu peux aussi indiquer le chemin d’une copie du même modèle dans **Archive**. [Modèle NixOS et empreinte SHA-256](https://hydra.nixos.org/build/355858381)

Le terminal affiche cinq étapes, ou six avec l’émulateur Android. Une coche verte signale une réussite et une flèche jaune indique une action sur le téléphone. Si une commande échoue, son diagnostic apparaît sous l’étape marquée en rouge. La rubrique **Accès au conteneur** regroupe l’IPv4, la commande de terminal et la clé SSH publique pour Git.

Au premier démarrage, le LXC doit avoir accès à Internet pour récupérer les paquets. L’assistant active la configuration NixOS `devbox` du tag de sa release. Cette étape crée le compte `codex` et installe Codex CLI, Chrome et la commande `update`. L’assistant exécute ensuite `update` pour ce même tag afin de synchroniser les consignes, les skills et les scripts Bash. [Versions publiées](https://github.com/lpoirothattermann/nixos-chatgpt-remote/releases)

Dans les commandes Proxmox de ce guide, remplace `CTID` par l’identifiant de ton conteneur, visible avec `pct list`. Pour ouvrir un terminal sous le compte `codex`, lance la commande suivante depuis le shell Proxmox.

```sh
pct exec CTID -- /bin/sh -lc 'exec runuser -l codex'
```

## Mettre à jour le conteneur

Lance la mise à jour depuis le shell Proxmox pour qu’elle se termine même si la session graphique d’une ancienne version se ferme ou si Codex redémarre.

```sh
pct exec CTID -- /bin/sh -lc update
```

Depuis un terminal du compte `codex`, tu peux aussi lancer `update` sans mot de passe. La commande compare le conteneur à la dernière version publiée sur GitHub. Si tout correspond, elle affiche « Déjà à jour ». Elle applique indépendamment les changements de `AGENTS.md` et des skills. Les nouveaux chats chargent les consignes mises à jour.

Si la configuration NixOS a changé, `update` la construit à partir du commit publié, vérifie le chemin système attendu et l’active dans le LXC.

En passant à la version sans écran, les paquets du bureau disparaissent du système actif. Sur un LXC existant, les anciennes générations Nix peuvent encore les conserver sur disque pour permettre un retour arrière. [Générations et nettoyage du magasin Nix](https://nix.dev/manual/nix/stable/package-management/garbage-collection.html)

**Migration depuis la 0.1.0 ou la 0.2.0.** La mise à jour remplace ChatGPT Desktop dans le LXC et interrompt sa connexion Remote. Une fois la mise à jour terminée, utilise l’option `--pair` ci-dessous pour appairer ton téléphone. Tes projets restent dans `/home/codex`.

## Connecter Codex CLI et appairer le téléphone

Depuis la version 0.3.1, l’assistant lance cette procédure dans le shell Proxmox à la fin de la création du LXC, après l’étape Tailscale.

Pour connecter Codex CLI avant l’appairage, ouvre **Paramètres → Sécurité** dans ChatGPT et active **Enable device code sign-in for Codex, Excel, PowerPoint, and Word**. Dans un espace de travail géré, l’administrateur doit autoriser la connexion par code. [Authentification Codex](https://learn.chatgpt.com/docs/auth#login-on-headless-devices)

1. **Connecte ton compte ChatGPT.** Si une connexion est nécessaire, scanne le QR code **ChatGPT** affiché dans le shell Proxmox, puis saisis sur ton téléphone le code de connexion indiqué par Codex. Depuis la version 0.3.2, l’assistant génère ce QR code sur le nœud Proxmox à partir du lien fourni par Codex. Le lien reste aussi affiché en clair.
2. **Ajoute le LXC dans ChatGPT.** Scanne le QR d’appairage avec ton téléphone. Dans ChatGPT, utilise le même compte et le même espace de travail que dans le LXC, puis confirme l’ajout de l’hôte. Si le QR ne peut pas s’afficher, ouvre le lien indiqué. Tu peux aussi saisir le code manuel dans **Codex** (ou **Remote**) lorsque l’assistant en affiche un. Choisis ensuite le LXC et le dossier de ton projet. [Appairage Codex Remote](https://learn.chatgpt.com/docs/developer-commands#codex-remote-control)

Pour reprendre après une interruption ou renouveler un code d’appairage expiré sur un LXC existant, lance cette commande dans le shell Proxmox avec le CTID du conteneur démarré.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-chatgpt-remote/main/install.sh)" -- --pair CTID
```

Pour un appairage manuel depuis le terminal du compte `codex`, vérifie d’abord `codex login status`. Si une connexion est nécessaire, lance `codex login --device-auth`, ouvre le lien sur ton téléphone et saisis le code. Redémarre ensuite le service avec `XDG_RUNTIME_DIR=/run/user/1000 systemctl --user restart codex-remote.service`, puis lance `codex remote-control pair` pour obtenir le code d’appairage.

Pour tester une application qui tourne dans le LXC, demande par exemple à Codex « Utilise le skill `chrome-devtools-cli` pour ouvrir `http://localhost:3000`, remplir le formulaire et vérifier le résultat ». Depuis un terminal du LXC, `codex --remote unix://` ouvre aussi l’interface de Codex sur le serveur local. [Connexion du terminal au serveur Codex](https://learn.chatgpt.com/docs/developer-commands#codex-interactive)

### Ouvrir les applications du LXC sur le téléphone

À la fin de la création du LXC, le shell Proxmox affiche un lien et un QR code. Scanne le code avec ton téléphone ou ouvre le lien, puis autorise le LXC avec ton compte Tailscale. L’assistant attend la confirmation pendant deux minutes. Passé ce délai, il affiche la commande à relancer depuis Proxmox pour terminer plus tard.

Pour rattacher un LXC déjà créé, lance `tailscale up --qr` dans le terminal du compte `codex`.

1. Vérifie que **MagicDNS** est activé dans la page **DNS** de la console Tailscale. Le nom attribué au LXC figure dans **Machines**. [Console DNS](https://login.tailscale.com/admin/dns) · [MagicDNS](https://tailscale.com/docs/features/magicdns)
2. Connecte le téléphone au même réseau Tailscale. Ouvre `http://<nom-MagicDNS>:<port>` en utilisant le nom du LXC affiché dans **Machines** et le port d’écoute de ton application.

En mode `userspace-networking`, Tailscale relaie les connexions entrantes autorisées vers le même port sur `127.0.0.1` dans le LXC. Accorde aux appareils concernés les ports dont ils ont besoin dans les règles d’accès Tailscale. [Réseau en mode userspace](https://tailscale.com/docs/reference/faq/other-vpns#userspace-networking) · [Règles d’accès](https://tailscale.com/docs/features/access-control/grants)

## Environnement de développement

`codex` dispose de Git, CMake, Python 3 (`python3`), Node.js avec npm et pnpm, ripgrep, Android Debug Bridge (`adb`), Docker Engine et Docker Compose. Node 24 et 26 sont préinstallés. Dans un projet, `node`, `npm` et `npx` suivent la version déclarée dans `.nvmrc` ou `.node-version`, y compris depuis un sous-dossier. La version par défaut est Node 26. [Gestion de Node avec mise](https://mise.jdx.dev/lang/node.html)

Lance `lazygit` dans un dépôt Git ou `lazydocker` pour voir les conteneurs et leurs journaux. Pour surveiller les processus du LXC, lance `btop` ou `htop`. Dans un projet qui fournit un `compose.yaml`, lance `docker compose up -d`. Le groupe `docker` donne à `codex` des droits équivalents à root dans le conteneur. [Accès au moteur Docker](https://docs.docker.com/engine/install/linux-postinstall/#manage-docker-as-a-non-root-user)

Une clé SSH Ed25519 pour les dépôts Git est créée au premier démarrage. L’assistant affiche la clé publique, que tu peux aussi relire avec la commande suivante.

```sh
pct exec CTID -- /bin/sh -lc 'cat /home/codex/.ssh/id_ed25519.pub'
```

### Variables d’environnement et scripts Bash

Dans le terminal du compte `codex`, crée par exemple `~/.bashrc.d/user/api.sh` avec `nano ~/.bashrc.d/user/api.sh`. Le dossier `user/` est créé vide et privé. Écris une ligne comme `export MON_API_TOKEN='ton-jeton-ici'` dans ce fichier local. Les mises à jour préservent tes scripts et leurs sous-dossiers.

Bash charge récursivement les fichiers ordinaires lisibles de `~/.bashrc.d/`, y compris les fichiers cachés ou sans extension. Il lit d’abord `default/`, puis les autres fichiers et dossiers, puis `user/`, par ordre de chemin dans chaque groupe. Chaque script choisit ses exports. Un nouveau terminal les reçoit dès son ouverture. Pour charger ces variables dans le service Remote, lance cette commande sous le compte `codex` entre deux tâches.

```sh
XDG_RUNTIME_DIR=/run/user/1000 systemctl --user restart codex-remote.service
```

Le dossier `~/.bashrc.d/default/` reproduit les scripts de la configuration NixOS publiée. À chaque `update`, les fichiers manquants sont ajoutés, les fichiers modifiés sont restaurés et les fichiers absents de la publication sont supprimés. [Exemple versionné](.bashrc.d/default/00-variables.sh)

Le client Bitwarden `bw` peut se connecter au chargement de `~/.bashrc.d/default/01-setup-bitwarden.sh`, avant les scripts de `user/`. Si `BITWARDEN_ENDPOINT`, `BITWARDEN_EMAIL` et `BITWARDEN_PASSWORD` sont déjà renseignées et que le compte est déconnecté, le script configure le serveur puis tente la connexion. [Script Bitwarden](.bashrc.d/default/01-setup-bitwarden.sh)

### Consignes des chats Codex

`update` installe les consignes du dépôt dans `/home/codex/.codex/AGENTS.md` à la création du conteneur et à chaque mise à jour. Modifie le fichier dans Git pour faire évoluer les consignes de tous les projets du compte `codex`. [Fichier versionné](codex/AGENTS.md)

Ouvre ensuite un nouveau chat Codex connecté au conteneur pour charger les consignes. [Chargement des fichiers AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md)

### Skills Codex

Dans le LXC, crée tes skills personnels sous `~/.codex/skills/user/`, par exemple `~/.codex/skills/user/tester-interface/SKILL.md`. Indique `name` et `description` dans l’en-tête YAML et place les scripts et ressources du skill à côté. L’installeur crée `user/` vide et privé. Tu peux y ajouter ou modifier tes skills à tout moment. [Format d’un skill](https://learn.chatgpt.com/docs/build-skills#how-chatgpt-and-codex-use-skills)

`~/.codex/skills/default/` regroupe les skills gérés par l’installeur. À la création du LXC et à chaque `update`, le compte `codex` vérifie la dernière version de `chrome-devtools-mcp` sur npm et l’installe avec `npm install -g chrome-devtools-mcp@latest` si nécessaire. Le lien symbolique `default/chrome-devtools-cli` pointe sur le dossier du skill dans le paquet. Les commandes npm globales du compte sont disponibles dans `~/.local/bin/`. [Skill officiel Chrome DevTools CLI](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/docs/cli.md#agent-skill)

NixOS fournit Google Chrome stable dans le LXC. Depuis le terminal de `codex`, lance `chrome-devtools list_pages` pour démarrer Chrome en mode headless et lister ses onglets. Le CLI utilise ce mode par défaut, y compris pour les captures d’écran. [Démarrage du navigateur par le CLI](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/docs/cli.md#how-it-works)

Pour distribuer un autre skill npm, modifie la liste à la fin de `update/install-skills.sh`. Chaque ligne indique le paquet, la commande qui affiche sa version avec `--version` et les noms des skills à lier dans `default/`. Utilise `''` à la place de la commande pour lire la version dans `package.json`. [Script d’installation des skills](update/install-skills.sh)

Pour distribuer un skill avec une release, ajoute `codex/skills/default/<nom>/SKILL.md` dans le dépôt et marque ses scripts exécutables dans Git. `update` synchronise ces skills avec le tag publié et retire ceux qui en ont disparu. Sur les LXC existants, il remplace l’ancien lien `nixos-chatgpt-remote/` par `default/` et préserve les skills personnels. Une publication limitée aux skills du dépôt ou aux consignes réutilise la même génération NixOS. [Skills versionnés](codex/skills/default/)

### Lancer un émulateur Android

L’appareil virtuel `codex-medium-phone-api36` utilise le profil **Medium Phone** (1 080 × 2 400) et l’image **Google Play d’Android 16** (API 36, x86_64). Pour compiler les applications, Gradle dispose du SDK Android 17 (API 37), des Build Tools 36.0.0 et 37.0.0, du NDK 27.1.12297006, de CMake 3.22.1 et du JDK 17. Le compte `codex` reçoit automatiquement `JAVA_HOME` et `ANDROID_HOME` à l’ouverture du terminal. [Profils et images Android](https://developer.android.com/studio/run/managing-avds) · [SDK Android 17](https://developer.android.com/about/versions/17/setup-sdk)

L’assistant utilise la transmission de périphérique de Proxmox VE 8.1 ou ultérieur pour donner à `codex` accès à `/dev/kvm`. Le nœud doit disposer de la virtualisation matérielle Intel VT-x ou AMD-V. Les composants du SDK sont téléchargés après acceptation de la licence. [Périphériques LXC dans Proxmox](https://pve.proxmox.com/pve-docs/pct.1.html) · [Accélération Android](https://developer.android.com/studio/run/emulator-acceleration) · [Licence du SDK](https://developer.android.com/studio/terms)

L’option Android autorise le LXC à utiliser jusqu’à 4 Gio du swap du nœud Proxmox pour les pics de compilation. Avec 8 Gio de RAM ou moins, Gradle utilise un seul worker et compile Kotlin dans le même processus. Le profil limite le tas Java à 2 Gio et les métadonnées des classes (Metaspace) à 2 Gio. Tu peux adapter ces limites avec `-Dorg.gradle.jvmargs` lors de l’appel à Gradle. [Mémoire de Gradle pour les compilations Android](https://developer.android.com/build/optimize-your-build)

Si Android est déjà installé, `update` crée le Medium Phone, puis arrête et supprime l’ancien Pixel 2 `codex-api36` avec ses applications, ses données et ses instantanés. Les mises à jour suivantes réutilisent le Medium Phone.

Pour ajouter Android à un LXC existant, lance cette commande dans le shell Proxmox avec le CTID du conteneur concerné. L’assistant propose de porter la RAM à 8 Gio et la limite de swap à 4 Gio si leurs valeurs sont inférieures.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-chatgpt-remote/main/install.sh)" -- --android CTID
```

Si le LXC a été créé avec le disque de 32 Gio, tu peux le porter à 64 Gio depuis Proxmox avec `pct resize CTID rootfs 64G`.

Dans le terminal de `codex`, lance l’émulateur avec le rendu logiciel et l’accélération KVM. Le paquet active le mode sans fenêtre et désactive l’animation de démarrage. [Options de l’émulateur Android](https://developer.android.com/studio/run/emulator-commandline)

```sh
emulator @codex-medium-phone-api36 -no-window -accel on -gpu software -no-audio
```

Dans un deuxième terminal du compte `codex`, lance la commande suivante avant d’installer ou d’ouvrir l’application.

```sh
wait-android-ready
```

La commande attend le déverrouillage d’Android et le traitement des événements de démarrage. Si Android signale que l’interface système, la téléphonie ou Bluetooth ne répond pas, elle choisit « Attendre » une fois pour le service concerné. Elle renvoie une erreur si le blocage persiste ou si l’application elle-même ne répond pas.

Pour récupérer une capture, lance `adb -e exec-out screencap -p > capture.png`. Pour arrêter proprement l’émulateur, utilise `adb -e emu kill`. Quick Boot peut alors reprendre depuis l’instantané au démarrage suivant. Les données de l’AVD persistent dans `~/.android/avd/`. [Instantanés Android](https://developer.android.com/studio/run/emulator-snapshots) · [Captures avec adb](https://developer.android.com/tools/adb#screencap)

## Construire le système

Le fichier `flake.lock` fixe la révision de Nixpkgs utilisée par le LXC. Pour construire la configuration que le LXC activera, lance cette commande sur une machine Nix `x86_64-linux`.

```sh
nix --extra-experimental-features 'nix-command flakes' build
```

L’option Android installe le paquet `.#android-emulator` du tag de l’assistant dans un profil Nix du compte `codex`, puis vérifie l’accès à KVM. Une fois l’option installée, `update` actualise ce profil en même temps que le conteneur.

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
