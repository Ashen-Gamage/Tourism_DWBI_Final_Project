-- STEP 9: Read the loaded warehouse and monthly mart with T-SQL.
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
-- ROLL-UP: aggregate arrival months into calendar years.
SELECT Year, COUNT(*) AS Bookings, SUM(CancelledFlag) AS CancelledBookings,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),2) AS CancellationPercent
FROM AnalyticalBookings GROUP BY Year ORDER BY Year;

-- DRILL-DOWN: examine quarters and months within 2016.
SELECT Year, Quarter, YearMonth, COUNT(*) AS Bookings
FROM AnalyticalBookings WHERE Year=2016
GROUP BY Year,Quarter,YearMonth ORDER BY YearMonth;

-- SLICE: one hotel. DICE: add year and channel restrictions.
SELECT CountryCode,COUNT(*) AS Bookings,ROUND(100.0*SUM(CancelledFlag)/COUNT(*),2) AS CancellationPercent
FROM AnalyticalBookings
WHERE HotelLabel='City Hotel' AND Year=2016 AND MarketSegment='Online TA'
GROUP BY CountryCode ORDER BY Bookings DESC;

-- Equal-period year comparison avoids misleading partial-year totals.
SELECT Year,COUNT(*) AS Bookings,SUM(IsCompleted) AS CompletedBookings
FROM AnalyticalBookings WHERE Year IN (2016,2017) AND MonthNumber<=8
GROUP BY Year ORDER BY Year;

-- Departmental mart aggregation recomputes the ratio from its numerator/denominator.
SELECT YearMonth,SUM(Bookings) AS Bookings,
       ROUND(100.0*SUM(CancelledBookings)/SUM(Bookings),2) AS CancellationPercent,
       SUM(CompletedValueCents)/100.0 AS CompletedStayValueProxy
FROM MartMonthlyRevenue GROUP BY YearMonth ORDER BY YearMonth;

-- FINDING 1: hotel cancellation comparison.
SELECT HotelLabel,COUNT(*) AS Bookings,SUM(CancelledFlag) AS Cancelled,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),4) AS CancellationPercent
FROM AnalyticalBookings GROUP BY HotelLabel ORDER BY HotelLabel;

-- FINDING 2: channel/market segment comparison; retain small groups for reconciliation.
SELECT MarketSegment,COUNT(*) AS Bookings,SUM(CancelledFlag) AS Cancelled,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),4) AS CancellationPercent
FROM AnalyticalBookings GROUP BY MarketSegment ORDER BY Bookings DESC;

-- FINDING 3: lead-time cohorts.
SELECT LeadTimeBand,COUNT(*) AS Bookings,SUM(CancelledFlag) AS Cancelled,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),4) AS CancellationPercent
FROM AnalyticalBookings GROUP BY LeadTimeBand,BandSort ORDER BY BandSort;

-- FINDING 4: repeat-flag cohorts, not unique customers.
SELECT GuestHistory,COUNT(*) AS Bookings,SUM(CancelledFlag) AS Cancelled,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),4) AS CancellationPercent
FROM AnalyticalBookings GROUP BY GuestHistory;

-- FINDING 5: source-country concentration; code-level lineage retained.
SELECT CountryCode,COUNT(*) AS Bookings,SUM(CancelledFlag) AS Cancelled,
       ROUND(100.0*COUNT(*)/(SELECT COUNT(*) FROM FactBooking),4) AS SharePercent,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),4) AS CancellationPercent
FROM AnalyticalBookings GROUP BY CountryCode ORDER BY Bookings DESC;

-- FINDING 6: January-August 2016 versus 2017, including completed demand and cancellations.
SELECT Year,COUNT(*) AS Bookings,SUM(IsCompleted) AS Completed,
       SUM(CancelledFlag) AS Cancelled,
       ROUND(100.0*SUM(CancelledFlag)/COUNT(*),4) AS CancellationPercent
FROM AnalyticalBookings WHERE Year IN (2016,2017) AND MonthNumber<=8
GROUP BY Year ORDER BY Year;

-- FINDING 7: monthly demand within the only complete calendar year.
SELECT YearMonth,COUNT(*) AS Bookings,SUM(IsCompleted) AS Completed,
       SUM(CancelledFlag) AS Cancelled
FROM AnalyticalBookings WHERE Year=2016
GROUP BY YearMonth ORDER BY YearMonth;

GO
