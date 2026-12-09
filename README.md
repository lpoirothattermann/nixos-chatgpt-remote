# nixos-orca-devbox

Une devbox IA distante pour Proxmox VE. Orca Server héberge les dépôts, les worktrees, les terminaux et les agents dans un LXC NixOS non privilégié. Orca Desktop et Orca Mobile s’y connectent comme clients. Tu peux fermer ton ordinateur pendant qu’un agent travaille.

```text
Orca Desktop ── LAN privé ou Tailscale ──┐
Orca Mobile ── LAN, Tailscale ou Relay ──┴── LXC NixOS → Orca Server → Codex et outils
```

La version 0.1.1 utilise l’archive Linux autonome d’Orca Server 1.4.301 et Codex CLI 0.175.0. Nix vérifie les archives et `nix-ld` permet de conserver le Node livré par Orca. Desktop gère les projets et les terminaux à distance. Mobile permet notamment de suivre les agents, d’envoyer des entrées au terminal et de consulter les fichiers et les diffs. [Distribution serveur Orca](https://github.com/stablyai/orca/releases/tag/v1.4.301) · [Fonctions mobiles](https://orca.dev/docs/mobile)

## Installer depuis Proxmox

Utilise le shell **root d’un nœud Proxmox VE 9 amd64** avec un pont réseau, un stockage acceptant les conteneurs et un accès sortant à Internet depuis le nœud et le LXC. Prévois 4 cœurs, 8 Gio de RAM et 48 Gio de disque. Pour l’émulateur, l’assistant propose 6 cœurs, 12 Gio de RAM et 80 Gio de disque. L’option émulateur exige que le nœud dispose de `/dev/kvm`.

Depuis le répertoire `/root`, télécharge et lance l’assistant.

```sh
curl -fLO https://raw.githubusercontent.com/lpoirothattermann/nixos-orca-devbox/0.1.1/installer-proxmox && python3 installer-proxmox
```

L’assistant affiche ses fenêtres dans le terminal Proxmox et installe `whiptail` sur le nœud si nécessaire. Utilise les **flèches** pour choisir, **Tab** pour changer de bouton et **Entrée** pour valider. Vérifie le récapitulatif puis sélectionne **Créer**. Pour utiliser les questions en texte simple, ajoute `--text` à la commande.

Choisis le CTID, le stockage, les ressources, le pont et le mode IPv4. Après ta confirmation, l’assistant vérifie le SHA-256 du modèle NixOS 26.11, crée le conteneur, attend le réseau et active le flake de la release. Android, les agents supplémentaires, Tailscale et l’accès des agents à Docker se choisissent séparément. Le mode **sdk** inclut les outils de compilation, le mode **emulator** ajoute l’AVD. [Modèle NixOS utilisé](https://hydra.nixos.org/build/356767104)

Le fichier reste dans `/root`. Pour reprendre une installation interrompue, lance `python3 /root/installer-proxmox --resume 201`. Pour appairer un nouvel appareil, lance `python3 /root/installer-proxmox --pair 201`. Remplace `201` par ton CTID.

## Connecter les comptes et les appareils

L’assistant exécute les commandes dans le LXC sous **orca**. Pour les lancer toi-même, ouvre `pct enter 201` sur Proxmox, puis `/bin/sh -l` et `su - orca`. Le serveur démarre automatiquement, indépendamment de cette console.

1. **Codex.** Lance `codex login --device-auth`. Ouvre le lien sur ton téléphone, saisis le code et vérifie avec `codex login status`. Si le code est refusé, active la connexion par code dans les paramètres de sécurité ChatGPT ou auprès de l’administrateur du workspace. Le compte *System default* d’Orca utilise ce login. [Authentification Codex](https://developers.openai.com/codex/auth)
2. **Tailscale, si choisi.** L’assistant propose le lien et le QR natifs. Pour reprendre manuellement, lance `tailscale up --qr` en root **dans le LXC**. `tailscale ip -4` donne l’adresse à annoncer aux clients du même tailnet.
3. **Mobile en direct.** Lance `orca-ide pair --mobile --address ADRESSE` avec l’IPv4 privée du LXC ou son IPv4 Tailscale. Dans Orca Mobile, choisis **Scan code** pour le QR ou **Paste code** pour le lien. Vérifie l’adresse du serveur, puis confirme avec **Pair**.
4. **Mobile via Orca Relay.** Lance `orca-ide auth login`, approuve le code dans le navigateur du téléphone, puis lance `orca-ide pair --mobile --relay`. Cette route fonctionne sans VPN. L’autorisation du compte Orca est distincte de celle de ChatGPT.
5. **Desktop.** Lance `orca-ide pair --address ADRESSE`. Dans **Settings → Remote Orca Servers → Add server → Paste access link**, colle le lien et enregistre le serveur. Sélectionne-le ensuite comme hôte du projet. Sur la version livrée, Desktop utilise le LAN ou le tailnet. [Serveurs distants](https://orca.dev/docs/remote-servers) · [Orca Mobile](https://orca.dev/docs/mobile)

Pour un nouvel appareil, relance l’appairage sous `orca`. Liste les autorisations avec `orca-ide pair devices`, puis utilise `orca-ide pair revoke ID` pour retirer un accès. Un lien d’appairage donne accès à la devbox. Conserve-le dans le terminal privé de l’administrateur. La fermeture d’un client laisse les tâches en cours sur le serveur. Un redémarrage du LXC arrête les processus Linux et conserve les dépôts, le profil Orca et les appairages sur disque.

## Travailler dans la devbox

Place tes dépôts dans **`~/Code`**. Utilise le sélecteur de projets d’Orca ou enregistre un dépôt existant avec `orca-ide repo add --path "$HOME/Code/mon-projet"`. Choisis Codex dans le projet. `orca-ide agent installed` liste les agents détectés sur le serveur. Claude Code et OpenCode utilisent leur propre authentification dans un terminal du compte `orca`. Pour ajouter un autre agent pris en charge, ajoute son paquet à `environment.systemPackages` dans `host.nix`, applique la configuration et vérifie sa détection. [Agents pris en charge](https://orca.dev/docs/agents/supported)

- **Développement.** Git, client SSH, CMake, Python 3, ripgrep, lazygit, btop et htop sont installés. Pour Git par SSH, lance `ssh-keygen -t ed25519`, puis enregistre la clé **publique** `~/.ssh/id_ed25519.pub` auprès de ta forge.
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

Pour ouvrir l’application depuis ton téléphone, connecte-le au même tailnet et utilise `http://IP-TAILSCALE:3000`. Pour récupérer un APK ou un rapport, lance par exemple `python3 -m http.server 8000 --bind 127.0.0.1 --directory ./artifacts` et ouvre le port 8000. Arrête le serveur après le transfert.

**Réseau.** Le LAN autorise TCP 6768 depuis le préfixe privé choisi. Tailscale utilise le mode userspace, sans périphérique TUN. Une connexion autorisée arrive sur le même port de localhost : configure les *grants* du tailnet pour les appareils et ports voulus, par exemple 6768 et 3000. Une règle de tailnet large permettrait aussi d’atteindre ADB ou un port de débogage Chrome. [Tailscale dans LXC](https://tailscale.com/docs/features/containers/lxc/lxc-unprivileged) · [Trafic entrant en mode userspace](https://tailscale.com/docs/reference/faq/other-vpns#userspace-networking)

### Android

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
| `/etc/nixos/host.nix` | Options locales `devbox.android`, `extraAgents`, `dockerAccess`, `tailscale`, `lanSubnet` et modules NixOS personnels. |
| `~/.local/share/orca` | Profil privé, projets enregistrés, état des terminaux, identités et appareils appairés. |
| `~/.codex`, `~/.agents/skills` | Login, configuration et instructions de Codex, Skills personnels. L’exemple initial `~/.codex/AGENTS.md` est modifiable. Les instructions propres à un dépôt vont dans son `AGENTS.md`. |
| `/etc/codex/skills` | Skill Chrome fourni avec la version de son CLI. Les agents optionnels reçoivent un lien dans leur répertoire de Skills. |
| `~/.config/environment.d/*.conf` | Variables personnelles du gestionnaire systemd utilisateur, sous la forme `NOM=valeur`. Redémarre le LXC entre deux tâches pour les transmettre aussi au démon de terminaux. |

Pour partager un MCP entre agents, sélectionne **le serveur distant** dans **Settings → MCP servers**. Tu peux également utiliser la configuration native d’un agent, par exemple `codex mcp add`. Orca laisse chaque agent appliquer ses permissions natives dès la première configuration. Les choix suivants se gèrent dans **Settings → Agents**. [MCP par hôte](https://orca.dev/docs/agents/mcp-servers) · [Skills Codex](https://developers.openai.com/codex/skills)

Configure Vaultwarden sous `orca` avec `bw config server https://ton-coffre.example`, puis `bw login`. Déverrouille le coffre dans le terminal qui en a besoin et termine avec `bw lock`. Garde mots de passe, sessions Bitwarden, clés privées, fichiers OAuth et codes d’appairage dans les emplacements privés des outils. Nix copie ses entrées dans un magasin lisible par les utilisateurs du système. Protège aussi les sauvegardes Proxmox : elles contiennent les identifiants du serveur et les clés locales qui les protègent. [Bitwarden CLI](https://bitwarden.com/help/cli/)

## Mettre à jour et revenir en arrière

En root dans le LXC, conserve une copie du `flake.nix` et du `flake.lock` de `/etc/nixos`. Remplace le tag à la fin de `inputs.devbox.url` par celui de la release souhaitée, puis :

```sh
cd /etc/nixos
nix flake update devbox
nixos-rebuild build --flake .#devbox
nixos-rebuild switch --flake .#devbox
```

Une modification de `host.nix` seule se déploie avec la dernière commande. Pour revenir à la génération système précédente, lance `nixos-rebuild switch --rollback --no-reexec`, puis restaure les deux fichiers conservés avant le prochain rebuild. Cette commande utilise le `nixos-rebuild` déjà installé. Une génération Nix couvre les logiciels et la configuration système. Pour retrouver aussi une base Orca, un dépôt, un AVD ou des identifiants dans leur état antérieur, utilise une sauvegarde Proxmox du LXC réalisée avant la mise à jour. [Releases du projet](https://github.com/lpoirothattermann/nixos-orca-devbox/releases)

## Dépannage

| Symptôme | Vérification |
|---|---|
| Installation interrompue | Relance `--resume CTID` sur le nœud d’origine. Vérifie le stockage, l’IPv4 du LXC, le DNS et les diagnostics Nix affichés. |
| Serveur déconnecté | Sous `orca`, exporte `XDG_RUNTIME_DIR=/run/user/1000`, puis lance `systemctl --user status orca-serve`, `journalctl --user -u orca-serve -b` et `orca-ide status --json`. Après correction, utilise `systemctl --user restart orca-serve`. |
| `.orcad-stop-request` et `EROFS` au démarrage | Orca 1.4.301 sonde son dossier d’installation en lecture seule et peut journaliser ce message une fois. Le service accepte `systemctl --user stop orca-serve` et `systemctl --user restart orca-serve`. |
| Appairage impossible | Vérifie l’adresse annoncée, le préfixe dans `host.nix` et les grants Tailscale. Relay nécessite la connexion Orca du LXC. En cas d’incompatibilité de protocole, vérifie les versions des deux côtés. |
| Agent absent ou en attente | Lance `orca-ide agent installed` et `codex login status` comme `orca`. Une demande d’approbation se traite dans la session de l’agent. |
| Émulateur arrêté | Lance `emulator -accel-check` et `adb devices`. Vérifie le périphérique KVM dans `pct config CTID`, puis la RAM et le swap alloués. |

Les [notes de la version 0.1.1](https://github.com/lpoirothattermann/nixos-orca-devbox/releases/tag/0.1.1) couvrent les essais de l’assistant. Les essais du LXC et des clients sont détaillés dans les [notes de la version 0.1.0](https://github.com/lpoirothattermann/nixos-orca-devbox/releases/tag/0.1.0).
