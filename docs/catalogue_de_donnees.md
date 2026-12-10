# Catalogue de données

Description des tables produites par le pipeline, de la source aux fichiers exportés. Les volumes correspondent à l'édition 2026 du fichier INSEE (naissances 1900-2025).

## Vue d'ensemble

| Couche | Objet | Type | Grain | Lignes |
|---|---|---|---|---|
| `raw` | `raw.prenoms` | table | prénom, sexe, année, zone | 6 622 949 |
| `staging` | `staging.stg_insee__prenoms` | vue | prénom, sexe, année, zone | 6 622 949 |
| `marts` | `marts.mart_prenoms_serie_nationale` | table | prénom, sexe, année | 6 594 840 |
| `marts` | `marts.mart_diversite_prenoms_par_annee` | table | année, sexe | 252 |
| `marts` | `marts.mart_cycles_de_vie_prenoms` | table | prénom, sexe | 6 437 |
| `marts` | `marts.mart_survie_prenoms_apres_le_pic` | table | groupe de vitesse, années depuis le pic | 251 |
| `marts` | `marts.mart_ecart_regions_france` | table | année | 126 |

![Flux de données, du fichier Parquet aux fichiers JSON](img/flux_de_donnees.png)

## `raw.prenoms`

Copie fidèle du fichier Parquet de l'INSEE, chargée par `ingest.py`. Les colonnes gardent leur nom et leur type d'origine ; deux colonnes techniques sont ajoutées.

| Colonne | Type | Description |
|---|---|---|
| `sexe` | VARCHAR | `1` (garçons) ou `2` (filles) |
| `prenom` | VARCHAR | Prénom en majuscules |
| `periode` | VARCHAR | Année de naissance, en texte |
| `niveau_geographique` | VARCHAR | `FRANCE`, `REG` ou `DEP` |
| `geographie` | VARCHAR | Code de la zone, à lire avec `niveau_geographique` |
| `valeur` | INTEGER | Nombre de naissances, arrondi à un multiple de 5 |
| `rang` | INTEGER | Rang du prénom pour l'année, le sexe et la zone ; ex aequo départagés dans un ordre arbitraire |
| `_loaded_at` | TIMESTAMP WITH TIME ZONE | Date et heure du chargement |
| `_source_sha256` | VARCHAR | Empreinte sha256 du fichier chargé |

## `staging.stg_insee__prenoms`

Nettoyage et typage de `raw.prenoms`, sans filtre ni agrégation : tous les niveaux géographiques sont conservés.

| Colonne | Type | Description | Exemple |
|---|---|---|---|
| `sexe` | VARCHAR | `M` ou `F` | `M` |
| `prenom` | VARCHAR | Prénom en majuscules, accents et apostrophes conservés | `STEVEN` |
| `annee` | INTEGER | Année de naissance | `1992` |
| `nombre_naissances` | INTEGER | Naissances, arrondies à un multiple de 5 (minimum 5) | `2045` |
| `rang` | INTEGER | Rang du prénom pour l'année, le sexe et la zone (1 = le plus donné), de 1 à n sans ex aequo | `43` |
| `niveau_geo` | VARCHAR | `FRANCE`, `REG` ou `DEP` | `FRANCE` |
| `geo_code` | VARCHAR | Code de la zone : `F` pour la France, 2 chiffres pour une région, 2 chiffres, `2A`, `2B` ou `971` à `976` pour un département | `F` |
| `_loaded_at` | TIMESTAMP WITH TIME ZONE | Repris de `raw` | |
| `_source_sha256` | VARCHAR | Repris de `raw` | |

Une zone s'identifie par `niveau_geo` + `geo_code` : `11` désigne l'Île-de-France en `REG` et l'Aude en `DEP`.

**À savoir**

- **`rang` départage les ex aequo dans un ordre arbitraire.** Il numérote les prénoms de 1 à n et suit l'ordre des effectifs (test `assert_rang_ordonne_par_effectif`), mais 95,6 % des lignes partagent leur effectif avec un autre prénom du groupe, et l'ordre entre eux n'est pas alphabétique. Pour un classement stable, utiliser `rank()` sur `nombre_naissances`.
- **Un prénom peut exister avec et sans tiret** (JEAN-PIERRE et JEANPIERRE, LOU-ANNE et LOUANNE), comme avec et sans accent. Chaque orthographe a ses propres lignes.

