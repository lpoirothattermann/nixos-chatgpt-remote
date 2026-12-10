# nixos-orca-devbox

Une devbox IA distante pour Proxmox VE. Orca Server héberge les dépôts, les worktrees, les terminaux et les agents dans un LXC NixOS non privilégié. Orca Desktop et Orca Mobile s’y connectent comme clients. Tu peux fermer ton ordinateur pendant qu’un agent travaille.

```text
Orca Desktop ── LAN privé ou Tailscale ──┐
Orca Mobile ── LAN, Tailscale ou Relay ──┴── LXC NixOS → Orca Server → Codex et outils
```

La version 0.1.10 utilise l’archive Linux autonome d’Orca Server 1.4.301 et Codex CLI 0.175.0. Nix vérifie les archives et `nix-ld` permet de conserver le Node livré par Orca. Desktop gère les projets et les terminaux à distance. Mobile permet notamment de suivre les agents, d’envoyer des entrées au terminal et de consulter les fichiers et les diffs. [Distribution serveur Orca](https://github.com/stablyai/orca/releases/tag/v1.4.301) · [Fonctions mobiles](https://orca.dev/docs/mobile)

## Installer depuis Proxmox

Dans l’interface de **Proxmox VE 9 amd64**, ouvre le **Shell** du nœud en tant que **root**. Le nœud doit disposer d’un pont réseau, d’un stockage acceptant les conteneurs et d’un accès Internet sortant pour lui-même et le LXC.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-orca-devbox/main/install.sh)"
```

1. **Règle le LXC.** L’assistant propose le prochain CTID libre, 8 Gio de RAM, 64 Gio de disque et le stockage disponible. Si le nœud dispose de `/dev/kvm`, il propose aussi l’émulateur Android. Choisis **Non** pour l’omettre ou **SDK seul** pour compiler. En IPv4 statique, les CTID de 100 à 254 proposent `192.168.1.<CTID>/24` et la passerelle `192.168.1.1`. Adapte ces valeurs à ton LAN ou choisis **DHCP**.
2. **Vérifie le tableau.** Chaque ligne est modifiable, y compris les 4 cœurs proposés, le pont et l’archive NixOS. Codex et Tailscale sont installés dans chaque LXC. **Options Orca** permet de régler le LAN privé, l’accès des agents au socket Docker, Claude Code et OpenCode. Utilise les flèches et **Entrée** pour ouvrir un réglage, **Espace** pour cocher une option et **Tab** pour changer de bouton.
3. **Choisis Installer, puis Créer.** **Revenir** rouvre le tableau avec tes réglages. Le terminal affiche les étapes de création, de construction NixOS et de démarrage d’Orca. À la fin, il affiche l’IPv4, la commande de terminal sous `orca` et la clé SSH publique pour Git.

Le lanceur vérifie le SHA-256 de l’assistant avant de le conserver dans `/root/installer-proxmox`. L’assistant installe `whiptail` sur le nœud si nécessaire. Le modèle LXC NixOS 26.11 est lui aussi vérifié, y compris si tu choisis une copie locale sous **Archive**. Pour reproduire exactement cette version, remplace `main` par `0.1.10` dans la commande. [Modèle NixOS utilisé](https://hydra.nixos.org/build/356767104)

Si tu as supprimé le LXC, relance la commande d’installation et choisis le même CTID. Dès que tu confirmes **Créer**, l’assistant vérifie que le CTID est toujours libre et enregistre tes nouveaux réglages. Pour reprendre une installation interrompue avec ses réglages enregistrés, lance `python3 /root/installer-proxmox --resume 102`. Cette commande recrée le LXC s’il a été supprimé.

Pour appairer un appareil à une devbox existante, lance cette commande sur Proxmox en remplaçant `102` par ton CTID. Elle télécharge l’assistant à jour et ouvre l’appairage.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-orca-devbox/main/install.sh)" -- --pair 102
```

Ensuite, `python3 /root/installer-proxmox --pair 102` rouvre le même assistant. Le menu des liens est toujours numéroté. L’option `--text` affiche aussi les autres menus en texte.

## Connecter les comptes et les appareils

