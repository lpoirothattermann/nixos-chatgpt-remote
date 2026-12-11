# nixos-orca-devbox

Une devbox IA distante pour Proxmox VE. Orca Server héberge les dépôts, les worktrees, les terminaux et les agents dans un LXC NixOS non privilégié. Orca Desktop et Orca Mobile s’y connectent comme clients. Tu peux fermer ton ordinateur pendant qu’un agent travaille.

```text
Orca Desktop ── LAN privé ou Tailscale ──┐
Orca Mobile ── LAN, Tailscale ou Relay ──┴── LXC NixOS → Orca Server → Codex, Claude Code et outils
```

La version 1.0.2 inclut l’archive Linux autonome d’Orca Server 1.4.305, Codex CLI 0.177.1, Tailscale 1.106.4 et le paquet Claude Code de Nixpkgs. Nix vérifie les archives et `nix-ld` permet de conserver le Node livré par Orca. Desktop gère les projets et les terminaux à distance. Mobile permet notamment de suivre les agents, d’envoyer des entrées au terminal et de consulter les fichiers et les diffs. [Distribution serveur Orca](https://github.com/stablyai/orca/releases/tag/v1.4.305) · [Fonctions mobiles](https://orca.dev/docs/mobile)

## Installer depuis Proxmox

Dans l’interface de **Proxmox VE 9 amd64**, ouvre le **Shell** du nœud en tant que **root**. L’assistant installe la devbox dans un nouveau LXC. Prévois un pont réseau, un stockage acceptant les conteneurs et un accès Internet sortant pour le nœud et le LXC.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/lpoirothattermann/nixos-orca-devbox/main/install.sh)"
```

Choisis **Par défaut** pour créer un LXC non privilégié avec le prochain CTID libre, DHCP, 4 cœurs, 8 Gio de RAM, 64 Gio de disque et l’accès depuis le LAN privé. Les deux modes incluent Codex, Claude Code et Tailscale. **Avancé** permet de choisir le pont, une IPv4 statique, les stockages, les ressources, l’accès Docker et le profil Android, ou d’ajouter OpenCode. L’émulateur est proposé sur un nœud équipé de KVM. Vérifie le récapitulatif puis confirme **Créer**.

Le lanceur vérifie le SHA-256 de l’installateur. Proxmox télécharge le modèle NixOS sur le stockage de modèles (`vztmpl`) et vérifie son SHA-256, y compris si le fichier y est déjà présent. Le disque du LXC utilise un stockage acceptant les conteneurs. En mode avancé, **Archive** accepte aussi le chemin d’une copie locale du même modèle. Pour épingler le lanceur, remplace `main` par `1.0.2` dans la commande. Pour installer ton propre flake, passe `--source RÉFÉRENCE` à `python3 /root/installer-proxmox` sur le nœud. La source doit être accessible depuis le LXC. [Modèle NixOS utilisé](https://hydra.nixos.org/build/356767104)

Une fois la création lancée, tu peux fermer le shell. L’installation continue dans un service transitoire systemd. La commande `journalctl -u …` affichée au départ permet de retrouver son journal. `Ctrl+C` annule la tentative et arrête le conteneur en cours de configuration.

Si la configuration du nouveau LXC échoue, l’assistant propose de le supprimer, de le conserver pour diagnostic ou de le reconstruire avec le journal détaillé. **Sur un terminal actif, Entrée ou 60 secondes sans réponse valident la suppression.** En cas de déconnexion ou de terminal illisible, le LXC est conservé. Si `pct create` échoue, consulte le journal de la tâche Proxmox. [Récupération des Community Scripts](https://github.com/community-scripts/core/blob/ff5c06dd04845d0c660670963508468c4297bec2/pve/backend.func#L2117-L2194)

## Connecter les comptes et les appareils

Ouvre la **Console** du LXC dans Proxmox, ou utilise `pct enter CTID` sur le nœud. Le bandeau de connexion rappelle les commandes avec le compte à utiliser. Pour joindre le réseau Tailscale, lance en root `tailscale up --qr` et autorise la devbox. Le LAN privé ou Orca Relay sur mobile peuvent également servir à l’appairage.

Passe sous le compte du serveur avec `su - orca`. Pour connecter Codex, lance `codex login --device-auth`, ouvre le lien indiqué et saisis le code. `codex login status` vérifie la connexion. [Authentification Codex](https://developers.openai.com/codex/auth)

La devbox est prête même sans compte Claude. Sous `orca`, `claude --version` vérifie l’installation. Si tu veux te connecter, lance `claude auth login`, ouvre le lien sur ton ordinateur et colle le code dans la console si Claude le demande. `claude auth status` affiche l’état de la connexion. [Connexion à Claude Code depuis un conteneur](https://code.claude.com/docs/en/troubleshoot-install#oauth-login-fails-in-wsl2-ssh-or-containers)

Sous `orca`, lance `orca-ide pair` pour Desktop ou `orca-ide pair --mobile` pour Mobile sur le LAN. Pour un appareil du même réseau Tailscale, indique l’adresse à annoncer.

```sh
adresse_devbox=$(tailscale ip -4)
# Desktop
orca-ide pair --address "$adresse_devbox"
# Mobile
orca-ide pair --mobile --address "$adresse_devbox"
```

Sur Desktop, colle le lien dans **Settings → Remote Orca Servers → Add server → Paste access link**. Sur Mobile, scanne le QR généré par Orca ou colle le lien. Pour utiliser le relais mobile, lance `orca-ide auth login` puis `orca-ide pair --mobile --relay` sous `orca`. Tu peux générer un nouveau lien pendant que le serveur fonctionne. Liste les appareils avec `orca-ide pair devices` et révoque un accès avec `orca-ide pair revoke ID`. [Appairage natif des serveurs Orca](https://orca.dev/docs/remote-servers#pair-without-restarting-the-server) · [Orca Mobile](https://orca.dev/docs/mobile)

La fermeture d’un client laisse les tâches en cours sur le serveur. Un redémarrage du LXC arrête les processus Linux et conserve les dépôts, le profil Orca et les appairages sur disque.

## Travailler dans la devbox

L’onglet **Console** du LXC ouvre une session `root`. Utilise `su - orca` pour travailler dans `/home/orca`.

Place tes dépôts dans **`~/Code`**. Utilise le sélecteur de projets d’Orca ou enregistre un dépôt existant avec `orca-ide repo add --path "$HOME/Code/mon-projet"`. Tu peux choisir Codex ou Claude Code dans le projet. `orca-ide agent installed` liste les agents détectés sur le serveur. Si tu as ajouté OpenCode, connecte-le également depuis un terminal du compte `orca`. Pour ajouter un autre agent pris en charge, ajoute son paquet à `environment.systemPackages` dans `host.nix`, applique la configuration et vérifie sa détection. [Agents pris en charge](https://orca.dev/docs/agents/supported)

- **Développement.** Git, client SSH, CMake, Python 3, ripgrep, lazygit, btop et htop sont installés. À l’ouverture de la première session utilisateur systemd, la devbox crée une clé Ed25519 pour `orca` si la paire est absente. Enregistre la clé **publique** `~/.ssh/id_ed25519.pub` affichée à la fin de l’installation auprès de ta forge. La clé privée reste dans le home du LXC.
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

**Accès par nom avec MagicDNS.** Après la connexion, `tailscale status --json` indique le nom complet attribué à la devbox dans `Self.DNSName`. Depuis un téléphone ou un ordinateur du même réseau Tailscale, ouvre par exemple `http://orca-102.exemple.ts.net:3000` en utilisant le nom affiché. Si MagicDNS est désactivé, un administrateur du réseau peut l’activer dans la console DNS. Le client doit accepter les réglages DNS de Tailscale. L’IPv4 Tailscale reste utilisable directement. [Console DNS](https://login.tailscale.com/admin/dns) · [Guide MagicDNS](https://tailscale.com/docs/features/magicdns)

