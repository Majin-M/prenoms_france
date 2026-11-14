-- Constat : dans chaque groupe (sexe, année, zone), rang numérote les prénoms de 1 à n,
-- sans trou ni doublon, du plus donné au moins donné. À effectif égal, l'ordre est
-- arbitraire (ni alphabétique, ni autre règle connue) : 96 % des lignes partagent leur
-- effectif avec un autre prénom du groupe. Le test vérifie la numérotation et l'ordre
-- des effectifs, jamais l'ordre des ex aequo.
with groupes as (

    select
        sexe,
        annee,
        niveau_geo,
        geo_code,
        count(*)             as nombre_prenoms,
        count(distinct rang) as rangs_distincts,
        min(rang)            as rang_min,
        max(rang)            as rang_max
    from {{ ref('stg_insee__prenoms') }}
    group by sexe, annee, niveau_geo, geo_code

),

inversions as (

    -- Un prénom mieux classé ne peut pas avoir moins de naissances que le suivant.
    select sexe, annee, niveau_geo, geo_code, count(*) as nombre_inversions
    from (
        select
            *,
            lag(nombre_naissances) over (
                partition by sexe, annee, niveau_geo, geo_code
                order by rang
            ) as naissances_rang_precedent
        from {{ ref('stg_insee__prenoms') }}
    )
    where nombre_naissances > naissances_rang_precedent
    group by sexe, annee, niveau_geo, geo_code

)

select g.*, coalesce(i.nombre_inversions, 0) as nombre_inversions
from groupes as g
left join inversions as i using (sexe, annee, niveau_geo, geo_code)
where g.rangs_distincts <> g.nombre_prenoms
   or g.rang_min <> 1
   or g.rang_max <> g.nombre_prenoms
   or i.nombre_inversions > 0
