-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
/*
  STEP 06 — Load one fact row for each accepted source booking with T-SQL.
  Run after 05_Load_Dimensions.sql in SSMS SQLCMD mode.
  Dimension joins resolve surrogate keys; quality observations are retained,
  flagged and recorded in DataQualityIssue. SourceRow/SnapshotKey preserve lineage.
  Financial fields are integer cents, matching the documented rounding rules.
*/
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF EXISTS (SELECT 1 FROM dbo.FactBooking) OR EXISTS (SELECT 1 FROM dbo.DataQualityIssue)
    THROW 50006, 'Fact and quality targets must be empty. Use a fresh project database.', 1;
IF NOT EXISTS (SELECT 1 FROM etl.CleanBooking WHERE IsValid = 1)
    THROW 50006, 'No accepted transformed bookings. Complete step 04 first.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.DimDate)
 OR NOT EXISTS (SELECT 1 FROM dbo.DimHotel)
 OR NOT EXISTS (SELECT 1 FROM dbo.DimGuestOrigin)
 OR NOT EXISTS (SELECT 1 FROM dbo.DimGuestProfile)
 OR NOT EXISTS (SELECT 1 FROM dbo.DimBookingChannel)
 OR NOT EXISTS (SELECT 1 FROM dbo.DimReservationStatus)
 OR NOT EXISTS (SELECT 1 FROM dbo.DimLeadTime)
    THROW 50006, 'All seven dimensions must be loaded before the fact table.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    ;WITH Accepted AS (
        SELECT c.*, CONVERT(INT, ROW_NUMBER() OVER (ORDER BY SourceRow)) AS BookingKey
        FROM etl.CleanBooking c WHERE IsValid = 1
    )
    INSERT dbo.FactBooking
        (BookingKey, SourceRow, SnapshotKey, ArrivalDateKey, InferredBookingDateKey,
         StatusDateKey, HotelKey, OriginKey, GuestProfileKey, ChannelKey, StatusKey,
         LeadTimeKey, BookingCount, CancelledFlag, IsCompleted, IsNoShow, StayNights,
         LeadTimeDays, Adults, Children, Babies, GuestInstances, ADRCents,
         IsValueEligible, EstimatedValueCents, CompletedValueCents, EligibleNights,
         CompletedNights, MissingChildren, ZeroGuests, ZeroNights, NegativeADR,
         HighADR, UnknownOrigin, UnmappedOrigin, HasQualityFlag, ReservedRoomType,
         AssignedRoomType, Meal, DepositType, AgentCode, CompanyCode, BookingChanges,
         SpecialRequests)
    SELECT c.BookingKey, c.SourceRow, c.SnapshotKey, ad.DateKey, bd.DateKey, sd.DateKey,
           h.HotelKey, o.OriginKey, p.GuestProfileKey, ch.ChannelKey, s.StatusKey,
           l.LeadTimeKey, 1, c.CancelledFlag, c.IsCompleted, c.IsNoShow, c.StayNights,
           c.LeadTimeDays, c.Adults, c.Children, c.Babies, c.GuestInstances, c.ADRCents,
           c.IsValueEligible, c.EstimatedValueCents, c.CompletedValueCents, c.EligibleNights,
           c.CompletedNights, c.MissingChildren, c.ZeroGuests, c.ZeroNights, c.NegativeADR,
           c.HighADR, c.UnknownOrigin, CASE WHEN o.MatchMethod = N'Unmapped' THEN 1 ELSE 0 END,
           CASE WHEN c.MissingChildren = 1 OR c.ZeroGuests = 1 OR c.ZeroNights = 1
                     OR c.NegativeADR = 1 OR c.HighADR = 1 OR c.UnknownOrigin = 1
                     OR o.MatchMethod = N'Unmapped' THEN 1 ELSE 0 END,
           c.ReservedRoomType, c.AssignedRoomType, c.Meal, c.DepositType, c.AgentCode,
           c.CompanyCode, c.BookingChanges, c.SpecialRequests
    FROM Accepted c
    JOIN dbo.DimDate ad ON ad.DateKey = CONVERT(INT, CONVERT(CHAR(8), c.ArrivalDate, 112))
    JOIN dbo.DimDate bd ON bd.DateKey = CONVERT(INT, CONVERT(CHAR(8), c.InferredBookingDate, 112))
    JOIN dbo.DimDate sd ON sd.DateKey = CONVERT(INT, CONVERT(CHAR(8), c.StatusDate, 112))
    JOIN dbo.DimHotel h ON h.HotelLabel COLLATE Latin1_General_100_BIN2 = c.HotelLabel COLLATE Latin1_General_100_BIN2
    JOIN dbo.DimGuestOrigin o ON o.CountryCode COLLATE Latin1_General_100_BIN2 = c.CountryCode COLLATE Latin1_General_100_BIN2
    JOIN dbo.DimGuestProfile p ON p.CustomerType COLLATE Latin1_General_100_BIN2 = c.CustomerType COLLATE Latin1_General_100_BIN2
                              AND p.IsRepeatedGuest = c.IsRepeatedGuest
    JOIN dbo.DimBookingChannel ch ON ch.MarketSegment COLLATE Latin1_General_100_BIN2 = c.MarketSegment COLLATE Latin1_General_100_BIN2
                                AND ch.DistributionChannel COLLATE Latin1_General_100_BIN2 = c.DistributionChannel COLLATE Latin1_General_100_BIN2
    JOIN dbo.DimReservationStatus s ON s.ReservationStatus COLLATE Latin1_General_100_BIN2 = c.ReservationStatus COLLATE Latin1_General_100_BIN2
    JOIN dbo.DimLeadTime l ON c.LeadTimeDays >= l.MinimumDays
                         AND (l.MaximumDays IS NULL OR c.LeadTimeDays <= l.MaximumDays);

    IF (SELECT COUNT_BIG(*) FROM dbo.FactBooking) <> (SELECT COUNT_BIG(*) FROM etl.CleanBooking WHERE IsValid = 1)
        THROW 50006, 'Fact loading lost accepted rows; check the dimension matches.', 1;

    ;WITH Issues AS (
        SELECT f.SourceRow, q.FlagOrder, q.IssueCode
        FROM dbo.FactBooking f
        CROSS APPLY (VALUES
            (1, N'MissingChildren', f.MissingChildren),
            (2, N'ZeroGuests', f.ZeroGuests),
            (3, N'ZeroNights', f.ZeroNights),
            (4, N'NegativeADR', f.NegativeADR),
            (5, N'HighADR', f.HighADR),
            (6, N'UnknownOrigin', f.UnknownOrigin),
            (7, N'UnmappedOrigin', f.UnmappedOrigin)
        ) q(FlagOrder, IssueCode, Active)
        WHERE q.Active = 1
    )
    INSERT dbo.DataQualityIssue (IssueKey, SourceRow, IssueCode, Detail)
    SELECT CONVERT(INT, ROW_NUMBER() OVER (ORDER BY SourceRow, FlagOrder)), SourceRow, IssueCode,
           N'Retained source observation; see documented eligibility rules'
    FROM Issues;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

