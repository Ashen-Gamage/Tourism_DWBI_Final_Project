-- Run in SSMS SQLCMD mode after successful validation. Update paths for your SQL Server.
:setvar DatabaseName "TourismDWBI_SQL"
:setvar BackupFile "C:\Tourism_DWBI_Project\05_DW_Design\Database_Backup\Tourism_DWBI_SQL_ETL.bak"
:ON ERROR EXIT
USE [$(DatabaseName)];
GO
SET NOCOUNT ON;
IF OBJECT_ID(N'etl.ValidationResult') IS NULL
    THROW 51040,'Run stage 08 validation before creating the backup.',1;
IF (SELECT COUNT(*) FROM etl.ValidationResult)<>66 OR EXISTS(SELECT 1 FROM etl.ValidationResult WHERE Passed=0)
    THROW 51041,'The 66 ETL validation checks must pass before backup.',1;
DECLARE @Exists INT;
EXEC master.dbo.xp_fileexist N'$(BackupFile)', @Exists OUTPUT;
IF @Exists=1 THROW 51042,'Backup file already exists. Choose another filename; no file was overwritten.',1;
BACKUP DATABASE [$(DatabaseName)] TO DISK=N'$(BackupFile)'
WITH COPY_ONLY,CHECKSUM,COMPRESSION,STATS=10,
NAME=N'Tourism SQL-only ETL warehouse full backup';
RESTORE VERIFYONLY FROM DISK=N'$(BackupFile)' WITH CHECKSUM;
SELECT DB_NAME() AS DatabaseName,N'$(BackupFile)' AS BackupFile,N'Backup completed; RESTORE VERIFYONLY completed' AS Result;
GO
