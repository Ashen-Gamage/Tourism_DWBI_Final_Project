# SQL Server data dictionary

This dictionary describes the SQL-only package. Business table types, nullability and keys below are read from `Full_Warehouse_Schema.sql`. Data extraction and transformations run in `04_ETL`.

## Source fields and mapping

The raw 32-column CSV is preserved in staging. Fields not used by the dimensional model remain available in RawJSON; they are not silently discarded from the source evidence.

| Source field | Meaning | Target |
|---|---|---|
| hotel | Anonymous City or Resort hotel label | DimHotel |
| is_canceled | Source cancellation flag; includes No-Show in this snapshot | FactBooking.CancelledFlag |
| lead_time | Days between booking entry and scheduled arrival | LeadTimeDays; DimLeadTime; inferred date |
| arrival_date_year | Scheduled arrival year | DimDate through ArrivalDateKey |
| arrival_date_month | Scheduled arrival month name | DimDate through ArrivalDateKey |
| arrival_date_week_number | Source arrival week number | StagingBooking.RawJSON; derived ISOWeek used in DimDate |
| arrival_date_day_of_month | Scheduled arrival day | DimDate through ArrivalDateKey |
| stays_in_weekend_nights | Booked weekend nights | Adds to FactBooking.StayNights |
| stays_in_week_nights | Booked weekday nights | Adds to FactBooking.StayNights |
| adults | Adults on the booking | FactBooking.Adults |
| children | Children on the booking, sometimes missing | FactBooking.Children; GuestInstances; MissingChildren |
| babies | Babies on the booking | FactBooking.Babies |
| meal | Meal-plan code | FactBooking.Meal |
| country | Guest country code supplied by booking source | DimGuestOrigin; ISO3/ISO2 lookup against World Bank |
| market_segment | Booking market segment | DimBookingChannel.MarketSegment |
| distribution_channel | Booking distribution channel | DimBookingChannel.DistributionChannel |
| is_repeated_guest | Source repeat-guest indicator | DimGuestProfile.IsRepeatedGuest; not a customer identity |
| previous_cancellations | Prior cancellations recorded in the source | StagingBooking.RawJSON only |
| previous_bookings_not_canceled | Prior bookings not cancelled in the source | StagingBooking.RawJSON only |
| reserved_room_type | Reserved room category code | FactBooking.ReservedRoomType |
| assigned_room_type | Assigned room category code | FactBooking.AssignedRoomType |
| booking_changes | Count of changes to the booking | FactBooking.BookingChanges |
| deposit_type | Deposit arrangement category | FactBooking.DepositType |
| agent | Anonymous agent code; may be absent | FactBooking.AgentCode |
| company | Anonymous company code; may be absent | FactBooking.CompanyCode |
| days_in_waiting_list | Waiting-list duration | StagingBooking.RawJSON only |
| customer_type | Contract, Group, Transient or Transient-Party | DimGuestProfile.CustomerType |
| adr | Average daily rate recorded in the source | FactBooking.ADRCents; used in estimated value |
| required_car_parking_spaces | Requested parking spaces | StagingBooking.RawJSON only |
| total_of_special_requests | Count of special requests | FactBooking.SpecialRequests |
| reservation_status | Final Check-Out, Canceled or No-Show outcome | DimReservationStatus and fact outcome flags |
| reservation_status_date | Date of the recorded reservation status | DimDate through StatusDateKey |

## SQL warehouse schema

The fifteen physical business/provenance tables use explicit SQL Server types and constraints. Cent amounts and aggregate measures use `BIGINT`; keys and counts use `INT`; source/category values use Unicode text. The business schema keeps original ISO date/timestamp strings in text columns for compatibility, while `etl.CleanBooking` constructs dates as SQL `DATE` values before loading.

Counts shown are reference expectations for the supplied source snapshot. The actual executed results are recorded by the SQL validation step and evidence files. All observations are full-snapshot records; this project does not implement slowly changing historical versions.

### dbo.SourceSnapshot

Original booking-file identity, SHA-256 snapshot key and load provenance.

Expected supplied-snapshot rows: 1.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| SnapshotKey | NVARCHAR(64) | Yes | Primary key |
| SourceFile | NVARCHAR(260) | Yes |  |
| SourceURL | NVARCHAR(2048) | Yes |  |
| SourceRows | INT | Yes |  |
| LoadedAtUTC | NVARCHAR(40) | Yes |  |

