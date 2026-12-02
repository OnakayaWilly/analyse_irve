CREATE OR REPLACE TABLE `bornes.bornes` AS
SELECT
  id_pdc_itinerance,
  id_station_itinerance,
  COALESCE(NULLIF(TRIM(nom_amenageur), ''), 'Non renseigné') AS nom_amenageur,
  COALESCE(NULLIF(TRIM(nom_operateur), ''), 'Non renseigné') AS nom_operateur,
  COALESCE(NULLIF(TRIM(nom_enseigne), ''), 'Non renseigné') AS nom_enseigne,
  nom_station,
  implantation_station,
  adresse_station,

  -- Reconstitution du code INSEE à 5 chiffres et extraction du département
  LPAD(TRIM(code_insee_commune), 5, '0') AS code_insee_commune,
  CASE 
    WHEN STARTS_WITH(LPAD(TRIM(code_insee_commune), 5, '0'), '97') 
      THEN LEFT(LPAD(TRIM(code_insee_commune), 5, '0'), 3)
    ELSE LEFT(LPAD(TRIM(code_insee_commune), 5, '0'), 2)
  END AS code_departement,

  -- Puissance nettoyée (exclusion des valeurs aberrantes > 1000 kW)
  CASE 
    WHEN puissance_nominale <= 1000 THEN puissance_nominale 
    ELSE NULL 
  END AS puissance_nominale,
  cat_puissance,

  -- Conversion des colonnes texte ('VRAI'/'FAUX') en vrais booléens (BOOL)
  (prise_type_ef = 'VRAI') AS prise_type_ef,
  (prise_type_2 = 'VRAI') AS prise_type_2,
  (prise_type_combo_ccs = 'VRAI') AS prise_type_combo_ccs,
  (prise_type_chademo = 'VRAI') AS prise_type_chademo,
  (prise_type_autre = 'VRAI') AS prise_type_autre,
  (gratuit = 'VRAI') AS gratuit,
  (paiement_cb = 'VRAI') AS paiement_cb,
  (paiement_autre = 'VRAI') AS paiement_autre,
  (reservation = 'VRAI') AS reservation,
  (maj_moins_12_mois = 'VRAI') AS maj_moins_12_mois,

  condition_acces,
  date_mise_en_service,
  date_maj,
  longitude,
  latitude

FROM `bornes.bornes`;
