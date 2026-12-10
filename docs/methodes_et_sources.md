# Méthodes et sources

Ce document dit, pour chaque indicateur produit par le pipeline, d'où vient la définition employée, quel principe statistique est appliqué et ce que le résultat ne permet pas de conclure. Les calculs eux-mêmes sont dans `dbt/models/marts/`, chaque modèle portant en en-tête son objectif, sa source et ses limites.

## Cycles de vie des prénoms

Modèles concernés : `mart_cycles_de_vie_prenoms`, `mart_survie_prenoms_apres_le_pic`.

### Définitions reprises de Berger & Le Mens (2009)

Les quatre définitions ci-dessous sont celles de l'article, appliquées telles quelles. Les auteurs travaillaient déjà sur le fichier des prénoms de l'INSEE, arrêté en 2004 ; elles sont ici rejouées sur l'édition 2026, qui couvre 1900-2025.

| Notion | Définition | Pourquoi ce choix |
|---|---|---|
| Popularité d'un prénom une année | Sa part parmi les naissances du même sexe recensées dans le fichier, et non son effectif | Le nombre annuel de naissances varie du simple au double sur un siècle : un effectif stable peut cacher une part qui s'effondre |
| Sommet (pic) | L'année où cette part est maximale ; à égalité, la première | Repère unique, calculé sur toute la série |
| Vitesse d'adoption | Croissance annuelle moyenne de la part sur les cinq années précédant le sommet : `(part_pic / part_pic-5)^(1/5) − 1` | Mesure la pente de la montée, indépendamment de la hauteur atteinte |
| Abandon | Première année après le sommet où la part retombe sous 10 % de la part du sommet | Définition relative à l'histoire du prénom : le fichier s'arrête en 2025, un abandon définitif ne s'observe pas |
| Entrée dans la population étudiée | Première année à au moins 30 naissances | En dessous, l'arrondi de l'INSEE à un multiple de 5 fait varier la série de façon disproportionnée |

Population d'analyse (colonne `est_eligible`) : prénoms nés après 1900 (aucune naissance publiée en 1900, sinon la montée a commencé avant le fichier) et dont la part cinq ans avant le sommet est connue et non nulle, sans quoi la vitesse n'est pas calculable. Soit 5 076 prénoms sur les 6 437 entrés dans le risque.

### Principes statistiques appliqués

**Estimateur de Kaplan-Meier.** 3 250 des 5 076 prénoms n'ont pas fini leur cycle à la dernière année publiée : un prénom qui culmine en 2020 n'a pas encore eu le temps de retomber. C'est une censure à droite, et elle n'est pas répartie au hasard (2 199 des 2 219 prénoms dont le sommet tombe dans les années 2020, contre 1 sur 50 pour les années 1930). Les écarter revient à ne décrire que les prénoms anciens ; les compter comme survivants fausse dans l'autre sens. L'estimateur de Kaplan-Meier les garde dans la population à risque jusqu'à la dernière année observée, puis les en retire sans les compter comme abandons :

```
S(t) = produit, pour chaque échéance t' ≤ t, de (1 − abandons(t') / à_risque(t'))
```

Il suppose que la censure est non informative, c'est-à-dire que la raison pour laquelle on cesse d'observer un prénom (la fin du fichier) est sans rapport avec sa probabilité d'être abandonné. Hypothèse raisonnable ici, mais à garder à l'esprit : les prénoms récents sont aussi ceux qui montent le plus vite.

**Terciles plutôt que seuils choisis.** Les trois groupes de vitesse découpent la population en trois parts égales, au lieu de seuils fixés à la main qui pourraient être choisis après coup pour servir la conclusion. Les bornes sont recalculées à chaque édition et exportées (`vitesse_min`, `vitesse_max`), pour que les graphiques affichent les seuils réels.

**Médiane plutôt que moyenne.** Les durées sont très dissymétriques et les moyennes seraient tirées par quelques prénoms à très longue traîne. La médiane de survie se lit directement sur la courbe : l'échéance à laquelle elle croise 50 %.

**Corrélation de Pearson.** Le lien entre durée de montée et durée de déclin (0,18) et celui entre vitesse et naissances cumulées (−0,21) sont des corrélations linéaires, calculées sur les logarithmes pour les grandeurs multiplicatives. Une corrélation ne démontre pas de causalité et ne capte qu'une relation linéaire.

**Contrôle de cohorte.** L'écart entre groupes de vitesse a été recalculé dans des fenêtres de sommet à recul d'observation égal (1900-1970, 1970-1990, 1990-2005) : il s'y retrouve à chaque fois. Il ne vient donc pas du seul fait que les prénoms récents montent plus vite et sont moins observés.

### Résultats et ce qu'ils ne disent pas

