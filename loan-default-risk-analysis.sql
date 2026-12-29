CREATE DATABASE Loan_Analysis ; 
GO 
USE Loan_Analysis ; 
GO

-- CHECKING ALL THE TABLE --


-- checking all rows are uploaded or not --
SELECT COUNT(*) AS TOTAL_ROWS 
FROM DBO.Loan_Default ;

--checking the data types --
SELECT COLUMN_NAME, DATA_TYPE 
FROM INFORMATION_SCHEMA.COLUMNS 
WHERE TABLE_NAME = 'loan_Default';

-- ANALYSIS OF DEFAULT RATE ON THE BASIS OF INCOME BRACKET --
SELECT 
    Income_Bracket,
    COUNT(*) AS total_applications,
    SUM([Default]) AS total_defaults,
    ROUND(AVG(cast([Default]as float)) * 100, 2) AS default_rate_pct,
    ROUND(SUM(CASE WHEN [Default] = 1 THEN LoanAmount ELSE 0 END), 0) AS defaulted_loan_exposure
FROM dbo.Loan_Default
GROUP BY Income_Bracket
ORDER BY default_rate_pct  desc ; 




-- CHECKING DEFAULT PROBABILITY ON THE BASIC LOANTYPE
SELECT 
    LoanPurpose as Loan_Type,
    COUNT(*) AS total_applications,
    SUM([Default]) AS total_defaults,
    ROUND(AVG(cast([Default]as float)) * 100, 2) AS default_rate_pct,
    ROUND(SUM(CASE WHEN [Default] = 1 THEN LoanAmount ELSE 0 END), 0) AS defaulted_loan_exposure
FROM dbo.Loan_Default
GROUP BY LoanPurpose
ORDER BY default_rate_pct  desc ; 

-- CHECKING DEFAULT PROBABILITY ON THE BASIS OF EMPLOYMENT HISTORY 
SELECT 
    Employment_History,
    COUNT(*) AS total_applications,
    SUM([Default]) AS total_defaults,
    ROUND(AVG(CAST([Default] AS FLOAT)) * 100, 2) AS default_rate_pct
FROM Loan_Default
GROUP BY Employment_History
ORDER BY default_rate_pct DESC;

-- CHECKING DEFAULT RATE PROBABILITY AS ON THE BASIS AS INTREST RATE 

SELECT 
    Interest_Rate_Tier,
    COUNT(*) AS total_applications,
    SUM([Default]) AS total_defaults,
    ROUND(AVG(CAST([Default] as float )) * 100, 2) AS default_rate_pct
FROM Loan_Default
GROUP BY Interest_Rate_Tier
ORDER BY default_rate_pct DESC;

-- ANALYSING A  CUSTOMER MULTIPLE CHARACTRISTIC  AND IDENTIFYING MULTIPLE RISK FACTORS 

WITH Risk_Flag AS (
     SELECT 
        LoanID , 
        LoanAmount , 
        [Default] , 
        Income_Bracket ,
        Interest_Rate_Tier , 
        Employment_History ,
        LoanPurpose ,
-- Defining the risk flag 
        CASE WHEN Income_Bracket = 'Low (<45K)' THEN 1 ELSE 0  END AS F_Income ,
        CASE WHEN Interest_Rate_Tier = 'Very High (>20%)' THEN 1 ELSE 0 END AS F_Rate , 
        CASE WHEN Employment_History = '< 1 Year (New)'  THEN 1 ELSE 0 END AS F_History , 
        CASE WHEN LoanPurpose = 'Business' THEN 1 ELSE 0 END AS F_Purpose
        FROM dbo.Loan_Default 
        ) , 
RiskCountSummary AS (
         SELECT * , (F_Income + F_Rate + F_History + F_Purpose ) AS Active_Risk_Factors
         FROM Risk_Flag 
         )
SELECT 
      Active_Risk_Factors AS Number_of_Risk_Factors,
      COUNT(*) AS Total_Applications , 
      ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM Loan_Default), 2) AS pct_of_customers,
      SUM([Default]) AS total_defaults,
      ROUND(AVG(CAST([Default] AS FLOAT)) * 100, 2) AS compounding_default_rate_pct,
      ROUND(SUM(CASE WHEN [Default] = 1 THEN LoanAmount ELSE 0 END), 0) AS defaulted_loan_amount
FROM RiskCountSummary
GROUP BY Active_Risk_Factors
ORDER BY Active_Risk_Factors ASC;

--adding the active_risk_factor coloumn in table 
ALTER TABLE dbo.Loan_Default
ADD Active_Risk_Factors INT;

UPDATE dbo.Loan_Default
SET Active_Risk_Factors =
    (CASE 
        WHEN Income_Bracket = 'Low (<45K)' THEN 1 ELSE 0 
     END)
    +
    (CASE 
        WHEN Interest_Rate_Tier = 'Very High (>20%)' THEN 1 ELSE 0 
     END)
    +
    (CASE 
        WHEN Employment_History = '< 1 Year (New)' THEN 1 ELSE 0 
     END)
    +
    (CASE 
        WHEN LoanPurpose = 'Business' THEN 1 ELSE 0 
     END);


--checking the table --
select*
from Loan_Default ;


--Making composit risk score and creadit decison rule 

