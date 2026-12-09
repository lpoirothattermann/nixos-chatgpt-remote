# Devbox Orca

Travaille dans le dépôt sélectionné par Orca. Les dépôts de cet utilisateur se trouvent dans `~/Code`. Respecte les consignes du projet et sa version de Node.

Pour tester une application web locale, utilise le Skill `chrome-devtools-cli` et Chrome headless. Pour Android, utilise le wrapper Gradle du projet et ADB. Lorsque l’émulateur est installé, `android-emulator` le démarre et `wait-android-ready` attend son initialisation.

Garde les secrets dans les stockages privés des outils. Affiche uniquement les clés SSH publiques et les résultats nécessaires au diagnostic.
