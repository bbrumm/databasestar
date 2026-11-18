/*
=====================================================================
Video 355: How I'd Fix a Stranger's 20-Second MySQL Query
Setup script: builds the authorchecklist and selectedrevlist tables
and fills them with sample data.

Tested on MySQL 8.4. Should also work on MySQL 8.0.

The data is generated deterministically (no RAND()), so every run
produces exactly the same rows.
 Sizes:
   authorchecklist: 12,000 manuscripts
   selectedrevlist: 48,000 rows (4 per manuscript)
To make the original query slower or faster, change @manuscripts
below. The original query's runtime grows roughly with the square
of this number.
=====================================================================
*/

CREATE DATABASE IF NOT EXISTS video355;
USE video355;

SET @manuscripts = 12000;
SET SESSION cte_max_recursion_depth = 1000000;

DROP TABLE IF EXISTS selectedrevlist;
DROP TABLE IF EXISTS authorchecklist;

-- Tables exactly as shown in the video: only the primary keys are indexed.
CREATE TABLE authorchecklist (
    OrderNumber INT PRIMARY KEY,
    manuscriptTitle VARCHAR(200),
    manuscriptStatus VARCHAR(50),
    submitStatus TINYINT
);

CREATE TABLE selectedrevlist (
    id INT AUTO_INCREMENT PRIMARY KEY,
    OrderNumber INT,
    editorType VARCHAR(20),
    editorID INT,
    scoreSubmit TINYINT
);

-- ---------------------------------------------------------------------
-- authorchecklist: one row per manuscript
--   manuscriptStatus: about 40% 'Awaiting Reviewer Assignment',
--                     the rest spread over 5 other statuses
--   submitStatus:     about 85% are 1, the rest 0
-- ---------------------------------------------------------------------

INSERT INTO authorchecklist (OrderNumber, manuscriptTitle, manuscriptStatus, submitStatus)
WITH RECURSIVE nums (n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM nums WHERE n < @manuscripts
)
SELECT
    1000 + n AS OrderNumber,
    CONCAT(
        ELT(1 + MOD(CRC32(CONCAT('a', n)), 10),
            'A Study of', 'Effects of', 'Towards', 'Rethinking', 'An Analysis of',
            'Measuring', 'Modelling', 'Evidence for', 'A Review of', 'Understanding'),
        ' ',
        ELT(1 + MOD(CRC32(CONCAT('b', n)), 10),
            'Urban', 'Coastal', 'Adaptive', 'Distributed', 'Early-Stage',
            'Rural', 'Long-Term', 'Low-Cost', 'Clinical', 'Regional'),
        ' ',
        ELT(1 + MOD(CRC32(CONCAT('c', n)), 10),
            'Water Systems', 'Learning Outcomes', 'Supply Chains', 'Soil Health',
            'Energy Use', 'Patient Recovery', 'Transport Networks', 'Housing Markets',
            'Crop Yields', 'Data Privacy')
    ) AS manuscriptTitle,
    CASE
        WHEN MOD(CRC32(CONCAT('s', n)), 100) < 40 THEN 'Awaiting Reviewer Assignment'
        ELSE ELT(1 + MOD(CRC32(CONCAT('t', n)), 5),
                 'Draft', 'Under Review', 'Revision Requested', 'Accepted', 'Rejected')
    END AS manuscriptStatus,
    CASE WHEN MOD(CRC32(CONCAT('u', n)), 100) < 85 THEN 1 ELSE 0 END AS submitStatus
FROM nums;

-- ---------------------------------------------------------------------
-- selectedrevlist: 4 rows per manuscript
--   slot 1: the handling 'Editor'. About 30% of manuscripts are handled
--           by editor 10, the rest by editors 1 to 25 (not 10).
--           About 80% have submitted a score.
--   slots 2 to 4: 'Reviewer' rows, reviewer IDs 1 to 200 (so editor 10
--           sometimes shows up as a Reviewer too, which is why the
--           editorType filter matters).
--
-- Each manuscript has at most 1 'Editor' row, so editor 10 never has
-- 2 submitted scores for the same manuscript.
--
-- The id is set explicitly (1 to 48,000) so there are no gaps. If you
-- let AUTO_INCREMENT fill it during a bulk INSERT ... SELECT, MySQL
-- reserves ids in batches and leaves gaps. The INSERT in the video
-- will get the next id after the highest one (48001 at the default size). That means COUNT(...) = 1
-- and EXISTS return the same rows until you run the INSERT in the video.
-- ---------------------------------------------------------------------
INSERT INTO selectedrevlist (id, OrderNumber, editorType, editorID, scoreSubmit)
WITH RECURSIVE nums (n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM nums WHERE n < @manuscripts
),
slots (slot) AS (
    SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
)
SELECT
    (n - 1) * 4 + slot AS id,
    1000 + n AS OrderNumber,
    CASE WHEN slot = 1 THEN 'Editor' ELSE 'Reviewer' END AS editorType,
    CASE
        WHEN slot = 1 AND MOD(CRC32(CONCAT('e', n)), 100) < 30 THEN 10
        WHEN slot = 1 THEN ELT(1 + MOD(CRC32(CONCAT('f', n)), 24),
                               1,2,3,4,5,6,7,8,9,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25)
        ELSE 1 + MOD(CRC32(CONCAT('r', n, '-', slot)), 200)
    END AS editorID,
    CASE WHEN MOD(CRC32(CONCAT('g', n, '-', slot)), 100) < 80 THEN 1 ELSE 0 END AS scoreSubmit
FROM nums
CROSS JOIN slots
ORDER BY n, slot;

ANALYZE TABLE authorchecklist, selectedrevlist;

-- ---------------------------------------------------------------------
-- Quick check
-- ---------------------------------------------------------------------
SELECT 'authorchecklist' AS table_name, COUNT(*) AS row_count FROM authorchecklist
UNION ALL
SELECT 'selectedrevlist', COUNT(*) FROM selectedrevlist;

-- Expected at the default size of 12,000 manuscripts:
--   authorchecklist:  12,000 rows
--   selectedrevlist:  48,000 rows
--   original query:   965 rows