/* Evidence: fact grain, key mapping, measures, quality flags and audit rows. */
SELECT N'06 FACT LOAD COMPLETE' AS EvidenceStep, COUNT_BIG(*) AS BookingFacts,
       COUNT_BIG(DISTINCT SourceRow) AS DistinctSourceRows,
       SUM(CONVERT(BIGINT, CancelledFlag)) AS CancelledBookings,
       SUM(CONVERT(BIGINT, IsCompleted)) AS CompletedBookings,
       SUM(CONVERT(BIGINT, IsNoShow)) AS NoShowBookings,
       SUM(CONVERT(BIGINT, StayNights)) AS BookedStayNights,
       SUM(EstimatedValueCents) AS EstimatedValueCents,
       SUM(CompletedValueCents) AS CompletedValueCents,
       SUM(CONVERT(BIGINT, HasQualityFlag)) AS FlaggedBookings
FROM dbo.FactBooking;

SELECT TOP (10) BookingKey, SourceRow, ArrivalDateKey, InferredBookingDateKey,
       StatusDateKey, HotelKey, OriginKey, GuestProfileKey, ChannelKey, StatusKey,
       LeadTimeKey, StayNights, ADRCents, IsValueEligible, EstimatedValueCents,
       CompletedValueCents, HasQualityFlag
FROM dbo.FactBooking ORDER BY BookingKey;

SELECT IssueCode, COUNT_BIG(*) AS IssueRows
FROM dbo.DataQualityIssue GROUP BY IssueCode ORDER BY IssueCode;
SELECT TOP (12) IssueKey, SourceRow, IssueCode, Detail
FROM dbo.DataQualityIssue ORDER BY IssueKey;
GO
