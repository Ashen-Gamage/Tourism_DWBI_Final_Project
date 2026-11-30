-- Run this stage in SSMS SQLCMD mode; keep the query and actual results visible.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar ProjectRoot "C:\Tourism_DWBI_Project"
:ON ERROR EXIT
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
