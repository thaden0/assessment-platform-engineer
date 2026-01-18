# Task 4: Search Procedure Optimization

Updated `usp_VehiclePart_ReadSearch` to fix some performance issues.

## The problem

The original query had this pattern:

```sql
WHERE v.VehicleName = @vehicleName
  AND (vp.Sku = @sku OR @sku IS NULL)
```

This is a common anti-pattern. The optimizer can't use indexes well because it doesn't know at compile time which conditions will actually apply.

## What I changed

Switched to dynamic SQL that only adds conditions when the parameter is provided:

```sql
SET @SQL = N'SELECT ... WHERE v.VehicleName = @pVehicleName';
IF @sku IS NOT NULL
    SET @SQL = @SQL + N' AND vp.Sku = @pSku';
```

This gives the optimizer a simpler query to work with each time.

## Indexes

Added a few indexes to support the query patterns:

- `IX_Vehicle_VehicleName` for the required lookup
- `IX_VehiclePart_Search` composite index for joins and filters
- `IX_VehiclePart_Sku` for exact SKU matches

Also added primary keys and a foreign key if they weren't there.

## Deployment

Run `schema_changes.sql` first to create the indexes, then `usp_VehiclePart_ReadSearch.sql` for the procedure.

## Trade-off

The extra indexes add some storage overhead and slow down writes a bit, but for a read-heavy search feature this is usually worth it.
