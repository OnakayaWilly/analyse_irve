# Analyse du parc IRVE en France — Où investir dans la recharge électrique ?

Projet d'analyse de données de bout en bout (nettoyage → SQL → dashboard) sur les **175 000 points de charge** des infrastructures de recharge pour véhicules électriques (IRVE) en France, avec une problématique d'investissement concrète.

## Contexte et problématique métier

**Problématique :** *Où et sur quels segments (puissance, type d'implantation, paiement) faut-il prioriser les prochains déploiements ou rachats de stations IRVE en France, pour capter la demande tout en comblant les déficits d'équipement et de qualité de service des opérateurs en place ?*

Quatre axes d'analyse :
1. **Offre et puissance** : `cat_puissance`, `puissance_nominale`, types de prises (CCS, Type 2…)
2. **Accessibilité et expérience utilisateur** : `paiement_cb`, `condition_acces`, `implantation_station`
3. **Couverture territoriale et géospatial** : `code_insee_commune`, `latitude`, `longitude`
4. **Concurrence et fiabilité** : `nom_operateur`, `maj_moins_12_mois`, `date_mise_en_service`

## Stack technique

| Étape | Outil |
|---|---|
| Nettoyage / préparation | Excel |
| Stockage et requêtes | Google BigQuery (SQL standard) |
| Visualisation | Data Studio (ex-Looker Studio) |
| Source |  Lien : [Base nationale des IRVE (schéma statique)](https://www.data.gouv.fr/datasets/base-nationale-des-points-de-recharge-pour-vehicules-electriques-en-france-irve) |

**Notions SQL mobilisées :** CTE, `GROUP BY`, `CASE WHEN`, `COUNTIF`, fonctions de fenêtrage (`LAG`, `RANK`, `DENSE_RANK`, `SUM() OVER()`), `QUALIFY`, fonctions géospatiales BigQuery (`ST_GEOGPOINT`, `ST_DISTANCE`), manipulation de chaînes (`LPAD`, `LEFT`), conversion de types.

## Structure du dépôt

```
analyse_irve/
├── sql_bornes/
│   ├── create_table.sql      # Création de bornes.bornes_clean
│   └── analyses_bornes.sql   # Requêtes Q1 à Q7
├── dashboard_pages/
│   ├── dashboard_page1.png
│   ├── dashboard_page2.png
│   └── dashboard_page3.png
└── README.md
```



##  Préparation des données

### 1. Nettoyage Excel 
À partir du fichier source (schéma IRVE statique, ~40 colonnes), j'ai conservé uniquement les 27 colonnes utiles à l'analyse :

```
id_pdc_itinerance, nom_amenageur, nom_operateur, nom_enseigne, id_station_itinerance,
nom_station, implantation_station, adresse_station, code_insee_commune, nbre_pdc,
puissance_nominale, cat_puissance, prise_type_ef, prise_type_2, prise_type_combo_ccs,
prise_type_chademo, prise_type_autre, gratuit, paiement_cb, paiement_autre,
condition_acces, reservation, date_mise_en_service, date_maj, maj_moins_12_mois,
longitude, latitude
```

Documentation du schéma : https://schema.data.gouv.fr/etalab/schema-irve-statique/2.3.1/documentation.html

Colonnes calculées :

- `cat_puissance` : Lente (< 7,4 kW) / Normale (7,4 ≤ x ≤ 22 kW) / Rapide (22 < x < 150 kW) / Ultra-rapide (≥ 150 kW)
- `maj_moins_12_mois` : indicateur de fraîcheur des données (`date_maj` < 12 mois)
- `longitude` / `latitude` : extraites de `coordonneesXY`


### 2. Nettoyage BigQuery (`bornes.bornes_clean`)

Le script complet est dans [`sql_bornes`](sql_bornes). Il corrige :


- **Codes INSEE** importés en entier (`6161` → `'06161'`) via `LPAD`, et extraction du **département** (gestion des DROM `97x`)
- **Booléens** texte français `'VRAI'/'FAUX'` → vrais `BOOL`
- **Valeurs vides** d'aménageur / opérateur / enseigne → `'Non renseigné'`
- **Valeurs aberrantes** de puissance (> 1 000 kW) → `NULL`

### Biais d'échelle
Dans le fichier, **1 ligne = 1 point de charge**, mais `nbre_pdc` (nombre de PDC de la station) est répété sur chaque ligne. Un `SUM(nbre_pdc)` multiplierait artificiellement le parc.
→ Tous les comptages utilisent `COUNT(DISTINCT id_pdc_itinerance)` (PDC) et `COUNT(DISTINCT id_station_itinerance)` (stations).


## 🔎 Questions business et requêtes SQL

Toutes les questions business sont dans [`sql_bornes/analyses_bornes.sql`](sql_bornes/analyses_bornes.sql)

### Bloc A — État du parc et adéquation technologique
- **Q1.** Répartition des PDC par catégorie de puissance et compatibilité par type de prise (CCS, Type 2, E/F, CHAdeMO). Quelle part du parc est limitée à la charge lente/normale ?
- **Q2.** Évolution annuelle des mises en service depuis 2018 par catégorie, avec `LAG()` pour la croissance annuelle : y a-t-il une bascule vers l'ultra-rapide ?

### Bloc B — Expérience utilisateur et conformité AFIR
- **Q3.** Taux de stations en accès libre acceptant la carte bancaire, par implantation × catégorie de puissance.
- **Q4.** Entonnoir de qualité : parc brut → accès libre → implantations publiques (voirie, parking public, station dédiée) → mise à jour < 12 mois.

### Bloc C — Stratégie géographique et zones blanches
- **Q5.** Classement des départements : nombre de PDC, part rapide / ultra-rapide, taille moyenne des hubs, et retard sur l'ultra-rapide.
- **Q6.** Détection de **« zones blanches »** : stations en accès libre équipées uniquement en lente/normale et situées à **plus de 15 km** de toute borne ultra-rapide (cibles de rétrofit), via `ST_GEOGPOINT` / `ST_DISTANCE`.

### Bloc D — Analyse concurrentielle
- **Q7.** Top 15 opérateurs en volume de PDC vs puissance cumulée, avec taux de données obsolètes (cibles potentielles de rachat), via `QUALIFY`.


## Résultats clés & Enseignements

| KPI | Valeur |
|---|---|
| Parc brut total (points de charge) | **174 719** |
| Parc en accès libre | **148 271** |
| Parc « fiable et ouvert » (accès libre + implantation publique + mise à jour < 12 mois) | **89 901** (≈ 51 % du brut) |
| Part de charge lente / normale (≤ 22 kW) | **59,61 %** |
| Part d'ultra-rapide (≥ 150 kW) | **17,89 %** |


-  **Plus de la moitié du parc reste en charge lente/normale** : le potentiel de montée en puissance (rétrofit) est important.
-  **Le déploiement de l'ultra-rapide s'est accéléré à partir de 2022-2023**, mais les créations annuelles de toutes catégories semblent ralentir sur 2026 (année en cours, données potentiellement incomplètes).
-  **Seule une fraction du parc est réellement exploitable par le grand public avec des données à jour** : l'entonnoir fait passer le parc de 174 719 à 89 901 PDC.
-  **Le paiement par carte bancaire reste minoritaire sur la voirie**, malgré l'obligation européenne AFIR sur les nouveaux déploiements rapides/ultra-rapides.
-  **Des départements très en retard sur l'ultra-rapide** : Paris (75) n'affiche que ~2 % d'ultra-rapide, suivi de la Creuse (23), des Alpes-Maritimes (06) et des Hauts-de-Seine (92).
-  **Les leaders en volume (Bouygues Énergies & Services, IZIVIA, Freshmile) reposent surtout sur la charge lente/normale**, alors que Tesla, Allego ou Power Dot dominent en puissance moyenne.
-  **Cibles potentielles de rachat / reprise de gestion** : des opérateurs de taille significative affichent un fort taux de données obsolètes (ex. TotalEnergies Marketing France ≈ 57 %, Power Dot France ≈ 49 %).

## Dashboard (Looker Studio, 3 pages)

**[Accéder au dashboard interactif en ligne sur Looker Studio](https://datastudio.google.com/reporting/f7135161-9b3c-4c47-9374-a05fee6adc38)**

### Page 1 — État du parc et dynamique
<img src="dashboard_pages/dashboard_page1.png" alt="Page 1" width="70%" />

### Page 2 — Territoires et rétrofit
<img src="dashboard_pages/dashboard_page2.png" alt="Page 2" width="70%" />

### Page 3 — Concurrents et opportunités de rachat
<img src="dashboard_pages/dashboard_page3.png" alt="Page 3" width="70%" />


##  Limites et pistes d'amélioration

- L'indicateur `maj_moins_12_mois` mesure la **fraîcheur de la donnée déclarée**, pas la disponibilité réelle de la borne.
- Les **coordonnées GPS** de la base déclarative contiennent des erreurs (quelques stations apparaissent hors de France ou avec des distances aberrantes) : un contrôle de cohérence géographique supplémentaire est à prévoir.
- L'année 2026 étant en cours, les créations de PDC de l'année sont **partielles**.
- L'analyse porte sur l'offre : l'ajouter à des données de **demande** (trafic, immatriculations VE, population) permettrait de prioriser plus finement les zones.
- Piste technique : industrialiser le nettoyage Excel dans un script (Python / dbt) pour rendre le pipeline reproductible.


##  À propos de l'auteur

Ce projet personnel a été réalisé par **Willy Onakaya Menge**, Data Analyst junior, dans une démarche de montée en compétences. Il illustre ma capacité à cadrer une problématique business, préparer des données, réaliser des analyses SQL avancées (fenêtrage, géospatial) et faire de la restitution décisionnelle.

Contact : [willy.onakaya@gmail.com](mailto:willy.onakaya@gmail.com)

*Dernière mise à jour : décembre 2026*
