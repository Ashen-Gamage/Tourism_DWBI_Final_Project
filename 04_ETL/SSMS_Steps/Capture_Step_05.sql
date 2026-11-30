-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
/*
  STEP 05 — Load the seven star-schema dimensions with T-SQL.
  Run after 04_Transform_Bookings.sql in SSMS SQLCMD mode.
  No Python, precomputed dimension CSV or existing warehouse is used.
  Business keys are sorted with BIN2 collation to produce repeatable keys.
  Unknown country uses key 0; date rows cover all three date roles.
*/
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LANGUAGE us_english;
SET DATEFIRST 7;

IF NOT EXISTS (SELECT 1 FROM etl.CleanBooking WHERE IsValid = 1)
    THROW 50005, 'No accepted transformed bookings. Complete step 04 first.', 1;
IF EXISTS (SELECT 1 FROM dbo.DimDate)
 OR EXISTS (SELECT 1 FROM dbo.DimHotel)
 OR EXISTS (SELECT 1 FROM dbo.DimGuestOrigin)
 OR EXISTS (SELECT 1 FROM dbo.DimGuestProfile)
 OR EXISTS (SELECT 1 FROM dbo.DimBookingChannel)
 OR EXISTS (SELECT 1 FROM dbo.DimReservationStatus)
 OR EXISTS (SELECT 1 FROM dbo.DimLeadTime)
    THROW 50005, 'Dimension targets must be empty. Use a fresh project database.', 1;
IF NOT EXISTS (SELECT 1 FROM etl.HotelReference)
 OR NOT EXISTS (SELECT 1 FROM etl.CountryReference)
    THROW 50005, 'Hotel and country reference extraction is required.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @FirstDate DATE, @LastDate DATE;
    SELECT @FirstDate = MIN(d.BusinessDate), @LastDate = MAX(d.BusinessDate)
    FROM etl.CleanBooking c
    CROSS APPLY (VALUES (c.ArrivalDate), (c.InferredBookingDate), (c.StatusDate)) d(BusinessDate)
    WHERE c.IsValid = 1;

    ;WITH Calendar AS (
        SELECT @FirstDate AS CalendarDate
        UNION ALL
        SELECT DATEADD(DAY, 1, CalendarDate)
        FROM Calendar
        WHERE CalendarDate < @LastDate
    )
    INSERT dbo.DimDate
        (DateKey, FullDate, [Year], [Quarter], QuarterNumber, MonthNumber,
         MonthName, YearMonth, YearMonthSort, DayOfMonth, ISOWeek, DayName, IsWeekend)
    SELECT CONVERT(INT, CONVERT(CHAR(8), CalendarDate, 112)),
           CONVERT(NVARCHAR(10), CalendarDate, 23), YEAR(CalendarDate),
           N'Q' + CONVERT(NVARCHAR(1), DATEPART(QUARTER, CalendarDate)),
           DATEPART(QUARTER, CalendarDate), MONTH(CalendarDate),
           DATENAME(MONTH, CalendarDate), CONVERT(NVARCHAR(7), CalendarDate, 23),
           YEAR(CalendarDate) * 100 + MONTH(CalendarDate), DAY(CalendarDate),
           DATEPART(ISO_WEEK, CalendarDate), DATENAME(WEEKDAY, CalendarDate),
           CASE WHEN DATEPART(WEEKDAY, CalendarDate) IN (1, 7) THEN 1 ELSE 0 END
    FROM Calendar
    OPTION (MAXRECURSION 0);

    INSERT dbo.DimHotel
        (HotelKey, HotelCode, HotelLabel, HotelType, DestinationContext, DestinationCountry)
    SELECT CONVERT(INT, ROW_NUMBER() OVER (ORDER BY SourceHotelLabel COLLATE Latin1_General_100_BIN2)),
           HotelCode, SourceHotelLabel, HotelType, DestinationContext, DestinationCountry
    FROM etl.HotelReference;

    INSERT dbo.DimGuestOrigin (OriginKey, CountryCode, CountryName, SourceRegion, MatchMethod)
    VALUES (0, N'Unknown', N'Unknown', N'Unknown', N'Missing source code');

    ;WITH OriginCodes AS (
        SELECT DISTINCT CountryCode COLLATE Latin1_General_100_BIN2 AS CountryCode
        FROM etl.CleanBooking
        WHERE IsValid = 1 AND CountryCode COLLATE Latin1_General_100_BIN2 <> N'Unknown'
    )
    INSERT dbo.DimGuestOrigin (OriginKey, CountryCode, CountryName, SourceRegion, MatchMethod)
    SELECT CONVERT(INT, ROW_NUMBER() OVER (ORDER BY o.CountryCode)), o.CountryCode,
           COALESCE(r.CountryName, o.CountryCode + N' (unmapped)'),
           COALESCE(r.SourceRegion, N'Unmapped'),
           CASE WHEN r.CountryCode IS NULL THEN N'Unmapped'
                WHEN r.CountryCode COLLATE Latin1_General_100_BIN2 = o.CountryCode THEN N'ISO3 exact'
                ELSE N'ISO2 exact' END
    FROM OriginCodes o
    OUTER APPLY (
        SELECT TOP (1) c.CountryCode, c.CountryName, c.SourceRegion
        FROM etl.CountryReference c
        WHERE c.IsAggregate = 0
          AND (c.CountryCode COLLATE Latin1_General_100_BIN2 = o.CountryCode
               OR c.ISO2Code COLLATE Latin1_General_100_BIN2 = o.CountryCode)
        ORDER BY CASE WHEN c.CountryCode COLLATE Latin1_General_100_BIN2 = o.CountryCode THEN 0 ELSE 1 END,
                 c.CountryCode COLLATE Latin1_General_100_BIN2
    ) r;

    ;WITH Profiles AS (
        SELECT DISTINCT CustomerType COLLATE Latin1_General_100_BIN2 AS CustomerType, IsRepeatedGuest
        FROM etl.CleanBooking WHERE IsValid = 1
    )
    INSERT dbo.DimGuestProfile (GuestProfileKey, CustomerType, IsRepeatedGuest, GuestHistory)
    SELECT CONVERT(INT, ROW_NUMBER() OVER (ORDER BY CustomerType, IsRepeatedGuest)),
           CustomerType, IsRepeatedGuest,
           CASE WHEN IsRepeatedGuest = 1 THEN N'Repeat guest booking' ELSE N'Other booking' END
    FROM Profiles;

    ;WITH Channels AS (
        SELECT DISTINCT MarketSegment COLLATE Latin1_General_100_BIN2 AS MarketSegment,
                        DistributionChannel COLLATE Latin1_General_100_BIN2 AS DistributionChannel
        FROM etl.CleanBooking WHERE IsValid = 1
    )
    INSERT dbo.DimBookingChannel (ChannelKey, MarketSegment, DistributionChannel)
    SELECT CONVERT(INT, ROW_NUMBER() OVER (ORDER BY MarketSegment, DistributionChannel)),
           MarketSegment, DistributionChannel
    FROM Channels;

    INSERT dbo.DimReservationStatus (StatusKey, ReservationStatus)
    VALUES (1, N'Check-Out'), (2, N'Canceled'), (3, N'No-Show');

    INSERT dbo.DimLeadTime (LeadTimeKey, LeadTimeBand, BandSort, MinimumDays, MaximumDays)
    VALUES (1, N'0–7 days', 1, 0, 7),
           (2, N'8–30 days', 2, 8, 30),
           (3, N'31–90 days', 3, 31, 90),
           (4, N'91–180 days', 4, 91, 180),
           (5, N'181–365 days', 5, 181, 365),
           (6, N'366+ days', 6, 366, NULL);

    IF (SELECT COUNT_BIG(*) FROM dbo.DimDate) <> DATEDIFF(DAY, @FirstDate, @LastDate) + 1
        THROW 50005, 'The calendar has a date gap.', 1;
    IF EXISTS (
        SELECT 1 FROM etl.CleanBooking c
        LEFT JOIN dbo.DimHotel h ON h.HotelLabel COLLATE Latin1_General_100_BIN2 = c.HotelLabel COLLATE Latin1_General_100_BIN2
        WHERE c.IsValid = 1 AND h.HotelKey IS NULL
    ) THROW 50005, 'An accepted booking has no hotel dimension match.', 1;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

