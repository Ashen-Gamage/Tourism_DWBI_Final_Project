/* Read-only inspection. Enable SQLCMD mode and set DatabaseName. */
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SELECT N'MartBookingDetail' AS MartObject, N'Booking detail view' AS ObjectPurpose, COUNT_BIG(*) AS RowCount FROM dbo.MartBookingDetail
UNION ALL SELECT N'MartMonthlyRevenue', N'Arrival month × hotel × channel aggregate', COUNT_BIG(*) FROM dbo.MartMonthlyRevenue
UNION ALL SELECT N'AnalyticalBookings', N'Booking detail with dimension labels', COUNT_BIG(*) FROM dbo.AnalyticalBookings;
SELECT TOP (10) * FROM dbo.MartMonthlyRevenue ORDER BY YearMonthSort, HotelKey, ChannelKey;
SELECT TOP (10) * FROM dbo.MartBookingDetail ORDER BY BookingKey;
SELECT N'Bookings' AS Measure, f.Value AS FactTotal, m.Value AS MartTotal,
       CASE WHEN f.Value = m.Value THEN N'PASS' ELSE N'FAIL' END AS Result
FROM (SELECT SUM(CONVERT(BIGINT, BookingCount)) AS Value FROM dbo.FactBooking) f
CROSS JOIN (SELECT SUM(Bookings) AS Value FROM dbo.MartMonthlyRevenue) m
UNION ALL SELECT N'Completed value cents', f.Value, m.Value, CASE WHEN f.Value = m.Value THEN N'PASS' ELSE N'FAIL' END
FROM (SELECT SUM(CompletedValueCents) AS Value FROM dbo.FactBooking) f
CROSS JOIN (SELECT SUM(CompletedValueCents) AS Value FROM dbo.MartMonthlyRevenue) m
UNION ALL SELECT N'Booked stay nights', f.Value, m.Value, CASE WHEN f.Value = m.Value THEN N'PASS' ELSE N'FAIL' END
FROM (SELECT SUM(CONVERT(BIGINT, StayNights)) AS Value FROM dbo.FactBooking) f
CROSS JOIN (SELECT SUM(BookedStayNights) AS Value FROM dbo.MartMonthlyRevenue) m;
SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.MartBookingDetail')) AS DetailedMartViewSQL;
SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.AnalyticalBookings')) AS AnalyticalViewSQL;
GO