## `marts.mart_prenoms_serie_nationale`

Série annuelle complète de chaque prénom au niveau France, de 1900 à la dernière année publiée. Les années où le prénom est absent du fichier sont complétées par 0.

- **Grain** : un prénom, un sexe, une année.
- **Source** : `stg_insee__prenoms`, niveau `FRANCE`.
- **Volume** : 52 340 couples (prénom, sexe) × 126 années.

| Colonne | Type | Description | Exemple |
|---|---|---|---|
| `prenom` | VARCHAR | Prénom | `STEVEN` |
| `sexe` | VARCHAR | `M` ou `F` | `M` |
| `annee` | INTEGER | Année de naissance | `1992` |
| `nombre_naissances` | INTEGER | Naissances publiées ; `0` si le prénom est absent du fichier cette année-là | `2045` |
| `rang` | INTEGER | Rang national, ex aequo départagés dans un ordre arbitraire ; vide si le prénom est absent du fichier | `43` |
| `est_publie` | BOOLEAN | Vrai si l'INSEE publie une ligne pour ce prénom, ce sexe et cette année | `true` |
| `part_naissances` | DOUBLE | Part du prénom parmi les naissances recensées dans le fichier, même année et même sexe (entre 0 et 1) | `0.0053` |

**À savoir**

- `nombre_naissances = 0` signifie « absent du fichier » : aucune naissance, ou trop peu pour être publiées. `est_publie` distingue ce 0 complété d'une valeur publiée.
- `part_naissances` est légèrement surestimée, car le dénominateur ne compte que les naissances recensées dans le fichier.
- Avant 2012, le niveau France exclut Mayotte.

## `marts.mart_diversite_prenoms_par_annee`

Indicateurs de diversité des prénoms donnés chaque année, au niveau France.

- **Grain** : une année, un sexe.
- **Source** : `mart_prenoms_serie_nationale`, lignes publiées uniquement.

| Colonne | Type | Description | Exemple (filles, 2025) |
|---|---|---|---|
| `annee` | INTEGER | Année de naissance | `2025` |
| `sexe` | VARCHAR | `M` ou `F` | `F` |
| `nombre_prenoms` | INTEGER | Prénoms distincts publiés | `7482` |
| `nombre_naissances` | INTEGER | Naissances recensées dans le fichier ; dénominateur des parts | `286795` |
| `part_top_10` | DOUBLE | Part des naissances portée par les 10 prénoms les plus donnés | `0.0868` |
| `nombre_prenoms_moitie_naissances` | INTEGER | Nombre minimal de prénoms, du plus au moins donné, pour couvrir la moitié des naissances | `180` |
| `nombre_effectif_prenoms` | DOUBLE | Inverse de l'indice de Simpson (1 / somme des parts au carré) : nombre de prénoms qui, donnés à parts égales, produiraient la même concentration | `427.4` |

**À savoir** : les prénoms trop rares ne sont pas dans le fichier, donc ces indicateurs sous-estiment la diversité réelle. Mayotte entre dans le périmètre en 2012 et apporte environ 2 % des prénoms publiés chaque année.

## `marts.mart_cycles_de_vie_prenoms`

Trajectoire de chaque prénom entré dans le risque : décollage, pic, vitesse d'adoption, abandon. Les définitions reprennent Berger & Le Mens, *How adoption speed affects the abandonment of cultural tastes*, PNAS, 2009.

- **Grain** : un prénom, un sexe.
- **Source** : `mart_prenoms_serie_nationale`.
- **Périmètre** : prénoms ayant atteint au moins 30 naissances une année.

