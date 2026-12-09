/*
=====================================================================
Video 355: How I'd Fix a Stranger's 37-Second MySQL Query
Queries used in the video, in the order they appear.

Run "Video 355 - Setup.sql" first to create and fill the tables.
=====================================================================
*/

USE video355;

-- ===================================================================
-- Section 1: The Query
-- ===================================================================

-- The original query, as posted on Stack Overflow
SELECT  *
    FROM  `authorchecklist` acl
    WHERE  acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
      AND  acl.submitStatus = '1'
      AND
        ( SELECT  COUNT( 1 )
            FROM  selectedrevlist srl
            WHERE  srl.OrderNumber = acl.OrderNumber
              AND  srl.editorType = 'Editor'
              AND  srl.editorID = '10'
              AND  srl.scoreSubmit = '1'
        ) = 1;

-- Look at what's in each table
SELECT * FROM authorchecklist;

SELECT * FROM selectedrevlist;


-- ===================================================================
-- Section 2: Read It Before You Fix It
-- ===================================================================

-- The planned execution
EXPLAIN
SELECT  *
    FROM  `authorchecklist` acl
    WHERE  acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
      AND  acl.submitStatus = '1'
      AND
        ( SELECT  COUNT( 1 )
            FROM  selectedrevlist srl
            WHERE  srl.OrderNumber = acl.OrderNumber
              AND  srl.editorType = 'Editor'
              AND  srl.editorID = '10'
              AND  srl.scoreSubmit = '1'
        ) = 1;

-- What actually happened (this runs the query, so it takes a while)
EXPLAIN ANALYZE
SELECT  *
    FROM  `authorchecklist` acl
    WHERE  acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
      AND  acl.submitStatus = '1'
      AND
        ( SELECT  COUNT( 1 )
            FROM  selectedrevlist srl
            WHERE  srl.OrderNumber = acl.OrderNumber
              AND  srl.editorType = 'Editor'
              AND  srl.editorID = '10'
              AND  srl.scoreSubmit = '1'
        ) = 1;


-- ===================================================================
-- Section 3: Fix 1, Rewrite It as a Join
-- ===================================================================

-- Step 1: the counting part on its own
SELECT OrderNumber
FROM selectedrevlist
WHERE editorType = 'Editor'
  AND editorID = 10
  AND scoreSubmit = 1
GROUP BY OrderNumber
HAVING COUNT(*) = 1;

-- Step 2: join it to authorchecklist as a derived table
SELECT acl.*
FROM authorchecklist acl
INNER JOIN (
    SELECT OrderNumber
    FROM selectedrevlist
    WHERE editorType = 'Editor'
      AND editorID = 10
      AND scoreSubmit = 1
    GROUP BY OrderNumber
    HAVING COUNT(*) = 1
) srl ON srl.OrderNumber = acl.OrderNumber
WHERE acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
  AND acl.submitStatus = 1;

-- The plan for the join version
EXPLAIN ANALYZE
SELECT acl.*
FROM authorchecklist acl
INNER JOIN (
    SELECT OrderNumber
    FROM selectedrevlist
    WHERE editorType = 'Editor'
      AND editorID = 10
      AND scoreSubmit = 1
    GROUP BY OrderNumber
    HAVING COUNT(*) = 1
) srl ON srl.OrderNumber = acl.OrderNumber
WHERE acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
  AND acl.submitStatus = 1;


-- ===================================================================
-- Section 4: Fix 2, EXISTS Instead of COUNT
-- ===================================================================

-- The EXISTS version (Tomer Shay's answer)
SELECT
    *
FROM
    `authorchecklist` acl
WHERE
    acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
        AND acl.submitStatus = '1'
        AND EXISTS (SELECT *
        FROM
            selectedrevlist srl
        WHERE
            srl.OrderNumber = acl.OrderNumber
                AND srl.editorType = 'Editor'
                AND srl.editorID = '10'
                AND srl.scoreSubmit = '1');

-- Add a second score for a manuscript that's in the results.
-- Then rerun the original query (964 rows) and the EXISTS version (965 rows).
INSERT INTO selectedrevlist (OrderNumber, editorType, editorID, scoreSubmit)
VALUES (1024, 'Editor', 10, 1);

-- Remove the extra row again
DELETE FROM selectedrevlist
WHERE id = 48001;


-- ===================================================================
-- Section 5: Fix 3, The Indexes and the Data Types
-- ===================================================================

-- Gordon Linoff's suggested indexes
CREATE INDEX idx_acl_status_order
    ON authorchecklist (submitStatus, manuscriptStatus, OrderNumber);

CREATE INDEX idx_srl_order_editor
    ON selectedrevlist (OrderNumber, editorID, scoreSubmit);

-- Rerun the original query, unchanged, and check its plan
EXPLAIN ANALYZE
SELECT  *
    FROM  `authorchecklist` acl
    WHERE  acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
      AND  acl.submitStatus = '1'
      AND
        ( SELECT  COUNT( 1 )
            FROM  selectedrevlist srl
            WHERE  srl.OrderNumber = acl.OrderNumber
              AND  srl.editorType = 'Editor'
              AND  srl.editorID = '10'
              AND  srl.scoreSubmit = '1'
        ) = 1;

-- Covering index: add editorType to the end of the index
DROP INDEX idx_srl_order_editor ON selectedrevlist;

CREATE INDEX idx_srl_order_editor
    ON selectedrevlist (OrderNumber, editorID, scoreSubmit, editorType);

-- The original query with the quotes removed from the numbers
EXPLAIN ANALYZE
SELECT  *
    FROM  `authorchecklist` acl
    WHERE  acl.manuscriptStatus = 'Awaiting Reviewer Assignment'
      AND  acl.submitStatus = 1
      AND
        ( SELECT  COUNT( 1 )
            FROM  selectedrevlist srl
            WHERE  srl.OrderNumber = acl.OrderNumber
              AND  srl.editorType = 'Editor'
              AND  srl.editorID = 10
              AND  srl.scoreSubmit = 1
        ) = 1;
