--Q1. Répartition des PDC par catégorie de puissance et compatibilité par type de prise (CCS, Type 2, E/F, CHAdeMO). Quelle part du parc est limitée à la charge lente/normale ?

WITH stats_puissance as (
SELECT 
  cat_puissance,
  COUNT(DISTINCT id_pdc_itinerance) as nb_pdc,
  COUNT(DISTINCT id_station_itinerance) as nb_stations,
  ROUND(AVG(puissance_nominale), 2) as puissance_moyenne_kw,
  COUNTIF(prise_type_2) as nb_prise_type2,
  COUNTIF(prise_type_ef) as nb_prise_ef,
  COUNTIF(prise_type_combo_ccs) as nb_prise_css,
  COUNTIF(prise_type_chademo) as nb_prise_chademo,
  COUNTIF(prise_type_autre) as nb_prise_autre
FROM bornes.bornes
WHERE cat_puissance != 'Non renseignée'
GROUP BY cat_puissance
)
SELECT 
  cat_puissance,
  nb_pdc,
  nb_stations,
  ROUND(100.0 *  nb_pdc / SUM(nb_pdc) OVER(),2) as pct_parc_total,
  puissance_moyenne_kw,
  ROUND(100 * nb_prise_css / nb_pdc, 1) AS pct_compatibilite_ccs,
  ROUND(100 * nb_prise_type2 / nb_pdc, 1) AS pct_compatibilite_type2,
  ROUND(100 * nb_prise_ef / nb_pdc, 1) AS pct_compatibilite_ef,
  ROUND(100 * nb_prise_chademo / nb_pdc, 1) AS pct_compatibilite_chademo
FROM stats_puissance

-- Q2. Évolution annuelle des mises en service depuis 2018 par catégorie, avec LAG() pour la croissance annuelle : y a-t-il une bascule vers l'ultra-rapide ?
with cte as (
SELECT
  EXTRACT(YEAR FROM date_mise_en_service) as annee,
  cat_puissance,
  COUNT(DISTINCT id_pdc_itinerance) as nb_pdc
FROM bornes.bornes
WHERE date_mise_en_service IS NOT NULL AND EXTRACT(YEAR FROM date_mise_en_service) >= 2018
GROUP BY annee, cat_puissance
)
SELECT
  *,
  LAG(nb_pdc) OVER(PARTITION BY cat_puissance ORDER BY annee) as nb_pdc_annee_precedente
FROM cte
ORDER BY annee


--Q3 Taux de stations en accès libre acceptant la carte bancaire, par implantation × catégorie de puissance.

SELECT 
  implantation_station,
  cat_puissance,
  COUNT(DISTINCT id_station_itinerance) as nb_stations,
  COUNT(DISTINCT IF(paiement_cb=TRUE,id_station_itinerance, NULL))  as nb_stations_cb,
  ROUND(100.0 * COUNT(DISTINCT IF(paiement_cb=TRUE,id_station_itinerance, NULL)) 
      / COUNT(DISTINCT id_station_itinerance),
        2) as pct_stations_cb,
  COUNT(*) as nb_pdc_total,
  COUNTIF(paiement_cb = TRUE) as nb_pdc_cb,
    ROUND(
    100.0 * COUNTIF(paiement_cb = TRUE) / COUNT(*), 
    2
  ) AS pct_pdc_cb
FROM bornes.bornes
WHERE condition_acces = 'Accès libre' AND cat_puissance != 'Non renseignée'
GROUP BY 1,2

-- Q4  Entonnoir de qualité : parc brut → accès libre → implantations publiques (voirie, parking public, station dédiée) → mise à jour < 12 mois.
with cte_1 as (
SELECT * 
FROM bornes.bornes
WHERE condition_acces = 'Accès libre'
), cte_2 as (
SELECT  *
FROM cte_1
WHERE implantation_station IN ('Voirie','Parking public','Station dédiée à la recharge rapide')
), cte_3 as (
  SELECT * FROM cte_2 WHERE maj_moins_12_mois = TRUE
)
SELECT '1. Parc brut' as etape,COUNT(*) as nb_pdc FROM bornes.bornes
UNION ALL 
SELECT '2. Parc accès libre' as etape, COUNT(*) as nb_pdc FROM cte_1 
UNION ALL 
SELECT '3. Parc accès libre / station ' as etape, COUNT(*) as nb_pdc FROM cte_2
UNION ALL 
SELECT 'Parc accès libre / station/maj_moins_12_mois' as etape,COUNT(*) as nb_pdc FROM cte_3



