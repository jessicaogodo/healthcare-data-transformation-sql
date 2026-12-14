# Healthcare Data Transformation - SQL Analysis

## Project Overview

This project simulates a typical request one might receive in a healthcare data environment. Completed as part of Bryant University's Managing Information for Applied Analytics coursework, the objective was to transform raw healthcare data into structured tables based on a client's reporting requirements.

This repository focuses on my individual contributions to the group project.

**Tools:** MySQL, MySQL Workbench

**Skills:** Data transformation, table creation, SQL joins, CASE statements, window functions, aggregation, and data validation.

## Database Overview

The source database, StudentProject, consists of six staging tables.

| Table | Description | Records |
|---|---|---:|
| StageEncounter | Patient encounters, admission and discharge details, and costs | 200 |
| StagePatient | Patient demographics | 80 |
| StagePhysician | Physician information | 12 |
| StageSpecialty | Medical specialties | 4 |
| StageAdmitType | Admission type reference data | 4 |
| StageDischargeType | Discharge type reference data | 6 |


### Database Relationships

```mermaid
erDiagram
    StagePatient ||--o{ StageEncounter : PATIENT_ID
    StagePhysician |o--o{ StageEncounter : PHYSICIAN_ID
    StageSpecialty ||--o{ StagePhysician : SPECIALTY_ID
    StageAdmitType |o--o{ StageEncounter : ADMIT_TYPE_KEY
    StageDischargeType |o--o{ StageEncounter : DISCHARGE_TYPE_KEY
```

## Project Requirements

The group was required to create four destination tables:

| Table | Requirement |
|---|---|
| HospitalEventData | Transform raw encounter data into a structured table. |
| CostSummary | Aggregate encounter costs and counts by admission date. |
| PatientFirstVisit | Retrieve each patient's earliest encounter and associated admission and discharge information. |
| SpecialtyCount | Calculate encounter counts by age group and medical specialty. |

## Data Exploration

**Objective:** Determine the total number of encounters, unique patients, and encounters with and without admission dates.

**Approach:** Use COUNT() and COUNT(DISTINCT) on the encounter table.

```sql
SELECT
    COUNT(*) AS total_encounters,
    COUNT(DISTINCT PATIENT_ID) AS unique_patients,
    COUNT(ADMIT_DATETIME) AS encounters_with_admission,
    COUNT(*) - COUNT(ADMIT_DATETIME) AS encounters_without_admission
FROM StageEncounter;
```

**Results:**

| Total Encounters | Unique Patients | With Admission | Without Admission |
|---:|---:|---:|---:|
| 200 | 79 | 144 | 56 |

Of the 80 patients in the database, 79 had encounter records. Additionally, 56 encounters had no admission date.

## Individual Contributions

### 1. Admission Type Transformation

**Objective:** Populate the ADMIT_TYPE column in HospitalEventData with the corresponding admission type descriptions.

**Approach:** Use INNER JOIN to match admission type keys and UPDATE to populate the destination column.

```sql
UPDATE HospitalEventData AS h
INNER JOIN StageEncounter AS e
    ON h.ENCOUNTER_ID = e.ENCOUNTER_ID
INNER JOIN StageAdmitType AS a
    ON e.ADMIT_TYPE_KEY = a.ADMIT_TYPE_KEY
SET h.ADMIT_TYPE = a.ADMIT_TYPE_NAME;
```

**Results:**

| Admission Type | Encounter Count |
|---|---:|
| Elective | 57 |
| Emergency | 41 |
| Urgent | 39 |
| Pregnancy | 7 |
| NULL | 56 |
| **Total** | **200** |

All 144 non-null admission type codes were successfully mapped, and all 200 encounter records were preserved.

### 2. PatientFirstVisit

**Objective:** Create a table containing each patient's earliest encounter and the associated admission and discharge information.

**Approach:** Use ROW_NUMBER() to rank encounters by date for each patient and LEFT JOIN to retrieve admission and discharge descriptions.

```sql
INSERT INTO PatientFirstVisit (
    PATIENT_ID,
    ENCOUNTER_ID,
    ADMIT_DATETIME,
    ADMIT_TYPE,
    DISCHARGE_TYPE
)
SELECT
    r.PATIENT_ID,
    r.ENCOUNTER_ID,
    r.ADMIT_DATETIME,
    h.ADMIT_TYPE,
    d.DISCHARGE_TYPE_NAME
FROM (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY PATIENT_ID
            ORDER BY ENCOUNTER_DATE, ENCOUNTER_ID
        ) AS visit_rank
    FROM StageEncounter
) AS r
LEFT JOIN HospitalEventData AS h
    ON r.ENCOUNTER_ID = h.ENCOUNTER_ID
LEFT JOIN StageDischargeType AS d
    ON r.DISCHARGE_TYPE_KEY = d.DISCHARGE_TYPE_KEY
WHERE r.visit_rank = 1;
```

**Results:**

| Validation | Count |
|---|---:|
| Total source encounters | 200 |
| Unique patients with encounters | 79 |
| First visit records | 79 |
| Duplicate patient records | 0 |