| Colonne | Type | Description | Exemple |
|---|---|---|---|
| `prenom` | VARCHAR | Prénom en majuscules | `SANDRA` |
| `sexe` | VARCHAR | `M` ou `F` | `F` |
| `total_naissances` | INTEGER | Naissances publiées, toutes années confondues | `103915` |
| `annee_entree_risque` | INTEGER | Première année à au moins 30 naissances | `1953` |
| `annee_pic` | INTEGER | Année où la part parmi les naissances du même sexe est maximale | `1973` |
| `part_pic` | DOUBLE | Part atteinte au pic, entre 0 et 1 | `0.0186` |
| `annee_abandon` | INTEGER | Première année après le pic sous 10 % de la part du pic ; `NULL` si le cycle n'est pas terminé | `1998` |
| `est_abandonne` | BOOLEAN | Vrai si l'abandon est observé dans la période couverte | `true` |
| `duree_montee` | INTEGER | Années entre le dernier passage sous 10 % du pic et le pic | `8` |
| `duree_declin` | INTEGER | Années entre le pic et l'abandon ; `NULL` si le cycle n'est pas terminé | `25` |
| `duree_observee` | INTEGER | Recul depuis le pic : jusqu'à l'abandon, ou jusqu'à la dernière année publiée | `25` |
| `vitesse_adoption` | DOUBLE | Croissance annuelle moyenne de la part sur les cinq ans précédant le pic | `0.3945` |
| `est_eligible` | BOOLEAN | Prénom né après 1900 et vitesse calculable : population d'analyse | `true` |

## `marts.mart_survie_prenoms_apres_le_pic`

Courbes de survie de Kaplan-Meier après le pic, par tercile de vitesse d'adoption. Les prénoms dont le cycle n'est pas terminé sont censurés à droite plutôt qu'écartés.

- **Grain** : un groupe de vitesse, un nombre d'années depuis le pic.
- **Source** : `mart_cycles_de_vie_prenoms`, lignes éligibles.

| Colonne | Type | Description | Exemple |
|---|---|---|---|
| `groupe_vitesse` | VARCHAR | Tercile de vitesse : `lent`, `moyen` ou `rapide` | `rapide` |
| `annees_depuis_pic` | INTEGER | Années écoulées depuis le pic | `19` |
| `nombre_prenoms` | INTEGER | Effectif du groupe, constant sur la courbe | `1692` |
| `vitesse_min` | DOUBLE | Vitesse la plus faible du groupe | `0.1911` |
| `vitesse_max` | DOUBLE | Vitesse la plus forte du groupe | `2.2618` |
| `nombre_a_risque` | INTEGER | Prénoms encore suivis à cette échéance | `363` |
| `nombre_abandons` | INTEGER | Prénoms abandonnés exactement à cette échéance | `24` |
| `survie` | DOUBLE | Probabilité d'être encore au-dessus de 10 % du pic | `0.4813` |

## `marts.mart_ecart_regions_france`

Écart annuel entre le total France et la somme des régions, tous sexes confondus. Un prénom publié au niveau national peut être trop rare dans chaque région pour y figurer.

- **Grain** : une année.
- **Source** : `stg_insee__prenoms`, niveaux `FRANCE` et `REG`.

| Colonne | Type | Description | Exemple |
|---|---|---|---|
| `annee` | INTEGER | Année de naissance | `2025` |
| `nombre_naissances_france` | INTEGER | Total des naissances au niveau France | `589485` |
| `nombre_naissances_regions` | INTEGER | Somme des naissances des régions | `528105` |
| `part_ecart` | DOUBLE | Part des naissances France absentes de la somme des régions | `0.1041` |

## Fichiers exportés

Écrits par `export.py` dans `exports/`, pour le portfolio. Seules les lignes publiées sont exportées.

| Fichier | Contenu | Source |
|---|---|---|
| `series/<INITIALE>.json` | `{"STEVEN": {"M": [[1946, 5], [1949, 5], ...]}}` : un fichier par initiale, sans accent et en majuscule (ÉLODIE est dans `E.json`) ; une année absente vaut 0 | `mart_prenoms_serie_nationale` |
| `diversite.json` | Une ligne par année et par sexe, avec toutes les colonnes du mart | `mart_diversite_prenoms_par_annee` |
| `cycles_de_vie.json` | `colonnes` (ordre des valeurs), `prenoms` (une liste par prénom) et `resume` (médianes, corrélations, effectifs) | `mart_cycles_de_vie_prenoms` |
| `survie_apres_le_pic.json` | `groupes` (effectif, bornes du tercile, médiane de survie) et `courbes` (`{"rapide": [[annees, survie, nombre_a_risque], ...]}`) | `mart_survie_prenoms_apres_le_pic` |
| `ecart_regions.json` | Une ligne par année, avec toutes les colonnes du mart | `mart_ecart_regions_france` |
| `metadata.json` | Date de génération, empreinte de la source, années couvertes, nombres de lignes, règles de lecture, résumé de la dernière exécution dbt | Staging et `dbt/target/run_results.json` |