Médianes de survie après le sommet : 23 ans (montées les plus lentes), 21 ans (moyennes), 19 ans (les plus rapides). Montée médiane 13 ans, déclin médian 17 ans ; 62,3 % des prénoms au cycle terminé déclinent plus lentement qu'ils n'ont monté. Vitesse d'adoption moyenne mesurée : 19,3 % (filles) et 18,5 % (garçons), contre 19,5 % dans l'article — contrôle de fidélité de l'implémentation.

Limites :

- **Lien, pas cause.** Berger et Le Mens attribuent l'effet à la méfiance envers ce qui ressemble à une mode, mais ils l'établissent par une enquête auprès de futurs parents, pas dans les registres de naissances. Le fichier seul ne distingue pas cette explication d'une dynamique d'imitation sans intention.
- **Un seul cycle par prénom.** Le modèle retient le sommet le plus haut. Les prénoms revenus à la mode après leur abandon (GABRIEL, LOUISE) sont décrits par un cycle unique.
- **Seuil de diffusion.** Les prénoms trop rares ne sont pas publiés : la part est calculée sur les naissances recensées dans le fichier, légèrement surestimée, surtout les années récentes.
- **Changement de périmètre en 2012** (Mayotte) et **arrondi à un multiple de 5** depuis l'édition 2026.

## Diversité des prénoms

Modèle concerné : `mart_diversite_prenoms_par_annee`.

**Nombre effectif de prénoms** : inverse de l'indice de Simpson, `1 / Σ parts²`. Il vaut N si N prénoms étaient donnés à parts égales, et chute dès que quelques prénoms concentrent les naissances. Préféré à un simple comptage, insensible à la concentration, et à l'indice de Simpson brut, difficile à lire. Indice introduit par Simpson (1949) pour mesurer la diversité d'une population.

**Nombre de prénoms couvrant la moitié des naissances** : lecture directe de la concentration, sans hypothèse de forme. Tous ces indicateurs sous-estiment la diversité réelle, puisque les prénoms les plus rares ne sont pas publiés.

## Bibliographie

### Références dont les définitions ou les méthodes sont utilisées ici

- Berger, J. & Le Mens, G. (2009). How adoption speed affects the abandonment of cultural tastes. *Proceedings of the National Academy of Sciences*, 106(20). <https://www.pnas.org/doi/10.1073/pnas.0812647106> — définitions de la vitesse d'adoption, de l'abandon et de la population à risque ; résultat reproduit ici.
- Kaplan, E. L. & Meier, P. (1958). Nonparametric estimation from incomplete observations. *Journal of the American Statistical Association*, 53(282), 457-481. — estimateur de survie en présence de censure à droite.
- Simpson, E. H. (1949). Measurement of diversity. *Nature*, 163. — indice de concentration dont le nombre effectif de prénoms est l'inverse.
- INSEE, *Fichier des prénoms*, édition 2026 (naissances 1900-2025). <https://www.insee.fr/fr/statistiques/8595130> — source unique du pipeline, avec sa documentation des règles de diffusion.

### Cadre théorique, non employé dans les calculs actuels

Ces travaux situent la question — les prénoms changent-ils au hasard ? — sans intervenir dans les indicateurs produits à ce jour. Ils cadrent les analyses prévues (diversification, loi de puissance, segmentation géographique).

- Boyd, R. & Richerson, P. J. (1985). *Culture and the Evolutionary Process*. University of Chicago Press. — socle de la théorie de la double hérédité : dérive culturelle, variation guidée, biais de transmission (conformiste, de prestige).
- Hahn, M. W. & Bentley, R. A. (2003). Drift as a mechanism for cultural change: an example from baby names. *Proceedings of the Royal Society B*, 270 (Suppl.). — les prénoms comme trait culturellement neutre ; distribution en loi de puissance.
- Bentley, R. A., Hahn, M. W. & Shennan, S. J. (2004). Random drift and culture change. *Proceedings of the Royal Society B*, 271(1547), 1443-1450. DOI 10.1098/rspb.2004.2746. — modèle neutre de copie aléatoire, pente prédite par le produit N × μ.
- Bentley, R. A., Lipo, C. P., Herzog, H. A. & Hahn, M. W. (2007). Regular rates of popular culture change reflect random copying. *Evolution and Human Behavior*, 28(3), 151-158. — loi de renouvellement d'un « top y » : z ≈ y × √μ, indépendante de la taille de la population.
- Newberry, M. G. & Plotkin, J. B. (2022). Measuring frequency-dependent selection in culture. *Nature Human Behaviour*. — mesure par maximum de vraisemblance d'une sélection dépendante de la fréquence ; met en évidence une sélection négative sur les prénoms, ce que le modèle neutre seul ne prédit pas.