CREATE or ALTER VIEW Loan_Risk_Dashboard AS 
WITH ScoredLoans AS (
      SELECT
       LoanID,
        Age,
        Income,
        Income_Bracket,
        LoanAmount,
        LoanPurpose AS Loan_Type ,
        MonthsEmployed,
        Employment_History,
        EmploymentType,
        InterestRate,
        Interest_Rate_Tier,
        CreditScore,
        Loan_to_Income_Ratio 
        HasCoSigner,
        [Default],
        Active_Risk_Factors,
        -- 1. intrest rate risk points (max 25)
        CASE 
            WHEN Interest_Rate_Tier = 'VeryHigh(>20%)' then 25 
            WHEN Interest_Rate_Tier = 'High(13%-20%)'  then 15
            WHEN Interest_Rate_Tier = 'Medium(8%-13%)' then 10
            ELSE 6
        END AS Rate_Risk_Pts,
        --2. income risk points (max20)
        CASE 
            WHEN Income_Bracket = 'Low(<48k)'        then 20
            WHEN Income_Bracket = 'Lower_Middle(48k-80k)' then 10
            WHEN Income_Bracket=  'Upper-middle(80k-115k)' then 8
            ELSE 6
       END AS Inc_Risk_pts , 
       --3. employment history risk points (max20)
       CASE 
           WHEN Employment_History = '<1Year(New)'  then 20
           WHEN Employment_History = ' 1-3Years(begieer)'  then 16
           WHEN Employment_History = ' 3-6Years(intermediate)' then 14
           ELSE 10
       End AS Emp_Risk_Pts,

     --4. LOAN  TYPE RISK POINTS (MAX 5 )
     CASE 
         WHEN LoanPurpose = 'Business' then 5 
         WHEN LoanPurpose = 'Education ' then 3
         ELSE 2
     END AS LoanType_Risk_Pts,

      -- 5. multiple_charr_pts (Max 30)
      CASE
      WHEN Active_Risk_Factors = 3  THEN 30  
      WHEN Active_Risk_Factors = 2  THEN 22
      WHEN Active_Risk_Factors = 1 THEN  15
      ELSE 10
    END AS Multiple_Charr_Pts 
    FROM Loan_Default )

SELECT* ,
         (Rate_Risk_Pts + Inc_Risk_pts + Emp_Risk_Pts +LoanType_Risk_Pts + Multiple_Charr_Pts ) AS Composit_Risk_Score , 
         CASE 
             WHEN (Rate_Risk_Pts + Inc_Risk_pts + Emp_Risk_Pts +LoanType_Risk_Pts + Multiple_Charr_Pts ) >= 60
                 THEN 'HIGH-RISK (AUTO-REJECT)'
          
             WHEN (Rate_Risk_Pts + Inc_Risk_pts + Emp_Risk_Pts +LoanType_Risk_Pts + Multiple_Charr_Pts ) BETWEEN 45 AND 59
                 THEN 'MANUAL RIVEW REQUIRED' 
             ELSE 'LOW RISK (AUTO-APPROVED)'

         END AS Credit_Decision
FROM ScoredLoans ; 

--proof and valadting the model 

SELECT 
    Credit_Decision,
    COUNT(*) AS Total_Applications,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM Loan_Risk_Dashboard), 2) AS Portfolio_Share_Pct,
    ROUND(AVG(CAST([Default] AS FLOAT)) * 100, 2) AS Actual_Default_Rate_Pct,
    ROUND(SUM(LoanAmount), 0) AS Total_Loan_Exposure
FROM Loan_Risk_Dashboard
GROUP BY Credit_Decision
ORDER BY Actual_Default_Rate_Pct DESC;


ALTER TABLE dbo.Loan_Default
ADD Composit_Risk_Score INT ;

UPDATE dbo.Loan_Default
SET 
Composit_Risk_Score = 
        (CASE WHEN Interest_Rate_Tier = 'VeryHigh (>20%)' THEN 35
              WHEN Interest_Rate_Tier = 'High (13%-20%)' THEN 15
              WHEN Interest_Rate_Tier = 'Medium (8%-13%)' THEN 10 ELSE 6 END ) +
        (CASE WHEN Income_Bracket = 'Low (<48K)' THEN 20
              WHEN Income_Bracket = 'Lower-Middle (48K-80K)' THEN 10
              WHEN Income_Bracket = 'Upper-Middle (80K-115K)' THEN 8 ELSE 6 END) +
        (CASE 
           WHEN Employment_History = '<1Year(New)'  then 20
           WHEN Employment_History = ' 1-3Years(begieer)'  then 16
           WHEN Employment_History = ' 3-6Years(intermediate)' then 14
           ELSE 10
       End ) +
        (CASE 
         WHEN LoanPurpose = 'Business' then 5 
         WHEN LoanPurpose = 'Education ' then 3
         ELSE 2
     END ) +
        (CASE
      WHEN Active_Risk_Factors = 3  THEN 30  
      WHEN Active_Risk_Factors = 2  THEN 22
      WHEN Active_Risk_Factors = 1 THEN  15
      ELSE 10
    END ) ;

       SELECT*
       FROM dbo.Loan_Default;

ALTER TABLE dbo.Loan_Default
ADD Credit_Decision VARCHAR(50);

UPDATE dbo.Loan_Default

SET Credit_Decision = 
    CASE 
        WHEN Active_Risk_Factors = 3 OR Composit_Risk_Score >= 60
            THEN 'High Risk (Auto-Reject)'
        WHEN Active_Risk_Factors = 2 OR Composit_Risk_Score BETWEEN 45 AND 59
            THEN 'Manual Review Required'
        ELSE 'Low Risk (Auto-Approve)'
    END;

    select count(*)
    from dbo.Loan_Default;

    select*
    from dbo.Loan_Default;