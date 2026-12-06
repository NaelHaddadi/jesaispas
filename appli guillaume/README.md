# Tableau de bord iOS

Projet iOS natif Swift pour afficher la page `Tableau_de_bord.html` dans un `WKWebView`. Le HTML, son CSS et son JavaScript sont embarqués dans l’application afin de conserver le rendu et les interactions existants. La page conserve ses données dans le `localStorage` du magasin WebKit persistant de l’application (`WKWebsiteDataStore.default()`), sur l’appareil et sans backend.

Le bouton engrenage natif SF Symbols, en haut à gauche, ouvre les réglages indépendamment de la navigation principale. Il utilise Liquid Glass sur iOS 26 et un matériau flouté natif sur les versions antérieures. Les réglages permettent de choisir l’apparence automatique (suit iOS), claire ou sombre; le choix reste enregistré localement.

## Ouvrir le projet

Ouvrir `CarnetDeComptes.xcodeproj` dans Xcode, sélectionner la destination iPhone 17 Pro (ou un simulateur iPhone), puis lancer la cible `CarnetDeComptes`.

## Contenu

- `CarnetDeComptes/` : code Swift et ressources de l’application
- `CarnetDeComptes/Resources/Tableau_de_bord.html` : copie de la page HTML fournie
