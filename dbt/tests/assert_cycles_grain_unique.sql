-- Constat : un seul cycle de vie par prénom et par sexe.
-- Un doublon viendrait d'une égalité de part au pic mal départagée.
select prenom, sexe, count(*) as lignes
from {{ ref('mart_cycles_de_vie_prenoms') }}
group by prenom, sexe
having count(*) > 1
