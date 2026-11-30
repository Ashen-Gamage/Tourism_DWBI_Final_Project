-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
/* Step 03 - profile the extracted source without changing its observations.
   Run after 02_Extract_Sources.sql in SQLCMD mode. All result sets are evidence.
   Identical values are review observations, not proven duplicate bookings. */
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'dbo.StagingBooking', N'U') IS NULL
    THROW 51030, 'Run extraction first: dbo.StagingBooking does not exist.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.StagingBooking)
    THROW 51031, 'The extracted booking snapshot is empty.', 1;
IF EXISTS (SELECT 1 FROM dbo.StagingBooking WHERE ISJSON(RawJSON) <> 1)
    THROW 51032, 'A staging record is not valid JSON; profile stopped.', 1;

/* 03A. Observe the source size, schema and repeated source-value records. */
SELECT N'03A - extracted source coverage' AS EvidenceStep,
       COUNT_BIG(*) AS ObservedBookingRows,
       COUNT(DISTINCT SnapshotKey) AS SourceSnapshots,
       MIN(SourceRow) AS FirstDataRow, MAX(SourceRow) AS LastDataRow,
       CONVERT(bigint, 119390) AS PublishedReferenceRows,
       CASE WHEN COUNT_BIG(*) = 119390 THEN N'PASS' ELSE N'REVIEW' END AS PublishedCountComparison
FROM dbo.StagingBooking;

SELECT N'03A - source columns' AS EvidenceStep, j.[key] AS SourceColumn,
       COUNT_BIG(*) AS RecordsWithField
FROM dbo.StagingBooking AS s CROSS APPLY OPENJSON(s.RawJSON) AS j
GROUP BY j.[key] ORDER BY j.[key];

;WITH fingerprints AS
(
    SELECT CAST(HASHBYTES('SHA2_256', RawJSON) AS binary(32)) AS SourceValueFingerprint
    FROM dbo.StagingBooking
), groups AS
(
    SELECT SourceValueFingerprint, COUNT_BIG(*) AS Occurrences
    FROM fingerprints GROUP BY SourceValueFingerprint
)
SELECT N'03A - repeated observations retained' AS EvidenceStep,
       COUNT_BIG(*) AS UniqueSourceValueRows,
       SUM(Occurrences - 1) AS RepeatedIdenticalRowsAfterFirst,
       SUM(CASE WHEN Occurrences > 1 THEN 1 ELSE 0 END) AS RepeatedValueGroups,
       N'SHA-256 of raw JSON with a fixed field order; no rows are removed.' AS Interpretation
FROM groups;

/* 03B. Lexical missing tokens are counted before replacement.
   NULL agent/company can mean not applicable; missing children stay unknown. */
