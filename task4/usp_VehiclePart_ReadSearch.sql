/*
 Optimized usp_VehiclePart_ReadSearch
 
 Uses dynamic SQL to avoid the "OR @param IS NULL" anti-pattern that
 prevents index usage. Supports optional filters for part name, SKU, 
 and stock status.
*/

CREATE OR ALTER PROCEDURE usp_VehiclePart_ReadSearch
    @vehicleName NVARCHAR(20),
    @vehiclePartName NVARCHAR(20) = NULL,
    @sku NVARCHAR(10) = NULL,
    @isStockItem BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    -- Build query dynamically to avoid OR/NULL patterns that hurt index usage
    
    DECLARE @SQL NVARCHAR(MAX);
    DECLARE @ParamDef NVARCHAR(500);
    
    -- Build the base query
    SET @SQL = N'
        SELECT 
            v.VehicleName,
            vp.VehiclePartName,
            vp.Sku,
            vp.IsStockItem
        FROM Vehicle v WITH (NOLOCK)
        INNER JOIN VehiclePart vp WITH (NOLOCK) 
            ON v.VehicleID = vp.VehicleID
        WHERE v.VehicleName = @pVehicleName';
    
    -- Dynamically add conditions only when parameters are provided
    -- This results in simpler, more optimizable WHERE clauses
    
    IF @vehiclePartName IS NOT NULL
    BEGIN
        SET @SQL = @SQL + N'
            AND vp.VehiclePartName LIKE ''%'' + @pVehiclePartName + ''%''';
    END
    
    IF @sku IS NOT NULL
    BEGIN
        SET @SQL = @SQL + N'
            AND vp.Sku = @pSku';
    END
    
    IF @isStockItem IS NOT NULL
    BEGIN
        SET @SQL = @SQL + N'
            AND vp.IsStockItem = @pIsStockItem';
    END
    
    -- Add ORDER BY for consistent results
    SET @SQL = @SQL + N'
        ORDER BY vp.DisplayOrder, vp.VehiclePartName';
    
    -- Define parameters for sp_executesql
    SET @ParamDef = N'
        @pVehicleName NVARCHAR(20),
        @pVehiclePartName NVARCHAR(20),
        @pSku NVARCHAR(10),
        @pIsStockItem BIT';
    
    -- Execute with OPTION(RECOMPILE) to handle varying parameter values optimally
    -- For very high-volume scenarios, remove RECOMPILE and use plan guides instead
    EXEC sp_executesql @SQL, @ParamDef,
        @pVehicleName = @vehicleName,
        @pVehiclePartName = @vehiclePartName,
        @pSku = @sku,
        @pIsStockItem = @isStockItem;
    
    RETURN 0;
END
GO


-- =========================================================================
-- Alternative: Static Query with OPTION(RECOMPILE)
-- Use this version if dynamic SQL is not preferred
-- =========================================================================
/*
CREATE OR ALTER PROCEDURE usp_VehiclePart_ReadSearch_Static
    @vehicleName NVARCHAR(20),
    @vehiclePartName NVARCHAR(20) = NULL,
    @sku NVARCHAR(10) = NULL,
    @isStockItem BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        v.VehicleName,
        vp.VehiclePartName,
        vp.Sku,
        vp.IsStockItem
    FROM Vehicle v
    INNER JOIN VehiclePart vp ON v.VehicleID = vp.VehicleID
    WHERE 
        v.VehicleName = @vehicleName
        AND (@vehiclePartName IS NULL OR vp.VehiclePartName LIKE '%' + @vehiclePartName + '%')
        AND (@sku IS NULL OR vp.Sku = @sku)
        AND (@isStockItem IS NULL OR vp.IsStockItem = @isStockItem)
    ORDER BY vp.DisplayOrder, vp.VehiclePartName
    OPTION (RECOMPILE);  -- Forces plan recompilation for each execution
    
    RETURN 0;
END
GO
*/
