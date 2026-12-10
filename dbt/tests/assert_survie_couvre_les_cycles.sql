-- Les trois groupes de vitesse se partagent exactement la population éligible :
-- aucun prénom perdu, aucun compté deux fois. Et chaque groupe porte à peu
-- près un tiers des prénoms, puisque les bornes sont des terciles.
with eligibles as (

    select count(*) as nombre_eligibles
    from {{ ref('mart_cycles_de_vie_prenoms') }}
    where est_eligible and vitesse_adoption is not null

),

tailles as (

    -- nombre_prenoms est constant au sein d'un groupe : une taille par groupe
    select distinct groupe_vitesse, nombre_prenoms
    from {{ ref('mart_survie_prenoms_apres_le_pic') }}

),

repartition as (

    select
        count(*)                                        as nombre_groupes,
        sum(nombre_prenoms)                             as nombre_classes,
        min(nombre_prenoms)                             as plus_petit_groupe,
        max(nombre_prenoms)                             as plus_grand_groupe
    from tailles

)

select *
from repartition
cross join eligibles
where nombre_groupes <> 3
   or nombre_classes <> nombre_eligibles
   or plus_grand_groupe - plus_petit_groupe > 0.02 * nombre_eligibles
