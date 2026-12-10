/*
=============================================================================
Modèle : mart_survie_prenoms_apres_le_pic
=============================================================================
Objectif :
    Répondre à « un prénom adopté vite est-il abandonné vite ? » sans jeter
    les prénoms dont le cycle n'est pas terminé.

    Les prénoms sont rangés en trois groupes de vitesse d'adoption (terciles :
    lent, moyen, rapide), puis on estime pour chaque groupe la courbe de
    survie de Kaplan-Meier : la probabilité qu'un prénom soit encore au-dessus
    de 10 % de son pic, n ans après ce pic.

    Kaplan-Meier est nécessaire parce que la majorité des prénoms sont
    censurés à droite : un prénom qui a culminé en 2020 n'a pas eu le temps
    d'être abandonné. Le jeter biaiserait l'analyse vers les prénoms anciens ;
    le compter comme survivant éternel la biaiserait dans l'autre sens. La
    méthode le garde dans la population à risque jusqu'à la dernière année où
    on l'observe, puis l'en retire sans le compter comme abandon.

    Lecture d'une ligne : « parmi les prénoms à montée rapide, il reste une
    probabilité survie d'être encore vivant annees_depuis_pic années après le
    pic ».
Source :
    mart_cycles_de_vie_prenoms, population éligible seulement.
Grain :
    Une ligne = un groupe de vitesse, un nombre d'années depuis le pic.
Attention :
    Les bornes des terciles sont recalculées à chaque édition du fichier :
    elles sont reportées dans vitesse_min et vitesse_max pour que les
    graphiques affichent les seuils réels et non des seuils supposés.
    La censure n'est pas indépendante de l'année du pic : les prénoms récents
    sont à la fois plus rapides et moins observés. La comparaison des groupes
    reste valable à fenêtre de pic constante (vérifié de 1900-1970 à
    1990-2005), mais les médianes publiées ici portent sur toute la période.
=============================================================================
*/

with eligibles as (

    select *
    from {{ ref('mart_cycles_de_vie_prenoms') }}
    where est_eligible
      and vitesse_adoption is not null

),

bornes as (

    select
        quantile_cont(vitesse_adoption, 1.0 / 3) as borne_lent,
        quantile_cont(vitesse_adoption, 2.0 / 3) as borne_rapide
    from eligibles

),

classes as (

    select
        case
            when e.vitesse_adoption <= b.borne_lent   then 'lent'
            when e.vitesse_adoption <= b.borne_rapide then 'moyen'
            else 'rapide'
        end                 as groupe_vitesse,
        e.vitesse_adoption,
        e.duree_observee,
        e.est_abandonne
    from eligibles as e
    cross join bornes as b

),

groupes as (

    select
        groupe_vitesse,
        cast(count(*) as integer)                               as nombre_prenoms,
        min(vitesse_adoption)                                   as vitesse_min,
        max(vitesse_adoption)                                   as vitesse_max,
        max(duree_observee)                                     as duree_max
    from classes
    group by groupe_vitesse

),

-- Une ligne par groupe et par année écoulée depuis le pic, même sans événement
grille as (

    select
        g.groupe_vitesse,
        g.nombre_prenoms,
        g.vitesse_min,
        g.vitesse_max,
        cast(unnest(range(0, g.duree_max + 1)) as integer) as annees_depuis_pic
    from groupes as g

),

etapes as (

    select
        gr.groupe_vitesse,
        gr.nombre_prenoms,
        gr.vitesse_min,
        gr.vitesse_max,
        gr.annees_depuis_pic,
        -- encore suivis à cette échéance : abandon ou observation plus tardive
        cast(count(c.duree_observee) as integer)                        as nombre_a_risque,
        cast(count(*) filter (
            where c.est_abandonne and c.duree_observee = gr.annees_depuis_pic
        ) as integer)                                                   as nombre_abandons
    from grille as gr
    left join classes as c
        on  c.groupe_vitesse = gr.groupe_vitesse
        and c.duree_observee >= gr.annees_depuis_pic
    group by all

)

select
    groupe_vitesse,
    annees_depuis_pic,
    nombre_prenoms,
    vitesse_min,
    vitesse_max,
    nombre_a_risque,
    nombre_abandons,
    -- Kaplan-Meier : produit des (1 - abandons / à risque) jusqu'à cette échéance
    product(
        case
            when nombre_a_risque > 0
            then 1 - nombre_abandons * 1.0 / nombre_a_risque
            else 1
        end
    ) over (
        partition by groupe_vitesse
        order by annees_depuis_pic
        rows between unbounded preceding and current row
    )                                                               as survie
from etapes