L’assistant gère Tailscale en root dans le LXC et exécute Codex et Orca sous **orca**. Tu peux tout faire depuis le shell Proxmox. Le serveur démarre automatiquement, indépendamment de cette console.

1. **Connecte Tailscale maintenant ou plus tard.** Son service démarre avec le LXC. À l’appairage, scanne le QR Tailscale ou ouvre le lien. Tu as deux minutes pour autoriser la devbox. **Plus tard** te laisse passer immédiatement au LAN ou à Orca Relay sur mobile. Une fois la devbox connectée, l’assistant propose son IPv4 Tailscale en premier sur Mobile et Desktop. Connecte tes appareils au même réseau Tailscale.
2. **Codex.** L’assistant lance `codex login --device-auth` et affiche le QR du lien de connexion si `qrencode` peut être installé sur le nœud et si le terminal est assez large. Scanne-le ou ouvre le lien sur ton téléphone, puis saisis le code de Codex. Vérifie avec `codex login status`. Si le code est refusé, active la connexion par code dans les paramètres de sécurité ChatGPT ou auprès de l’administrateur du workspace. Le compte *System default* d’Orca utilise ce login. [Authentification Codex](https://developers.openai.com/codex/auth)
3. **Appairage Orca.** Le menu revient immédiatement sous chaque lien et son QR. Tu peux demander les liens dans l’ordre que tu veux, y compris plusieurs fois pour le même type d’appareil.

| Choix | Action |
|---|---|
| **1 · Lien Desktop** | Affiche le lien ordinateur et son QR pour Tailscale ou le LAN. Colle le lien `orca://…` dans **Settings → Remote Orca Servers → Add server → Paste access link**. |
| **2 · Lien Mobile** | Affiche le lien téléphone et son QR pour Tailscale, le LAN ou Orca Relay. Dans Orca Mobile, choisis **Scan code** ou **Paste code**, puis **Pair**. Relay demande la connexion au compte Orca. |
| **3 · Continuer** | Termine l’étape à tout moment, même si tu n’as demandé aucun lien. |

Quand plusieurs réseaux sont disponibles, l’assistant te laisse choisir et propose Tailscale en premier. Le QR Desktop est généré localement avec `qrencode`, que l’assistant installe au besoin sur Proxmox. Pour voir le QR en entier, agrandis la console ou réduis son zoom et redemande le lien. Tu peux aussi copier le lien dans le terminal.

Un lien inutilisé peut être proposé de nouveau par Orca pour le même client et le même réseau. Garde-le privé tant qu’il est valable. Sous `orca`, liste les autorisations avec `orca-ide pair devices` et révoque un accès avec `orca-ide pair revoke ID`. [Appairage des serveurs Orca](https://orca.dev/docs/remote-servers) · [Orca Mobile](https://orca.dev/docs/mobile)

La fermeture d’un client laisse les tâches en cours sur le serveur. Un redémarrage du LXC arrête les processus Linux et conserve les dépôts, le profil Orca et les appairages sur disque.

## Travailler dans la devbox

Sur les nouvelles installations, l’onglet **Console** du conteneur dans Proxmox ouvre directement une session `root`. Le message de bienvenue rappelle la commande `su - orca` pour travailler dans `/home/orca`.

Place tes dépôts dans **`~/Code`**. Utilise le sélecteur de projets d’Orca ou enregistre un dépôt existant avec `orca-ide repo add --path "$HOME/Code/mon-projet"`. Choisis Codex dans le projet. `orca-ide agent installed` liste les agents détectés sur le serveur. Claude Code et OpenCode utilisent leur propre authentification dans un terminal du compte `orca`. Pour ajouter un autre agent pris en charge, ajoute son paquet à `environment.systemPackages` dans `host.nix`, applique la configuration et vérifie sa détection. [Agents pris en charge](https://orca.dev/docs/agents/supported)

- **Développement.** Git, client SSH, CMake, Python 3, ripgrep, lazygit, btop et htop sont installés. L’assistant prépare une clé Ed25519 sans phrase de passe sous le compte `orca` si la paire est absente. Enregistre la clé **publique** `~/.ssh/id_ed25519.pub` affichée à la fin de l’installation auprès de ta forge. La clé privée reste dans le home du LXC.
- **Node.** Node 26, Node 24, npm et pnpm sont fournis. `node`, `npm` et `npx` suivent `.nvmrc` ou `.node-version` via mise. Pour une autre version déclarée par ton projet, utilise `mise install` dans le dépôt. [Node avec mise](https://mise.jdx.dev/lang/node.html)
- **Docker.** Le socket active Docker Engine à la demande. Avec l’accès accordé, utilise `docker compose up -d` et `lazydocker`. Le groupe `docker` donne des droits équivalents à root dans le LXC. Proxmox conserve un conteneur non privilégié avec `nesting` et `keyctl`. Les ports publiés sans adresse explicite sont liés à loopback. [Permissions Docker](https://docs.docker.com/engine/install/linux-postinstall/) · [Ports publiés](https://docs.docker.com/engine/network/port-publishing/)

### Tests web et accès aux applications

Les panneaux navigateur d’Orca dépendent d’Electron. Dans cette devbox, les agents pilotent Google Chrome headless avec le Skill **chrome-devtools-cli**. Lance ton application dans un terminal, puis exécute ces commandes depuis le projet.

```sh
chrome-devtools start --headless --workspace="$PWD"
chrome-devtools list_pages
chrome-devtools navigate_page 1 --url http://127.0.0.1:3000
chrome-devtools take_snapshot 1
chrome-devtools list_network_requests 1
chrome-devtools list_console_messages 1
chrome-devtools take_screenshot 1 --filePath "$PWD/capture.png"
chrome-devtools stop
```

Adapte le numéro de page à la sortie de `list_pages`. Les identifiants de `take_snapshot` permettent de cliquer et de remplir des champs avec `click` et `fill`. Chrome fonctionne sans serveur graphique. [Référence Chrome DevTools CLI](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/chrome-devtools-mcp-v1.16.0/docs/cli.md)

**Accès par nom avec MagicDNS.** Après la connexion, l’assistant affiche le nom complet attribué par Tailscale. Depuis un téléphone ou un ordinateur du même réseau Tailscale, ouvre par exemple `http://orca-102.exemple.ts.net:3000` en utilisant le nom affiché. Si MagicDNS est désactivé, un administrateur du réseau peut l’activer dans la console DNS. Le client doit accepter les réglages DNS de Tailscale. L’IPv4 Tailscale reste utilisable directement. [Console DNS](https://login.tailscale.com/admin/dns) · [Guide MagicDNS](https://tailscale.com/docs/features/magicdns)

Pour récupérer un APK ou un rapport, lance par exemple `python3 -m http.server 8000 --bind 127.0.0.1 --directory ./artifacts`, puis ouvre le même nom sur le port 8000. Arrête le serveur après le transfert.

**Réseau.** Le LAN autorise TCP 6768 depuis le préfixe privé choisi. Tailscale utilise le mode userspace, sans périphérique TUN. Une connexion autorisée arrive sur le même port de localhost : configure les *grants* du tailnet pour les appareils et ports voulus, par exemple 6768 et 3000. Une règle de tailnet large permettrait aussi d’atteindre ADB ou un port de débogage Chrome. [Tailscale dans LXC](https://tailscale.com/docs/features/containers/lxc/lxc-unprivileged) · [Trafic entrant en mode userspace](https://tailscale.com/docs/reference/faq/other-vpns#userspace-networking)

### Android

Pour ajouter Android après la création, lance `python3 /root/installer-proxmox --android 102` sur le nœud. Choisis le SDK ou l’émulateur. L’assistant présente les changements de ressources et de périphériques avant confirmation. Il adapte l’affectation `devbox.android` du fichier `host.nix` généré, applique la configuration et redémarre le LXC. Termine tes tâches avant de confirmer. Si tu as réécrit ce bloc Nix, tu peux régler le profil dans ta configuration et appliquer le flake toi-même.

Les profils Android installent le JDK 17 headless, la plateforme API 37, les Build Tools 36.0.0 et 37.0.0, le NDK 30, CMake et ADB. Utilise le wrapper Gradle du projet. Le SDK est en lecture seule dans le magasin Nix. Les AVD et les caches Gradle restent dans le home. En mode émulateur, `android-emulator` crée le Medium Phone Google APIs x86_64 au premier lancement et le démarre sans fenêtre. Le périphérique `/dev/kvm` appartient à `orca` en mode `0600` et lui permet de lancer des machines virtuelles utilisant le noyau de l’hôte.

```sh
./gradlew assembleDebug
android-emulator
# Dans un deuxième terminal
wait-android-ready
adb -e install -r app/build/outputs/apk/debug/app-debug.apk
adb -e shell input keyevent KEYCODE_HOME
adb -e exec-out screencap -p > ecran.png
adb -e logcat
# Pour arrêter l’émulateur
adb -e emu kill
```

Sur les petits conteneurs Android, la devbox propose des limites Gradle dans `~/.gradle/gradle.properties` si ce fichier est absent. Le SDK seul permet de construire les APK sur les nœuds sans KVM. Après un changement de profil Android, redémarre le LXC entre deux tâches pour transmettre le nouveau `ANDROID_HOME` aux terminaux persistants. [ADB](https://developer.android.com/tools/adb) · [Accélération de l’émulateur](https://developer.android.com/studio/run/emulator-acceleration)

## Configuration et secrets

| Emplacement | Usage |
|---|---|
| `/etc/nixos/host.nix` | Options locales `devbox.android`, `extraAgents`, `dockerAccess`, `lanSubnet` et modules NixOS personnels. |
| `~/.local/share/orca` | Profil privé, projets enregistrés, état des terminaux, identités et appareils appairés. |
| `~/.codex`, `~/.agents/skills` | Login et configuration de Codex, skills personnels. La commande `update` remplace `~/.codex/AGENTS.md` par les consignes publiées. Les instructions propres à un dépôt vont dans son `AGENTS.md`. |
| `/etc/codex/skills` | Skill Chrome fourni avec la version de son CLI. Les agents optionnels reçoivent un lien dans leur répertoire de Skills. |
| `~/.config/environment.d/*.conf` | Variables personnelles du gestionnaire systemd utilisateur, sous la forme `NOM=valeur`. Redémarre le LXC entre deux tâches pour les transmettre aussi au démon de terminaux. |

Pour partager un MCP entre agents, sélectionne **le serveur distant** dans **Settings → MCP servers**. Tu peux également utiliser la configuration native d’un agent, par exemple `codex mcp add`. Orca laisse chaque agent appliquer ses permissions natives dès la première configuration. Les choix suivants se gèrent dans **Settings → Agents**. [MCP par hôte](https://orca.dev/docs/agents/mcp-servers) · [Skills Codex](https://developers.openai.com/codex/skills)

Configure Vaultwarden sous `orca` avec `bw config server https://ton-coffre.example`, puis `bw login`. Déverrouille le coffre dans le terminal qui en a besoin et termine avec `bw lock`. Garde mots de passe, sessions Bitwarden, clés privées, fichiers OAuth et codes d’appairage dans les emplacements privés des outils. Nix copie ses entrées dans un magasin lisible par les utilisateurs du système. Protège aussi les sauvegardes Proxmox : elles contiennent les identifiants du serveur et les clés locales qui les protègent. [Bitwarden CLI](https://bitwarden.com/help/cli/)

## Mettre à jour et revenir en arrière

Depuis la console **root du LXC**, tape `update`. La commande récupère la dernière release du dépôt officiel, actualise les paquets et les skills et applique la configuration avec tes réglages de `/etc/nixos/host.nix`. Seul `root` a accès au script `/root/.local/bin/update` (mode `0700`). Si ton installation utilise un fork ou une source locale, mets cette source à jour manuellement.

À chaque lancement, `update` remplace les consignes personnalisées de `/home/orca/.codex/AGENTS.md` par celles de la release, sans sauvegarde. Les nouveaux chats les chargeront. Si le binaire d’Orca Server change, `update` redémarre automatiquement le service actif après l’activation. Les clients se déconnectent pendant ce redémarrage.

**Première mise à jour depuis la 0.1.9 ou une version Orca antérieure.** En root dans le LXC, conserve une copie de `/etc/nixos/flake.nix` et de `/etc/nixos/flake.lock`. Dans `flake.nix`, remplace le tag à la fin de `inputs.devbox.url` par `0.1.10`. Exécute ensuite ces commandes pour installer `update` et synchroniser les consignes.

```sh
cd /etc/nixos
nix flake update devbox
nixos-rebuild switch --flake .#devbox
update
```

Une modification de `host.nix` seule se déploie depuis `/etc/nixos` avec `nixos-rebuild switch --flake .#devbox`. Pour préparer un retour arrière, conserve `flake.nix` et `flake.lock` avant la mise à jour. Pour revenir à la génération système précédente, lance `nixos-rebuild switch --rollback --no-reexec`, puis restaure les deux fichiers avant le prochain rebuild. Une génération Nix couvre les logiciels et la configuration système. Pour retrouver aussi une base Orca, un dépôt, un AVD ou des identifiants dans leur état antérieur, utilise une sauvegarde Proxmox du LXC réalisée avant la mise à jour. [Releases du projet](https://github.com/lpoirothattermann/nixos-orca-devbox/releases)

**Pour publier une version du projet**, règle `RELEASE` dans `installer-proxmox`, puis `version` et `digest` dans `install.sh` avec le résultat de `sha256sum installer-proxmox`. Lance `python3 -m unittest discover -s tests`. Publie le tag et joins le fichier `installer-proxmox` à sa release avant de diffuser le lanceur sur `main`.

## Dépannage

| Symptôme | Vérification |
|---|---|
| Installation interrompue | Relance `--resume CTID` sur le nœud d’origine. Vérifie le stockage, l’IPv4 du LXC, le DNS et les diagnostics Nix affichés. |
| Étape 1 interrompue avec `tar: …/rootfs: Cannot open: Permission denied` et `umask 077` | Relance la commande d’installation en haut de ce README avec le même CTID libre. L’assistant prépare les deux répertoires nécessaires à l’extraction en conservant le masque du nœud. [Diagnostic Proxmox](https://lore.proxmox.com/all/20261111215739.8325-1-lucasbarros.kam@gmail.com/T/) |
| Étape 2 interrompue avec `pct exec` et le code 129 | Ajoute `-- --resume 102` à la commande d’installation en haut de ce README, en adaptant le CTID. Elle télécharge l’assistant corrigé et reprend dans le LXC existant avec les réglages enregistrés. [Signalement Proxmox](https://bugzilla.proxmox.com/show_bug.cgi?id=8380) |
| « Une création est en attente » après avoir supprimé le LXC | Une ancienne version a conservé les réglages sur le nœud. Relance la commande d’installation en haut de ce README, choisis le CTID libre et confirme **Créer**. |
| Serveur déconnecté | Sous `orca`, exporte `XDG_RUNTIME_DIR=/run/user/1000`, puis lance `systemctl --user status orca-serve`, `journalctl --user -u orca-serve -b` et `orca-ide status --json`. Après correction, utilise `systemctl --user restart orca-serve`. |
| `.orcad-stop-request` et `EROFS` au démarrage | Orca 1.4.301 sonde son dossier d’installation en lecture seule et peut journaliser ce message une fois. Le service accepte `systemctl --user stop orca-serve` et `systemctl --user restart orca-serve`. |
| Appairage impossible | Vérifie l’adresse annoncée, le préfixe dans `host.nix` et les grants Tailscale. Relay nécessite la connexion Orca du LXC. En cas d’incompatibilité de protocole, vérifie les versions des deux côtés. |
| Desktop affiche « This link grants mobile-only access » | Le lien collé provient d’un appairage Mobile. Relance la commande `--pair` ci-dessus et choisis **1 · Lien Desktop**, puis le réseau de l’ordinateur si le choix est proposé. |
| Agent absent ou en attente | Lance `orca-ide agent installed` et `codex login status` comme `orca`. Une demande d’approbation se traite dans la session de l’agent. |
| Émulateur arrêté | Lance `emulator -accel-check` et `adb devices`. Vérifie le périphérique KVM dans `pct config CTID`, puis la RAM et le swap alloués. |

Les [notes de la version 0.1.2](https://github.com/lpoirothattermann/nixos-orca-devbox/releases/tag/0.1.2) couvrent les essais du parcours d’installation. Les essais des clients et des outils de développement sont détaillés dans les [notes de la version 0.1.0](https://github.com/lpoirothattermann/nixos-orca-devbox/releases/tag/0.1.0).
