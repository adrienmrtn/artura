# Artura

Application iOS (SwiftUI, iOS 17+) : un chef-d'œuvre par jour, son histoire en quelques minutes, et des mini-jeux pour s'en souvenir.

- **Bundle ID** : `com.vikstudios.artura`
- **Langue** : anglais
- **Dépendances** : RevenueCat (paquet Swift `purchases-ios-spm`, suivi des abonnements) ; sinon SwiftUI, StoreKit 2, AuthenticationServices, UserNotifications

## Ouvrir le projet

1. Ouvrir `Artura.xcodeproj` avec **Xcode 16 ou plus récent**.
2. Dans *Signing & Capabilities*, choisir ton équipe de développement.
3. Lancer sur un simulateur iPhone.

Le projet utilise un dossier synchronisé : tout fichier ajouté dans `Artura/` est pris en compte sans toucher au fichier projet.
Si le projet ne s'ouvre pas, `project.yml` permet de le régénérer avec [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`xcodegen` à la racine).

## Organisation

| Dossier | Contenu |
|---|---|
| `Artura/App` | Point d'entrée, bascule onboarding / appli |
| `Artura/Core` | Thème (couleurs, police Figtree, formes), composants, haptique |
| `Artura/Data` | Modèles, contenu embarqué, profil et progression (stockés sur l'appareil) |
| `Artura/Services` | Rappels (notifications locales) et abonnement Artura Pro (StoreKit 2) |
| `Artura/Onboarding` | Les écrans d'accueil, du premier écran à l'essai gratuit (`OnboardingFlow.swift` donne l'ordre) |
| `Artura/Learn` | Lecture d'un cours bloc par bloc, quiz |
| `Artura/Main` | Onglets Explorer, Jeux, Profil, barre d'onglets, écran de résultat |
| `Artura/Feed` | Onglet Aujourd'hui : fil vertical d'œuvres, filtres, recherche, bibliothèque (favoris, enregistrés, historique), partage |
| `Artura/Review` | Onglet Review : cartes du jour tirées des cours lus, entraînement libre |
| `Artura/Widget` | Vues du widget (partagées avec l'extension) et page « Add the widget » du profil |
| `ArturaWidget/` | Extension WidgetKit « Artwork of the day » (cible séparée, identifiant `com.vikstudios.artura.widget`) |
| `Artura/Games` | Zoom mystère, Chronologie, Vrai ou faux, Palette |
| `Artura/Resources/content.json` | Œuvres, cours, quiz, anecdotes, courants |

## Onboarding

L'ordre des écrans est l'énumération `OnbStep` dans `Artura/Onboarding/OnboardingFlow.swift`. Les briques communes (personnage de la Joconde, bulle, texte qui s'écrit, mur de tableaux) sont dans `OnboardingKit.swift`.

Pour ouvrir directement un écran en build Debug, ajouter des arguments de lancement au schéma (*Product › Scheme › Edit Scheme › Run › Arguments*) :

| Argument | Effet |
|---|---|
| `-onbStep graph` | Démarre l'onboarding à cette étape (nom d'un cas de `OnbStep`) |
| `-onbName Max` | Prénom utilisé dans les écrans |
| `-onbPreviewOffer YES` | Affiche les écrans d'essai avec des prix d'exemple, sans StoreKit (`-onbNoTrial YES` : sans essai gratuit) |
| `-noPlans YES` | L'App Store ne donne aucune offre : écrans « Prix indisponible » |
| `-onbGiftOpen YES` | Écran cadeau déjà ouvert |
| `-onbExitOffer YES` | Ouvre l'offre « 7 jours » dès l'écran d'essai |
| `-onbQuotesShown 3` | Nombre de citations déjà affichées sur l'écran des citations |
| `-onbShown 2` | Nombre de blocs déjà révélés sur les pages qui se dévoilent au toucher (étude, regarder, les trois cases) |
| `-onbLine 2` | Réplique affichée d'abord sur un écran où la Joconde parle (0 = la première) |
| `-onbWidgetHome YES` | Écran du widget en version « écran d'accueil » |
| `-noSplash YES` | Saute l'écran de lancement |
| `-holdSplash YES` | Garde l'écran de lancement affiché |
| `-skipOnboarding YES` | Ouvre directement l'appli |

## Écrans de l'appli (Debug)

| Argument | Effet |
|---|---|
| `-demoProfile YES` | Profil d'exemple (cours lus, favoris, enregistrés), sans onboarding |
| `-demoEmpty YES` | Avec le précédent : profil vide, pour voir les états vides |
| `-appTab review` | Onglet ouvert au lancement (`explore`, `review`, `games`, `profile`) |
| `-feedSheet filter` | Feuille ouverte sur le fil (`filter`, `search`, `history`, `library`, `saved`) |
| `-exploreFilter Museums` | Onglet Explorer sur ce filtre (`Movements`, `Artists`, `Periods`, `Museums`) |
| `-museumMap YES` | Avec `-appTab explore` : carte des musées ouverte |
| `-reviewMode practice` | Onglet Review sur « Practice » |
| `-openGame training` | Avec `-appTab games` : jeu ouvert (`zoom`, `chronology`, `palette`, `trueFalse`, `training`) |
| `-openQuiz YES` | Quiz de La Nuit étoilée ouvert |
| `-reviewSession YES` | Lance directement les cartes du jour |
| `-profileSheet widget` | Ouvre la page du widget depuis le profil |
| `-profileScroll bottom` | Profil ouvert en bas de page (réglages) |

## Carte des musées

*Explorer › Museums › Museums near you* (`Artura/Main/MuseumMapView.swift`) : carte MapKit des musées autour de l'utilisateur, avec nom, distance à vol d'oiseau et itinéraire dans Plans. Les musées viennent d'Apple Plans, sans clé d'API et sans lien avec le catalogue. La localisation n'est demandée qu'à l'ouverture de la carte ; elle n'est ni enregistrée ni envoyée dans les statistiques. Sans elle, on peut déplacer la carte et chercher dans la zone affichée.

## Widget

Le widget « Artwork of the day » (petit, moyen, grand, écran verrouillé) est dans la cible `ArturaWidget`. À chaque ouverture, l'appli lui prépare les œuvres des 14 prochains jours avec leurs images (`WidgetFeed`), dans le dossier commun aux deux cibles (groupe d'apps `group.com.vikstudios.artura`) : le widget et le fil montrent la même œuvre. Tant que l'appli n'a pas téléchargé le catalogue, ou si elle n'est pas ouverte pendant plus de 14 jours, il montre l'une des 8 œuvres de `content.json`. Ses vues sont dans `Artura/Widget` et appartiennent aux deux cibles.

- Les images de ces 8 œuvres sont des copies réduites (720 px) dans `ArturaWidget/Assets.xcassets`, sous le même nom que dans l'appli. Une œuvre ajoutée au contenu doit y être ajoutée aussi ; sans image, le widget affiche un fond uni.
- Dans Xcode, choisir l'équipe de signature pour les **deux** cibles (Artura et ArturaWidget) avant d'archiver.
- Le groupe d'apps doit exister dans le compte Apple Developer et être coché pour les **deux** identifiants (`com.vikstudios.artura` et `com.vikstudios.artura.widget`), sinon la signature échoue.

## Œuvre du jour

Le calendrier est dans la table Supabase `daily_artworks` : une ligne par date. Pour choisir l'œuvre d'une date, modifier `artwork_slug` dans le Table Editor ; aucune mise à jour de l'appli n'est nécessaire.

- `fallback_slug` est l'œuvre montrée dans les langues où le cours de `artwork_slug` n'est pas encore traduit. Pour montrer la même œuvre à tout le monde, mettre une œuvre traduite dans `artwork_slug`.
- Le calendrier va jusqu'au 8 juillet 2028. Pour le prolonger, dans le SQL Editor : `select private.fill_daily_artworks('2029-12-31');` (les dates déjà remplies ne changent pas).
- Pour une date sans ligne, l'appli applique sa propre règle (`ContentStore.artworkOfTheDay`).
- iPhone et Android lisent le même calendrier.

## Build automatique

`.github/workflows/build.yml` compile l'appli pour le simulateur, à la main (Actions > « Build iOS » > Run workflow). Si le message d'un commit poussé sur une branche `claude/**` contient `[captures]`, le même job part tout seul, lance l'appli dans un simulateur et prend une capture de chaque écran de l'onboarding et de l'appli (visibles dans les logs du job). `[captures:app]` ne prend que les écrans de l'appli, `[captures:nom1,nom2]` seulement les captures citées.

## Contenu

Tout le contenu est dans `Artura/Resources/content.json`. Ajouter une œuvre = ajouter une entrée dans `artworks` et une image `art_<id>` dans `Assets.xcassets`.

## Abonnement (StoreKit 2)

Les achats passent par StoreKit 2 (`ProStore`). RevenueCat (`Artura/Services/RevenueCatBridge.swift`, projet RevenueCat « Artura », app « Artura iOS ») ne fait que les enregistrer pour son tableau de bord (`purchasesAreCompletedBy: .myApp`) : l'abonnement fonctionne même si RevenueCat ne répond pas. Les abonnements pris avant son ajout (2.0 à 2.2) lui sont envoyés une fois, au premier lancement de la nouvelle version.

Produits attendus :

- `Artura_yearly` (essai gratuit de 3 jours)
- `Artura_monthly` (sans essai gratuit)
- `Artura_yearly_gift` (offre cadeau : annuel 40 % moins cher, essai gratuit de 7 jours ; proposée une fois quand on ferme l'écran d'essai ou qu'on annule la feuille de paiement)

`Artura/Artura.storekit` permet de tester les achats dans le simulateur sans App Store Connect ; le schéma partagé le référence déjà. **Les prix qu'il contient (29,99, 6,99 et 17,99) reprennent la zone 1 d'App Store Connect**, où les tarifs sont définis par pays.

### Comptage des essais pour les pubs Meta (iOS)

L'essai arrive chez Meta par RevenueCat. Pour les personnes qui refusent le suivi, l'appli prévient en plus le compteur anonyme d'Apple (SKAdNetwork, `Artura/Services/AdCounter.swift`) : 0 à l'installation, 62 (« low ») au début d'un essai gratuit.

- **Avant de sortir une version avec ce comptage** : dans le Gestionnaire d'événements de Meta, configuration SKAdNetwork de l'app, choisir une intégration personnalisée et associer « Démarrage d'essai » à la valeur 62 et à la valeur approximative « faible ».
- Il ne sert qu'aux campagnes mesurées avec SKAdNetwork. Celles mesurées avec l'« Aggregated Event Measurement » de Meta n'en tiennent pas compte.
- Ne pas envoyer aussi l'essai avec le SDK de Meta : il serait compté deux fois.

## Connexion

*Sign in with Apple* est branché (capacité déclarée dans `Artura.entitlements`), avec une option « Continuer sans compte ». La connexion Google passe par OAuth 2 dans la fenêtre d'authentification du système, sans bibliothèque externe. Dans les deux cas l'identifiant du compte est seulement mémorisé sur l'appareil : il n'y a pas encore de serveur.

## Statistiques d'usage

L'appli envoie des événements anonymes dans la table Supabase `app_events` (`Artura/Services/Analytics.swift`) : chaque étape de l'onboarding avec les réponses déjà données, ouverture et progression des cours (% lu), réponses aux quiz, paywalls vus et fermés, achats, œuvres vues dans le fil, zoom, favoris, jeux, changement de langue. Chaque ligne porte un identifiant aléatoire de l'appareil, la session, la langue, la version de l'appli et d'iOS, et si l'utilisateur est abonné. Le prénom, l'e-mail et les identifiants Apple ou Google ne sont jamais envoyés.

L'appli ne peut qu'ajouter des lignes ; pour les lire, utiliser le tableau de bord Supabase (clé de service). Les lancements avec des arguments de debug (`-onbStep`, `-demoProfile`…) n'envoient rien.

## À faire avant une mise en ligne

- Déclarer dans App Store Connect (confidentialité) les données d'usage collectées : identifiant de l'appareil et interactions avec l'appli, non liées à l'identité.

- Tenir à jour `SocialProof.rating` (`OnboardingKit.swift` et `OnboardingKit.kt`) : la note moyenne sur l'App Store (4,76 le 28 décembre 2026, affichée « 4,8 »).
- L'onboarding annonce « près de 400 tableaux et artistes en un an » : à vérifier avec le nombre d'œuvres du catalogue.
- Connexion Google : renseigner `GoogleAuth.clientID` (`Artura/Services/GoogleAuth.swift`) avec un identifiant client OAuth de type iOS créé dans Google Cloud Console. Sans lui, le bouton n'apparaît qu'en build Debug.
- Les prix et l'essai gratuit viennent toujours de l'App Store ou de Google Play. Sans réponse, les écrans disent « Prix indisponible », proposent de réessayer ou de continuer gratuitement ; les prix d'exemple n'existent qu'en Debug (`-onbPreviewOffer YES`).
- Vérifier les licences des reproductions (Wikimedia Commons) et celle des illustrations générées.
- Renseigner `AppLinks.appStore` (`Artura/Feed/ArtworkShare.swift`) : le lien ajouté aux partages. L'adresse de support est `support@vikstudios.com`.
- Widget : à tester sur un vrai téléphone (ajout à l'écran d'accueil, changement d'œuvre à minuit).
- Histoires audio : annoncées dans l'offre Pro, pas encore implémentées.

## Crédits

- Police [Figtree](https://fonts.google.com/specimen/Figtree), licence OFL (voir `Artura/Fonts/LICENSE_FONT`).
- Reproductions d'œuvres (`art_*`, `wall_*`) : Wikimedia Commons, œuvres du domaine public.