-- Q5 Classement des départements : nombre de PDC, part rapide / ultra-rapide, taille moyenne des hubs, et retard sur l'ultra-rapide
with stats_departement as (
SELECT
  CASE WHEN LEFT(code_insee_commune,2) = '97' THEN LEFT(code_insee_commune, 3)
        ELSE LEFT(code_insee_commune,2)
  END as departement,
  COUNT(DISTINCT id_pdc_itinerance) as nb_pdc,
  ROUND(100.0 * COUNTIF(cat_puissance = 'Ultra-rapide') / COUNT(DISTINCT id_pdc_itinerance),3) pct_ultra,
  ROUND(100.0 * COUNTIF(cat_puissance IN ('Rapide', 'Ultra-rapide')) / COUNT(DISTINCT id_pdc_itinerance),3) as pct_rapide_et_ultra,
  ROUND(COUNT(DISTINCT id_pdc_itinerance) / COUNT(DISTINCT id_station_itinerance),2)  as ratio_pdc_station
FROM bornes.bornes
WHERE code_insee_commune != 'Non r'
GROUP BY departement
)
SELECT
  *,
  DENSE_RANK() OVER(ORDER BY nb_pdc DESC) as rk_pdc,
  DENSE_RANK() OVER(ORDER BY pct_rapide_et_ultra ASC ) as rk_retard_ultra
FROM stats_departement
ORDER BY rk_retard_ultra ASC


-- Q6  Détection de « zones blanches » : stations en accès libre équipées uniquement en lente/normale et situées à plus de 15 km de toute borne ultra-rapide (cibles de rétrofit), via ST_GEOGPOINT / ST_DISTANCE.
WITH stations_candidates AS (
  SELECT
    id_station_itinerance,
    ANY_VALUE(nom_station) AS nom_station,
    ANY_VALUE(code_insee_commune) AS code_insee_commune,
    COUNT(DISTINCT id_pdc_itinerance) AS nb_pdc,
    ST_GEOGPOINT(AVG(longitude), AVG(latitude)) AS point_geo
  FROM `bornes.bornes`
  WHERE condition_acces = 'Accès libre'
    AND longitude BETWEEN -180 AND 180
    AND latitude BETWEEN -90 AND 90
  GROUP BY id_station_itinerance
  HAVING COUNTIF(cat_puissance IN ('Lente', 'Normale')) > 0
     AND COUNTIF(cat_puissance IN ('Rapide', 'Ultra-rapide')) = 0
),

stations_ultra AS (
  SELECT
    id_station_itinerance,
    ST_GEOGPOINT(AVG(longitude), AVG(latitude)) AS point_geo
  FROM `bornes.bornes`
  WHERE longitude BETWEEN -180 AND 180
    AND latitude BETWEEN -90 AND 90
  GROUP BY id_station_itinerance
  HAVING COUNTIF(cat_puissance = 'Ultra-rapide') > 0
)

SELECT
  c.id_station_itinerance,
  c.nom_station,
  c.code_insee_commune,
  c.nb_pdc,
  ANY_VALUE(c.point_geo) as point_geo,
  ROUND(MIN(ST_DISTANCE(c.point_geo, u.point_geo)) / 1000, 2) AS dist_ultra_la_plus_proche_km
FROM stations_candidates c
CROSS JOIN stations_ultra u
GROUP BY
  c.id_station_itinerance,
  c.nom_station,
  c.code_insee_commune,
  c.nb_pdc
HAVING dist_ultra_la_plus_proche_km > 15
ORDER BY c.nb_pdc DESC;


-- Q7. Top 15 opérateurs en volume de PDC vs puissance cumulée, avec taux de données obsolètes (cibles potentielles de rachat), via QUALIFY
SELECT
  nom_operateur,
  COUNT(DISTINCT id_pdc_itinerance) as nb_pdc,
  COUNT(DISTINCT id_station_itinerance) as nb_stations,
  ROUND(SUM(puissance_nominale),0) as puissance_totale_kw,
  ROUND(AVG(puissance_nominale), 1) as puissance_moyenne_kw,
  ROUND(100.0 * COUNTIF(maj_moins_12_mois = FALSE) / COUNT(*),2) as pct_obsolete,
  RANK() OVER(ORDER BY COUNT(DISTINCT id_pdc_itinerance) DESC) as rang_volume,
  RANK() OVER(ORDER BY SUM(puissance_nominale) DESC) as rang_puissance
FROM bornes.bornes
WHERE nom_operateur != 'Inconnu' AND puissance_nominale IS NOT NULL
GROUP BY nom_operateur
QUALIFY rang_volume <= 15 OR rang_puissance <= 15
ORDER BY rang_volume ASC;
