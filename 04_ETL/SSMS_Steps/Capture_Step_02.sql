-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
-- STEP 2: Extract the unchanged CSV and both JSON inputs using SQL Server only.
-- The files must be readable by the SQL Server service. ProjectRoot is the SERVER-visible folder.
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF EXISTS(SELECT 1 FROM etl.RawBooking) OR EXISTS(SELECT 1 FROM dbo.SourceSnapshot)
    THROW 51001, 'Extraction targets are not empty. Use a fresh database for a complete run.', 1;
BEGIN TRANSACTION;
-- Windows accepts an explicit UTF-8 code page. Linux SQL Server rejects the
-- CODEPAGE option; this project database uses a UTF-8 default collation.
DECLARE @BulkCommand NVARCHAR(MAX)=N'BULK INSERT etl.RawBookingImport
FROM ''$(ProjectRoot)/01_Raw_Data/hotels.csv''
WITH (FORMAT=''CSV'',FIRSTROW=2,FIELDQUOTE=''"'',FIELDTERMINATOR='','',ROWTERMINATOR=''0x0a'',TABLOCK,KEEPNULLS,MAXERRORS=0'
 +CASE WHEN (SELECT host_platform FROM sys.dm_os_host_info)=N'Windows' THEN N',CODEPAGE=''65001''' ELSE N'' END+N');';
EXEC sys.sp_executesql @BulkCommand;
IF (SELECT COUNT_BIG(*) FROM etl.RawBooking)<>119390
    THROW 51002, 'The supplied project CSV must contain exactly 119390 source rows.',1;
DECLARE @SnapshotKey VARCHAR(64),@CountryHash VARCHAR(64),@HotelHash VARCHAR(64);
SELECT @SnapshotKey=LOWER(CONVERT(VARCHAR(64),HASHBYTES('SHA2_256',BulkColumn),2))
FROM OPENROWSET(BULK '$(ProjectRoot)/01_Raw_Data/hotels.csv',SINGLE_BLOB) src;
SELECT @CountryHash=LOWER(CONVERT(VARCHAR(64),HASHBYTES('SHA2_256',BulkColumn),2))
FROM OPENROWSET(BULK '$(ProjectRoot)/02_External_Source/worldbank_countries.json',SINGLE_BLOB) src;
SELECT @HotelHash=LOWER(CONVERT(VARCHAR(64),HASHBYTES('SHA2_256',BulkColumn),2))
FROM OPENROWSET(BULK '$(ProjectRoot)/02_External_Source/hotel_reference.json',SINGLE_BLOB) src;
INSERT dbo.SourceSnapshot VALUES (@SnapshotKey,N'hotels.csv',N'https://raw.githubusercontent.com/rfordatascience/tidytuesday/main/data/2020/2020-02-11/hotels.csv',119390,CONVERT(NVARCHAR(40),SYSUTCDATETIME(),127)+N'Z');
INSERT dbo.StagingBooking (SourceRow,SnapshotKey,RawJSON)
SELECT r.SourceRow,@SnapshotKey,(SELECT
COALESCE(r.[hotel],N'') AS [hotel],
COALESCE(r.[is_canceled],N'') AS [is_canceled],
COALESCE(r.[lead_time],N'') AS [lead_time],
COALESCE(r.[arrival_date_year],N'') AS [arrival_date_year],
COALESCE(r.[arrival_date_month],N'') AS [arrival_date_month],
COALESCE(r.[arrival_date_week_number],N'') AS [arrival_date_week_number],
COALESCE(r.[arrival_date_day_of_month],N'') AS [arrival_date_day_of_month],
COALESCE(r.[stays_in_weekend_nights],N'') AS [stays_in_weekend_nights],
COALESCE(r.[stays_in_week_nights],N'') AS [stays_in_week_nights],
COALESCE(r.[adults],N'') AS [adults],
COALESCE(r.[children],N'') AS [children],
COALESCE(r.[babies],N'') AS [babies],
COALESCE(r.[meal],N'') AS [meal],
COALESCE(r.[country],N'') AS [country],
COALESCE(r.[market_segment],N'') AS [market_segment],
COALESCE(r.[distribution_channel],N'') AS [distribution_channel],
COALESCE(r.[is_repeated_guest],N'') AS [is_repeated_guest],
COALESCE(r.[previous_cancellations],N'') AS [previous_cancellations],
COALESCE(r.[previous_bookings_not_canceled],N'') AS [previous_bookings_not_canceled],
COALESCE(r.[reserved_room_type],N'') AS [reserved_room_type],
COALESCE(r.[assigned_room_type],N'') AS [assigned_room_type],
COALESCE(r.[booking_changes],N'') AS [booking_changes],
COALESCE(r.[deposit_type],N'') AS [deposit_type],
COALESCE(r.[agent],N'') AS [agent],
COALESCE(r.[company],N'') AS [company],
COALESCE(r.[days_in_waiting_list],N'') AS [days_in_waiting_list],
COALESCE(r.[customer_type],N'') AS [customer_type],
COALESCE(r.[adr],N'') AS [adr],
COALESCE(r.[required_car_parking_spaces],N'') AS [required_car_parking_spaces],
COALESCE(r.[total_of_special_requests],N'') AS [total_of_special_requests],
COALESCE(r.[reservation_status],N'') AS [reservation_status],
COALESCE(r.[reservation_status_date],N'') AS [reservation_status_date]
FOR JSON PATH,WITHOUT_ARRAY_WRAPPER) FROM etl.RawBooking r;
DECLARE @CountryJSON NVARCHAR(MAX),@HotelJSON NVARCHAR(MAX);
SELECT @CountryJSON=CONVERT(NVARCHAR(MAX),BulkColumn COLLATE Latin1_General_100_BIN2_UTF8) FROM OPENROWSET(BULK '$(ProjectRoot)/02_External_Source/worldbank_countries.json',SINGLE_CLOB) src;
SELECT @HotelJSON=CONVERT(NVARCHAR(MAX),BulkColumn COLLATE Latin1_General_100_BIN2_UTF8) FROM OPENROWSET(BULK '$(ProjectRoot)/02_External_Source/hotel_reference.json',SINGLE_CLOB) src;
IF ISJSON(@CountryJSON)<>1 OR ISJSON(@HotelJSON)<>1 THROW 51003,'Reference inputs must be valid JSON.',1;
IF TRY_CONVERT(INT,JSON_VALUE(@CountryJSON,'$[0].pages'))<>1 THROW 51004,'Country response is incomplete.',1;
INSERT dbo.StagingCountry (CountryCode,RawJSON)
SELECT JSON_VALUE([value],'$.id'),[value] FROM OPENJSON(@CountryJSON,'$[1]');
IF (SELECT COUNT(*) FROM dbo.StagingCountry)<>TRY_CONVERT(INT,JSON_VALUE(@CountryJSON,'$[0].total')) THROW 51005,'Country metadata count mismatch.',1;
SELECT c.CountryCode, JSON_VALUE(c.RawJSON,'$.iso2Code') AS ISO2Code,
       JSON_VALUE(c.RawJSON,'$.name') AS CountryName, JSON_VALUE(c.RawJSON,'$.region.value') AS SourceRegion,
       CONVERT(BIT,CASE WHEN JSON_VALUE(c.RawJSON,'$.region.id')='NA' THEN 1 ELSE 0 END) AS IsAggregate
INTO etl.CountryReference FROM dbo.StagingCountry c;
SELECT JSON_VALUE([value],'$.source_hotel_label') AS SourceHotelLabel,
       JSON_VALUE([value],'$.anonymous_hotel_code') AS HotelCode,
       JSON_VALUE([value],'$.hotel_type') AS HotelType,
       JSON_VALUE([value],'$.location_context') AS DestinationContext,
       JSON_VALUE([value],'$.country') AS DestinationCountry
INTO etl.HotelReference FROM OPENJSON(@HotelJSON,'$.hotels');
IF (SELECT COUNT(*) FROM etl.HotelReference)<>2 OR EXISTS(SELECT SourceHotelLabel FROM etl.HotelReference GROUP BY SourceHotelLabel HAVING COUNT(*)>1)
    THROW 51006,'Hotel mapping must contain the two distinct project hotels.',1;
INSERT dbo.ReferenceSource VALUES
(N'World Bank country metadata',N'https://api.worldbank.org/v2/country?format=json&per_page=400',@CountryHash,(SELECT COUNT(*) FROM dbo.StagingCountry)),
(N'Hotel reference',JSON_VALUE(@HotelJSON,'$.source_url'),@HotelHash,2);
INSERT etl.ExecutionAudit(StepName,SourceRows,OutputRows,Notes) VALUES
(N'02_EXTRACT_CSV',119390,(SELECT COUNT_BIG(*) FROM dbo.StagingBooking),N'BULK INSERT of original CSV; source-row identity assigned during import; raw strings preserved as JSON.'),
(N'02_EXTRACT_JSON',295,(SELECT COUNT_BIG(*) FROM etl.CountryReference WHERE IsAggregate=0),N'OPENROWSET and OPENJSON extracted country metadata and hotel mapping.');
COMMIT TRANSACTION;
SELECT N'CSV extraction' AS StepName,COUNT_BIG(*) AS RawRows FROM etl.RawBooking;
SELECT N'Country JSON extraction' AS StepName,COUNT(*) AS AllMembers,SUM(CONVERT(INT,1-IsAggregate)) AS Countries,SUM(CONVERT(INT,IsAggregate)) AS AggregateMembers FROM etl.CountryReference;
SELECT * FROM etl.HotelReference ORDER BY SourceHotelLabel;
SELECT TOP(5) SourceRow,hotel,arrival_date_year,arrival_date_month,adr,reservation_status FROM etl.RawBooking ORDER BY SourceRow;
SELECT * FROM dbo.ReferenceSource;
GO
