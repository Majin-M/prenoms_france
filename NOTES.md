# Notes d'exploration

Constats tirés de [exploration/explore.py](exploration/explore.py) sur le fichier `prenoms-2025.parquet` (édition juillet 2026), complétés par des requêtes sur les modèles dbt pour l'écart régions / France et Mayotte.

## Constats

- 6 622 949 lignes : FRANCE 724 645, REG 1 928 764, DEP 3 969 540.
- 126 années distinctes (1900-2025), vérifiées avec `count(DISTINCT periode)`. Le 117 donné par `SUMMARIZE` est une estimation (`approx_unique`), pas un vrai trou.
- Aucune valeur nulle, aucun doublon sur (`prenom`, `sexe`, `periode`, `niveau_geographique`, `geographie`).
- Effectifs tous multiples de 5, minimum 5.
- Colonnes en minuscules dans le Parquet, en majuscules dans la documentation INSEE. `ingest.py` compare les noms en minuscules et accepte donc les deux.
- **Une année absente n'a pas de ligne, pas de 0.** STEVEN a 78 lignes au niveau FRANCE ; il manque par exemple 1947 et 1948.
- **Pas de ligne qui regroupe les prénoms rares** (aucun prénom en `_`) : ils sont absents du fichier.
- **2020 : 677 665 naissances dans le fichier, contre 735 186 selon l'INSEE (France).** Il manque 57 521 naissances, soit 7,8 %, environ une sur treize.
- **La somme des régions est toujours inférieure au total France**, par année et par sexe, sur les 252 couples (année, sexe). L'écart moyen passe de 1,1 % dans les années 1900 à 2,5 % dans les années 1970, 6,1 % dans les années 2000 et 10,0 % dans les années 2020, avec un maximum de 11,6 % (filles, 2024). Surveillé par le test `assert_regions_coherentes_avec_france` (avertissement au-delà de 15 %).
- **Une zone = `niveau_geographique` + `geographie`.** `11` désigne l'Île-de-France au niveau REG et l'Aude au niveau DEP ; `01` désigne la Guadeloupe ou l'Ain.
- **Le périmètre change en 2012 : Mayotte entre dans le fichier.** D'après la page INSEE, les données d'avant 2012 couvrent la France hors Mayotte. Mayotte (`DEP 976`, `REG 06`) n'a de lignes qu'à partir de 2012 ; ce sont les deux seules zones dont la série ne commence pas en 1900. Ses naissances pèsent peu dans le total France (0,37 % en 2012, 0,68 % en 2025), mais elle apporte des prénoms rares ailleurs : chaque année, 110 à 170 prénoms par sexe publiés au niveau France n'apparaissent, au niveau départemental, qu'à Mayotte (1,4 % à 2,2 % de `nombre_prenoms`). En 2012, `nombre_prenoms` augmente de 295 (filles) et 222 (garçons), une hausse qui se fond dans la tendance (+525 et +414 en 2010). Ce décompte est approximatif : un prénom peut avoir quelques naissances ailleurs, sous le seuil de diffusion. Surveillé par le test `assert_couverture_zones`.
- Prénoms avec apostrophe (92 prénoms distincts, dont `A'LIA`, le premier par ordre alphabétique) et caractères non français (`ÜMMÜ`). Les requêtes doivent être paramétrées, jamais construites par concaténation.
- **`rang` classe les prénoms, mais départage les ex aequo dans un ordre arbitraire.** Dans chacun des 29 792 groupes (sexe, année, zone), il numérote les prénoms de 1 à n, sans trou ni doublon, et ne contredit jamais l'ordre des effectifs. Mais 95,6 % des lignes partagent leur effectif avec un autre prénom du groupe, et l'ordre de ces ex aequo n'est pas alphabétique : 50 % des paires consécutives seulement le sont, autant qu'au hasard (en 2025, filles, à 5 naissances : ROQAYA 3 366, SHAILY 3 367, NIDA 3 368, ALÉSIA 3 369). Au niveau France, 51,5 % des lignes valent 5 : leur rang ne dit rien. Surveillé par le test `assert_rang_ordonne_par_effectif`.
- **Des prénoms existent avec et sans tiret.** 416 formes (sans accent ni tiret) ont au moins une orthographe avec tiret et une sans, au niveau France. Certaines sont de vraies orthographes, parfois la plus donnée : LOU-ANNE (7 655 naissances) et LOUANNE (5 010), ANNE-LISE et ANNELISE, ABDEL-KADER et ABDELKADER ; l'orthographe avec tiret domine dans 100 de ces formes. D'autres ressemblent à des erreurs de saisie : JEANPIERRE (30, contre 215 420 JEAN-PIERRE), ANNEMARIE (185), LI-NA (25, contre 74 705 LINA). La forme minoritaire de chaque prénom pèse 31 305 naissances, 0,04 % des naissances au niveau France. Quatre prénoms contiennent une espace (`M HAMED`, `N DEYE`, `M BAREK`, `M BARKA`).