### dbo.StagingBooking

All original source strings preserved as JSON with a source-row and snapshot link.

Expected supplied-snapshot rows: 119,390.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| SourceRow | INT | Yes | Primary key |
| SnapshotKey | NVARCHAR(64) | Yes | SourceSnapshot.SnapshotKey |
| RawJSON | NVARCHAR(MAX) | Yes |  |

### dbo.ReferenceSource

Hashes, source URLs and record counts for the frozen country and hotel reference inputs.

Expected supplied-snapshot rows: 2.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| SourceName | NVARCHAR(128) | Yes | Primary key |
| SourceURL | NVARCHAR(2048) | Yes |  |
| SHA256 | NVARCHAR(64) | Yes |  |
| SourceRows | INT | Yes |  |

### dbo.StagingCountry

The complete frozen country API response, including aggregate records.

Expected supplied-snapshot rows: 295.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| CountryCode | NVARCHAR(16) | Yes | Primary key |
| RawJSON | NVARCHAR(MAX) | Yes |  |

### dbo.RejectedBooking

Source-row rejection reasons. Structural rejection is different from a retained quality flag.

Expected supplied-snapshot rows: 0.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| SourceRow | INT | Yes | Primary key; StagingBooking.SourceRow |
| Reason | NVARCHAR(MAX) | Yes |  |

### dbo.DataQualityIssue

One row per active quality flag/source observation; flags can overlap.

Expected supplied-snapshot rows: 1,463.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| IssueKey | INT | Yes | Primary key |
| SourceRow | INT | Yes | StagingBooking.SourceRow |
| IssueCode | NVARCHAR(64) | Yes |  |
| Detail | NVARCHAR(512) | Yes |  |

### dbo.DimDate

Continuous calendar across all three date roles, with explicit sortable attributes.

Expected supplied-snapshot rows: 1,544.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| DateKey | INT | Yes | Primary key |
| FullDate | NVARCHAR(10) | Yes | Unique member/composite-key field |
| Year | INT | Yes |  |
| Quarter | NVARCHAR(8) | Yes |  |
| QuarterNumber | INT | Yes |  |
| MonthNumber | INT | Yes |  |
| MonthName | NVARCHAR(20) | Yes |  |
| YearMonth | NVARCHAR(7) | Yes |  |
| YearMonthSort | INT | Yes |  |
| DayOfMonth | INT | Yes |  |
| ISOWeek | INT | Yes |  |
| DayName | NVARCHAR(20) | Yes |  |
| IsWeekend | INT | Yes |  |

### dbo.DimHotel

The two anonymous hotels and their source-paper context.

Expected supplied-snapshot rows: 2.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| HotelKey | INT | Yes | Primary key |
| HotelCode | NVARCHAR(16) | Yes | Unique member/composite-key field |
| HotelLabel | NVARCHAR(64) | Yes | Unique member/composite-key field |
| HotelType | NVARCHAR(32) | Yes |  |
| DestinationContext | NVARCHAR(128) | Yes |  |
| DestinationCountry | NVARCHAR(128) | Yes |  |

### dbo.DimGuestOrigin

Supplied origin codes enriched through ISO3/ISO2 matching, plus Unknown/unmapped members.

Expected supplied-snapshot rows: 178.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| OriginKey | INT | Yes | Primary key |
| CountryCode | NVARCHAR(16) | Yes | Unique member/composite-key field |
| CountryName | NVARCHAR(256) | Yes |  |
| SourceRegion | NVARCHAR(128) | Yes |  |
| MatchMethod | NVARCHAR(64) | Yes |  |

### dbo.DimGuestProfile

Customer-type and repeated-guest categories, not distinct customers.

Expected supplied-snapshot rows: 8.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| GuestProfileKey | INT | Yes | Primary key |
| CustomerType | NVARCHAR(64) | Yes | Unique member/composite-key field |
| IsRepeatedGuest | INT | Yes | Unique member/composite-key field |
| GuestHistory | NVARCHAR(64) | Yes |  |

### dbo.DimBookingChannel

Market-segment/distribution-channel combinations.

