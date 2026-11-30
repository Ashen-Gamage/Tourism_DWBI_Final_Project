-- Complete SQL-only source pipeline. Enable Query > SQLCMD Mode before executing.
-- Use the individual SSMS_Steps files to capture each stage separately.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
-- STEP 1: Create a separate database for SQL-only ETL. Existing databases are preserved.
USE [master];
GO
IF DB_ID(N'$(DatabaseName)') IS NOT NULL
    THROW 51000, 'Target database already exists. Choose a new database name; no database was changed.', 1;
CREATE DATABASE [$(DatabaseName)] COLLATE Latin1_General_100_BIN2_UTF8;
GO
USE [$(DatabaseName)];
GO
CREATE SCHEMA etl AUTHORIZATION dbo;
GO
CREATE TABLE etl.ExecutionAudit (
    AuditID INT IDENTITY(1,1) PRIMARY KEY, StepName NVARCHAR(128) NOT NULL,
    ExecutedAtUTC DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    SourceRows BIGINT NULL, OutputRows BIGINT NULL, Notes NVARCHAR(2000) NULL
);
CREATE TABLE etl.RawBooking (
    SourceRow INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    [hotel] NVARCHAR(256) NULL,
    [is_canceled] NVARCHAR(256) NULL,
    [lead_time] NVARCHAR(256) NULL,
    [arrival_date_year] NVARCHAR(256) NULL,
    [arrival_date_month] NVARCHAR(256) NULL,
    [arrival_date_week_number] NVARCHAR(256) NULL,
    [arrival_date_day_of_month] NVARCHAR(256) NULL,
    [stays_in_weekend_nights] NVARCHAR(256) NULL,
    [stays_in_week_nights] NVARCHAR(256) NULL,
    [adults] NVARCHAR(256) NULL,
    [children] NVARCHAR(256) NULL,
    [babies] NVARCHAR(256) NULL,
    [meal] NVARCHAR(256) NULL,
    [country] NVARCHAR(256) NULL,
    [market_segment] NVARCHAR(256) NULL,
    [distribution_channel] NVARCHAR(256) NULL,
    [is_repeated_guest] NVARCHAR(256) NULL,
    [previous_cancellations] NVARCHAR(256) NULL,
    [previous_bookings_not_canceled] NVARCHAR(256) NULL,
    [reserved_room_type] NVARCHAR(256) NULL,
    [assigned_room_type] NVARCHAR(256) NULL,
    [booking_changes] NVARCHAR(256) NULL,
    [deposit_type] NVARCHAR(256) NULL,
    [agent] NVARCHAR(256) NULL,
    [company] NVARCHAR(256) NULL,
    [days_in_waiting_list] NVARCHAR(256) NULL,
    [customer_type] NVARCHAR(256) NULL,
    [adr] NVARCHAR(256) NULL,
    [required_car_parking_spaces] NVARCHAR(256) NULL,
    [total_of_special_requests] NVARCHAR(256) NULL,
    [reservation_status] NVARCHAR(256) NULL,
    [reservation_status_date] NVARCHAR(256) NULL
);
GO
CREATE VIEW etl.RawBookingImport AS SELECT [hotel],[is_canceled],[lead_time],[arrival_date_year],[arrival_date_month],[arrival_date_week_number],[arrival_date_day_of_month],[stays_in_weekend_nights],[stays_in_week_nights],[adults],[children],[babies],[meal],[country],[market_segment],[distribution_channel],[is_repeated_guest],[previous_cancellations],[previous_bookings_not_canceled],[reserved_room_type],[assigned_room_type],[booking_changes],[deposit_type],[agent],[company],[days_in_waiting_list],[customer_type],[adr],[required_car_parking_spaces],[total_of_special_requests],[reservation_status],[reservation_status_date] FROM etl.RawBooking;
GO
/*
  Complete Tourism DWBI warehouse schema copy for SQL Server 2019+.

  Source: tourism_dw/sql/schema.sql, tourism_dw/sql/marts.sql and the
  populated output/current/tourism.sqlite, audited read-only.
  Creates all 15 original physical tables and both original views in the
  database selected by the caller. No database is created/dropped and no
  data is loaded by this schema file.

  Every original column, column order, optional field, key relationship,
  UNIQUE constraint, CHECK constraint and explicit index is retained.
  SQL Server primary keys necessarily use NOT NULL; all supplied primary
  key values are non-NULL. All 16 monthly mart fields retain the nullable
  definitions of the original SQLite CREATE TABLE AS SELECT result.

  Keys/counts/indicators use INT; cent amounts and monthly aggregate
  measures use BIGINT to retain SQLite's 64-bit aggregate range. Original
  ISO date and timestamp strings remain text. Unicode text lengths have
  been audited against the complete populated source; generous bounded
  sizes preserve all values. RawJSON and the empty rejected-row Reason
  field use NVARCHAR(MAX), avoiding arbitrary truncation.

  All provenance is included: FactBooking has the original SourceRow and
  SnapshotKey foreign keys in addition to its nine dimensional links.
  No IDENTITY property is added, so imported source keys remain unchanged.
  GO separates each CREATE VIEW into its required independent batch.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;

CREATE TABLE dbo.SourceSnapshot (
    SnapshotKey NVARCHAR(64) NOT NULL,
    SourceFile NVARCHAR(260) NOT NULL,
    SourceURL NVARCHAR(2048) NOT NULL,
    SourceRows INT NOT NULL,
    LoadedAtUTC NVARCHAR(40) NOT NULL,
    CONSTRAINT PK_SourceSnapshot PRIMARY KEY (SnapshotKey),
    CONSTRAINT CK_SourceSnapshot_SourceRows CHECK (SourceRows > 0)
);

CREATE TABLE dbo.StagingBooking (
    SourceRow INT NOT NULL,
    SnapshotKey NVARCHAR(64) NOT NULL,
    RawJSON NVARCHAR(MAX) NOT NULL,
    CONSTRAINT PK_StagingBooking PRIMARY KEY (SourceRow),
    CONSTRAINT FK_StagingBooking_Snapshot FOREIGN KEY (SnapshotKey) REFERENCES dbo.SourceSnapshot(SnapshotKey)
);

CREATE TABLE dbo.ReferenceSource (
    SourceName NVARCHAR(128) NOT NULL,
    SourceURL NVARCHAR(2048) NOT NULL,
    SHA256 NVARCHAR(64) NOT NULL,
    SourceRows INT NOT NULL,
    CONSTRAINT PK_ReferenceSource PRIMARY KEY (SourceName)
);

CREATE TABLE dbo.StagingCountry (
    CountryCode NVARCHAR(16) NOT NULL,
    RawJSON NVARCHAR(MAX) NOT NULL,
    CONSTRAINT PK_StagingCountry PRIMARY KEY (CountryCode)
);

CREATE TABLE dbo.RejectedBooking (
    SourceRow INT NOT NULL,
    Reason NVARCHAR(MAX) NOT NULL,
    CONSTRAINT PK_RejectedBooking PRIMARY KEY (SourceRow),
    CONSTRAINT FK_RejectedBooking_SourceRow FOREIGN KEY (SourceRow) REFERENCES dbo.StagingBooking(SourceRow)
);

CREATE TABLE dbo.DataQualityIssue (
    IssueKey INT NOT NULL,
    SourceRow INT NOT NULL,
    IssueCode NVARCHAR(64) NOT NULL,
    Detail NVARCHAR(512) NOT NULL,
    CONSTRAINT PK_DataQualityIssue PRIMARY KEY (IssueKey),
    CONSTRAINT FK_DataQualityIssue_SourceRow FOREIGN KEY (SourceRow) REFERENCES dbo.StagingBooking(SourceRow)
);

CREATE TABLE dbo.DimDate (
    DateKey INT NOT NULL,
    FullDate NVARCHAR(10) NOT NULL,
    [Year] INT NOT NULL,
    [Quarter] NVARCHAR(8) NOT NULL,
    QuarterNumber INT NOT NULL,
    MonthNumber INT NOT NULL,
    MonthName NVARCHAR(20) NOT NULL,
    YearMonth NVARCHAR(7) NOT NULL,
    YearMonthSort INT NOT NULL,
    DayOfMonth INT NOT NULL,
    ISOWeek INT NOT NULL,
    DayName NVARCHAR(20) NOT NULL,
    IsWeekend INT NOT NULL,
    CONSTRAINT PK_DimDate PRIMARY KEY (DateKey),
    CONSTRAINT UQ_DimDate_FullDate UNIQUE (FullDate)
);

CREATE TABLE dbo.DimHotel (
    HotelKey INT NOT NULL,
    HotelCode NVARCHAR(16) NOT NULL,
    HotelLabel NVARCHAR(64) NOT NULL,
    HotelType NVARCHAR(32) NOT NULL,
    DestinationContext NVARCHAR(128) NOT NULL,
    DestinationCountry NVARCHAR(128) NOT NULL,
    CONSTRAINT PK_DimHotel PRIMARY KEY (HotelKey),
    CONSTRAINT UQ_DimHotel_HotelCode UNIQUE (HotelCode),
    CONSTRAINT UQ_DimHotel_HotelLabel UNIQUE (HotelLabel)
);

CREATE TABLE dbo.DimGuestOrigin (
    OriginKey INT NOT NULL,
    CountryCode NVARCHAR(16) NOT NULL,
    CountryName NVARCHAR(256) NOT NULL,
    SourceRegion NVARCHAR(128) NOT NULL,
    MatchMethod NVARCHAR(64) NOT NULL,
    CONSTRAINT PK_DimGuestOrigin PRIMARY KEY (OriginKey),
    CONSTRAINT UQ_DimGuestOrigin_CountryCode UNIQUE (CountryCode)
);

CREATE TABLE dbo.DimGuestProfile (
    GuestProfileKey INT NOT NULL,
    CustomerType NVARCHAR(64) NOT NULL,
    IsRepeatedGuest INT NOT NULL,
    GuestHistory NVARCHAR(64) NOT NULL,
    CONSTRAINT PK_DimGuestProfile PRIMARY KEY (GuestProfileKey),
    CONSTRAINT UQ_DimGuestProfile_Category UNIQUE (CustomerType, IsRepeatedGuest),
    CONSTRAINT CK_DimGuestProfile_IsRepeatedGuest CHECK (IsRepeatedGuest IN (0, 1))
);

CREATE TABLE dbo.DimBookingChannel (
    ChannelKey INT NOT NULL,
    MarketSegment NVARCHAR(64) NOT NULL,
    DistributionChannel NVARCHAR(64) NOT NULL,
    CONSTRAINT PK_DimBookingChannel PRIMARY KEY (ChannelKey),
    CONSTRAINT UQ_DimBookingChannel_Category UNIQUE (MarketSegment, DistributionChannel)
);

CREATE TABLE dbo.DimReservationStatus (
    StatusKey INT NOT NULL,
    ReservationStatus NVARCHAR(32) NOT NULL,
    CONSTRAINT PK_DimReservationStatus PRIMARY KEY (StatusKey),
    CONSTRAINT UQ_DimReservationStatus_Status UNIQUE (ReservationStatus)
);

CREATE TABLE dbo.DimLeadTime (
    LeadTimeKey INT NOT NULL,
    LeadTimeBand NVARCHAR(32) NOT NULL,
    BandSort INT NOT NULL,
    MinimumDays INT NOT NULL,
    MaximumDays INT NULL,
    CONSTRAINT PK_DimLeadTime PRIMARY KEY (LeadTimeKey),
    CONSTRAINT UQ_DimLeadTime_Band UNIQUE (LeadTimeBand)
);

CREATE TABLE dbo.FactBooking (
    BookingKey INT NOT NULL,
    SourceRow INT NOT NULL,
    SnapshotKey NVARCHAR(64) NOT NULL,
    ArrivalDateKey INT NOT NULL,
    InferredBookingDateKey INT NOT NULL,
    StatusDateKey INT NOT NULL,
    HotelKey INT NOT NULL,
    OriginKey INT NOT NULL,
    GuestProfileKey INT NOT NULL,
    ChannelKey INT NOT NULL,
    StatusKey INT NOT NULL,
    LeadTimeKey INT NOT NULL,
    BookingCount INT NOT NULL,
    CancelledFlag INT NOT NULL,
    IsCompleted INT NOT NULL,
    IsNoShow INT NOT NULL,
    StayNights INT NOT NULL,
    LeadTimeDays INT NOT NULL,
    Adults INT NOT NULL,
    Children INT NULL,
    Babies INT NOT NULL,
    GuestInstances INT NULL,
    ADRCents BIGINT NOT NULL,
    IsValueEligible INT NOT NULL,
    EstimatedValueCents BIGINT NULL,
    CompletedValueCents BIGINT NOT NULL,
    EligibleNights INT NOT NULL,
    CompletedNights INT NOT NULL,
    MissingChildren INT NOT NULL,
    ZeroGuests INT NOT NULL,
    ZeroNights INT NOT NULL,
    NegativeADR INT NOT NULL,
    HighADR INT NOT NULL,
    UnknownOrigin INT NOT NULL,
    UnmappedOrigin INT NOT NULL,
    HasQualityFlag INT NOT NULL,
    ReservedRoomType NVARCHAR(16) NOT NULL,
    AssignedRoomType NVARCHAR(16) NOT NULL,
    Meal NVARCHAR(32) NOT NULL,
    DepositType NVARCHAR(32) NOT NULL,
    AgentCode NVARCHAR(64) NOT NULL,
    CompanyCode NVARCHAR(64) NOT NULL,
    BookingChanges INT NOT NULL,
    SpecialRequests INT NOT NULL,
    CONSTRAINT PK_FactBooking PRIMARY KEY (BookingKey),
    CONSTRAINT UQ_FactBooking_SourceRow UNIQUE (SourceRow),
    CONSTRAINT FK_FactBooking_SourceRow FOREIGN KEY (SourceRow) REFERENCES dbo.StagingBooking(SourceRow),
    CONSTRAINT FK_FactBooking_Snapshot FOREIGN KEY (SnapshotKey) REFERENCES dbo.SourceSnapshot(SnapshotKey),
    CONSTRAINT FK_FactBooking_ArrivalDate FOREIGN KEY (ArrivalDateKey) REFERENCES dbo.DimDate(DateKey),
    CONSTRAINT FK_FactBooking_InferredBookingDate FOREIGN KEY (InferredBookingDateKey) REFERENCES dbo.DimDate(DateKey),
    CONSTRAINT FK_FactBooking_StatusDate FOREIGN KEY (StatusDateKey) REFERENCES dbo.DimDate(DateKey),
    CONSTRAINT FK_FactBooking_Hotel FOREIGN KEY (HotelKey) REFERENCES dbo.DimHotel(HotelKey),
    CONSTRAINT FK_FactBooking_GuestOrigin FOREIGN KEY (OriginKey) REFERENCES dbo.DimGuestOrigin(OriginKey),
    CONSTRAINT FK_FactBooking_GuestProfile FOREIGN KEY (GuestProfileKey) REFERENCES dbo.DimGuestProfile(GuestProfileKey),
    CONSTRAINT FK_FactBooking_BookingChannel FOREIGN KEY (ChannelKey) REFERENCES dbo.DimBookingChannel(ChannelKey),
    CONSTRAINT FK_FactBooking_ReservationStatus FOREIGN KEY (StatusKey) REFERENCES dbo.DimReservationStatus(StatusKey),
    CONSTRAINT FK_FactBooking_LeadTime FOREIGN KEY (LeadTimeKey) REFERENCES dbo.DimLeadTime(LeadTimeKey),
    CONSTRAINT CK_FactBooking_BookingCount CHECK (BookingCount = 1),
    CONSTRAINT CK_FactBooking_CancelledFlag CHECK (CancelledFlag IN (0, 1)),
    CONSTRAINT CK_FactBooking_IsCompleted CHECK (IsCompleted IN (0, 1)),
    CONSTRAINT CK_FactBooking_IsNoShow CHECK (IsNoShow IN (0, 1)),
    CONSTRAINT CK_FactBooking_StayNights CHECK (StayNights >= 0),
    CONSTRAINT CK_FactBooking_LeadTimeDays CHECK (LeadTimeDays >= 0),
    CONSTRAINT CK_FactBooking_Adults CHECK (Adults >= 0),
    CONSTRAINT CK_FactBooking_Children CHECK (Children >= 0),
    CONSTRAINT CK_FactBooking_Babies CHECK (Babies >= 0),
    CONSTRAINT CK_FactBooking_IsValueEligible CHECK (IsValueEligible IN (0, 1)),
    CONSTRAINT CK_FactBooking_GuestInstances CHECK (GuestInstances IS NULL OR GuestInstances >= 0),
    CONSTRAINT CK_FactBooking_ValueEligibility CHECK (
        (IsValueEligible = 1 AND EstimatedValueCents IS NOT NULL) OR
        (IsValueEligible = 0 AND EstimatedValueCents IS NULL)
    ),
    CONSTRAINT CK_FactBooking_CompletedValueCents CHECK (CompletedValueCents >= 0)
);

CREATE INDEX IX_FactBooking_Arrival ON dbo.FactBooking(ArrivalDateKey);
CREATE INDEX IX_FactBooking_HotelChannel ON dbo.FactBooking(HotelKey, ChannelKey);
CREATE INDEX IX_FactBooking_Origin ON dbo.FactBooking(OriginKey);

CREATE INDEX IX_DataQuality_SourceRow ON dbo.DataQualityIssue(SourceRow);

CREATE TABLE dbo.MartMonthlyRevenue (
    YearMonth NVARCHAR(7) NULL,
    YearMonthSort INT NULL,
    HotelKey INT NULL,
    ChannelKey INT NULL,
    Bookings BIGINT NULL,
    CancelledBookings BIGINT NULL,
    CompletedBookings BIGINT NULL,
    NoShows BIGINT NULL,
    BookedStayNights BIGINT NULL,
    CompletedNights BIGINT NULL,
    ValueEligibleBookings BIGINT NULL,
    EstimatedValueCents BIGINT NULL,
    CompletedValueCents BIGINT NULL,
    EligibleNights BIGINT NULL,
    LeadTimeDaysTotal BIGINT NULL,
    FlaggedBookings BIGINT NULL
);
CREATE UNIQUE INDEX UX_MonthlyMart ON dbo.MartMonthlyRevenue(YearMonth, HotelKey, ChannelKey);
GO

CREATE VIEW dbo.MartBookingDetail AS
SELECT BookingKey, ArrivalDateKey, InferredBookingDateKey, StatusDateKey,
       HotelKey, OriginKey, GuestProfileKey, ChannelKey, StatusKey, LeadTimeKey,
       BookingCount, CancelledFlag, IsCompleted, IsNoShow, StayNights, LeadTimeDays,
       GuestInstances, ADRCents, IsValueEligible, EstimatedValueCents, CompletedValueCents,
       EligibleNights, CompletedNights, HasQualityFlag, HighADR
FROM dbo.FactBooking;
GO

CREATE VIEW dbo.AnalyticalBookings AS
SELECT f.*, d.FullDate AS ArrivalDate, d.[Year], d.[Quarter], d.MonthNumber, d.MonthName, d.YearMonth,
       h.HotelLabel, h.DestinationContext, o.CountryCode, o.CountryName, o.SourceRegion,
       g.CustomerType, g.GuestHistory, c.MarketSegment, c.DistributionChannel,
       s.ReservationStatus, l.LeadTimeBand, l.BandSort
FROM dbo.FactBooking f
JOIN dbo.DimDate d ON f.ArrivalDateKey = d.DateKey
JOIN dbo.DimHotel h ON f.HotelKey = h.HotelKey
JOIN dbo.DimGuestOrigin o ON f.OriginKey = o.OriginKey
JOIN dbo.DimGuestProfile g ON f.GuestProfileKey = g.GuestProfileKey
JOIN dbo.DimBookingChannel c ON f.ChannelKey = c.ChannelKey
JOIN dbo.DimReservationStatus s ON f.StatusKey = s.StatusKey
JOIN dbo.DimLeadTime l ON f.LeadTimeKey = l.LeadTimeKey;
GO

GO
INSERT INTO etl.ExecutionAudit (StepName,Notes) VALUES(N'01_DATABASE_SETUP',N'Fresh SQL database and raw CSV import table created; original databases preserved.');
SELECT DB_NAME() AS DatabaseName, SERVERPROPERTY('ProductVersion') AS SQLVersion, N'SQL-only ETL ready' AS SetupStatus;
SELECT COUNT(*) AS WarehouseTables FROM sys.tables WHERE schema_id=SCHEMA_ID(N'dbo');
SELECT COUNT(*) AS TrustedForeignKeys FROM sys.foreign_keys WHERE is_disabled=0 AND is_not_trusted=0;
GO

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

/* Step 04 - transform the raw JSON into typed, auditable booking observations.
   SQL only: all parsing, cleaning, dates, flags and value rules execute here.
   The working table is created once; a rerun never silently overwrites a run. */
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'dbo.StagingBooking',N'U') IS NULL OR OBJECT_ID(N'dbo.RejectedBooking',N'U') IS NULL
    THROW 51040, 'Create the schema and extract the sources before transformation.', 1;
