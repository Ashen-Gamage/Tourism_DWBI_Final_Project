-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
/*
  Step 08 — Validate the SQL-only tourism ETL.
  Run after the extraction, transformation, dimension/fact load and mart scripts.
  SQLCMD mode supplies DatabaseName. Validation reads the retained source JSON
  independently of the cleaned table; expected snapshot totals are documented
  separately from calculated source-to-target and mart-to-detail comparisons.
  Re-running this script replaces only the latest validation-result rows.
*/
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'etl.ValidationResult', N'U') IS NULL
BEGIN
    CREATE TABLE etl.ValidationResult
    (
        CheckName NVARCHAR(160) NOT NULL PRIMARY KEY,
        ActualValue BIGINT NOT NULL,
        ExpectedValue BIGINT NOT NULL,
        Passed BIT NOT NULL
    );
END;

DECLARE @Check TABLE
(
    CheckName NVARCHAR(160) NOT NULL PRIMARY KEY,
    ActualValue BIGINT NOT NULL,
    ExpectedValue BIGINT NOT NULL
);
DECLARE @SourceRows BIGINT = (SELECT COUNT_BIG(*) FROM etl.RawBooking);
DECLARE @StagingRows BIGINT = (SELECT COUNT_BIG(*) FROM dbo.StagingBooking);
DECLARE @FactRows BIGINT = (SELECT COUNT_BIG(*) FROM dbo.FactBooking);

-- Evidence 08-A: confirm every original physical table against this source snapshot.
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'snapshot_count', COUNT_BIG(*), 1 FROM dbo.SourceSnapshot
UNION ALL SELECT N'raw_source_count', @SourceRows, 119390
UNION ALL SELECT N'staging_count', COUNT_BIG(*), 119390 FROM dbo.StagingBooking
UNION ALL SELECT N'country_reference_count', COUNT_BIG(*), 295 FROM dbo.StagingCountry
UNION ALL SELECT N'reference_source_count', COUNT_BIG(*), 2 FROM dbo.ReferenceSource
UNION ALL SELECT N'rejected_booking_count', COUNT_BIG(*), 0 FROM dbo.RejectedBooking
UNION ALL SELECT N'quality_issue_count', COUNT_BIG(*), 1463 FROM dbo.DataQualityIssue
UNION ALL SELECT N'date_dimension_count', COUNT_BIG(*), 1544 FROM dbo.DimDate
UNION ALL SELECT N'hotel_dimension_count', COUNT_BIG(*), 2 FROM dbo.DimHotel
UNION ALL SELECT N'origin_dimension_count', COUNT_BIG(*), 178 FROM dbo.DimGuestOrigin
UNION ALL SELECT N'guest_profile_dimension_count', COUNT_BIG(*), 8 FROM dbo.DimGuestProfile
UNION ALL SELECT N'channel_dimension_count', COUNT_BIG(*), 26 FROM dbo.DimBookingChannel
UNION ALL SELECT N'status_dimension_count', COUNT_BIG(*), 3 FROM dbo.DimReservationStatus
UNION ALL SELECT N'lead_time_dimension_count', COUNT_BIG(*), 6 FROM dbo.DimLeadTime
UNION ALL SELECT N'fact_booking_count', @FactRows, 119390
UNION ALL SELECT N'monthly_mart_count', COUNT_BIG(*), 667 FROM dbo.MartMonthlyRevenue;

-- The count of source records must reconcile without dropping or double-counting rows.
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'raw_to_staging_count', @StagingRows, @SourceRows
UNION ALL SELECT N'snapshot_manifest_row_count', COALESCE(SUM(CONVERT(BIGINT, SourceRows)), 0), @SourceRows FROM dbo.SourceSnapshot
UNION ALL SELECT N'accepted_plus_rejected', @FactRows + (SELECT COUNT_BIG(*) FROM dbo.RejectedBooking), @StagingRows
UNION ALL SELECT N'accepted_rejected_overlap', COUNT_BIG(*), 0 FROM dbo.FactBooking f JOIN dbo.RejectedBooking r ON r.SourceRow = f.SourceRow
UNION ALL SELECT N'unaccounted_source_rows', COUNT_BIG(*), 0 FROM dbo.StagingBooking s
    WHERE NOT EXISTS (SELECT 1 FROM dbo.FactBooking f WHERE f.SourceRow = s.SourceRow)
      AND NOT EXISTS (SELECT 1 FROM dbo.RejectedBooking r WHERE r.SourceRow = s.SourceRow)
