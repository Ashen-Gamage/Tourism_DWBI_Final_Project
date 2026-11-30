-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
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