Pour récupérer un APK ou un rapport, lance par exemple `python3 -m http.server 8000 --bind 127.0.0.1 --directory ./artifacts`, puis ouvre le même nom sur le port 8000. Arrête le serveur après le transfert.

**Réseau.** Le LAN autorise TCP 6768 depuis le préfixe privé choisi. Tailscale utilise le mode userspace, sans périphérique TUN. Une connexion autorisée arrive sur le même port de localhost : configure les *grants* du tailnet pour les appareils et ports voulus, par exemple 6768 et 3000. Une règle de tailnet large permettrait aussi d’atteindre ADB ou un port de débogage Chrome. [Tailscale dans LXC](https://tailscale.com/docs/features/containers/lxc/lxc-unprivileged) · [Trafic entrant en mode userspace](https://tailscale.com/docs/reference/faq/other-vpns#userspace-networking)

### Android

Pour ajouter Android dans une devbox existante, règle `android` dans le bloc `devbox` de `/etc/nixos/host.nix`. Choisis `"sdk"` pour compiler ou `"emulator"` pour utiliser aussi l’AVD. En activant un profil Android, tu acceptes la [licence du SDK](https://developer.android.com/studio/terms). Applique la configuration en root dans le LXC avec `nixos-rebuild switch --flake /etc/nixos#devbox`.

Pour l’émulateur, vérifie l’accès à `/dev/kvm` dans `pct config CTID` sur le nœud. Si tu dois l’ajouter, choisis un emplacement `devN` libre. Par exemple, pour le CTID 102 avec `dev0` libre :

```sh
pct set 102 --dev0 path=/dev/kvm,uid=1000,mode=0600
pct reboot 102
```

Prévois au moins 8 Gio de RAM et 4 Gio de swap pour l’émulateur. Redémarre le conteneur entre deux tâches pour appliquer ses changements de matériel et d’environnement. Sous `orca`, `emulator -accel-check` vérifie l’accélération. [Paramètres Proxmox du LXC](https://github.com/proxmox/pve-docs/blob/master/generated/pct.1-synopsis.adoc)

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

Sur les petits conteneurs Android, la devbox propose des limites Gradle dans `~/.gradle/gradle.properties` si ce fichier est absent. Le SDK seul permet de construire les APK sur les nœuds sans KVM. [ADB](https://developer.android.com/tools/adb) · [Accélération de l’émulateur](https://developer.android.com/studio/run/emulator-acceleration)

## Configuration et secrets

| Emplacement | Usage |
|---|---|
| `/etc/nixos/host.nix` | Options locales `devbox.android`, `extraAgents`, `dockerAccess`, `lanSubnet` et modules NixOS personnels. |
| `~/.local/share/orca` | Profil privé, projets enregistrés, état des terminaux, identités et appareils appairés. |
| `~/.codex`, `~/.agents/skills` | Login et configuration de Codex, skills personnels. La commande `update` remplace `~/.codex/AGENTS.md` par les consignes publiées. Les instructions propres à un dépôt vont dans son `AGENTS.md`. |
| `/etc/codex/skills` | Skill Chrome fourni avec la version de son CLI. Claude Code et, si tu l’ajoutes, OpenCode y accèdent depuis leur répertoire de skills. |
| `~/.config/environment.d/*.conf` | Variables personnelles du gestionnaire systemd utilisateur, sous la forme `NOM=valeur`. Redémarre le LXC entre deux tâches pour les transmettre aussi au démon de terminaux. |

Pour partager un MCP entre agents, sélectionne **le serveur distant** dans **Settings → MCP servers**. Tu peux également utiliser la configuration native d’un agent, par exemple `codex mcp add`. Orca laisse chaque agent appliquer ses permissions natives dès la première configuration. Les choix suivants se gèrent dans **Settings → Agents**. [MCP par hôte](https://orca.dev/docs/agents/mcp-servers) · [Skills Codex](https://developers.openai.com/codex/skills)

Configure Vaultwarden sous `orca` avec `bw config server https://ton-coffre.example`, puis `bw login`. Déverrouille le coffre dans le terminal qui en a besoin et termine avec `bw lock`. Garde mots de passe, sessions Bitwarden, clés privées, fichiers OAuth et codes d’appairage dans les emplacements privés des outils. Nix copie ses entrées dans un magasin lisible par les utilisateurs du système. Protège aussi les sauvegardes Proxmox : elles contiennent les identifiants du serveur et les clés locales qui les protègent. [Bitwarden CLI](https://bitwarden.com/help/cli/)

## Mettre à jour et revenir en arrière

Depuis la console **root du LXC**, tape `update`. La commande récupère la dernière release du dépôt officiel, actualise les paquets et les skills et applique la configuration avec tes réglages de `/etc/nixos/host.nix`. Seul `root` a accès au script `/root/.local/bin/update` (mode `0700`). Si ton installation utilise un fork ou une source locale, mets cette source à jour manuellement.

À chaque lancement, `update` remplace les consignes personnalisées de `/home/orca/.codex/AGENTS.md` par celles de la release. Les nouveaux chats les chargeront. Si le binaire d’Orca Server change, NixOS redémarre son service utilisateur pendant l’activation. Les clients se déconnectent pendant ce redémarrage. Le service étant activé au démarrage de la session, un `switch` peut aussi le relancer après un arrêt manuel. [Activation des services utilisateur dans NixOS 26.11](https://github.com/NixOS/nixpkgs/blob/c8885d2a398f53541d10ffc942829889bb43c941/pkgs/by-name/sw/switch-to-configuration-ng/src/main.rs#L1388-L1618)

Le flake local garde sa source. `update` prépare un nouveau `flake.lock` pour la release, construit la génération avec ce verrou, puis l’installe et active le système. Un échec de construction laisse le verrou installé en place. Une modification de `host.nix` seule s’applique avec `nixos-rebuild switch --flake /etc/nixos#devbox`.

Pour préparer un retour arrière, conserve une copie de `/etc/nixos/flake.lock` avant `update`. En root, `nixos-rebuild switch --rollback --no-reexec` réactive la génération précédente et applique ses unités systemd. Restaure le verrou sauvegardé avant le prochain rebuild. Pour restaurer un dépôt, un AVD, une base Orca ou des identifiants, utilise une sauvegarde Proxmox du LXC. [Releases du projet](https://github.com/lpoirothattermann/nixos-orca-devbox/releases)

**Pour publier une version du projet**, règle `RELEASE` dans `installer-proxmox`, puis `version` et `digest` dans `install.sh` avec le résultat de `sha256sum installer-proxmox`. Lance `python3 -m unittest discover -s tests`. Publie le tag et joins le fichier `installer-proxmox` à sa release avant de diffuser le lanceur sur `main`.

## Dépannage

**Reprendre dans un LXC conservé.** Consulte le journal de l’unité `orca-install-…` sur le nœud. Si nécessaire, démarre le LXC avec `pct start CTID`, puis ouvre-le avec `pct enter CTID`. Lorsque `/etc/nixos/flake.nix` et `host.nix` sont présents, corrige la cause signalée et utilise la configuration sur place. Pour l’installation officielle 1.0.2, lance ces commandes en root dans le LXC.

```sh
cd /etc/nixos
export NIX_CONFIG='extra-experimental-features = nix-command flakes'
systemctl start nix-daemon.socket
if [ ! -f flake.lock ]; then
    nix flake lock --override-input devbox github:lpoirothattermann/nixos-orca-devbox/1.0.2 --output-lock-file flake.lock
fi
nixos-rebuild switch --no-update-lock-file --flake .#devbox
```

Avec une source personnalisée, `nix flake lock` crée son verrou initial. Après cette première activation, `pct reboot CTID` sur le nœud ouvre la devbox avec sa console root et ses services utilisateur. Si les fichiers de configuration n’ont pas encore été écrits, relance une installation neuve.

| Symptôme | Vérification |
|---|---|
| Serveur déconnecté | Sous `orca`, exporte `XDG_RUNTIME_DIR=/run/user/1000`, puis lance `systemctl --user status orca-serve`, `journalctl --user -u orca-serve -b` et `orca-ide status --json`. Après correction, utilise `systemctl --user restart orca-serve`. |
| `.orcad-stop-request` et `EROFS` au démarrage | Ce message signale une tentative d’écriture dans le dossier d’installation d’Orca, monté en lecture seule. Le service accepte `systemctl --user stop orca-serve` et `systemctl --user restart orca-serve`. |
| Appairage impossible | Vérifie l’adresse annoncée, le préfixe dans `host.nix` et les grants Tailscale. Relay nécessite la connexion Orca du LXC. En cas d’incompatibilité de protocole, vérifie les versions des deux côtés. |
| Desktop affiche « This link grants mobile-only access » | Le lien collé provient d’un appairage Mobile. Sous `orca`, génère un lien Desktop avec `orca-ide pair --address ADRESSE` en utilisant une IPv4 joignable depuis l’ordinateur. |
| Agent absent ou en attente | Sous `orca`, lance `orca-ide agent installed`, puis vérifie la connexion de l’agent concerné avec `codex login status` ou `claude auth status`. Une demande d’approbation se traite dans la session de l’agent. |
| Émulateur arrêté | Lance `emulator -accel-check` et `adb devices`. Vérifie le périphérique KVM dans `pct config CTID`, puis la RAM et le swap alloués. |