Expected supplied-snapshot rows: 26.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| ChannelKey | INT | Yes | Primary key |
| MarketSegment | NVARCHAR(64) | Yes | Unique member/composite-key field |
| DistributionChannel | NVARCHAR(64) | Yes | Unique member/composite-key field |

### dbo.DimReservationStatus

Check-Out, Canceled and No-Show outcomes.

Expected supplied-snapshot rows: 3.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| StatusKey | INT | Yes | Primary key |
| ReservationStatus | NVARCHAR(32) | Yes | Unique member/composite-key field |

### dbo.DimLeadTime

The six lead-time bands and their boundaries/sort order.

Expected supplied-snapshot rows: 6.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| LeadTimeKey | INT | Yes | Primary key |
| LeadTimeBand | NVARCHAR(32) | Yes | Unique member/composite-key field |
| BandSort | INT | Yes |  |
| MinimumDays | INT | Yes |  |
| MaximumDays | INT | No |  |

### dbo.FactBooking

One accepted source observation per fact with three date roles, six other dimensional links and audit measures.

Expected supplied-snapshot rows: 119,390.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| BookingKey | INT | Yes | Primary key |
| SourceRow | INT | Yes | Unique member/composite-key field; StagingBooking.SourceRow |
| SnapshotKey | NVARCHAR(64) | Yes | SourceSnapshot.SnapshotKey |
| ArrivalDateKey | INT | Yes | DimDate.DateKey |
| InferredBookingDateKey | INT | Yes | DimDate.DateKey |
| StatusDateKey | INT | Yes | DimDate.DateKey |
| HotelKey | INT | Yes | DimHotel.HotelKey |
| OriginKey | INT | Yes | DimGuestOrigin.OriginKey |
| GuestProfileKey | INT | Yes | DimGuestProfile.GuestProfileKey |
| ChannelKey | INT | Yes | DimBookingChannel.ChannelKey |
| StatusKey | INT | Yes | DimReservationStatus.StatusKey |
| LeadTimeKey | INT | Yes | DimLeadTime.LeadTimeKey |
| BookingCount | INT | Yes |  |
| CancelledFlag | INT | Yes |  |
| IsCompleted | INT | Yes |  |
| IsNoShow | INT | Yes |  |
| StayNights | INT | Yes |  |
| LeadTimeDays | INT | Yes |  |
| Adults | INT | Yes |  |
| Children | INT | No |  |
| Babies | INT | Yes |  |
| GuestInstances | INT | No |  |
| ADRCents | BIGINT | Yes |  |
| IsValueEligible | INT | Yes |  |
| EstimatedValueCents | BIGINT | No |  |
| CompletedValueCents | BIGINT | Yes |  |
| EligibleNights | INT | Yes |  |
| CompletedNights | INT | Yes |  |
| MissingChildren | INT | Yes |  |
| ZeroGuests | INT | Yes |  |
| ZeroNights | INT | Yes |  |
| NegativeADR | INT | Yes |  |
| HighADR | INT | Yes |  |
| UnknownOrigin | INT | Yes |  |
| UnmappedOrigin | INT | Yes |  |
| HasQualityFlag | INT | Yes |  |
| ReservedRoomType | NVARCHAR(16) | Yes |  |
| AssignedRoomType | NVARCHAR(16) | Yes |  |
| Meal | NVARCHAR(32) | Yes |  |
| DepositType | NVARCHAR(32) | Yes |  |
| AgentCode | NVARCHAR(64) | Yes |  |
| CompanyCode | NVARCHAR(64) | Yes |  |
| BookingChanges | INT | Yes |  |
| SpecialRequests | INT | Yes |  |

### dbo.MartMonthlyRevenue

Physical month/hotel/channel aggregate mart, containing additive measure components.

Expected supplied-snapshot rows: 667.

| Column | SQL Server type | Required | Key relationship |
| --- | --- | --- | --- |
| YearMonth | NVARCHAR(7) | No |  |
| YearMonthSort | INT | No |  |
| HotelKey | INT | No |  |
| ChannelKey | INT | No |  |
| Bookings | BIGINT | No |  |
| CancelledBookings | BIGINT | No |  |
| CompletedBookings | BIGINT | No |  |
| NoShows | BIGINT | No |  |
| BookedStayNights | BIGINT | No |  |
| CompletedNights | BIGINT | No |  |
| ValueEligibleBookings | BIGINT | No |  |
| EstimatedValueCents | BIGINT | No |  |
| CompletedValueCents | BIGINT | No |  |
| EligibleNights | BIGINT | No |  |
| LeadTimeDaysTotal | BIGINT | No |  |
| FlaggedBookings | BIGINT | No |  |