IF SCHEMA_ID(N'etl') IS NULL
    THROW 51041, 'The etl schema is missing; run the schema creation step first.', 1;
IF OBJECT_ID(N'etl.CleanBooking',N'U') IS NOT NULL
    THROW 51042, 'etl.CleanBooking already exists. Use a fresh database for a new full-snapshot run.', 1;
IF EXISTS (SELECT 1 FROM dbo.RejectedBooking)
    THROW 51043, 'RejectedBooking already contains a run; transformation will not overwrite it.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.StagingBooking)
    THROW 51044, 'There are no extracted booking observations to transform.', 1;
IF EXISTS (SELECT 1 FROM dbo.StagingBooking WHERE ISJSON(RawJSON)<>1)
    THROW 51045, 'Malformed staging JSON detected; transformation stopped.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    /* 04A. Read the original strings; staging and its source row numbers stay intact. */
    ;WITH raw_fields AS
    (
        SELECT s.SourceRow,s.SnapshotKey,
               LTRIM(RTRIM(p.hotel)) AS HotelLabel,
               LTRIM(RTRIM(p.reservation_status)) AS ReservationStatus,
               LOWER(LTRIM(RTRIM(p.arrival_date_month))) AS ArrivalMonthName,
               LTRIM(RTRIM(p.reservation_status_date)) AS RawStatusDate,
               p.is_canceled,p.is_repeated_guest,p.lead_time,p.arrival_date_year,
               p.arrival_date_day_of_month,p.stays_in_weekend_nights,p.stays_in_week_nights,
               p.adults AS RawAdults,p.children AS RawChildren,p.babies AS RawBabies,
               p.adr,p.booking_changes,p.total_of_special_requests,
               p.country,p.customer_type,p.market_segment,p.distribution_channel,
               p.reserved_room_type,p.assigned_room_type,p.meal,p.deposit_type,p.agent,p.company
        FROM dbo.StagingBooking AS s
        CROSS APPLY OPENJSON(s.RawJSON) WITH
        (
            hotel nvarchar(100),reservation_status nvarchar(100),
            arrival_date_month nvarchar(100),reservation_status_date nvarchar(100),
            is_canceled nvarchar(100),is_repeated_guest nvarchar(100),lead_time nvarchar(100),
            arrival_date_year nvarchar(100),arrival_date_day_of_month nvarchar(100),
            stays_in_weekend_nights nvarchar(100),stays_in_week_nights nvarchar(100),
            adults nvarchar(100),children nvarchar(100),babies nvarchar(100),adr nvarchar(100),
            booking_changes nvarchar(100),total_of_special_requests nvarchar(100),
            country nvarchar(100),customer_type nvarchar(100),market_segment nvarchar(100),
            distribution_channel nvarchar(100),reserved_room_type nvarchar(100),
            assigned_room_type nvarchar(100),meal nvarchar(100),deposit_type nvarchar(100),
            agent nvarchar(100),company nvarchar(100)
        ) AS p
    ), decimals AS
    (
        SELECT r.*,
            CASE WHEN UPPER(LTRIM(RTRIM(is_canceled))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),is_canceled) END AS nCancelled,
            CASE WHEN UPPER(LTRIM(RTRIM(is_repeated_guest))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),is_repeated_guest) END AS nRepeated,
            CASE WHEN UPPER(LTRIM(RTRIM(lead_time))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),lead_time) END AS nLead,
            CASE WHEN UPPER(LTRIM(RTRIM(arrival_date_year))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),arrival_date_year) END AS nYear,
            CASE WHEN UPPER(LTRIM(RTRIM(arrival_date_day_of_month))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),arrival_date_day_of_month) END AS nDay,
            CASE WHEN UPPER(LTRIM(RTRIM(stays_in_weekend_nights))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),stays_in_weekend_nights) END AS nWeekend,
            CASE WHEN UPPER(LTRIM(RTRIM(stays_in_week_nights))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),stays_in_week_nights) END AS nWeek,
            CASE WHEN UPPER(LTRIM(RTRIM(RawAdults))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),RawAdults) END AS nAdults,
            CASE WHEN RawChildren IS NULL OR UPPER(LTRIM(RTRIM(RawChildren))) IN
                 (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),RawChildren) END AS nChildren,
            CASE WHEN UPPER(LTRIM(RTRIM(RawBabies))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),RawBabies) END AS nBabies,
            CASE WHEN UPPER(LTRIM(RTRIM(adr))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),adr) END AS nADR,
            CASE WHEN UPPER(LTRIM(RTRIM(booking_changes))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),booking_changes) END AS nChanges,
            CASE WHEN UPPER(LTRIM(RTRIM(total_of_special_requests))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN NULL
                 ELSE TRY_CONVERT(decimal(28,8),total_of_special_requests) END AS nRequests,
            CASE WHEN RawChildren IS NULL OR UPPER(LTRIM(RTRIM(RawChildren))) IN
                 (N'',N'NA',N'N/A',N'NULL',N'NAN') THEN 1 ELSE 0 END AS ChildrenMissingToken,
            CASE ArrivalMonthName
                 WHEN N'january' THEN 1 WHEN N'february' THEN 2 WHEN N'march' THEN 3
                 WHEN N'april' THEN 4 WHEN N'may' THEN 5 WHEN N'june' THEN 6
                 WHEN N'july' THEN 7 WHEN N'august' THEN 8 WHEN N'september' THEN 9
                 WHEN N'october' THEN 10 WHEN N'november' THEN 11 WHEN N'december' THEN 12 END AS MonthNumber
        FROM raw_fields AS r
    ), typed AS
    (
        /* SQL ROUND uses half away from zero, matching Decimal ROUND_HALF_UP cents. */
        SELECT d.*,
            CASE WHEN nCancelled=ROUND(nCancelled,0,1) THEN TRY_CONVERT(int,nCancelled) END AS CancelledFlag,
            CASE WHEN nRepeated=ROUND(nRepeated,0,1) THEN TRY_CONVERT(int,nRepeated) END AS IsRepeatedGuest,
            CASE WHEN nLead=ROUND(nLead,0,1) THEN TRY_CONVERT(int,nLead) END AS LeadTimeDays,
            CASE WHEN nYear=ROUND(nYear,0,1) THEN TRY_CONVERT(int,nYear) END AS ArrivalYear,
            CASE WHEN nDay=ROUND(nDay,0,1) THEN TRY_CONVERT(int,nDay) END AS ArrivalDay,
            CASE WHEN nWeekend=ROUND(nWeekend,0,1) THEN TRY_CONVERT(int,nWeekend) END AS WeekendNights,
            CASE WHEN nWeek=ROUND(nWeek,0,1) THEN TRY_CONVERT(int,nWeek) END AS WeekNights,
            CASE WHEN nAdults=ROUND(nAdults,0,1) THEN TRY_CONVERT(int,nAdults) END AS Adults,
            CASE WHEN nChildren=ROUND(nChildren,0,1) THEN TRY_CONVERT(int,nChildren) END AS Children,
            CASE WHEN nBabies=ROUND(nBabies,0,1) THEN TRY_CONVERT(int,nBabies) END AS Babies,
            CASE WHEN nChanges=ROUND(nChanges,0,1) THEN TRY_CONVERT(int,nChanges) END AS BookingChanges,
            CASE WHEN nRequests=ROUND(nRequests,0,1) THEN TRY_CONVERT(int,nRequests) END AS SpecialRequests,
            TRY_CONVERT(bigint,ROUND(nADR*CONVERT(decimal(3,0),100),0)) AS ADRCents
        FROM decimals AS d
    ), dates_and_categories AS
    (
        /* Unknown children are not guessed; missing agent/company is not applicable. */
        SELECT t.*,
            CASE WHEN ArrivalYear BETWEEN 1 AND 9999 AND ArrivalDay BETWEEN 1 AND 31 AND MonthNumber IS NOT NULL
                 THEN TRY_CONVERT(date,CONCAT(RIGHT(N'0000'+CONVERT(nvarchar(10),ArrivalYear),4),N'-',
                      RIGHT(N'00'+CONVERT(nvarchar(2),MonthNumber),2),N'-',
                      RIGHT(N'00'+CONVERT(nvarchar(2),ArrivalDay),2)),23) END AS ArrivalDate,
            TRY_CONVERT(date,RawStatusDate,23) AS StatusDate,
            TRY_CONVERT(int,CONVERT(bigint,WeekendNights)+WeekNights) AS StayNights,
            CASE WHEN ChildrenMissingToken=1 THEN NULL
                 ELSE TRY_CONVERT(int,CONVERT(bigint,Adults)+Children+Babies) END AS GuestInstances,
            CASE WHEN country IS NULL OR UPPER(LTRIM(RTRIM(country))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(country)) END AS CountryCode,
            CASE WHEN customer_type IS NULL OR UPPER(LTRIM(RTRIM(customer_type))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(customer_type)) END AS CustomerType,
            CASE WHEN market_segment IS NULL OR UPPER(LTRIM(RTRIM(market_segment))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(market_segment)) END AS MarketSegment,
            CASE WHEN distribution_channel IS NULL OR UPPER(LTRIM(RTRIM(distribution_channel))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(distribution_channel)) END AS DistributionChannel,
            CASE WHEN reserved_room_type IS NULL OR UPPER(LTRIM(RTRIM(reserved_room_type))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(reserved_room_type)) END AS ReservedRoomType,
            CASE WHEN assigned_room_type IS NULL OR UPPER(LTRIM(RTRIM(assigned_room_type))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(assigned_room_type)) END AS AssignedRoomType,
            CASE WHEN meal IS NULL OR UPPER(LTRIM(RTRIM(meal))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(meal)) END AS Meal,
            CASE WHEN deposit_type IS NULL OR UPPER(LTRIM(RTRIM(deposit_type))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Unknown' ELSE LTRIM(RTRIM(deposit_type)) END AS DepositType,
            CASE WHEN agent IS NULL OR UPPER(LTRIM(RTRIM(agent))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Not applicable' ELSE LTRIM(RTRIM(agent)) END AS AgentCode,
            CASE WHEN company IS NULL OR UPPER(LTRIM(RTRIM(company))) IN (N'',N'NA',N'N/A',N'NULL',N'NAN')
                 THEN N'Not applicable' ELSE LTRIM(RTRIM(company)) END AS CompanyCode
        FROM typed AS t
    ), derived AS
    (
        /* The inferred date is an analytical estimate, not a recorded transaction date. */
        SELECT d.*,
            CASE WHEN LeadTimeDays>=0 AND ArrivalDate IS NOT NULL AND
                      LeadTimeDays<=DATEDIFF(day,CONVERT(date,'00010101',112),ArrivalDate)
                 THEN DATEADD(day,-LeadTimeDays,ArrivalDate) END AS InferredBookingDate,
            CASE WHEN ReservationStatus COLLATE Latin1_General_100_BIN2=N'Check-Out' THEN 1 ELSE 0 END AS IsCompleted,
            CASE WHEN ReservationStatus COLLATE Latin1_General_100_BIN2=N'No-Show' THEN 1 ELSE 0 END AS IsNoShow,
            CASE WHEN nADR>=0 AND StayNights>0 AND GuestInstances>0 THEN 1 ELSE 0 END AS IsValueEligible,
            ChildrenMissingToken AS MissingChildren,
            CASE WHEN GuestInstances=0 THEN 1 ELSE 0 END AS ZeroGuests,
            CASE WHEN StayNights=0 THEN 1 ELSE 0 END AS ZeroNights,
            CASE WHEN nADR<0 THEN 1 ELSE 0 END AS NegativeADR,
            CASE WHEN nADR>1000 THEN 1 ELSE 0 END AS HighADR,
            CASE WHEN CountryCode COLLATE Latin1_General_100_BIN2=N'Unknown' THEN 1 ELSE 0 END AS UnknownOrigin
        FROM dates_and_categories AS d
    ), valued AS
    (
        SELECT d.*,
            CASE WHEN IsValueEligible=1 THEN
                 TRY_CONVERT(bigint,CONVERT(decimal(28,0),ADRCents)*StayNights) END AS EstimatedValueCents
        FROM derived AS d
    ), validated AS
    (
        /* Separate structural rejection from retained quality-review flags. */
        SELECT v.*,
            CAST(CASE
              WHEN HotelLabel IS NULL OR HotelLabel COLLATE Latin1_General_100_BIN2 NOT IN (N'City Hotel',N'Resort Hotel') THEN N'Unmapped hotel'
              WHEN CancelledFlag IS NULL THEN N'Expected integer: is_canceled'
              WHEN IsRepeatedGuest IS NULL THEN N'Expected integer: is_repeated_guest'
              WHEN LeadTimeDays IS NULL THEN N'Expected integer: lead_time'
              WHEN ArrivalYear IS NULL THEN N'Expected integer: arrival_date_year'
              WHEN ArrivalDay IS NULL THEN N'Expected integer: arrival_date_day_of_month'
              WHEN WeekendNights IS NULL THEN N'Expected integer: stays_in_weekend_nights'
              WHEN WeekNights IS NULL THEN N'Expected integer: stays_in_week_nights'
              WHEN Adults IS NULL THEN N'Expected integer: adults'
              WHEN Babies IS NULL THEN N'Expected integer: babies'
              WHEN BookingChanges IS NULL THEN N'Expected integer: booking_changes'
              WHEN SpecialRequests IS NULL THEN N'Expected integer: total_of_special_requests'
              WHEN CancelledFlag<0 OR IsRepeatedGuest<0 OR LeadTimeDays<0 OR ArrivalYear<0 OR ArrivalDay<0
                   OR WeekendNights<0 OR WeekNights<0 OR Adults<0 OR Babies<0 OR BookingChanges<0 OR SpecialRequests<0 THEN N'Negative count'
              WHEN ChildrenMissingToken=0 AND Children IS NULL THEN N'Expected integer: children'
              WHEN Children<0 THEN N'Negative children'
              WHEN CancelledFlag NOT IN (0,1) OR IsRepeatedGuest NOT IN (0,1) THEN N'Invalid binary flag'
              WHEN ReservationStatus IS NULL OR ReservationStatus COLLATE Latin1_General_100_BIN2 NOT IN (N'Check-Out',N'Canceled',N'No-Show') THEN N'Unknown reservation status'
              WHEN CancelledFlag<>CASE WHEN ReservationStatus COLLATE Latin1_General_100_BIN2=N'Check-Out' THEN 0 ELSE 1 END THEN N'Reservation status and cancellation flag disagree'
              WHEN ArrivalDate IS NULL THEN N'Invalid arrival date'
              WHEN StatusDate IS NULL THEN N'Invalid reservation status date'
              WHEN InferredBookingDate IS NULL THEN N'Inferred booking date outside SQL date range'
              WHEN nADR IS NULL THEN N'Missing or invalid ADR'
              WHEN ADRCents IS NULL THEN N'ADR cents outside SQL bigint range'
              WHEN StayNights IS NULL THEN N'Stay nights outside SQL integer range'
              WHEN ChildrenMissingToken=0 AND GuestInstances IS NULL THEN N'Guest total outside SQL integer range'
              WHEN IsValueEligible=1 AND EstimatedValueCents IS NULL THEN N'Estimated value outside SQL bigint range'
              ELSE NULL END AS nvarchar(500)) AS RejectionReason
        FROM valued AS v
    )
    SELECT SourceRow,SnapshotKey,HotelLabel,ReservationStatus,
           ArrivalDate,InferredBookingDate,StatusDate,
           CancelledFlag,IsRepeatedGuest,LeadTimeDays,Adults,Children,Babies,
           StayNights,GuestInstances,ADRCents,IsCompleted,IsNoShow,IsValueEligible,
           EstimatedValueCents,
           CAST(CASE WHEN IsCompleted=1 AND IsValueEligible=1 THEN EstimatedValueCents ELSE 0 END AS bigint) AS CompletedValueCents,
           CASE WHEN IsValueEligible=1 THEN StayNights ELSE 0 END AS EligibleNights,
           CASE WHEN IsCompleted=1 THEN StayNights ELSE 0 END AS CompletedNights,
           MissingChildren,ZeroGuests,ZeroNights,NegativeADR,HighADR,UnknownOrigin,
           CountryCode,CustomerType,MarketSegment,DistributionChannel,
           ReservedRoomType,AssignedRoomType,Meal,DepositType,AgentCode,CompanyCode,
           BookingChanges,SpecialRequests,
           CAST(CASE WHEN RejectionReason IS NULL THEN 1 ELSE 0 END AS bit) AS IsValid,
           RejectionReason
    INTO etl.CleanBooking
    FROM validated;

    CREATE UNIQUE CLUSTERED INDEX IX_CleanBooking_SourceRow ON etl.CleanBooking(SourceRow);

    /* 04B. Record only failed structural rules; flagged valid observations stay eligible for loading. */
    INSERT dbo.RejectedBooking(SourceRow,Reason)
    SELECT SourceRow,RejectionReason FROM etl.CleanBooking WHERE IsValid=0;

    IF NOT EXISTS (SELECT 1 FROM etl.CleanBooking WHERE IsValid=1)
        THROW 51046, 'No valid booking observations remain; transformation rolled back.', 1;
    IF (SELECT COUNT_BIG(*) FROM etl.CleanBooking) <> (SELECT COUNT_BIG(*) FROM dbo.StagingBooking)
        THROW 51047, 'Transformation row reconciliation failed.', 1;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

/* 04C. Screenshot evidence: row reconciliation, cleaned samples, flags and value formulas. */
SELECT N'04C - transformation reconciliation' AS EvidenceStep,
       (SELECT COUNT_BIG(*) FROM dbo.StagingBooking) AS ExtractedRows,
       COUNT_BIG(*) AS TransformedRows,
       SUM(CONVERT(bigint,IsValid)) AS AcceptedRows,
       SUM(CONVERT(bigint,CASE WHEN IsValid=0 THEN 1 ELSE 0 END)) AS RejectedRows,
       N'Repeated source observations are retained; missing children are not imputed.' AS TransformationRule
FROM etl.CleanBooking;

SELECT N'04C - retained quality flags' AS EvidenceStep,
       SUM(CONVERT(bigint,MissingChildren)) AS MissingChildren,
       SUM(CONVERT(bigint,ZeroGuests)) AS ZeroGuests,
       SUM(CONVERT(bigint,ZeroNights)) AS ZeroNights,
       SUM(CONVERT(bigint,NegativeADR)) AS NegativeADR,
       SUM(CONVERT(bigint,HighADR)) AS HighADR,
       SUM(CONVERT(bigint,UnknownOrigin)) AS UnknownOrigin,
       SUM(CONVERT(bigint,CASE WHEN MissingChildren+ZeroGuests+ZeroNights+NegativeADR+HighADR+UnknownOrigin>0 THEN 1 ELSE 0 END)) AS FlaggedValidBookings
FROM etl.CleanBooking WHERE IsValid=1;

SELECT TOP (10) N'04C - transformed sample' AS EvidenceStep,
       SourceRow,HotelLabel,ArrivalDate,InferredBookingDate,StatusDate,
       LeadTimeDays,Adults,Children,Babies,StayNights,GuestInstances,ADRCents,
       IsValueEligible,EstimatedValueCents,CompletedValueCents,
       CountryCode,AgentCode,CompanyCode,IsValid
FROM etl.CleanBooking ORDER BY SourceRow;

SELECT N'04C - value calculation evidence' AS EvidenceStep,
       COUNT_BIG(*) AS AcceptedRows,
       SUM(CONVERT(bigint,IsCompleted)) AS CompletedBookings,
       SUM(CONVERT(bigint,CancelledFlag)) AS CancelledBookings,
       SUM(CONVERT(bigint,StayNights)) AS BookedStayNights,
       SUM(CONVERT(bigint,IsValueEligible)) AS ValueEligibleBookings,
       SUM(EstimatedValueCents) AS EstimatedValueCents,
       SUM(CompletedValueCents) AS CompletedValueCents,
       SUM(CONVERT(bigint,CASE WHEN IsValueEligible=1 AND
           (EstimatedValueCents<>ADRCents*CONVERT(bigint,StayNights) OR StayNights<=0 OR GuestInstances<=0 OR ADRCents<0)
           THEN 1 ELSE 0 END)) AS EligibleFormulaViolations,
       SUM(CONVERT(bigint,CASE WHEN IsValueEligible=0 AND EstimatedValueCents IS NOT NULL THEN 1 ELSE 0 END)) AS IneligibleValueViolations
FROM etl.CleanBooking WHERE IsValid=1;

SELECT N'04C - rejected structural observations' AS EvidenceStep,SourceRow,Reason
FROM dbo.RejectedBooking ORDER BY SourceRow;
GO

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

-- Run 10_Backup_Database.sql separately after validation.
