-- Une courbe de Kaplan-Meier est une probabilité : elle part de 1, reste entre
-- 0 et 1 et ne remonte jamais. La population à risque, elle, ne peut que
-- diminuer quand les années passent.
with courbe as (

    select
        *,
        lag(survie)           over (partition by groupe_vitesse order by annees_depuis_pic) as survie_precedente,
        lag(nombre_a_risque)  over (partition by groupe_vitesse order by annees_depuis_pic) as a_risque_precedent,
        first_value(survie)   over (partition by groupe_vitesse order by annees_depuis_pic) as survie_initiale
    from {{ ref('mart_survie_prenoms_apres_le_pic') }}

)

select *
from courbe
where survie not between 0 and 1
   or survie > coalesce(survie_precedente, 1) + 1e-9
   or nombre_a_risque > coalesce(a_risque_precedent, nombre_a_risque)
   or nombre_abandons > nombre_a_risque
   or (annees_depuis_pic = 0 and abs(survie_initiale - 1) > 1e-9)
