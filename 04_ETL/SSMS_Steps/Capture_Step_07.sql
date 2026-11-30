-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
/*
  STEP 07 — Build the monthly revenue/reservations mart with T-SQL.
  Run after 06_Load_Fact.sql in SSMS SQLCMD mode.
  Grain: one arrival month + hotel + booking-channel combination.
  Additive sums retain the components needed for valid Power BI rates/averages.
  MartBookingDetail and AnalyticalBookings are existing SQL views over the fact.
*/
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF EXISTS (SELECT 1 FROM dbo.MartMonthlyRevenue)
    THROW 50007, 'The monthly mart target must be empty. Use a fresh project database.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.FactBooking)
    THROW 50007, 'The fact table is empty. Complete step 06 first.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    INSERT dbo.MartMonthlyRevenue
        (YearMonth, YearMonthSort, HotelKey, ChannelKey, Bookings, CancelledBookings,
         CompletedBookings, NoShows, BookedStayNights, CompletedNights,
         ValueEligibleBookings, EstimatedValueCents, CompletedValueCents,
         EligibleNights, LeadTimeDaysTotal, FlaggedBookings)
    SELECT d.YearMonth, d.YearMonthSort, f.HotelKey, f.ChannelKey,
           SUM(CONVERT(BIGINT, f.BookingCount)),
           SUM(CONVERT(BIGINT, f.CancelledFlag)),
           SUM(CONVERT(BIGINT, f.IsCompleted)),
           SUM(CONVERT(BIGINT, f.IsNoShow)),
           SUM(CONVERT(BIGINT, f.StayNights)),
           SUM(CONVERT(BIGINT, f.CompletedNights)),
           SUM(CONVERT(BIGINT, f.IsValueEligible)),
           COALESCE(SUM(f.EstimatedValueCents), CONVERT(BIGINT, 0)),
           SUM(f.CompletedValueCents),
           SUM(CONVERT(BIGINT, f.EligibleNights)),
           SUM(CONVERT(BIGINT, f.LeadTimeDays)),
           SUM(CONVERT(BIGINT, f.HasQualityFlag))
    FROM dbo.FactBooking f
    JOIN dbo.DimDate d ON d.DateKey = f.ArrivalDateKey
    GROUP BY d.YearMonth, d.YearMonthSort, f.HotelKey, f.ChannelKey;

    IF (SELECT SUM(Bookings) FROM dbo.MartMonthlyRevenue) <> (SELECT COUNT_BIG(*) FROM dbo.FactBooking)
        THROW 50007, 'The monthly mart does not reconcile to the fact grain.', 1;
    IF (SELECT SUM(CompletedValueCents) FROM dbo.MartMonthlyRevenue) <> (SELECT SUM(CompletedValueCents) FROM dbo.FactBooking)
        THROW 50007, 'The monthly mart completed value does not reconcile to facts.', 1;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

/* Evidence: mart row count, total reconciliation and monthly analytical output. */
SELECT N'07 DATA MART BUILT' AS EvidenceStep, COUNT_BIG(*) AS MonthlyMartRows,
       SUM(Bookings) AS Bookings, SUM(CancelledBookings) AS CancelledBookings,
       SUM(CompletedBookings) AS CompletedBookings, SUM(NoShows) AS NoShows,
       SUM(BookedStayNights) AS BookedStayNights,
       SUM(EstimatedValueCents) AS EstimatedValueCents,
       SUM(CompletedValueCents) AS CompletedValueCents
FROM dbo.MartMonthlyRevenue;

SELECT m.YearMonth, h.HotelLabel, SUM(m.Bookings) AS Bookings,
       SUM(m.CompletedBookings) AS CompletedBookings,
       SUM(m.CancelledBookings) AS CancelledBookings,
       CAST(100.0 * SUM(m.CancelledBookings) / NULLIF(SUM(m.Bookings), 0) AS DECIMAL(6, 2)) AS CancellationRatePercent,
       CAST(SUM(m.CompletedValueCents) / 100.0 AS DECIMAL(19, 2)) AS CompletedBookingValue
FROM dbo.MartMonthlyRevenue m
JOIN dbo.DimHotel h ON h.HotelKey = m.HotelKey
GROUP BY m.YearMonth, m.YearMonthSort, h.HotelLabel
ORDER BY m.YearMonthSort, h.HotelLabel;

SELECT TOP (10) * FROM dbo.MartMonthlyRevenue
ORDER BY YearMonthSort, HotelKey, ChannelKey;
SELECT N'MartBookingDetail' AS ViewName, COUNT_BIG(*) AS ViewRows FROM dbo.MartBookingDetail
UNION ALL SELECT N'AnalyticalBookings', COUNT_BIG(*) FROM dbo.AnalyticalBookings;
GO