The resulting table contains one record per patient with an encounter history. Encounter date was used instead of admission date to include visits that did not involve hospital admission.

### 3. SpecialtyCount

**Objective:** Calculate encounter counts for four medical specialties across eight patient age groups.

**Approach:** Calculate patient age using TIMESTAMPDIFF() and assign age groups using a CASE statement.

```sql
UPDATE HospitalEventData AS h
INNER JOIN StagePatient AS p
    ON h.PATIENT_ID = p.PATIENT_ID
SET h.PATIENT_AGE = TIMESTAMPDIFF(
    YEAR, p.PATIENT_DOB, h.ENCOUNTER_DATE
);

UPDATE HospitalEventData
SET PATIENT_AGE_GROUP =
    CASE
        WHEN PATIENT_AGE BETWEEN 0 AND 12 THEN '0-12'
        WHEN PATIENT_AGE BETWEEN 13 AND 18 THEN '13-18'
        WHEN PATIENT_AGE BETWEEN 19 AND 30 THEN '19-30'
        WHEN PATIENT_AGE BETWEEN 31 AND 50 THEN '31-50'
        WHEN PATIENT_AGE BETWEEN 51 AND 65 THEN '51-65'
        WHEN PATIENT_AGE BETWEEN 66 AND 75 THEN '66-75'
        WHEN PATIENT_AGE BETWEEN 76 AND 85 THEN '76-85'
        WHEN PATIENT_AGE > 85 THEN 'over 85'
    END;
```

Join the encounter, physician, and specialty tables and use SUM() with CASE statements to calculate encounter counts by age group.

```sql
INSERT INTO SpecialtyCount
SELECT
    h.PATIENT_AGE_GROUP,
    SUM(CASE WHEN s.SPECIALTY_NAME = 'Trauma Orthopedics'
        THEN 1 ELSE 0 END),
    SUM(CASE WHEN s.SPECIALTY_NAME = 'Cardiology'
        THEN 1 ELSE 0 END),
    SUM(CASE WHEN s.SPECIALTY_NAME = 'Respiratory Medicine'
        THEN 1 ELSE 0 END),
    SUM(CASE WHEN s.SPECIALTY_NAME = 'Obsterics'
        THEN 1 ELSE 0 END)
FROM HospitalEventData AS h
INNER JOIN StageEncounter AS e
    ON h.ENCOUNTER_ID = e.ENCOUNTER_ID
LEFT JOIN StagePhysician AS p
    ON e.PHYSICIAN_ID = p.PHYSICIAN_ID
LEFT JOIN StageSpecialty AS s
    ON p.SPECIALTY_ID = s.SPECIALTY_ID
GROUP BY h.PATIENT_AGE_GROUP;
```

*Note: 'Obsterics' is the spelling used in the source database.*

**Results:**

| Age Group | Trauma Orthopedics | Cardiology | Respiratory Medicine | Obstetrics |
|---|---:|---:|---:|---:|
| 0-12 | 5 | 3 | 5 | 4 |
| 13-18 | 4 | 1 | 5 | 6 |
| 19-30 | 5 | 7 | 1 | 7 |
| 31-50 | 10 | 12 | 8 | 7 |
| 51-65 | 3 | 7 | 6 | 7 |
| 66-75 | 8 | 9 | 14 | 8 |
| 76-85 | 4 | 4 | 6 | 4 |
| Over 85 | 1 | 4 | 4 | 5 |
| **Total** | **40** | **47** | **49** | **48** |

Of the 200 encounters, 184 were classified by medical specialty.

## Data Quality Findings

**Objective:** Identify why 16 encounters were not accounted for in SpecialtyCount.

**Approach:** Use LEFT JOIN and IS NULL to identify physician IDs without corresponding records in StagePhysician.

```sql
SELECT
    e.PHYSICIAN_ID,
    COUNT(*) AS unmatched_encounters
FROM StageEncounter AS e
LEFT JOIN StagePhysician AS p
    ON e.PHYSICIAN_ID = p.PHYSICIAN_ID
WHERE p.PHYSICIAN_ID IS NULL
GROUP BY e.PHYSICIAN_ID;
```

**Results:**

| Physician ID | Unmatched Encounters |
|---:|---:|
| 13 | 16 |

Physician ID 13 appeared in 16 encounter records but did not exist in the physician reference table. This prevented 8% of encounters from being classified by medical specialty.

These records were retained in HospitalEventData rather than removed or assigned an incorrect specialty.


## Project Files

| File | Description |
|---|---|
| [SQL Script](sql/healthcare_data_transformations.sql) | Data exploration, transformations, and validation queries |
| [Admission Type Summary](results/admission_type_summary.csv) | Encounter counts by admission type |
| [Patient First Visit](results/patient_first_visit.csv) | Earliest encounter and associated admission and discharge information for each patient |
| [Specialty Count](results/specialty_count.csv) | Encounter counts by age group and medical specialty |