/* Evidence: loaded dimensions, calendar bounds and reference enrichment. */
SELECT N'05 DIMENSIONS LOADED' AS EvidenceStep, N'DimDate' AS DimensionTable, COUNT_BIG(*) AS LoadedRows FROM dbo.DimDate
UNION ALL SELECT N'05 DIMENSIONS LOADED', N'DimHotel', COUNT_BIG(*) FROM dbo.DimHotel
UNION ALL SELECT N'05 DIMENSIONS LOADED', N'DimGuestOrigin', COUNT_BIG(*) FROM dbo.DimGuestOrigin
UNION ALL SELECT N'05 DIMENSIONS LOADED', N'DimGuestProfile', COUNT_BIG(*) FROM dbo.DimGuestProfile
UNION ALL SELECT N'05 DIMENSIONS LOADED', N'DimBookingChannel', COUNT_BIG(*) FROM dbo.DimBookingChannel
UNION ALL SELECT N'05 DIMENSIONS LOADED', N'DimReservationStatus', COUNT_BIG(*) FROM dbo.DimReservationStatus
UNION ALL SELECT N'05 DIMENSIONS LOADED', N'DimLeadTime', COUNT_BIG(*) FROM dbo.DimLeadTime;

SELECT MIN(FullDate) AS FirstDate, MAX(FullDate) AS LastDate, COUNT_BIG(*) AS CalendarDays
FROM dbo.DimDate;
SELECT * FROM dbo.DimHotel ORDER BY HotelKey;
SELECT TOP (12) OriginKey, CountryCode, CountryName, SourceRegion, MatchMethod
FROM dbo.DimGuestOrigin
ORDER BY CASE WHEN MatchMethod IN (N'Unmapped', N'Missing source code') THEN 0 ELSE 1 END, OriginKey;
SELECT * FROM dbo.DimLeadTime ORDER BY LeadTimeKey;
GO
