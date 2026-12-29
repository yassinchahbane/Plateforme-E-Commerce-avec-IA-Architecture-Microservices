# Boutique Flutter

Frontend Flutter de la plateforme e-commerce. L’application utilise les API
existantes à travers la Gateway Spring Cloud sur `http://localhost:8080`.

## Lancer l’application

Depuis ce dossier :

```powershell
flutter pub get
flutter run -d chrome --web-port 3000 --dart-define=API_BASE_URL=http://localhost:8080
```

Si le port `8080` est déjà utilisé, démarrez la Gateway sur `8090` et remplacez
l’URL de l’API :

```powershell
flutter run -d chrome --web-port 3000 --dart-define=API_BASE_URL=http://localhost:8090
```

Le serveur de configuration, Eureka, les services utilisateur/produit/commande
et la Gateway doivent être démarrés selon les instructions du README à la
racine du dépôt.

Pour un émulateur Android, `localhost` désigne l’émulateur lui-même. Utilisez
l’adresse de la machine hôte :

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Pour une autre machine ou un autre environnement, remplacez l’adresse par
l’URL de la Gateway, par exemple :

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080
```

Le HTTP en clair n’est autorisé que pour le lancement Android en mode debug.
Pour une version de production, utilisez une URL HTTPS.

L’application affiche d’abord l’écran de connexion et d’inscription. Après
authentification, le catalogue utilise `/product-service/api/products` et la
création de commande ainsi que l’historique utilisent
`/order-service/api/orders`.

Les photos de démonstration sont servies par Unsplash et nécessitent une
connexion Internet. Si l’API produit fournit `imageUrl`, cette image est
utilisée à la place de la photo de catégorie. Les montants reçus de l’API sont
affichés en dirhams (DH), sans conversion automatique.

Pour Flutter Web en développement, la Gateway autorise l’origine
`http://localhost:3000`. Lancez Flutter avec `--web-port 3000` afin que le
navigateur utilise cette origine.
