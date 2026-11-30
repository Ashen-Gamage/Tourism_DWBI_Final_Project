# Hotel Booking and Revenue Management DWBI Project

## Project title
Design and Implementation of a Hotel Booking and Revenue Management Data Warehouse and Business Intelligence Solution

## Project contents
- `01_Raw_Data` – main hotel booking source (119,390 records)
- `02_External_Source` – country and hotel reference sources
- `04_ETL` – SQL Server database setup, extraction, profiling, transformation, dimension/fact loading, Data Mart and validation
- `05_DW_Design` – dimensional model, data dictionary, architecture and schema figures
- `06_Data_Mart` – Data Mart inspection/query scripts
- `07_OLAP` – OLAP analysis operations
- `08_PowerBI` – Power BI project, semantic model and DAX measures
- `09_Screenshots` – implementation and dashboard evidence
- `10_Report` – final report in DOCX and PDF formats

## Core warehouse model
- 1 fact table: `FactBooking`
- 7 dimensions: `DimDate`, `DimHotel`, `DimGuestOrigin`, `DimGuestProfile`, `DimBookingChannel`, `DimReservationStatus`, `DimLeadTime`
- 1 departmental Data Mart: `MartMonthlyRevenue`

## ETL sequence
Run the numbered SQL scripts in `04_ETL` in order, or use `00_Run_All.sql` in SQLCMD mode as appropriate for the local SQL Server environment.

## Important measure note
Stay-value figures are analytical proxies derived from ADR and stay duration. They are not claimed to be audited accounting revenue.
