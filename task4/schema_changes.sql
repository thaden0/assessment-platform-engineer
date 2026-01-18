-- Schema changes for search optimization
-- Run BEFORE deploying the optimized stored procedure

-- Primary Keys

-- Add primary key to Vehicle table
IF NOT EXISTS (
    SELECT 1 FROM sys.key_constraints 
    WHERE name = 'PK_Vehicle' AND parent_object_id = OBJECT_ID('Vehicle')
)
BEGIN
    ALTER TABLE Vehicle
    ADD CONSTRAINT PK_Vehicle PRIMARY KEY CLUSTERED (VehicleID);
    PRINT 'Added PK_Vehicle primary key';
END
GO

-- Add primary key to VehiclePart table
IF NOT EXISTS (
    SELECT 1 FROM sys.key_constraints 
    WHERE name = 'PK_VehiclePart' AND parent_object_id = OBJECT_ID('VehiclePart')
)
BEGIN
    ALTER TABLE VehiclePart
    ADD CONSTRAINT PK_VehiclePart PRIMARY KEY CLUSTERED (VehiclePartID);
    PRINT 'Added PK_VehiclePart primary key';
END
GO

-- Foreign Key Constraint

-- Add foreign key from VehiclePart to Vehicle
IF NOT EXISTS (
    SELECT 1 FROM sys.foreign_keys 
    WHERE name = 'FK_VehiclePart_Vehicle' AND parent_object_id = OBJECT_ID('VehiclePart')
)
BEGIN
    ALTER TABLE VehiclePart
    ADD CONSTRAINT FK_VehiclePart_Vehicle 
    FOREIGN KEY (VehicleID) REFERENCES Vehicle(VehicleID);
    PRINT 'Added FK_VehiclePart_Vehicle foreign key';
END
GO

-- Search Indexes

-- Index on Vehicle.VehicleName for the required parameter lookup
-- This is critical as VehicleName is required for every search
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE name = 'IX_Vehicle_VehicleName' AND object_id = OBJECT_ID('Vehicle')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_Vehicle_VehicleName
    ON Vehicle (VehicleName)
    INCLUDE (VehicleID);  -- Cover the join column
    PRINT 'Created IX_Vehicle_VehicleName index';
END
GO

-- Composite index on VehiclePart for the join and common filter columns
-- Ordered by selectivity: VehicleID (join), IsStockItem (boolean), Sku (exact match)
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE name = 'IX_VehiclePart_Search' AND object_id = OBJECT_ID('VehiclePart')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_VehiclePart_Search
    ON VehiclePart (VehicleID, IsStockItem, Sku)
    INCLUDE (VehiclePartName, DisplayOrder);  -- Cover SELECT and ORDER BY columns
    PRINT 'Created IX_VehiclePart_Search index';
END
GO

-- Index specifically for SKU lookups (exact match)
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE name = 'IX_VehiclePart_Sku' AND object_id = OBJECT_ID('VehiclePart')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_VehiclePart_Sku
    ON VehiclePart (Sku)
    INCLUDE (VehicleID, VehiclePartName, IsStockItem, DisplayOrder);
    PRINT 'Created IX_VehiclePart_Sku index';
END
GO

-- Index for DisplayOrder to support the UNIQUE constraint and ordering
-- Note: The UNIQUE constraint in the original schema already creates an index,
-- but we add this for explicit ordering support
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes 
    WHERE name = 'IX_VehiclePart_DisplayOrder' AND object_id = OBJECT_ID('VehiclePart')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_VehiclePart_DisplayOrder
    ON VehiclePart (VehicleID, DisplayOrder)
    INCLUDE (VehiclePartName, Sku, IsStockItem);
    PRINT 'Created IX_VehiclePart_DisplayOrder index';
END
GO

-- Update statistics on both tables for best performance

-- Update statistics on both tables
UPDATE STATISTICS Vehicle WITH FULLSCAN;
UPDATE STATISTICS VehiclePart WITH FULLSCAN;
PRINT 'Updated statistics on Vehicle and VehiclePart tables';
GO

-- Verify indexes were created

SELECT 
    t.name AS TableName,
    i.name AS IndexName,
    i.type_desc AS IndexType,
    STUFF((
        SELECT ', ' + c.name
        FROM sys.index_columns ic
        INNER JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
        WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0
        ORDER BY ic.key_ordinal
        FOR XML PATH('')
    ), 1, 2, '') AS KeyColumns,
    STUFF((
        SELECT ', ' + c.name
        FROM sys.index_columns ic
        INNER JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
        WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 1
        ORDER BY ic.key_ordinal
        FOR XML PATH('')
    ), 1, 2, '') AS IncludedColumns
FROM sys.indexes i
INNER JOIN sys.tables t ON i.object_id = t.object_id
WHERE t.name IN ('Vehicle', 'VehiclePart')
    AND i.type > 0
ORDER BY t.name, i.name;
GO
