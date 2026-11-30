/* Read-only T-SQL OLAP. Enable SQLCMD mode; set DatabaseName.
   Run labelled blocks separately. All date analysis uses arrival dates. */
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;

/* 01 BASELINE: expected 119390 / 75166 / 44224 / 409257 / 25986976.03. */
SELECT N'BASELINE' AS Operation, COUNT_BIG(*) AS Bookings,
       SUM(CONVERT(BIGINT, IsCompleted)) AS CompletedBookings,
       SUM(CONVERT(BIGINT, CancelledFlag)) AS CancelledBookings,
       SUM(CONVERT(BIGINT, StayNights)) AS StayNights,
       CAST(SUM(CompletedValueCents) / 100.0 AS DECIMAL(19, 2)) AS CompletedValueProxy,
       CAST(100.0 * SUM(CONVERT(BIGINT, CancelledFlag)) / NULLIF(COUNT_BIG(*), 0) AS DECIMAL(6, 2)) AS CancellationRatePercent
FROM dbo.FactBooking;

/* 02 SLICE: arrival year 2016; hotel totals sum to 56707. */
SELECT N'SLICE YEAR 2016' AS Operation, [Year], HotelLabel, COUNT_BIG(*) AS Bookings,
       SUM(CONVERT(BIGINT, IsCompleted)) AS CompletedBookings,
       SUM(CONVERT(BIGINT, CancelledFlag)) AS CancelledBookings
FROM dbo.AnalyticalBookings WHERE [Year] = 2016
GROUP BY [Year], HotelLabel ORDER BY HotelLabel;

/* 03 DICE: Year 2016 + City Hotel: 38140 / 22733 / 6855611.85. */
SELECT N'DICE 2016 CITY HOTEL' AS Operation, COUNT_BIG(*) AS Bookings,
       SUM(CONVERT(BIGINT, IsCompleted)) AS CompletedBookings,
       SUM(CONVERT(BIGINT, CancelledFlag)) AS CancelledBookings,
       CAST(100.0 * SUM(CONVERT(BIGINT, CancelledFlag)) / NULLIF(COUNT_BIG(*), 0) AS DECIMAL(6, 2)) AS CancellationRatePercent,
       CAST(SUM(CompletedValueCents) / 100.0 AS DECIMAL(19, 2)) AS CompletedValueProxy
FROM dbo.AnalyticalBookings WHERE [Year] = 2016 AND HotelLabel = N'City Hotel';

/* 04 DRILL-DOWN: four levels of the same 2016 arrival calendar. */
SELECT N'YEAR' AS DrillLevel, [Year], COUNT_BIG(*) AS Bookings
FROM dbo.AnalyticalBookings WHERE [Year] = 2016 GROUP BY [Year];
SELECT N'QUARTER' AS DrillLevel, [Year], [Quarter], COUNT_BIG(*) AS Bookings
FROM dbo.AnalyticalBookings WHERE [Year] = 2016
GROUP BY [Year], [Quarter] ORDER BY [Year], [Quarter];
SELECT N'MONTH' AS DrillLevel, [Year], [Quarter], YearMonth, COUNT_BIG(*) AS Bookings
FROM dbo.AnalyticalBookings WHERE [Year] = 2016
GROUP BY [Year], [Quarter], YearMonth ORDER BY [Year], [Quarter], YearMonth;
SELECT N'DAY' AS DrillLevel, [Year], [Quarter], YearMonth, ArrivalDate, COUNT_BIG(*) AS Bookings
FROM dbo.AnalyticalBookings WHERE [Year] = 2016
GROUP BY [Year], [Quarter], YearMonth, ArrivalDate ORDER BY ArrivalDate;

/* 05 ROLL-UP: grouping level 0=month, 1=quarter, 3=year, 7=grand total. */
SELECT N'ROLL-UP' AS Operation, [Year], [Quarter], YearMonth,
       GROUPING_ID([Year], [Quarter], YearMonth) AS GroupingLevel, COUNT_BIG(*) AS Bookings,
       CAST(SUM(CompletedValueCents) / 100.0 AS DECIMAL(19, 2)) AS CompletedValueProxy
FROM dbo.AnalyticalBookings GROUP BY ROLLUP([Year], [Quarter], YearMonth)
ORDER BY GROUPING([Year]), [Year], GROUPING([Quarter]), [Quarter], GROUPING(YearMonth), YearMonth;

/* 06 PIVOT: months in rows; hotels in columns. */
SELECT N'PIVOT MONTH BY HOTEL' AS Operation, YearMonth,
       SUM(CONVERT(BIGINT, CASE WHEN HotelLabel = N'City Hotel' THEN BookingCount ELSE 0 END)) AS CityHotelBookings,
       SUM(CONVERT(BIGINT, CASE WHEN HotelLabel = N'Resort Hotel' THEN BookingCount ELSE 0 END)) AS ResortHotelBookings,
       SUM(CONVERT(BIGINT, BookingCount)) AS TotalBookings
FROM dbo.AnalyticalBookings GROUP BY YearMonth ORDER BY YearMonth;

/* 07 COMPARABLE PERIODS: 2016 Jan–Aug 36796; 2017 Jan–Aug 40687. */
SELECT N'JANUARY-AUGUST COMPARISON' AS Operation, [Year], COUNT_BIG(*) AS Bookings,
       CAST(SUM(CompletedValueCents) / 100.0 AS DECIMAL(19, 2)) AS CompletedValueProxy
FROM dbo.AnalyticalBookings
WHERE [Year] IN (2016, 2017) AND MonthNumber BETWEEN 1 AND 8
GROUP BY [Year] ORDER BY [Year];
GO
