/*
 usp_VehiclePart_UpdateDisplayOrder
 
 Updates DisplayOrder for VehiclePart records from JSON input.
 Handles partial updates and uses return codes for errors.

 Return Codes:
   0  = Success
   1  = Invalid JSON
   2  = Empty/NULL input
   3  = VehiclePartID not found
   4  = Would create duplicate DisplayOrder
   5  = NULL/invalid DisplayOrder value
   99 = Unexpected error
*/

CREATE OR ALTER PROCEDURE usp_VehiclePart_UpdateDisplayOrder
    @JsonInput NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    
    -- Return code variable
    DECLARE @ReturnCode INT = 0;
    
    -- Check for NULL/empty input
    IF @JsonInput IS NULL OR LTRIM(RTRIM(@JsonInput)) = ''
    BEGIN
        SET @ReturnCode = 2; -- Empty or NULL JSON input
        RETURN @ReturnCode;
    END
    
    -- Validate JSON format
    IF ISJSON(@JsonInput) = 0
    BEGIN
        SET @ReturnCode = 1; -- Invalid JSON format
        RETURN @ReturnCode;
    END
    
    -- Parse JSON into temp table
    DECLARE @UpdateData TABLE (
        RowNum INT IDENTITY(1,1),
        VehiclePartID INT,
        DisplayOrder INT,
        VehicleID INT NULL  -- Will be populated during validation
    );
    
    -- Extract data from JSON array
    INSERT INTO @UpdateData (VehiclePartID, DisplayOrder)
    SELECT 
        JSON_VALUE(value, '$.VehiclePartID'),
        JSON_VALUE(value, '$.DisplayOrder')
    FROM OPENJSON(@JsonInput);
    
    -- Check if we got any records
    IF NOT EXISTS (SELECT 1 FROM @UpdateData)
    BEGIN
        SET @ReturnCode = 2; -- Empty JSON array
        RETURN @ReturnCode;
    END
    
    -- Reject NULL DisplayOrder values
    IF EXISTS (SELECT 1 FROM @UpdateData WHERE DisplayOrder IS NULL)
    BEGIN
        SET @ReturnCode = 5; -- DisplayOrder value is NULL or invalid
        RETURN @ReturnCode;
    END
    
    -- Validate VehiclePartIDs exist
    UPDATE ud
    SET ud.VehicleID = vp.VehicleID
    FROM @UpdateData ud
    INNER JOIN VehiclePart vp ON ud.VehiclePartID = vp.VehiclePartID;
    
    IF EXISTS (SELECT 1 FROM @UpdateData WHERE VehicleID IS NULL)
    BEGIN
        SET @ReturnCode = 3; -- VehiclePartID not found
        RETURN @ReturnCode;
    END
    
    -- Check for duplicate DisplayOrder values
    
    -- Check for duplicates within the input itself
    IF EXISTS (
        SELECT VehicleID, DisplayOrder
        FROM @UpdateData
        GROUP BY VehicleID, DisplayOrder
        HAVING COUNT(*) > 1
    )
    BEGIN
        SET @ReturnCode = 4; -- Duplicate DisplayOrder within same VehicleID
        RETURN @ReturnCode;
    END
    
    -- Two-phase update to handle UNIQUE constraint:
    -- Phase 1: temp negative values, Phase 2: actual values
    BEGIN TRANSACTION;
    
    BEGIN TRY
        -- Phase 1: Temporarily offset DisplayOrder to avoid constraint violations
        -- Use negative values as temporary placeholders
        UPDATE vp
        SET vp.DisplayOrder = -ud.RowNum  -- Use negative row number as temp value
        FROM VehiclePart vp
        INNER JOIN @UpdateData ud ON vp.VehiclePartID = ud.VehiclePartID;
        
        -- Phase 2: Check for conflicts with non-updated records
        -- (records in same VehicleID that are NOT being updated but have the target DisplayOrder)
        IF EXISTS (
            SELECT 1 
            FROM VehiclePart vp
            INNER JOIN @UpdateData ud ON vp.VehicleID = ud.VehicleID 
                                      AND vp.DisplayOrder = ud.DisplayOrder
            WHERE vp.VehiclePartID NOT IN (SELECT VehiclePartID FROM @UpdateData)
        )
        BEGIN
            SET @ReturnCode = 4; -- Conflict with existing DisplayOrder
            ROLLBACK TRANSACTION;
            RETURN @ReturnCode;
        END
        
        -- Phase 3: Apply the actual DisplayOrder values
        UPDATE vp
        SET vp.DisplayOrder = ud.DisplayOrder
        FROM VehiclePart vp
        INNER JOIN @UpdateData ud ON vp.VehiclePartID = ud.VehiclePartID;
        
        COMMIT TRANSACTION;
        SET @ReturnCode = 0; -- Success
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        SET @ReturnCode = 99; -- Unexpected error
    END CATCH
    
    RETURN @ReturnCode;
