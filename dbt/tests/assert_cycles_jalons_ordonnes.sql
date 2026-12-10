-- Les jalons d'un cycle de vie se suivent dans l'ordre : le prénom entre dans
-- le risque, culmine, puis est abandonné. Un abandon avant le pic ou une durée
-- négative signalerait une erreur de fenêtrage.
-- La vitesse d'adoption est un taux de croissance annuel : elle ne peut pas
-- descendre sous -100 %, et le pic ne peut pas être une baisse (vitesse < 0).
select
    prenom,
    sexe,
    annee_entree_risque,
    annee_pic,
    annee_abandon,
    duree_montee,
    duree_declin,
    duree_observee,
    vitesse_adoption
from {{ ref('mart_cycles_de_vie_prenoms') }}
where annee_pic not between 1900 and {{ var('derniere_annee') }}
   or annee_entree_risque not between 1900 and {{ var('derniere_annee') }}
   or (annee_abandon is not null and annee_abandon <= annee_pic)
   or (annee_abandon is not null and annee_abandon > {{ var('derniere_annee') }})
   or duree_observee < 0
   or coalesce(duree_montee, 1) <= 0
   or coalesce(duree_declin, 1) <= 0
   or (est_abandonne and duree_declin is distinct from duree_observee)
   or vitesse_adoption <= -1