SELECT N'03B - missing-token profile' AS EvidenceStep, j.[key] AS SourceColumn,
       SUM(CONVERT(bigint, CASE WHEN j.[value] IS NULL OR
            UPPER(LTRIM(RTRIM(j.[value]))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
            THEN 1 ELSE 0 END)) AS MissingTokenRows
FROM dbo.StagingBooking AS s CROSS APPLY OPENJSON(s.RawJSON) AS j
GROUP BY j.[key] ORDER BY j.[key];

/* 03C. Decimal parsing preserves monetary precision. A fractional count is invalid. */
;WITH numeric_fields AS
(
    SELECT FieldName FROM (VALUES
       (N'is_canceled'),(N'lead_time'),(N'arrival_date_year'),
       (N'arrival_date_week_number'),(N'arrival_date_day_of_month'),
       (N'stays_in_weekend_nights'),(N'stays_in_week_nights'),
       (N'adults'),(N'children'),(N'babies'),(N'is_repeated_guest'),
       (N'previous_cancellations'),(N'previous_bookings_not_canceled'),
       (N'booking_changes'),(N'days_in_waiting_list'),(N'adr'),
       (N'required_car_parking_spaces'),(N'total_of_special_requests')) AS f(FieldName)
), numeric_values AS
(
    SELECT f.FieldName,
           CASE WHEN j.[value] IS NULL OR UPPER(LTRIM(RTRIM(j.[value])))
                     IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN 1 ELSE 0 END AS IsMissing,
           TRY_CONVERT(decimal(28,8), NULLIF(LTRIM(RTRIM(j.[value])), N'')) AS NumericValue
    FROM dbo.StagingBooking AS s CROSS APPLY OPENJSON(s.RawJSON) AS j
    JOIN numeric_fields AS f ON f.FieldName = j.[key]
)
SELECT N'03C - numeric ranges and validity' AS EvidenceStep, FieldName,
       MIN(CASE WHEN IsMissing=0 THEN NumericValue END) AS MinimumValue,
       MAX(CASE WHEN IsMissing=0 THEN NumericValue END) AS MaximumValue,
       SUM(CONVERT(bigint, IsMissing)) AS MissingRows,
       SUM(CONVERT(bigint, CASE WHEN IsMissing=0 AND
           (NumericValue IS NULL OR (FieldName <> N'adr' AND NumericValue <> ROUND(NumericValue,0,1)))
           THEN 1 ELSE 0 END)) AS InvalidNumericRows,
       SUM(CONVERT(bigint, CASE WHEN IsMissing=0 AND FieldName <> N'adr'
           AND NumericValue < 0 THEN 1 ELSE 0 END)) AS NegativeCountRows
FROM numeric_values GROUP BY FieldName ORDER BY FieldName;

/* 03D. Observe category coverage using the same lexical missing definition. */
;WITH category_values AS
(
    SELECT j.[key] AS FieldName,
           (CASE WHEN j.[value] IS NULL OR UPPER(LTRIM(RTRIM(j.[value])))
             IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN N'<missing>'
             ELSE LTRIM(RTRIM(j.[value])) END) COLLATE Latin1_General_100_BIN2 AS CategoryValue
    FROM dbo.StagingBooking AS s CROSS APPLY OPENJSON(s.RawJSON) AS j
    WHERE j.[key] IN (N'hotel',N'country',N'market_segment',N'distribution_channel',
                    N'customer_type',N'reservation_status',N'deposit_type')
)
SELECT N'03D - category coverage' AS EvidenceStep, FieldName, CategoryValue,
       COUNT_BIG(*) AS BookingRows
FROM category_values GROUP BY FieldName, CategoryValue
ORDER BY FieldName, BookingRows DESC, CategoryValue;

/* 03E. Parse source date parts for an independent date/status check. */
SELECT s.SourceRow, p.hotel AS HotelLabel, p.reservation_status AS ReservationStatus,
       TRY_CONVERT(decimal(28,8),p.is_canceled) AS CancelledFlag,
       TRY_CONVERT(decimal(28,8),p.is_repeated_guest) AS RepeatedFlag,
       TRY_CONVERT(decimal(28,8),p.adr) AS ADR,
       TRY_CONVERT(decimal(28,8),p.stays_in_weekend_nights) AS WeekendNights,
       TRY_CONVERT(decimal(28,8),p.stays_in_week_nights) AS WeekNights,
       TRY_CONVERT(decimal(28,8),p.adults) AS Adults,
       CASE WHEN UPPER(LTRIM(RTRIM(p.children))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
            THEN NULL ELSE TRY_CONVERT(decimal(28,8),p.children) END AS Children,
       TRY_CONVERT(decimal(28,8),p.babies) AS Babies,
       TRY_CONVERT(date, p.reservation_status_date, 23) AS StatusDate,
       TRY_CONVERT(date, CONCAT(p.arrival_date_year,N'-',
            RIGHT(N'00'+CONVERT(nvarchar(2),m.MonthNumber),2),N'-',
            RIGHT(N'00'+p.arrival_date_day_of_month,2)),23) AS ArrivalDate
INTO #SourceProfile
FROM dbo.StagingBooking AS s
CROSS APPLY OPENJSON(s.RawJSON) WITH
(
    hotel nvarchar(100), is_canceled nvarchar(100), is_repeated_guest nvarchar(100),
    adr nvarchar(100), stays_in_weekend_nights nvarchar(100), stays_in_week_nights nvarchar(100),
    adults nvarchar(100), children nvarchar(100), babies nvarchar(100),
    arrival_date_year nvarchar(100), arrival_date_month nvarchar(100),
    arrival_date_day_of_month nvarchar(100), reservation_status nvarchar(100),
    reservation_status_date nvarchar(100)
) AS p
OUTER APPLY (SELECT CASE LOWER(LTRIM(RTRIM(p.arrival_date_month)))
    WHEN N'january' THEN 1 WHEN N'february' THEN 2 WHEN N'march' THEN 3
    WHEN N'april' THEN 4 WHEN N'may' THEN 5 WHEN N'june' THEN 6
    WHEN N'july' THEN 7 WHEN N'august' THEN 8 WHEN N'september' THEN 9
    WHEN N'october' THEN 10 WHEN N'november' THEN 11 WHEN N'december' THEN 12 END AS MonthNumber) AS m;

SELECT N'03E - source date and status validity' AS EvidenceStep,
       MIN(ArrivalDate) AS EarliestArrival, MAX(ArrivalDate) AS LatestArrival,
       SUM(CONVERT(bigint,CASE WHEN ArrivalDate IS NULL THEN 1 ELSE 0 END)) AS InvalidArrivalRows,
       SUM(CONVERT(bigint,CASE WHEN StatusDate IS NULL THEN 1 ELSE 0 END)) AS InvalidStatusDateRows,
       SUM(CONVERT(bigint,CASE WHEN HotelLabel COLLATE Latin1_General_100_BIN2
             IN (N'City Hotel',N'Resort Hotel') THEN 0 ELSE 1 END)) AS UnmappedHotelRows,
       SUM(CONVERT(bigint,CASE WHEN CancelledFlag IN (0,1) THEN 0 ELSE 1 END)) AS InvalidCancellationFlagRows,
       SUM(CONVERT(bigint,CASE WHEN RepeatedFlag IN (0,1) THEN 0 ELSE 1 END)) AS InvalidRepeatedGuestFlagRows,
       SUM(CONVERT(bigint,CASE WHEN ReservationStatus COLLATE Latin1_General_100_BIN2
             IN (N'Check-Out',N'Canceled',N'No-Show') THEN 0 ELSE 1 END)) AS UnknownStatusRows,
       SUM(CONVERT(bigint,CASE WHEN CancelledFlag IN (0,1) AND
           ReservationStatus COLLATE Latin1_General_100_BIN2 IN (N'Check-Out',N'Canceled',N'No-Show')
           AND CancelledFlag <> CASE WHEN ReservationStatus=N'Check-Out' THEN 0 ELSE 1 END
           THEN 1 ELSE 0 END)) AS StatusFlagDisagreements
FROM #SourceProfile;

SELECT N'03E - source monthly coverage' AS EvidenceStep,
       CONVERT(char(7),ArrivalDate,23) AS ArrivalMonth, COUNT_BIG(*) AS BookingRows
FROM #SourceProfile WHERE ArrivalDate IS NOT NULL
GROUP BY CONVERT(char(7),ArrivalDate,23) ORDER BY ArrivalMonth;

SELECT N'03F - retained quality observations' AS EvidenceStep,
       SUM(CONVERT(bigint,CASE WHEN ADR < 0 THEN 1 ELSE 0 END)) AS NegativeADR,
       SUM(CONVERT(bigint,CASE WHEN ADR > 1000 THEN 1 ELSE 0 END)) AS ADRAboveReviewThreshold1000,
       SUM(CONVERT(bigint,CASE WHEN WeekendNights+WeekNights=0 THEN 1 ELSE 0 END)) AS ZeroTotalNights,
       SUM(CONVERT(bigint,CASE WHEN Adults+Children+Babies=0 THEN 1 ELSE 0 END)) AS ZeroTotalGuests,
       SUM(CONVERT(bigint,CASE WHEN Children IS NULL THEN 1 ELSE 0 END)) AS MissingChildren,
       N'Quality flags can overlap and do not mean all affected rows are rejected.' AS Interpretation
FROM #SourceProfile;
DROP TABLE #SourceProfile;
GO