END
GO

-- =========================================================================
-- Test Cases
-- =========================================================================
/*
-- Setup: Run the Appendix A script first to create tables and seed data

-- Test 1: Basic swap of DisplayOrder (should return 0 - Success)
DECLARE @RC INT;
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder 
    N'[{"VehiclePartID": 1, "DisplayOrder": 2}, {"VehiclePartID": 2, "DisplayOrder": 1}]';
SELECT 'Test 1 - Basic Swap' AS Test, @RC AS ReturnCode, 
    CASE @RC WHEN 0 THEN 'PASS' ELSE 'FAIL' END AS Result;

-- Verify the swap
SELECT * FROM VehiclePart WHERE VehicleID = 1;

-- Test 2: Partial update - only one record (should return 0 - Success)
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder 
    N'[{"VehiclePartID": 4, "DisplayOrder": 5}]';
SELECT 'Test 2 - Partial Update' AS Test, @RC AS ReturnCode,
    CASE @RC WHEN 0 THEN 'PASS' ELSE 'FAIL' END AS Result;

-- Test 3: Invalid JSON (should return 1)
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder N'not valid json';
SELECT 'Test 3 - Invalid JSON' AS Test, @RC AS ReturnCode,
    CASE @RC WHEN 1 THEN 'PASS' ELSE 'FAIL' END AS Result;

-- Test 4: Empty input (should return 2)
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder N'';
SELECT 'Test 4 - Empty Input' AS Test, @RC AS ReturnCode,
    CASE @RC WHEN 2 THEN 'PASS' ELSE 'FAIL' END AS Result;

-- Test 5: Non-existent VehiclePartID (should return 3)
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder 
    N'[{"VehiclePartID": 999, "DisplayOrder": 1}]';
SELECT 'Test 5 - Non-existent ID' AS Test, @RC AS ReturnCode,
    CASE @RC WHEN 3 THEN 'PASS' ELSE 'FAIL' END AS Result;

-- Test 6: Duplicate DisplayOrder in input (should return 4)
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder 
    N'[{"VehiclePartID": 1, "DisplayOrder": 1}, {"VehiclePartID": 2, "DisplayOrder": 1}]';
SELECT 'Test 6 - Duplicate DisplayOrder' AS Test, @RC AS ReturnCode,
    CASE @RC WHEN 4 THEN 'PASS' ELSE 'FAIL' END AS Result;

-- Test 7: NULL DisplayOrder (should return 5)
EXEC @RC = usp_VehiclePart_UpdateDisplayOrder 
    N'[{"VehiclePartID": 1, "DisplayOrder": null}]';
SELECT 'Test 7 - NULL DisplayOrder' AS Test, @RC AS ReturnCode,
    CASE @RC WHEN 5 THEN 'PASS' ELSE 'FAIL' END AS Result;
*/