## Décisions de modélisation

| Sujet | Décision | Statut |
|---|---|---|
| Années sans ligne | Compléter par 0 dans le mart `mart_prenoms_serie_nationale` (colonne `est_publie` pour distinguer un 0 complété d'une ligne publiée) | Décidé |
| Clé d'une zone | Toujours joindre sur `niveau_geographique` + `geographie` (`niveau_geo` + `geo_code` dans le staging) | Décidé |
| Rang | Garder `rang` tel que publié, sans le recalculer. Ne s'en servir que pour un classement par effectif, jamais pour départager des ex aequo ; pour un rang stable, utiliser `rank()` sur `nombre_naissances` | Décidé |
| Prénoms avec et sans tiret | Ne pas les regrouper : le fichier ne distingue pas une vraie orthographe (LOU-ANNE / LOUANNE) d'une erreur de saisie (JEANPIERRE). Le portfolio regroupe seulement les orthographes qui ne diffèrent que par les accents | Décidé |
| Part de naissances | Colonne `part_naissances` du mart : `nombre_naissances` / total du fichier pour la même année et le même sexe. Affichée avec la mention « part parmi les naissances recensées dans le fichier des prénoms ». Légèrement surestimée, surtout les années récentes | Décidé |
| Export vers le portfolio | Le mart reste complet (89 % de zéros complétés) pour l'analyse en SQL ; l'export n'envoie que les lignes `est_publie`, le portfolio complète les années manquantes par 0 | Décidé |
| Mayotte avant 2012 | Ne jamais compléter par 0 une série de Mayotte avant 2012 : ces années ne sont pas couvertes, ce n'est pas une absence de naissances. Les graphiques de diversité et de totaux signalent le changement de périmètre en 2012 | Décidé |

## Interprétations

- **Écart régions / France : les prénoms trop rares au niveau régional ne sont pas publiés.** Un prénom assez fréquent en France pour être diffusé peut être sous le seuil dans chaque région : il compte alors pour la France et pour aucune région. L'arrondi à 5 ne suffit pas à l'expliquer, car il ferait varier l'écart dans les deux sens, alors qu'il va toujours dans le même sens. L'écart grandit avec la diversité des prénoms. Explication fortement appuyée, mais non prouvée directement : les données sous le seuil ne sont pas accessibles.
- **Les indicateurs de diversité sous-estiment la variété réelle des prénoms**, puisque les prénoms les plus rares ne sont pas comptés. Le sens de l'écart est certain, son ampleur inconnue.

## Hypothèses à vérifier

- **La part des naissances absentes augmente avec le temps.** Les parents choisissent des prénoms de plus en plus variés depuis les années 1970, donc davantage d'enfants portent un prénom trop rare pour figurer dans le fichier. Pour le vérifier, il faut refaire le calcul de 2020 sur 1950, 1980 et 2000, avec les totaux de naissances publiés par l'INSEE.

## Pistes d'amélioration

- Ajouter les naissances annuelles de l'INSEE comme seconde source, pour calculer les parts sur le vrai nombre de naissances.
