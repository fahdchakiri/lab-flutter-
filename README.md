# fahd_app

## API FastAPI

Depuis la racine du projet, dans PowerShell, créez l’environnement Python et
installez les dépendances.

```powershell
python -m venv backend/.venv
& backend/.venv/Scripts/python.exe -m pip install -r backend/requirements.txt
```

Renseignez les deux valeurs publiques de `lib/supabase_config.dart`, puis
démarrez le serveur.

```powershell
$env:SUPABASE_URL = 'https://votre-projet.supabase.co'
$env:SUPABASE_PUBLISHABLE_KEY = 'sb_publishable_…'
& backend/.venv/Scripts/python.exe -m uvicorn main:app --app-dir backend --host 127.0.0.1 --port 8000
```

L’API expose `GET /health`, `GET /api/me` et `PUT /api/me`. Les routes de profil attendent
le jeton d’accès Supabase dans l’en-tête `Authorization: Bearer <jeton>`.
Pour modifier le nom affiché, utilisez le menu « Modifier le profil » dans
Flutter ou envoyez `{"display_name":"Nouveau nom"}` à `PUT /api/me`.
La documentation interactive est disponible sur [Swagger](http://127.0.0.1:8000/docs).

Dans un autre terminal, lancez Flutter avec `flutter run -d chrome --no-pub`
après résolution des dépendances avec `flutter pub get`. Flutter appelle l’API
locale par défaut. Pour une autre adresse, ajoutez `--dart-define=API_URL=...`.
Pour un déploiement Web, configurez `FRONTEND_ORIGINS` avec les origines
autorisées séparées par des virgules et définissez `FRONTEND_ORIGIN_REGEX` sur
une chaîne vide pour désactiver l’autorisation des origines locales.

A new Flutter project.

## Chatbot EMSI

Le menu **EMSI Chatbot** envoie la question à `POST /api/chat` avec la
session Supabase. Le serveur indexe `backend/data/Brochure_EMSI.pdf` et affiche
les extraits et les images des pages pertinentes. Le chat transmet les trois
dernières questions pour contextualiser les relances.

Pour afficher un portrait de la brochure, essayez « Montre-moi la photo de
Kamal Daissaoui ». Le chatbot affiche le portrait avec sa légende et sa page
source. Cette recherche fonctionne sans modèle de langage.

Pour activer les réponses générées et l’audio, configurez
`$env:OPENAI_API_KEY` dans le terminal qui lance FastAPI, puis redémarrez-le.
La clé reste côté serveur. Le bouton **Joindre un fichier audio** envoie un
fichier de 10 Mo maximum à FastAPI, qui le transmet à OpenAI pour transcription
et répond ensuite à partir de la brochure.

Pour une synthèse locale, démarrez Ollama avec un modèle installé et définissez
`$env:OLLAMA_MODEL` sur son nom avant de lancer FastAPI. La clé OpenAI, si
présente, donne la priorité à OpenAI. Sans modèle disponible, le chatbot
affiche les extraits et les images.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