UNION ALL SELECT N'source_json_validity_violations', COUNT_BIG(*), 0 FROM dbo.StagingBooking WHERE ISJSON(RawJSON) <> 1
UNION ALL SELECT N'source_row_uniqueness', COUNT_BIG(DISTINCT SourceRow), @FactRows FROM dbo.FactBooking
UNION ALL SELECT N'booking_key_uniqueness', COUNT_BIG(DISTINCT BookingKey), @FactRows FROM dbo.FactBooking
UNION ALL SELECT N'no_fanout_after_dimension_joins', COUNT_BIG(*), @FactRows FROM dbo.AnalyticalBookings
UNION ALL SELECT N'mart_detail_count', COUNT_BIG(*), @FactRows FROM dbo.MartBookingDetail;

-- Evidence 08-B: all twelve additive measures reconcile from the monthly mart to fact detail.
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'mart_reconciliation_Bookings',
       COALESCE((SELECT SUM(CONVERT(BIGINT, Bookings)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, BookingCount)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_CancelledBookings',
       COALESCE((SELECT SUM(CONVERT(BIGINT, CancelledBookings)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, CancelledFlag)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_CompletedBookings',
       COALESCE((SELECT SUM(CONVERT(BIGINT, CompletedBookings)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, IsCompleted)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_BookedStayNights',
       COALESCE((SELECT SUM(CONVERT(BIGINT, BookedStayNights)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, StayNights)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_CompletedValueCents',
       COALESCE((SELECT SUM(CompletedValueCents) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CompletedValueCents) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_EstimatedValueCents',
       COALESCE((SELECT SUM(EstimatedValueCents) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(EstimatedValueCents) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_NoShows',
       COALESCE((SELECT SUM(CONVERT(BIGINT, NoShows)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, IsNoShow)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_CompletedNights',
       COALESCE((SELECT SUM(CONVERT(BIGINT, CompletedNights)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, CompletedNights)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_ValueEligibleBookings',
       COALESCE((SELECT SUM(CONVERT(BIGINT, ValueEligibleBookings)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, IsValueEligible)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_EligibleNights',
       COALESCE((SELECT SUM(CONVERT(BIGINT, EligibleNights)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, EligibleNights)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_LeadTimeDaysTotal',
       COALESCE((SELECT SUM(CONVERT(BIGINT, LeadTimeDaysTotal)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, LeadTimeDays)) FROM dbo.FactBooking), 0)
UNION ALL SELECT N'mart_reconciliation_FlaggedBookings',
       COALESCE((SELECT SUM(CONVERT(BIGINT, FlaggedBookings)) FROM dbo.MartMonthlyRevenue), 0),
       COALESCE((SELECT SUM(CONVERT(BIGINT, HasQualityFlag)) FROM dbo.FactBooking), 0);

-- Also reconcile each month/hotel/channel bucket so swapped groups cannot pass
-- merely because the grand totals agree.
;WITH ExpectedBucket AS
(
    SELECT d.YearMonth, f.HotelKey, f.ChannelKey,
           SUM(CONVERT(BIGINT, f.BookingCount)) AS Bookings,
           SUM(CONVERT(BIGINT, f.CancelledFlag)) AS CancelledBookings,
           SUM(CONVERT(BIGINT, f.IsCompleted)) AS CompletedBookings,
           SUM(CONVERT(BIGINT, f.IsNoShow)) AS NoShows,
           SUM(CONVERT(BIGINT, f.StayNights)) AS BookedStayNights,
           SUM(CONVERT(BIGINT, f.CompletedNights)) AS CompletedNights,
           SUM(CONVERT(BIGINT, f.IsValueEligible)) AS ValueEligibleBookings,
           COALESCE(SUM(f.EstimatedValueCents), 0) AS EstimatedValueCents,
           SUM(f.CompletedValueCents) AS CompletedValueCents,
           SUM(CONVERT(BIGINT, f.EligibleNights)) AS EligibleNights,
           SUM(CONVERT(BIGINT, f.LeadTimeDays)) AS LeadTimeDaysTotal,
           SUM(CONVERT(BIGINT, f.HasQualityFlag)) AS FlaggedBookings
    FROM dbo.FactBooking f JOIN dbo.DimDate d ON d.DateKey = f.ArrivalDateKey
    GROUP BY d.YearMonth, f.HotelKey, f.ChannelKey
)
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'monthly_mart_bucket_violations', COUNT_BIG(*), 0
FROM ExpectedBucket e FULL OUTER JOIN dbo.MartMonthlyRevenue m
    ON m.YearMonth = e.YearMonth AND m.HotelKey = e.HotelKey AND m.ChannelKey = e.ChannelKey
WHERE e.YearMonth IS NULL OR m.YearMonth IS NULL
   OR m.Bookings <> e.Bookings OR m.CancelledBookings <> e.CancelledBookings
   OR m.CompletedBookings <> e.CompletedBookings OR m.NoShows <> e.NoShows
   OR m.BookedStayNights <> e.BookedStayNights OR m.CompletedNights <> e.CompletedNights
   OR m.ValueEligibleBookings <> e.ValueEligibleBookings OR m.EstimatedValueCents <> e.EstimatedValueCents
   OR m.CompletedValueCents <> e.CompletedValueCents OR m.EligibleNights <> e.EligibleNights
   OR m.LeadTimeDaysTotal <> e.LeadTimeDaysTotal OR m.FlaggedBookings <> e.FlaggedBookings
   OR m.Bookings IS NULL OR m.CancelledBookings IS NULL OR m.CompletedBookings IS NULL OR m.NoShows IS NULL
   OR m.BookedStayNights IS NULL OR m.CompletedNights IS NULL OR m.ValueEligibleBookings IS NULL
   OR m.EstimatedValueCents IS NULL OR m.CompletedValueCents IS NULL OR m.EligibleNights IS NULL
   OR m.LeadTimeDaysTotal IS NULL OR m.FlaggedBookings IS NULL;

-- Independent source totals read only source JSON for accepted records, not CleanBooking.
;WITH SourceMeasures AS
(
    SELECT TRY_CONVERT(BIGINT, JSON_VALUE(s.RawJSON, '$.is_canceled')) AS Cancelled,
           CASE WHEN JSON_VALUE(s.RawJSON, '$.reservation_status') = N'Check-Out' THEN CONVERT(BIGINT, 1) ELSE CONVERT(BIGINT, 0) END AS Completed,
           TRY_CONVERT(BIGINT, JSON_VALUE(s.RawJSON, '$.stays_in_week_nights'))
             + TRY_CONVERT(BIGINT, JSON_VALUE(s.RawJSON, '$.stays_in_weekend_nights')) AS Nights
    FROM dbo.StagingBooking s
    WHERE EXISTS (SELECT 1 FROM dbo.FactBooking f WHERE f.SourceRow = s.SourceRow)
)
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'independent_source_cancel_total', (SELECT COALESCE(SUM(CONVERT(BIGINT, CancelledFlag)), 0) FROM dbo.FactBooking), COALESCE(SUM(Cancelled), 0) FROM SourceMeasures
UNION ALL SELECT N'independent_source_completed_total', (SELECT COALESCE(SUM(CONVERT(BIGINT, IsCompleted)), 0) FROM dbo.FactBooking), COALESCE(SUM(Completed), 0) FROM SourceMeasures
UNION ALL SELECT N'independent_source_night_total', (SELECT COALESCE(SUM(CONVERT(BIGINT, StayNights)), 0) FROM dbo.FactBooking), COALESCE(SUM(Nights), 0) FROM SourceMeasures;

-- Per-booking comparisons prevent a correct grand total from concealing wrong row values.
;WITH SourceMeasures AS
(
    SELECT f.*, s.RawJSON,
           TRY_CONVERT(INT, JSON_VALUE(s.RawJSON, '$.is_canceled')) AS SourceCancelled,
           JSON_VALUE(s.RawJSON, '$.reservation_status') AS SourceStatus,
           TRY_CONVERT(INT, JSON_VALUE(s.RawJSON, '$.stays_in_week_nights'))
             + TRY_CONVERT(INT, JSON_VALUE(s.RawJSON, '$.stays_in_weekend_nights')) AS SourceNights,
           TRY_CONVERT(DECIMAL(28, 8), JSON_VALUE(s.RawJSON, '$.adr')) AS SourceADR
    FROM dbo.FactBooking f JOIN dbo.StagingBooking s ON s.SourceRow = f.SourceRow
)
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'per_booking_source_cancel_violations', COUNT_BIG(*), 0 FROM SourceMeasures WHERE SourceCancelled IS NULL OR CancelledFlag <> SourceCancelled
UNION ALL SELECT N'per_booking_source_status_violations', COUNT_BIG(*), 0 FROM SourceMeasures
    WHERE SourceStatus IS NULL OR SourceStatus NOT IN (N'Check-Out', N'Canceled', N'No-Show')
       OR IsCompleted <> CASE WHEN SourceStatus = N'Check-Out' THEN 1 ELSE 0 END
       OR IsNoShow <> CASE WHEN SourceStatus = N'No-Show' THEN 1 ELSE 0 END
UNION ALL SELECT N'per_booking_source_night_violations', COUNT_BIG(*), 0 FROM SourceMeasures WHERE SourceNights IS NULL OR StayNights <> SourceNights
UNION ALL SELECT N'per_booking_source_ADR_cent_violations', COUNT_BIG(*), 0 FROM SourceMeasures
    WHERE SourceADR IS NULL OR ADRCents <> CONVERT(BIGINT, ROUND(SourceADR * 100, 0));

INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'snapshot_cancelled_total', COALESCE(SUM(CONVERT(BIGINT, CancelledFlag)), 0), 44224 FROM dbo.FactBooking
UNION ALL SELECT N'snapshot_completed_total', COALESCE(SUM(CONVERT(BIGINT, IsCompleted)), 0), 75166 FROM dbo.FactBooking
UNION ALL SELECT N'snapshot_stay_night_total', COALESCE(SUM(CONVERT(BIGINT, StayNights)), 0), 409257 FROM dbo.FactBooking
UNION ALL SELECT N'snapshot_completed_value_cents', COALESCE(SUM(CompletedValueCents), 0), 2598697603 FROM dbo.FactBooking
UNION ALL SELECT N'snapshot_estimated_value_cents', COALESCE(SUM(EstimatedValueCents), 0), 4271360565 FROM dbo.FactBooking;

-- Evidence 08-C: NULL handling, eligibility and completed-value scope remain explicit.
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'eligible_value_formula_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE IsValueEligible = 1 AND (EstimatedValueCents IS NULL OR EstimatedValueCents <> ADRCents * StayNights
          OR StayNights <= 0 OR GuestInstances IS NULL OR GuestInstances <= 0 OR ADRCents < 0)
UNION ALL SELECT N'ineligible_values_nonnull', COUNT_BIG(*), 0 FROM dbo.FactBooking WHERE IsValueEligible = 0 AND EstimatedValueCents IS NOT NULL
UNION ALL SELECT N'value_eligibility_scope_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE IsValueEligible <> CASE WHEN ADRCents >= 0 AND StayNights > 0 AND GuestInstances > 0 THEN 1 ELSE 0 END
UNION ALL SELECT N'completed_proxy_scope_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE CompletedValueCents <> CASE WHEN IsCompleted = 1 AND IsValueEligible = 1 THEN EstimatedValueCents ELSE 0 END
UNION ALL SELECT N'eligible_nights_scope_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE EligibleNights <> CASE WHEN IsValueEligible = 1 THEN StayNights ELSE 0 END
UNION ALL SELECT N'completed_nights_scope_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE CompletedNights <> CASE WHEN IsCompleted = 1 THEN StayNights ELSE 0 END
UNION ALL SELECT N'guest_instance_formula_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE (Children IS NULL AND GuestInstances IS NOT NULL)
       OR (Children IS NOT NULL AND (GuestInstances IS NULL OR GuestInstances <> Adults + Children + Babies))
UNION ALL SELECT N'missing_children_flag_violations', COUNT_BIG(*), 0 FROM dbo.FactBooking
    WHERE MissingChildren <> CASE WHEN Children IS NULL THEN 1 ELSE 0 END
UNION ALL SELECT N'duplicate_quality_issues', COUNT_BIG(*), 0
    FROM (SELECT SourceRow, IssueCode FROM dbo.DataQualityIssue GROUP BY SourceRow, IssueCode HAVING COUNT_BIG(*) > 1) duplicates
UNION ALL SELECT N'date_dimension_continuity', COUNT_BIG(*),
    CONVERT(BIGINT, DATEDIFF(DAY, MIN(CONVERT(DATE, FullDate, 23)), MAX(CONVERT(DATE, FullDate, 23)))) + 1 FROM dbo.DimDate
UNION ALL SELECT N'date_key_formula_violations', COUNT_BIG(*), 0 FROM dbo.DimDate
    WHERE DateKey <> CONVERT(INT, REPLACE(FullDate, N'-', N''))
UNION ALL SELECT N'original_warehouse_foreign_key_count', COUNT_BIG(*), 14 FROM sys.foreign_keys
    WHERE schema_id = SCHEMA_ID(N'dbo')
UNION ALL SELECT N'original_warehouse_untrusted_or_disabled_foreign_keys', COUNT_BIG(*), 0 FROM sys.foreign_keys
    WHERE schema_id = SCHEMA_ID(N'dbo') AND (is_not_trusted = 1 OR is_disabled = 1)
UNION ALL SELECT N'original_warehouse_untrusted_or_disabled_check_constraints', COUNT_BIG(*), 0 FROM sys.check_constraints
    WHERE schema_id = SCHEMA_ID(N'dbo') AND (is_not_trusted = 1 OR is_disabled = 1);

-- DBCC performs a real constraint check; its reported violations are counted.
CREATE TABLE #ConstraintViolation
(
    [Table] NVARCHAR(512) NULL,
    [Constraint] NVARCHAR(512) NULL,
    [Where] NVARCHAR(MAX) NULL
);
INSERT #ConstraintViolation
EXEC(N'DBCC CHECKCONSTRAINTS WITH ALL_CONSTRAINTS, ALL_ERRORMSGS, NO_INFOMSGS;');
INSERT @Check (CheckName, ActualValue, ExpectedValue)
SELECT N'database_constraint_violations', COUNT_BIG(*), 0 FROM #ConstraintViolation;

DELETE FROM etl.ValidationResult;
INSERT etl.ValidationResult (CheckName, ActualValue, ExpectedValue, Passed)
SELECT CheckName, ActualValue, ExpectedValue, CONVERT(BIT, CASE WHEN ActualValue = ExpectedValue THEN 1 ELSE 0 END)
FROM @Check;

-- Screenshot point: actual values, independently calculated expectations and PASS/FAIL.
SELECT CheckName, ActualValue, ExpectedValue, CASE WHEN Passed = 1 THEN N'PASS' ELSE N'FAIL' END AS Result
FROM etl.ValidationResult ORDER BY CheckName;
SELECT COUNT_BIG(*) AS ChecksRun,
       SUM(CONVERT(BIGINT, Passed)) AS ChecksPassed,
       CASE WHEN MIN(CONVERT(INT, Passed)) = 1 THEN N'PASS' ELSE N'FAIL' END AS ValidationStatus
FROM etl.ValidationResult;

IF EXISTS (SELECT 1 FROM etl.ValidationResult WHERE Passed = 0)
    THROW 51008, 'ETL validation failed. Inspect etl.ValidationResult before using this warehouse.', 1;

-- Evidence 08-D: inspect the genuine SQL Server integrity-check Messages output.
-- No pre-written PASS row is substituted for DBCC output.
DBCC CHECKDB WITH NO_INFOMSGS, ALL_ERRORMSGS;
GO
