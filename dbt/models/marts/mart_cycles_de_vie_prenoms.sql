/*
=============================================================================
Modèle : mart_cycles_de_vie_prenoms
=============================================================================
Objectif :
    Décrire la trajectoire complète de chaque prénom : quand il décolle, quand
    il culmine, à quelle vitesse il a monté, et quand il est abandonné. Permet
    de tester l'hypothèse de Berger & Le Mens (2009) : un prénom adopté vite
    serait abandonné vite.

    Les définitions reprennent celles de l'article, appliquées au fichier
    français (les auteurs travaillaient déjà sur les données INSEE 1900-2004) :
      - part : part du prénom parmi les naissances du fichier, même sexe,
        même année. On raisonne en part et non en effectif, parce que le
        nombre de naissances varie beaucoup d'une année à l'autre.
      - pic : année où la part est maximale ; en cas d'égalité, la première.
      - vitesse d'adoption : (part_pic / part cinq ans plus tôt)^(1/5) - 1,
        soit le taux de croissance annuel moyen de la part sur les cinq
        années qui précèdent le pic.
      - abandon : première année après le pic où la part retombe sous 10 %
        de la part du pic.
      - entrée dans le risque : première année à au moins 30 naissances,
        seuil au-dessus duquel un prénom est vraiment en circulation.
Source :
    mart_prenoms_serie_nationale (niveau France, années complétées par 0).
Grain :
    Une ligne = un prénom, un sexe. Seuls les prénoms entrés dans le risque
    (au moins 30 naissances une année) sont retenus.
Attention :
    - Censure à droite : un prénom dont la part est encore au-dessus du seuil
      la dernière année publiée n'est pas abandonné, il est seulement
      inachevé. duree_declin vaut alors NULL et est_abandonne vaut faux ;
      duree_observee donne le recul dont on dispose. Comparer des moyennes de
      duree_declin sans tenir compte de la censure surestime les prénoms
      anciens : c'est le rôle de mart_survie_prenoms_apres_le_pic.
    - est_eligible isole la population d'analyse de l'article : prénoms nés
      après 1900 (aucune naissance publiée en 1900, sinon la montée est déjà
      commencée quand le fichier débute) et dont la part cinq ans avant le pic
      est connue et non nulle, faute de quoi la vitesse n'est pas calculable.
    - Un prénom qui revient à la mode après son abandon (Gabriel, Louise)
      garde ici un seul pic, le plus haut : le modèle décrit un cycle, pas
      plusieurs.
=============================================================================
*/

with serie as (

    select prenom, sexe, annee, nombre_naissances, part_naissances
    from {{ ref('mart_prenoms_serie_nationale') }}

),

-- Pic de popularité et jalons calculés sur la série entière
reperes as (

    select
        prenom,
        sexe,
        cast(sum(nombre_naissances) as integer)                         as total_naissances,
        max(part_naissances)                                            as part_pic,
        min(annee) filter (where part_naissances = part_maximale)       as annee_pic,
        min(annee) filter (where nombre_naissances >= 30)               as annee_entree_risque,
        max(nombre_naissances) filter (where annee = 1900)              as naissances_1900
    from (
        select *, max(part_naissances) over (partition by prenom, sexe) as part_maximale
        from serie
    )
    group by prenom, sexe

),

-- Passages du seuil des 10 % du pic, de part et d'autre de celui-ci
seuils as (

    select
        r.prenom,
        r.sexe,
        r.total_naissances,
        r.part_pic,
        r.annee_pic,
        r.annee_entree_risque,
        r.naissances_1900,
        -- dernière année sous le seuil avant le pic : la montée commence juste après
        max(s.annee) filter (
            where s.annee < r.annee_pic and s.part_naissances < 0.10 * r.part_pic
        )                                                               as annee_avant_montee,
        -- première année sous le seuil après le pic : l'abandon
        min(s.annee) filter (
            where s.annee > r.annee_pic and s.part_naissances < 0.10 * r.part_pic
        )                                                               as annee_abandon,
        max(s.part_naissances) filter (where s.annee = r.annee_pic - 5) as part_cinq_ans_avant
    from reperes as r
    join serie as s
        on  s.prenom = r.prenom
        and s.sexe   = r.sexe
    where r.annee_entree_risque is not null
    group by all

)

select
    prenom,
    sexe,
    total_naissances,
    annee_entree_risque,
    annee_pic,
    part_pic,
    annee_abandon,
    annee_abandon is not null                                   as est_abandonne,
    cast(annee_pic - annee_avant_montee as integer)             as duree_montee,
    cast(annee_abandon - annee_pic as integer)                  as duree_declin,
    -- Durée suivie depuis le pic : jusqu'à l'abandon, ou jusqu'à la dernière
    -- année publiée pour les prénoms dont le cycle n'est pas terminé.
    cast(coalesce(annee_abandon, {{ var('derniere_annee') }}) - annee_pic as integer)
                                                                as duree_observee,
    case
        when part_cinq_ans_avant > 0
        then pow(part_pic / part_cinq_ans_avant, 1.0 / 5) - 1
    end                                                         as vitesse_adoption,
    (naissances_1900 = 0 and part_cinq_ans_avant > 0)           as est_eligible
from seuils