## Reporting views

| View | Grain and purpose | Expected supplied-snapshot rows |
| --- | --- | ---: |
| `dbo.MartBookingDetail` | Booking-grain reporting projection, containing dimension keys and selected measures. Power BI imports this view as its FactBooking table. It is a subset of the full warehouse fact. | 119,390 |
| `dbo.AnalyticalBookings` | Fact joined to its active arrival calendar, hotel, origin, profile, channel, status and lead-time attributes for SQL analysis. It must not fan out the fact. | 119,390 |

Views expose their underlying SQL column types. Their grain and row counts are checked against `dbo.FactBooking` in the SQL validation stage.

## SQL ETL work and evidence tables

| Object | Purpose and creating stage |
| --- | --- |
| `etl.RawBooking` | Step 01 creates the 32 original source fields as NVARCHAR(256), plus an integer source-row identity; step 02 imports the CSV without prematurely coercing its values. |
| `etl.RawBookingImport` | Import view listing the 32 source fields in CSV order, leaving source-row identity assignment to SQL Server. |
| `etl.CountryReference` | Step 02 parses country code, ISO2 code, name, region and aggregate flag from the preserved JSON. |
| `etl.HotelReference` | Step 02 parses the two source-hotel labels, hotel code, type and destination context. |
| `etl.CleanBooking` | Step 04 retains every source row with typed counts, SQL DATE roles, BIGINT monetary cents, normalized categories, six quality flags, IsValid and RejectionReason. Valid rows feed the dimensions/fact; invalid rows are audited rather than silently removed. |
| `etl.ExecutionAudit` | SQL stage names, execution timestamps, source/output counts and notes. It records execution metadata, not a screenshot. |
| `etl.ValidationResult` | Step 08 actual/expected comparisons and pass/fail outcomes. These values describe the database that was actually checked. |

The authoritative working-table expressions and rejection rules are in the numbered SQL scripts. Work tables support the ETL and are separate from the original fifteen business/provenance tables.

## Derived measure policies

- BookingCount = 1 for each accepted source row. SourceRow plus SnapshotKey identifies the observation.
- StayNights = stays_in_weekend_nights + stays_in_week_nights.
- GuestInstances = adults + children + babies; null if children is missing. It is not a count of distinct guests.
- InferredBookingDate = arrival date minus lead_time. This is a derived date, not an observed transaction timestamp.
- IsCompleted = 1 for Check-Out; IsNoShow = 1 for No-Show. CancelledFlag uses is_canceled.
- ADRCents = decimal ADR multiplied by 100 and rounded half up.
- IsValueEligible = 1 when ADR >= 0, stay nights > 0, and guest count is known and positive.
- EstimatedValueCents = ADRCents * StayNights when eligible; otherwise null.
- CompletedValueCents = eligible EstimatedValueCents for Check-Out; otherwise zero.
- EligibleNights = StayNights for value-eligible records; otherwise zero.
- CompletedNights = StayNights for Check-Out records; otherwise zero.
- MissingChildren, ZeroGuests, ZeroNights, NegativeADR, HighADR, UnknownOrigin and UnmappedOrigin are quality flags. HighADR uses ADR > 1000 and remains included unless another rule excludes the value.
- HasQualityFlag = 1 if any quality flag applies. Categories overlap.
- OriginKey 0 represents missing country. Nonmissing unmatched codes retain a separate source-code member.
- Rates and averages use additive numerators and denominators; never average subgroup rates.
- Source currency is not asserted. Monetary-style measures are labelled value proxies in unspecified source units.

## Reference JSON fields

World Bank: id (ISO3-like code), iso2Code, name and region.id/value are used. Rows whose region.id is NA represent aggregates and are excluded from the country lookup. Other API fields remain in StagingCountry.RawJSON. Hotel mapping fields preserve the anonymous source label, hotel type and paper-based destination context.
