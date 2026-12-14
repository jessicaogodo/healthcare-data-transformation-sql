-- Healthcare Data Transformation
-- Individual contributions

USE studentproject; 

-- Data exploration 

SELECT 'StageEncounter' AS table_name, COUNT(*) AS row_count
FROM StageEncounter
UNION ALL
SELECT 'StagePatient', COUNT(*)
FROM StagePatient
UNION ALL
SELECT 'StagePhysician', COUNT(*)
FROM StagePhysician
UNION ALL
SELECT 'StageSpecialty', COUNT(*)
FROM StageSpecialty
UNION ALL
SELECT 'StageAdmitType', COUNT(*)
FROM StageAdmitType
UNION ALL
SELECT 'StageDischargeType', COUNT(*)
FROM StageDischargeType;

SELECT
    COUNT(*) AS total_encounters,
    COUNT(DISTINCT PATIENT_ID) AS unique_patients,
    COUNT(ADMIT_DATETIME) AS encounters_with_admission,
    COUNT(*) - COUNT(ADMIT_DATETIME) AS encounters_without_admission
FROM StageEncounter;

SELECT *
FROM StageAdmitType;

SELECT ADMIT_TYPE_KEY, COUNT(*) AS encounter_count
FROM StageEncounter
GROUP BY ADMIT_TYPE_KEY
ORDER BY ADMIT_TYPE_KEY;

-- Admission Type Transformation

CREATE TABLE HospitalEventData (
    ENCOUNTER_ID INT,
    PATIENT_ID VARCHAR(50),
    PATIENT_AGE INT,
    PATIENT_AGE_GROUP VARCHAR(50),
    PATIENT_GENDER INT,
    PATIENT_GENDER_LABEL VARCHAR(6),
    ENCOUNTER_DATE DATE,
    ADMIT_DATETIME DATETIME,
    ADMIT_TIME VARCHAR(5),
    ADMIT_YYYYMM_LABEL VARCHAR(7),
    ADMIT_MONTH_LABEL VARCHAR(8),
    ADMIT_TYPE VARCHAR(255),
    DISCHARGE_DATETIME DATETIME,
    DISCHARGE_TYPE VARCHAR(255),
    LENGTH_OF_STAY INT,
    COST DECIMAL(8,2),
    PHYSICIAN_NAME VARCHAR(255),
    PHYSICIAN_SPECIALTY VARCHAR(255),
    ONE_DAY_FLAG INT
);

INSERT INTO HospitalEventData (
    ENCOUNTER_ID,
    PATIENT_ID,
    ENCOUNTER_DATE,
    ADMIT_DATETIME,
    DISCHARGE_DATETIME,
    COST
)
SELECT
    ENCOUNTER_ID,
    PATIENT_ID,
    DATE(ENCOUNTER_DATE),
    ADMIT_DATETIME,
    DISCHARGE_DATETIME,
    CAST(COST AS DECIMAL(8,2))
FROM StageEncounter;

SET SQL_SAFE_UPDATES = 0;

UPDATE HospitalEventData AS h
INNER JOIN StageEncounter AS e
    ON h.ENCOUNTER_ID = e.ENCOUNTER_ID
INNER JOIN StageAdmitType AS a
    ON e.ADMIT_TYPE_KEY = a.ADMIT_TYPE_KEY
SET h.ADMIT_TYPE = a.ADMIT_TYPE_NAME;
    
SET SQL_SAFE_UPDATES = 1;
    
-- Validate admission type transformation

SELECT ADMIT_TYPE, COUNT(*) AS encounter_count
FROM HospitalEventData
GROUP BY ADMIT_TYPE
ORDER BY encounter_count DESC;

SELECT
    COUNT(*) AS total_encounters,
    COUNT(ADMIT_TYPE) AS mapped_admission_types,
    COUNT(*) - COUNT(ADMIT_TYPE) AS missing_admission_types
FROM HospitalEventData;
    
-- Patient First Visit

CREATE TABLE PatientFirstVisit (
    PATIENT_ID VARCHAR(50),
    ENCOUNTER_ID INT,
    ADMIT_DATETIME DATETIME,
    ADMIT_TYPE VARCHAR(255),
    DISCHARGE_TYPE VARCHAR(255)
);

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

-- Validate one record per patient 
SELECT *
FROM PatientFirstVisit
ORDER BY CAST(PATIENT_ID AS UNSIGNED);

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT PATIENT_ID) AS unique_patients
FROM PatientFirstVisit;

-- Specialty Count

SET SQL_SAFE_UPDATES = 0;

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

SET SQL_SAFE_UPDATES = 1;

CREATE TABLE SpecialtyCount (
    AGE_GROUP VARCHAR(50),
    TRAUMA_ORTHOPEDICS INT,
    CARDIOLOGY INT,
    RESPIRATORY_MEDICINE INT,
    OBSTETRICS INT
);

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

-- Validate specialty counts

SELECT *
FROM SpecialtyCount
ORDER BY CAST(AGE_GROUP AS UNSIGNED); 

SELECT
    SUM(
        TRAUMA_ORTHOPEDICS +
        CARDIOLOGY +
        RESPIRATORY_MEDICINE +
        OBSTETRICS
    ) AS total_classified_encounters
FROM SpecialtyCount;

-- Encounters with missing physician records

SELECT
    e.PHYSICIAN_ID,
    COUNT(*) AS unmatched_encounters
FROM StageEncounter AS e
LEFT JOIN StagePhysician AS p
    ON e.PHYSICIAN_ID = p.PHYSICIAN_ID
WHERE p.PHYSICIAN_ID IS NULL
GROUP BY e.PHYSICIAN_ID;

-- Final table counts

SELECT 'HospitalEventData' AS table_name, COUNT(*) AS row_count
FROM HospitalEventData
UNION ALL
SELECT 'PatientFirstVisit', COUNT(*)
FROM PatientFirstVisit
UNION ALL
SELECT 'SpecialtyCount', COUNT(*)
FROM SpecialtyCount;
