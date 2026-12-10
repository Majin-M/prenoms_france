# Prénoms en France, 1900-2025

[![Pipeline](https://github.com/Majin-M/prenoms_france/actions/workflows/pipeline.yml/badge.svg)](https://github.com/Majin-M/prenoms_france/actions/workflows/pipeline.yml)

Pipeline de données construit sur le **fichier des prénoms de l'INSEE** (édition juillet 2026, 6,6 millions de lignes) : ingestion traçable, modèle en couches dans DuckDB, 63 tests de qualité avec dbt, puis export JSON lu par le portfolio : [voir la page du projet](https://portfolio-data-lovat.vercel.app/projets/prenoms-de-france/).

**Stack** : Python (ingestion et export), DuckDB (stockage), dbt (transformations et tests), GitHub Actions (intégration continue).

## Architecture

![Architecture du pipeline : source INSEE, couches raw, staging et marts dans DuckDB, exports JSON](docs/img/architecture.png)

### Flux de données

![Flux de données, du fichier Parquet aux fichiers JSON](docs/img/flux_de_donnees.png)

| Couche | Rôle | Objets |
|---|---|---|
| `raw` | Copie fidèle du fichier source, avec la date de chargement et l'empreinte sha256 du fichier | `raw.prenoms` (table, `ingest.py`) |
| `staging` | Nettoyage et typage, sans logique métier | `stg_insee__prenoms` (vue dbt) |
| `marts` | Tables prêtes pour l'analyse et l'export | `mart_prenoms_serie_nationale`, `mart_diversite_prenoms_par_annee`, `mart_cycles_de_vie_prenoms`, `mart_survie_prenoms_apres_le_pic`, `mart_ecart_regions_france` (tables dbt) |
| export | Fichiers JSON pour le portfolio, lignes publiées uniquement | `exports/series/<INITIALE>.json`, `diversite.json`, `cycles_de_vie.json`, `survie_apres_le_pic.json`, `ecart_regions.json`, `metadata.json` |

| Mart | Grain | Contenu |
|---|---|---|
| `mart_prenoms_serie_nationale` | prénom, sexe, année | Naissances de 1900 à 2025, complétées par 0 ; `est_publie` ; part des naissances |
| `mart_diversite_prenoms_par_annee` | année, sexe | Nombre de prénoms, part du top 10, prénoms couvrant la moitié des naissances, nombre effectif (inverse de l'indice de Simpson) |
| `mart_cycles_de_vie_prenoms` | prénom, sexe | Pic de popularité, vitesse d'adoption avant le pic, durées de montée et de déclin, abandon observé ou non |
| `mart_survie_prenoms_apres_le_pic` | groupe de vitesse, années depuis le pic | Courbes de survie de Kaplan-Meier par tercile de vitesse d'adoption |
| `mart_ecart_regions_france` | année | Part des naissances du total France absentes de la somme des régions |

Chaque colonne est décrite dans le [catalogue de données](docs/catalogue_de_donnees.md), les règles de nommage dans les [conventions de nommage](docs/conventions_de_nommage.md), et les définitions, principes statistiques et références dans [méthodes et sources](docs/methodes_et_sources.md). Les sources des deux schémas sont dans `docs/` (draw.io).

## Ce que montrent les données

![Part des naissances portée par les 10 prénoms les plus donnés, 1900-2025](docs/img/part_top_10.png)

**En 1900, près d'un enfant sur deux recevait l'un des 10 prénoms les plus donnés. En 2025, c'est environ un sur dix.** Marie portait à elle seule 20,6 % des naissances de filles en 1900. Chez les garçons, la concentration culmine en 1945 (50 %), puis les deux courbes se rejoignent et baissent ensemble à partir des années 1970.

**Les prénoms mixtes reviennent.** En 2025, 1,55 % des enfants (9 150) portent un prénom plus souvent donné à l'autre sexe cette année-là : sept fois plus qu'en 1982 (0,21 %), presque autant qu'en 1955, au temps des DOMINIQUE (1,69 %). En 2025, CAMILLE est même donné à plus de garçons (915) que de filles (640). CAMILLE passe de 35 % de filles dans les années 1900 à 93 % dans les années 1990, puis 51 % dans les années 2020 ; ANDREA et EDEN deviennent surtout des prénoms de garçon, CHARLIE de fille. MARIE a été donné à 26 755 garçons, surtout au début du siècle, et 90 des 100 prénoms de garçons les plus donnés l'ont été au moins une fois à une fille.

**Un prénom adopté vite est abandonné vite.** Parmi les 5 076 prénoms dont la trajectoire est mesurable, ceux dont la part a monté le plus vite avant leur pic (plus de 19 % par an sur cinq ans) retombent sous 10 % de ce pic au bout de 19 ans en médiane, contre 23 ans pour les plus lents (moins de 9,4 % par an) ; vingt ans après le pic, 45 % des premiers sont encore vivants, contre 60 % des seconds. C'est le résultat de Berger et Le Mens (2009), retrouvé sur l'édition 2026 du fichier et sur une période plus longue que la leur. L'estimation est faite par la méthode de Kaplan-Meier, parce que 3 250 des 5 076 prénoms n'ont pas fini leur cycle : les écarter aurait réduit l'analyse aux prénoms anciens.

**Mais un prénom ne redescend pas comme il est monté.** La montée dure 13 ans en médiane, le déclin 17 : 62 % des prénoms mettent plus de temps à être abandonnés qu'ils n'en ont mis à s'imposer, et la corrélation entre les deux durées est faible (0,18). La vitesse d'adoption raccourcit le déclin, elle ne le reflète pas.

## Exécution

`run.ps1` enchaîne trois étapes et s'arrête à la première en échec :

1. `ingest.py` télécharge le fichier INSEE, vérifie son schéma et remplace la table `raw.prenoms`.
2. `dbt build` crée les modèles `staging` et `marts` et lance les 63 tests. Un test en échec bloque les modèles qui en dépendent.
3. `export.py` écrit les fichiers JSON dans `exports/`, avec le résumé de l'exécution dbt (modèles, durées, tests par statut) dans `metadata.json`.

À chaque push et pull request sur `main`, GitHub Actions ([pipeline.yml](.github/workflows/pipeline.yml)) rejoue tout le pipeline sur Linux avec le vrai fichier INSEE ; un test en échec fait échouer le workflow. Les versions de Python et des dépendances sont figées (`requirements.txt`). Les données ne changent qu'une fois par an, à chaque édition de l'INSEE : le portfolio garde une copie des fichiers JSON.

## Décisions techniques

| Décision | Pourquoi |
|---|---|
| **DuckDB dans un fichier local** | Base analytique en colonnes, sans serveur à installer. Elle lit le Parquet directement et traite les 6,6 millions de lignes en quelques secondes. |
| **`raw` est une copie fidèle, avec `_loaded_at` et `_source_sha256`** | On sait toujours quelle version du fichier a été chargée et quand. Tout nettoyage se fait dans dbt, où il est versionné et testé. |
| **Staging en vue, marts en tables** | Le staging ne fait que renommer et typer : une vue suffit et ne stocke rien. Le mart de la série nationale (6,6 millions de lignes, fonctions de fenêtre) est matérialisé pour ne pas être recalculé à chaque lecture. |
| **Années absentes complétées par 0, avec une colonne `est_publie`** | Un 0 ajouté par le pipeline ne veut pas dire la même chose qu'un 0 observé : il signifie « absent du fichier », c'est-à-dire aucune naissance ou trop peu pour être publiées. La différence est gardée dans la table, pas seulement dans la documentation. |
| **L'export n'envoie que les lignes publiées, découpées par initiale** | 89 % des lignes du mart sont des zéros complétés. L'export ne garde que les 724 645 lignes publiées, réparties en 26 fichiers (7,9 Mo au total), au format `{"STEVEN": {"M": [[1946, 5], ...]}}`. Le site ne charge que l'initiale tapée (sans accent : ÉLODIE est dans `E.json`) et complète lui-même les zéros. |
| **Le projet s'arrête aux fichiers JSON** | Les graphiques sont codés à un seul endroit, le portfolio, avec la même identité visuelle partout. |
| **Parts calculées sur les naissances recensées dans le fichier** | C'est le seul dénominateur disponible dans la source. Les parts sont donc légèrement surestimées (7,8 % des naissances de 2020 manquent), ce que `metadata.json` rappelle au site. La proportion neutralise l'effet du baby-boom, qui fausse les effectifs bruts. |
| **Un test singulier par constat d'exploration** | Chaque particularité découverte (effectifs multiples de 5, grain unique, années continues, pas de ligne de regroupement, Mayotte à partir de 2012…) devient une vérification automatique, relancée à chaque exécution. |
| **Chaque test singulier a été vu en échec** | Un test mal écrit peut passer à tous les coups. Chaque test singulier a été lancé une fois sur des données volontairement faussées (ligne en double, code géographique invalide, année manquante…) ou avec une règle modifiée (`% 5` remplacé par `% 7`), pour vérifier qu'il détecte bien le défaut. |
| **Avertissement, et non échec, sur l'écart régions / France, au seuil de 15 %** | L'écart mesuré par année et par sexe va de 0,7 % à 11,6 %, toujours dans le même sens, ce qui exclut l'arrondi comme cause. Un seuil à 1 % aurait déclenché 226 avertissements sur 252, et un avertissement permanent n'est plus lu. |
| **Variable dbt `derniere_annee`** | Une nouvelle édition de l'INSEE demande de changer une seule ligne. La variable permet aussi de détecter une édition incomplète, à qui il manquerait la dernière année. |
| **Conventions de nommage écrites et appliquées** | `stg_<source>__<entité>`, `mart_<sujet>`, préfixe `nombre_` pour les comptages, colonnes techniques préfixées par `_`. |

## Qualité des données

63 tests dbt, lancés à chaque `dbt build` :

- **47 tests génériques** : `not_null`, `unique` et `accepted_values`, sur les colonnes de chaque modèle.
- **15 tests singuliers bloquants** : grain unique, effectifs multiples de 5, rang ordonné par effectif, années continues depuis 1900, couverture de chaque zone (Mayotte à partir de 2012), cohérence des codes géographiques avec leur niveau, absence de ligne de regroupement des prénoms rares, série nationale complète, conservation des naissances entre staging et mart, somme des parts égale à 1, cohérence des indicateurs de diversité, jalons des cycles de vie dans l'ordre, un seul cycle par prénom, courbe de survie décroissante entre 0 et 1, groupes de vitesse couvrant exactement la population étudiée.
- **1 avertissement** : écart entre la somme des régions et le total France.

Les constats qui justifient chaque test sont détaillés dans [NOTES.md](NOTES.md).

## Limites des données

- **Toutes les naissances ne sont pas dans le fichier.** Pour 2020, le fichier compte 677 665 naissances en France, contre 735 186 selon l'INSEE : 7,8 % des naissances manquent. Les prénoms trop rares ne sont pas diffusés, et aucune ligne ne les regroupe. Une somme de naissances n'est donc pas un nombre total de naissances.
- **Les niveaux géographiques ne s'additionnent pas.** La somme des régions est toujours inférieure au total France, et l'écart grandit avec le temps : environ 1 % dans les années 1900, jusqu'à 11,6 % pour les filles en 2024 (10,3 % tous sexes confondus). Cause probable : un prénom assez fréquent pour être publié au niveau national peut être trop rare dans chaque région pour y figurer. Pour un total national, il faut utiliser le niveau `FRANCE`, jamais une somme de régions ou de départements.
- **Les effectifs sont arrondis à 5.** Toutes les valeurs sont des multiples de 5, la plus petite vaut 5. Les petits effectifs sont donc approximatifs : un 5 ne veut pas dire exactement 5 naissances.
- **Une année sans naissance n'a pas de ligne.** Il n'y a pas de ligne à zéro : LIAM, par exemple, n'apparaît que sur 41 des 126 années. Le mart de la série nationale complète ces années par 0.
- **Une zone s'identifie par deux colonnes.** Le code `11` désigne l'Île-de-France au niveau région, mais l'Aude au niveau département. Il faut toujours joindre sur le niveau et le code ensemble (`niveau_geo` + `geo_code` dans le staging).
- **Mayotte n'est couverte qu'à partir de 2012.** Avant 2012, le fichier porte sur la France hors Mayotte : le périmètre change donc en cours de série. L'effet sur les totaux est faible (0,4 % à 0,7 % des naissances), mais plus visible sur le nombre de prénoms distincts, car Mayotte apporte des prénoms rares ailleurs en France (environ 2 % des prénoms publiés chaque année). Pour Mayotte, une année avant 2012 n'est pas une année sans naissance : elle n'est pas couverte.
- **Avant 1946, l'exhaustivité n'est pas garantie** d'après l'INSEE. Les comparaisons entre avant et après 1946 sont donc à prendre avec prudence.
- **Les indicateurs de diversité sous-estiment la diversité réelle**, puisque les prénoms les plus rares ne sont pas comptés.
- **`rang` départage les ex aequo dans un ordre arbitraire.** Il classe bien les prénoms par effectif, de 1 à n, mais 95,6 % des lignes partagent leur effectif avec un autre prénom de la même année, du même sexe et de la même zone, et l'ordre entre eux n'est ni alphabétique ni expliqué. Au niveau France, la moitié des lignes valent 5 : leur rang ne dit rien. Pour un classement stable, recalculer le rang sur `nombre_naissances`.
- **Des prénoms existent avec et sans tiret** (JEAN-PIERRE et JEANPIERRE, LOU-ANNE et LOUANNE) : 416 cas au niveau France. Certains sont de vraies orthographes, d'autres des erreurs de saisie, et le fichier ne permet pas de les distinguer. Ils ne sont pas regroupés ; la forme minoritaire pèse 0,04 % des naissances.
- **Le codage des accents change en cours de série.** Chaque graphie est comptée à part (KEVIN, KÉVIN, KÈVIN), et la répartition entre graphies varie avec la saisie, pas seulement avec le choix des parents : beaucoup d'accents disparaissent en 1999 (KÉVIN passe de 1 160 à 205), puis reviennent en 2010-2012 (CHLOE passe de 5 à 1 850). En 2010, le nombre de prénoms de filles augmente de 525 en graphies, mais baisse de 96 sans accent. Pour suivre un prénom ou la diversité dans le temps, il faut regrouper les graphies sans accent.
- **Le sexe ne se déduit pas du prénom.** Des naissances portent un prénom surtout donné à l'autre sexe (10 filles prénommées KEVIN, 530 JEAN). 716 prénoms ont un sexe minoritaire sous 1 % : 46 845 naissances, 0,05 % du fichier. Le fichier ne distingue pas un choix des parents d'une erreur de saisie, et rien ne justifie de présumer l'erreur : ces naissances sont gardées et montrées telles quelles.

## Données source

| | |
|---|---|
| Producteur | INSEE, fichier des prénoms |
| Format | Parquet, un seul fichier |
| Période couverte | Naissances de 1900 à 2025 |
| Niveaux géographiques | France entière, région, département |
| Volume | 6 622 949 lignes |

Une ligne donne le nombre de naissances pour un prénom, un sexe, une année et une zone géographique.

## Structure du dépôt

```text
prenoms_france/
├── .github/workflows/
│   └── pipeline.yml           # Intégration continue : pipeline complet à chaque push
├── run.ps1                    # Pipeline complet : ingestion, dbt build, export
├── ingest.py                  # Ingestion : INSEE -> raw.prenoms
├── export.py                  # Export : marts -> exports/*.json
├── NOTES.md                   # Constats d'exploration, interprétations et décisions
├── dbt/
│   ├── dbt_project.yml        # Configuration, dont la variable derniere_annee
│   ├── models/staging/        # stg_insee__prenoms : nettoyage et typage
│   ├── models/marts/          # Série nationale, diversité par année, écart régions / France
│   ├── tests/                 # Tests singuliers, un par constat d'exploration
│   └── macros/
├── exploration/
│   └── explore.py             # Requêtes d'exploration du fichier source
├── docs/                      # Schémas (draw.io et PNG), catalogue de données, conventions de nommage
├── data/                      # Fichier source et base DuckDB (non versionnés)
├── exports/                   # Fichiers JSON pour le portfolio (non versionnés)
├── logs/                      # Journaux d'exécution (non versionnés)
├── LICENSE
└── requirements.txt
```

## Licence

Code sous licence MIT : voir [LICENSE](LICENSE).

## À propos

Marc Steven Mouthoud, data engineer. Portfolio : [portfolio-data-lovat.vercel.app](https://portfolio-data-lovat.vercel.app/).
