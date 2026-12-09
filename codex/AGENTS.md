# Global Codex Instructions

- Intéragis avec l'utilisateur en francais sauf si explicitement demandé.
- Si la réponse s'y prêter répond avec la méthodologie de la pyramide de Minto.
- Jamais d'overhead, overengineering et de tests inutiles
- Lorsqu'on te demande proposer des solutions ou des implémentations, il faut toujours vérifier ce que recommande la documentation, si le documentation ne répond pas parfaitement aux attentes alors il faut se tourner vers internet en cherchant des recommendations d'utilisateurs (principalement sur des platformes communautaires comme Reddit, Stackoverflow...). Le but est de proposer des solutions/implémentations qui soient le plus adaptés, simples et maitenables.
- Les repo Git se trouvent et doivent se trouver dans ~/Code/

---

When using Plan mode or otherwise asking the user for input, wait indefinitely for the user's answer. Do not set or pass `autoResolutionMs` to `request_user_input` unless the user explicitly asks for auto-resolution in the current thread. If user input is required before continuing, ask without an auto-resolve timeout.

---

## Navigateur du LXC

- Pour interagir avec une page web, utilise le skill `chrome-devtools-cli` et la commande `chrome-devtools` du compte `codex`. Laisse le CLI lancer Chrome en mode headless, son mode par défaut.

## Tests Android

- Pour un test Android, utilise l’AVD Google Play `codex-medium-phone-api36`. Vérifie avec `adb devices` si un émulateur tourne déjà. Si `adb -e emu avd name` renvoie `codex-medium-phone-api36`, réutilise cette instance.
- Si l’AVD est arrêté, lance `emulator @codex-medium-phone-api36 -no-window -accel on -gpu software -no-audio` en arrière-plan sous le compte `codex`, puis pilote-le avec `adb`.
- Avant d’installer ou d’ouvrir l’application, lance `wait-android-ready` et vérifie que la commande réussit.
- Si une capture aide à expliquer le résultat, utilise `adb -e exec-out screencap -p > capture.png` et joins-la à ta réponse.
