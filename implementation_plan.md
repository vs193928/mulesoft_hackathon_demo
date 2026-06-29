# Implementation Plan — SBA CAFS Loan Servicing System API
# GET /v1/cafs/loan-servicing/loans (ExtractServicing)

---

## Artifacts

| Artifact | Link |
|---|---|
| Jira Ticket | https://us-sba.atlassian.net/browse/ONEMULE-173 |
| Sequence Diagram (Lucid) | https://lucid.app/lucidchart/2448ba9c-c64e-44d3-925d-e787de9705d0/edit |

---

## Section 1 — Overview

This API modernizes the legacy ColdFusion `ExtractServicing` SOAP operation served by `act_ExtractServicing.cfm` in the CAFS `catweb` application. It replaces credential-in-body SOAP with a REST GET endpoint secured by Omni (Flex) Gateway client-ID enforcement, retrieves the full loan servicing snapshot from the `catweb` SQL Server database via 1 identity-resolution query followed by 8 parallel data queries, and returns a structured JSON response whose types are sourced from the `sba_etran_complex_types` Exchange library. The API is a **System API** targeting the CAFS business group, deployed on CloudHub 2.0 in the `sba-non-prod-ps` private space.

**Out of scope for v1.0:** The legacy `ExtractOptions` flags `lqd` (LiquidCreditTbl) and `oda` (ODALoanTbl / catweb_oda) are deferred. The `ExtractAppList` and `ExtractLoanList` multi-loan batch modes are also deferred — the modern API accepts a single identifier only.

---

## Section 2 — Architecture

| Property | Value |
|---|---|
| API Layer | System API |
| Business Group | CAFS (`d0bdc583-272a-429e-ae0f-e08b36c7581f`) |
| Environments | Dev → QA → UAT |
| Runtime | CloudHub 2.0 |
| Private Space | `sba-non-prod-ps` |
| Region | `usa-e1` (US East 1) |
| Omni Gateway (External) | `sba-non-prod-mfgw` — `https://sba-non-prod-mfgw-n2xddv.0qy8as.usa-e1.cloudhub.io` |
| Omni Gateway (Internal) | `sba-non-prod-mfgw-internal` |
| API Base Path | `/v1/cafs/loan-servicing` |
| Exchange Asset | `sba-loan-servicing-sys-api v1.0.2` (CAFS org) |

---

## Section 3 — Data Sources

All queries target the **`catweb`** datasource (Microsoft SQL Server). No Oracle. No stored procedures — all are direct SQL queries.

| Ref | Type | Datasource | DB | Table | Input Params | Key Output Fields | Depends On |
|---|---|---|---|---|---|---|---|
| Q1 | Direct SQL | catweb | SQL Server | `dbo.LoanGntyTbl` | `LoanAppNmb` OR `LoanNmb` | `LoanNmb`, `LoanAppNmb` | — (first query) |
| Q2 | Direct SQL | catweb | SQL Server | `dbo.LoanGntyTbl` JOIN `dbo.LenderTbl` | `LoanNmb` (from Q1) | Full loan + lender fields | Q1 |
| Q3 | Direct SQL | catweb | SQL Server | `dbo.BorrowerTbl` | `LoanAppNmb` (from Q2) | Borrower fields | Q2 |
| Q4 | Direct SQL | catweb | SQL Server | `dbo.PrincipalTbl` | `LoanAppNmb` (from Q2) | Principal fields | Q2 |
| Q5 | Direct SQL | catweb | SQL Server | `dbo.GuarantorTbl` | `LoanAppNmb` (from Q2) | Guarantor fields | Q2 |
| Q6 | Direct SQL | catweb | SQL Server | `dbo.CollateralTbl` | `LoanAppNmb` (from Q2) | Collateral fields | Q2 |
| Q7 | Direct SQL | catweb | SQL Server | `dbo.DisbursementTbl` LEFT JOIN `dbo.DisbPaymentTbl` | `LoanAppNmb` (from Q2) | Disbursement + Payment fields | Q2 |
| Q8 | Direct SQL | catweb | SQL Server | `dbo.InterestTbl` | `LoanAppNmb` (from Q2) | Interest rate fields | Q2 |
| Q9 | Direct SQL | catweb | SQL Server | `dbo.UseOfProceedsTbl` | `LoanAppNmb` (from Q2) | Proceeds fields | Q2 |

**Q3–Q9 are fully independent of each other** and must run in parallel via a Mule Scatter-Gather scope.

### SQL Statements (verbatim from legacy)

**Q1a — Resolve by ApplicationNumber:**
```sql
SELECT LoanNmb, LoanAppNmb
FROM dbo.LoanGntyTbl
WHERE LoanAppNmb = :loanAppNmb
```

**Q1b — Resolve by LoanNumber (direct, no resolve needed):**
LoanNmb is passed directly as the lookup key.

**Q2 — Main Loan + Lender:**
```sql
SELECT l.LoanNmb, l.LoanAppNmb, l.LoanAppStatCd, l.LoanAppStatDt,
       l.LoanNm, l.LoanTypCd, l.ProcessingMethodCd, l.RequestedAmt,
       l.ApprovedAmt, l.SBAGntyPct, l.LoanTermMnths, l.PymtFrequency,
       l.PymtAmt, l.NextInstlmntDueDt, l.MaturityDt, l.NoteDt,
       l.SBAServicingOffice, l.FundDt, l.FirstDisbDt, l.UndisbAmt,
       l.OutstandingBalAmt, l.IntrstRateTypCd, l.BaseRateCd,
       l.SpreadPct, l.LoanApplicAppvDt, l.LoanEntryDt, l.LenderID,
       l.LenderLoanNmb, l.LenderApplicNmb, l.NAICSCd, l.NAICSYear,
       l.RuralUrbanInd, l.RevolvingInd, l.SoldSecMarketInd,
       l.CancelReasonCd, l.CancelDt, l.ReinstatedDt,
       lnd.LenderNm, lnd.LenderTypeCD,
       lnd.PhysStrtName1 AS LenderStreet1, lnd.PhysStrtName2 AS LenderStreet2,
       lnd.PhysCityName  AS LenderCity,    lnd.PhysStCd AS LenderState,
       lnd.PhysZipCd     AS LenderZip
FROM   dbo.LoanGntyTbl l
JOIN   dbo.LenderTbl    lnd ON lnd.LenderID = l.LenderID
WHERE  l.LoanNmb = :loanNmb
```

**Q3 — Borrowers:**
```sql
SELECT b.LoanAppNmb, b.TaxId, b.BusinessPersonInd, b.BusinessName,
       b.FirstName, b.LastName, b.MiddleInitial, b.NameSuffix,
       b.PhysStrtName1, b.PhysStrtName2, b.PhysCityName, b.PhysStCd, b.PhysZipCd,
       b.MailStrtName1, b.MailCityName, b.MailStCd, b.MailZipCd,
       b.PrimaryPhone, b.PrimaryEmail, b.NAICSCd, b.LegalOrgnztnCd,
       b.BnkrptcyInd, b.ConvictdInd, b.PrevGovFinInd, b.VetCd,
       b.GndrCd, b.EthnicCd, b.EmployeeSize, b.RevenueAmt,
       b.USCitznInd, b.BirthDt, b.AlienRgstrtnNmb
FROM   dbo.BorrowerTbl b
WHERE  b.LoanAppNmb = :loanAppNmb
ORDER BY b.LoanAppNmb
```

**Q4 — Principals:**
```sql
SELECT p.LoanAppNmb, p.TaxId, p.BusinessPersonInd,
       p.FirstName, p.LastName, p.MiddleInitial, p.OwnershipPct,
       p.PhysStrtName1, p.PhysCityName, p.PhysStCd, p.PhysZipCd,
       p.BirthDt, p.USCitznInd, p.VetCd, p.ConvictdInd,
       p.FedEmplyAffiltInd, p.GndrCd, p.EthnicCd
FROM   dbo.PrincipalTbl p
WHERE  p.LoanAppNmb = :loanAppNmb
ORDER BY p.LoanAppNmb, p.TaxId
```

**Q5 — Guarantors:**
```sql
SELECT g.LoanAppNmb, g.TaxId, g.BusinessPersonInd,
       g.BusinessName, g.FirstName, g.LastName,
       g.GuarTypeCD, g.GuarAmt, g.GuarPct,
       g.PhysStrtName1, g.PhysCityName, g.PhysStCd, g.PhysZipCd
FROM   dbo.GuarantorTbl g
WHERE  g.LoanAppNmb = :loanAppNmb
ORDER BY g.LoanAppNmb, g.TaxId
```

**Q6 — Collateral:**
```sql
SELECT c.LoanAppNmb, c.CollateralSequenceNmb, c.TypCd, c.SubtypCd,
       c.DescriptionTxt, c.MrktValuAmt, c.MrktValuDt, c.MrktValuSourcCd,
       c.LienPosition, c.SecurityAmt, c.StrtName1, c.CityName,
       c.StCd, c.ZipCd, c.StatusCd,
       c.InsFloodInd, c.InsRealEstHazInd, c.InsPerPropHazInd
FROM   dbo.CollateralTbl c
WHERE  c.LoanAppNmb = :loanAppNmb
ORDER BY c.LoanAppNmb, c.CollateralSequenceNmb
```

**Q7 — Disbursements + Payments (LEFT JOIN):**
```sql
SELECT d.LoanAppNmb, d.DisbSeqNmb, d.DisbAmt, d.DisbDt,
       d.DisbClosingCode, d.UndisbAmt,
       dp.PaymentAmt, dp.PaymentDt, dp.PaymentType,
       dp.PayeeName, dp.ACHBankName
FROM   dbo.DisbursementTbl d
LEFT   JOIN dbo.DisbPaymentTbl dp ON dp.LoanAppNmb = d.LoanAppNmb
                                 AND dp.DisbSeqNmb  = d.DisbSeqNmb
WHERE  d.LoanAppNmb = :loanAppNmb
ORDER BY d.LoanAppNmb, d.DisbSeqNmb, dp.PaymentDt
```

**Q8 — Interest:**
```sql
SELECT i.LoanAppNmb, i.IntrstRateTypCd, i.BaseRateCd,
       i.SpreadPct, i.FixedRatePct, i.CeilingPct, i.FloorPct,
       i.CalendarBasisCode, i.IntrstAccrualMethodCd
FROM   dbo.InterestTbl i
WHERE  i.LoanAppNmb = :loanAppNmb
```

**Q9 — Use of Proceeds:**
```sql
SELECT u.LoanAppNmb, u.ProceedTypCd, u.LoanProceedTypCd,
       u.ProceedAmt, u.ProceedOthTypTxt
FROM   dbo.UseOfProceedsTbl u
WHERE  u.LoanAppNmb = :loanAppNmb
ORDER BY u.LoanAppNmb, u.ProceedTypCd
```

---

## Section 4 — Flow Design

### Main Flow — step-by-step (in execution order)

```
1.  HTTP Listener — receive GET /v1/cafs/loan-servicing/loans
    - Extract query params: loanApplicationNumber, loanNumber

2.  Input Validation (Choice router or Validation component)
    - If BOTH loanApplicationNumber and loanNumber present → 400 MISSING_IDENTIFIER
    - If NEITHER present → 400 MISSING_IDENTIFIER
    - If loanApplicationNumber present: validate pattern ^\d{1,10}$ → 400 INVALID_APP_NUMBER if fails
    - If loanNumber present: validate pattern ^\d{10}$ → 400 INVALID_LOAN_NUMBER if fails
    - Store vars.inputAppNmb or vars.inputLoanNmb

3.  Q1 — Resolve identifier to LoanNmb (conditional)
    - IF loanApplicationNumber provided:
        Execute Q1a: SELECT LoanNmb, LoanAppNmb FROM dbo.LoanGntyTbl WHERE LoanAppNmb = :loanAppNmb
        IF no results → 404 LOAN_NOT_FOUND
        Store vars.resolvedLoanNmb = result.LoanNmb
        Store vars.resolvedLoanAppNmb = result.LoanAppNmb
    - IF loanNumber provided:
        vars.resolvedLoanNmb = loanNumber (pass-through)
        vars.resolvedLoanAppNmb = null (will be set from Q2 result)

4.  Q2 — Main loan + lender query
    Execute Q2 with vars.resolvedLoanNmb
    IF no results → 404 LOAN_NOT_FOUND (loan not found or lender mismatch)
    Store vars.loanResult (single row)
    Store vars.resolvedLoanAppNmb = vars.loanResult.LoanAppNmb (for loanNumber input path)

5.  Scatter-Gather — execute Q3 through Q9 in parallel, all using vars.resolvedLoanAppNmb
    Route 1: Execute Q3 → store vars.borrowers
    Route 2: Execute Q4 → store vars.principals
    Route 3: Execute Q5 → store vars.guarantors
    Route 4: Execute Q6 → store vars.collateral
    Route 5: Execute Q7 → store vars.disbursementsRaw (flat JOIN result)
    Route 6: Execute Q8 → store vars.interest (single row)
    Route 7: Execute Q9 → store vars.useOfProceeds

6.  DataWeave Transform — build-response.dwl
    - Map vars.loanResult + lender fields → loan object
    - Map vars.borrowers rows → borrowers array (Y/N → boolean)
    - Map vars.principals rows → principals array
    - Map vars.guarantors rows → guarantors array
    - Map vars.collateral rows → collateral array (Y/N → boolean)
    - Group vars.disbursementsRaw by DisbSeqNmb → disbursements array with nested disbPayments
      (filter disbPayments where PaymentAmt IS NOT NULL)
    - Map vars.interest → interest object
    - Map vars.useOfProceeds rows → useOfProceeds array
    - Wrap in LoanServicingResponse envelope: { data: { loan, borrowers, ... }, meta: { requestId, timestamp, apiVersion } }

7.  Set HTTP status 200, return response
```

### Sub-flows / Private Flows

| Name | Purpose | Inputs | Outputs | Trigger |
|---|---|---|---|---|
| `global-error-handler` | Catch and format all errors | `error` object | Standard ErrorResponse JSON | All unhandled exceptions |
| `validate-input-sub` | Centralise input param validation | `attributes.queryParams` | `vars.resolvedInput` or error | Called from main flow step 2 |

---

## Section 5 — Field Mapping: Request → DB Inputs

| Input Parameter | Stored In | Passed To | As Parameter |
|---|---|---|---|
| `loanApplicationNumber` | `vars.inputAppNmb` | Q1a, Q2 (indirect via Q1 result) | `LoanAppNmb` (INTEGER) |
| `loanNumber` | `vars.inputLoanNmb` | Q2 directly | `LoanNmb` (VARCHAR) |
| Q1 result `LoanNmb` | `vars.resolvedLoanNmb` | Q2 | `LoanNmb` (VARCHAR) |
| Q2 result `LoanAppNmb` | `vars.resolvedLoanAppNmb` | Q3, Q4, Q5, Q6, Q7, Q8, Q9 | `LoanAppNmb` (INTEGER) |

---

## Section 6 — Field Mapping: DB → Response

### Loan Record (from Q2 — LoanGntyTbl + LenderTbl JOIN)

| # | JSON Key | Source | Table | DB Column | Transformation | Default If Empty |
|---|---|---|---|---|---|---|
| 1 | `LoanNmb` | Q2 | LoanGntyTbl | `LoanNmb` | Pass-through | "" |
| 2 | `LoanAppNmb` | Q2 | LoanGntyTbl | `LoanAppNmb` | Pass-through | "" |
| 3 | `LoanAppStatCd` | Q2 | LoanGntyTbl | `LoanAppStatCd` | Pass-through | "" |
| 4 | `LoanAppStatDt` | Q2 | LoanGntyTbl | `LoanAppStatDt` | date-only `YYYY-MM-DD` | null |
| 5 | `LoanNm` | Q2 | LoanGntyTbl | `LoanNm` | Pass-through | "" |
| 6 | `LoanTypCd` | Q2 | LoanGntyTbl | `LoanTypCd` | Pass-through | "" |
| 7 | `ProcessingMethodCd` | Q2 | LoanGntyTbl | `ProcessingMethodCd` | Pass-through | "" |
| 8 | `RequestedAmt` | Q2 | LoanGntyTbl | `RequestedAmt` | number | 0 |
| 9 | `ApprovedAmt` | Q2 | LoanGntyTbl | `ApprovedAmt` | number | 0 |
| 10 | `SBAGntyPct` | Q2 | LoanGntyTbl | `SBAGntyPct` | number | 0 |
| 11 | `LoanTermMnths` | Q2 | LoanGntyTbl | `LoanTermMnths` | integer | 0 |
| 12 | `PymtFrequency` | Q2 | LoanGntyTbl | `PymtFrequency` | Pass-through | "" |
| 13 | `PymtAmt` | Q2 | LoanGntyTbl | `PymtAmt` | number | 0 |
| 14 | `NextInstlmntDueDt` | Q2 | LoanGntyTbl | `NextInstlmntDueDt` | date-only `YYYY-MM-DD` | null |
| 15 | `MaturityDt` | Q2 | LoanGntyTbl | `MaturityDt` | date-only `YYYY-MM-DD` | null |
| 16 | `NoteDt` | Q2 | LoanGntyTbl | `NoteDt` | date-only `YYYY-MM-DD` | null |
| 17 | `SBAServicingOffice` | Q2 | LoanGntyTbl | `SBAServicingOffice` | integer | 0 |
| 18 | `FundDt` | Q2 | LoanGntyTbl | `FundDt` | date-only `YYYY-MM-DD` | null |
| 19 | `FirstDisbDt` | Q2 | LoanGntyTbl | `FirstDisbDt` | date-only `YYYY-MM-DD` | null |
| 20 | `UndisbAmt` | Q2 | LoanGntyTbl | `UndisbAmt` | number | 0 |
| 21 | `OutstandingBalAmt` | Q2 | LoanGntyTbl | `OutstandingBalAmt` | number | 0 |
| 22 | `IntrstRateTypCd` | Q2 | LoanGntyTbl | `IntrstRateTypCd` | Pass-through | "" |
| 23 | `BaseRateCd` | Q2 | LoanGntyTbl | `BaseRateCd` | Pass-through | "" |
| 24 | `SpreadPct` | Q2 | LoanGntyTbl | `SpreadPct` | number | 0 |
| 25 | `LoanApplicAppvDt` | Q2 | LoanGntyTbl | `LoanApplicAppvDt` | date-only `YYYY-MM-DD` | null |
| 26 | `LoanEntryDt` | Q2 | LoanGntyTbl | `LoanEntryDt` | date-only `YYYY-MM-DD` | null |
| 27 | `LenderLoanNmb` | Q2 | LoanGntyTbl | `LenderLoanNmb` | Pass-through | "" |
| 28 | `LenderApplicNmb` | Q2 | LoanGntyTbl | `LenderApplicNmb` | Pass-through | "" |
| 29 | `NAICSCd` | Q2 | LoanGntyTbl | `NAICSCd` | integer | 0 |
| 30 | `NAICSYear` | Q2 | LoanGntyTbl | `NAICSYear` | integer | null |
| 31 | `RuralUrbanInd` | Q2 | LoanGntyTbl | `RuralUrbanInd` | Pass-through | "" |
| 32 | `RevolvingInd` | Q2 | LoanGntyTbl | `RevolvingInd` | `b.RevolvingInd == "Y"` → boolean | false |
| 33 | `SoldSecMarketInd` | Q2 | LoanGntyTbl | `SoldSecMarketInd` | `b.SoldSecMarketInd == "Y"` → boolean | false |
| 34 | `CancelReasonCd` | Q2 | LoanGntyTbl | `CancelReasonCd` | conditional — omit if empty | omit field |
| 35 | `CancelDt` | Q2 | LoanGntyTbl | `CancelDt` | conditional — omit if CancelReasonCd empty; date-only if present | omit field |
| 36 | `ReinstatedDt` | Q2 | LoanGntyTbl | `ReinstatedDt` | date-only `YYYY-MM-DD` | null |
| 37 | `lender.lenderName` | Q2 | LenderTbl | `LenderNm` | Pass-through | "" |
| 38 | `lender.lenderTypeCode` | Q2 | LenderTbl | `LenderTypeCD` | Pass-through | "" |
| 39 | `lender.lenderStreet1` | Q2 | LenderTbl | `LenderStreet1` | Pass-through | "" |
| 40 | `lender.lenderStreet2` | Q2 | LenderTbl | `LenderStreet2` | Pass-through | "" |
| 41 | `lender.lenderCity` | Q2 | LenderTbl | `LenderCity` | Pass-through | "" |
| 42 | `lender.lenderState` | Q2 | LenderTbl | `LenderState` | Pass-through | "" |
| 43 | `lender.lenderZip` | Q2 | LenderTbl | `LenderZip` | Pass-through | "" |

### Borrowers Array (from Q3 — BorrowerTbl)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 44 | `BusinessPersonInd` | `BusinessPersonInd` | Pass-through | "" |
| 45 | `TaxId` | `TaxId` | Pass-through | "" |
| 46 | `BusinessName` | `BusinessName` | conditional — omit if empty | omit |
| 47 | `FirstName` | `FirstName` | conditional — omit if empty | omit |
| 48 | `LastName` | `LastName` | conditional — omit if empty | omit |
| 49 | `MiddleInitial` | `MiddleInitial` | Pass-through | "" |
| 50 | `NameSuffix` | `NameSuffix` | Pass-through | "" |
| 51 | `PhysStrtName1` | `PhysStrtName1` | Pass-through | "" |
| 52 | `PhysStrtName2` | `PhysStrtName2` | Pass-through | "" |
| 53 | `PhysCityName` | `PhysCityName` | Pass-through | "" |
| 54 | `PhysStCd` | `PhysStCd` | Pass-through | "" |
| 55 | `PhysZipCd` | `PhysZipCd` | Pass-through | "" |
| 56 | `MailStrtName1` | `MailStrtName1` | Pass-through | "" |
| 57 | `MailCityName` | `MailCityName` | Pass-through | "" |
| 58 | `MailStCd` | `MailStCd` | Pass-through | "" |
| 59 | `MailZipCd` | `MailZipCd` | Pass-through | "" |
| 60 | `PrimaryPhone` | `PrimaryPhone` | Pass-through | "" |
| 61 | `PrimaryEmail` | `PrimaryEmail` | Pass-through | "" |
| 62 | `NAICSCd` | `NAICSCd` | integer | 0 |
| 63 | `LegalOrgnztnCd` | `LegalOrgnztnCd` | Pass-through | "" |
| 64 | `BnkrptcyInd` | `BnkrptcyInd` | `b.BnkrptcyInd == "Y"` → boolean | false |
| 65 | `ConvictdInd` | `ConvictdInd` | `b.ConvictdInd == "Y"` → boolean | false |
| 66 | `PrevGovFinInd` | `PrevGovFinInd` | `b.PrevGovFinInd == "Y"` → boolean | false |
| 67 | `VetCd` | `VetCd` | Pass-through | "" |
| 68 | `GndrCd` | `GndrCd` | Pass-through | "" |
| 69 | `EthnicCd` | `EthnicCd` | Pass-through | "" |
| 70 | `EmployeeSize` | `EmployeeSize` | integer | null |
| 71 | `RevenueAmt` | `RevenueAmt` | number | null |
| 72 | `USCitznInd` | `USCitznInd` | `b.USCitznInd == "Y"` → boolean | false |
| 73 | `BirthDt` | `BirthDt` | date-only `YYYY-MM-DD` | null |
| 74 | `AlienRgstrtnNmb` | `AlienRgstrtnNmb` | Pass-through | "" |

### Principals Array (from Q4 — PrincipalTbl)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 75 | `BusinessPersonInd` | `BusinessPersonInd` | Pass-through | "" |
| 76 | `TaxId` | `TaxId` | Pass-through | "" |
| 77 | `FirstName` | `FirstName` | Pass-through | "" |
| 78 | `LastName` | `LastName` | Pass-through | "" |
| 79 | `MiddleInitial` | `MiddleInitial` | Pass-through | "" |
| 80 | `OwnershipPct` | `OwnershipPct` | number | 0 |
| 81 | `PhysStrtName1` | `PhysStrtName1` | Pass-through | "" |
| 82 | `PhysCityName` | `PhysCityName` | Pass-through | "" |
| 83 | `PhysStCd` | `PhysStCd` | Pass-through | "" |
| 84 | `PhysZipCd` | `PhysZipCd` | Pass-through | "" |
| 85 | `BirthDt` | `BirthDt` | date-only `YYYY-MM-DD` | null |
| 86 | `USCitznInd` | `USCitznInd` | `b.USCitznInd == "Y"` → boolean | false |
| 87 | `VetCd` | `VetCd` | Pass-through | "" |
| 88 | `ConvictdInd` | `ConvictdInd` | `b.ConvictdInd == "Y"` → boolean | false |
| 89 | `FedEmplyAffiltInd` | `FedEmplyAffiltInd` | `b.FedEmplyAffiltInd == "Y"` → boolean | false |
| 90 | `GndrCd` | `GndrCd` | Pass-through | "" |
| 91 | `EthnicCd` | `EthnicCd` | Pass-through | "" |

### Guarantors Array (from Q5 — GuarantorTbl)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 92 | `BusinessPersonInd` | `BusinessPersonInd` | Pass-through | "" |
| 93 | `TaxId` | `TaxId` | Pass-through | "" |
| 94 | `BusinessName` | `BusinessName` | conditional — omit if empty | omit |
| 95 | `FirstName` | `FirstName` | conditional — omit if empty | omit |
| 96 | `LastName` | `LastName` | conditional — omit if empty | omit |
| 97 | `GuarTypeCD` | `GuarTypeCD` | Pass-through | "" |
| 98 | `GuarAmt` | `GuarAmt` | number | 0 |
| 99 | `GuarPct` | `GuarPct` | number | 0 |
| 100 | `PhysStrtName1` | `PhysStrtName1` | Pass-through | "" |
| 101 | `PhysCityName` | `PhysCityName` | Pass-through | "" |
| 102 | `PhysStCd` | `PhysStCd` | Pass-through | "" |
| 103 | `PhysZipCd` | `PhysZipCd` | Pass-through | "" |

### Collateral Array (from Q6 — CollateralTbl)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 104 | `CollateralSequenceNmb` | `CollateralSequenceNmb` | integer | 0 |
| 105 | `TypCd` | `TypCd` | integer | 0 |
| 106 | `SubtypCd` | `SubtypCd` | integer | 0 |
| 107 | `DescriptionTxt` | `DescriptionTxt` | Pass-through | "" |
| 108 | `MrktValuAmt` | `MrktValuAmt` | number | 0 |
| 109 | `MrktValuDt` | `MrktValuDt` | date-only `YYYY-MM-DD` | null |
| 110 | `MrktValuSourcCd` | `MrktValuSourcCd` | integer | 0 |
| 111 | `LienPosition` | `LienPosition` | Pass-through | "" |
| 112 | `SecurityAmt` | `SecurityAmt` | number | 0 |
| 113 | `StrtName1` | `StrtName1` | Pass-through | "" |
| 114 | `CityName` | `CityName` | Pass-through | "" |
| 115 | `StCd` | `StCd` | Pass-through | "" |
| 116 | `ZipCd` | `ZipCd` | Pass-through | "" |
| 117 | `StatusCd` | `StatusCd` | integer | 0 |
| 118 | `InsFloodInd` | `InsFloodInd` | `b.InsFloodInd == "Y"` → boolean | false |
| 119 | `InsRealEstHazInd` | `InsRealEstHazInd` | `b.InsRealEstHazInd == "Y"` → boolean | false |
| 120 | `InsPerPropHazInd` | `InsPerPropHazInd` | `b.InsPerPropHazInd == "Y"` → boolean | false |

### Disbursements Array (from Q7 — DisbursementTbl + DisbPaymentTbl)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 121 | `DisbSeqNmb` | `DisbSeqNmb` | integer | 0 |
| 122 | `DisbAmt` | `DisbAmt` | number | 0 |
| 123 | `DisbDt` | `DisbDt` | date-only `YYYY-MM-DD` | null |
| 124 | `DisbClosingCode` | `DisbClosingCode` | Pass-through | "" |
| 125 | `UndisbAmt` | `UndisbAmt` | number | 0 |
| 126 | `disbPayments[].PaymentAmt` | `PaymentAmt` | number — **filter rows where PaymentAmt IS NOT NULL** | omit row |
| 127 | `disbPayments[].PaymentDt` | `PaymentDt` | date-only `YYYY-MM-DD` | null |
| 128 | `disbPayments[].PaymentType` | `PaymentType` | Pass-through | "" |
| 129 | `disbPayments[].PayeeName` | `PayeeName` | Pass-through | "" |
| 130 | `disbPayments[].ACHBankName` | `ACHBankName` | Pass-through | "" |

### Interest (from Q8 — InterestTbl, single row)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 131 | `IntrstRateTypCd` | `IntrstRateTypCd` | Pass-through | "" |
| 132 | `BaseRateCd` | `BaseRateCd` | Pass-through | "" |
| 133 | `SpreadPct` | `SpreadPct` | number | 0 |
| 134 | `FixedRatePct` | `FixedRatePct` | number | null |
| 135 | `CeilingPct` | `CeilingPct` | number | null |
| 136 | `FloorPct` | `FloorPct` | number | null |
| 137 | `CalendarBasisCode` | `CalendarBasisCode` | Pass-through | "" |
| 138 | `IntrstAccrualMethodCd` | `IntrstAccrualMethodCd` | Pass-through | "" |
| 139 | `Phase` | *(no DB column)* | **[GAP]** — ETran.Interest requires `Phase` (number) but InterestTbl has no corresponding column. Default to `1` pending business resolution. | **[GAP]** |

### Use of Proceeds Array (from Q9 — UseOfProceedsTbl)

| # | JSON Key | DB Column | Transformation | Default |
|---|---|---|---|---|
| 140 | `ProceedTypCd` | `ProceedTypCd` | Pass-through | "" |
| 141 | `LoanProceedTypCd` | `LoanProceedTypCd` | Pass-through | "" |
| 142 | `ProceedAmt` | `ProceedAmt` | number | 0 |
| 143 | `ProceedOthTypTxt` | `ProceedOthTypTxt` | conditional — omit if empty/null (legacy: `LEN(TRIM()) > 0`) | omit field |

---

## Section 7 — Calculated Fields

### CancelReasonCd / CancelDt — Conditional Output

**Source variables:**
| Variable | Source | DB Column |
|---|---|---|
| `CancelReasonCd` | Q2 | LoanGntyTbl.CancelReasonCd |
| `CancelDt` | Q2 | LoanGntyTbl.CancelDt |

**Formula (verbatim from legacy, line 339–342):**
`<cfif LEN(TRIM(qLoan.CancelReasonCd))>` — only emit if non-empty.

**DataWeave implementation:**
```dataweave
%dw 2.0
output application/json
---
{
  (CancelReasonCd: loan.CancelReasonCd) if (!isEmpty(loan.CancelReasonCd default "")),
  (CancelDt: loan.CancelDt as Date {format: "yyyy-MM-dd"}) if (!isEmpty(loan.CancelReasonCd default ""))
}
```

---

### DisbPayments — Nested Under Disbursement (Group-By DisbSeqNmb)

**Source variables:**
| Variable | Source | DB Column |
|---|---|---|
| `vars.disbursementsRaw` | Q7 | DisbursementTbl LEFT JOIN DisbPaymentTbl |

**Formula (verbatim from legacy, lines 433–456):**
- DISTINCT on DisbSeqNmb for disbursement header
- Sub-query filters: `PaymentAmt IS NOT NULL`
- Group by DisbSeqNmb, nest payment rows

**DataWeave implementation:**
```dataweave
%dw 2.0
output application/json
---
vars.disbursementsRaw
  groupBy $.DisbSeqNmb
  pluck (payments, seqNmb) -> {
    DisbSeqNmb:      payments[0].DisbSeqNmb as Number,
    DisbAmt:         payments[0].DisbAmt as Number default 0,
    DisbDt:          payments[0].DisbDt as Date {format: "yyyy-MM-dd"} default null,
    DisbClosingCode: payments[0].DisbClosingCode default "",
    UndisbAmt:       payments[0].UndisbAmt as Number default 0,
    disbPayments: payments
      filter ($.PaymentAmt != null)
      map (p) -> {
        PaymentAmt:  p.PaymentAmt as Number,
        PaymentDt:   p.PaymentDt as Date {format: "yyyy-MM-dd"} default null,
        PaymentType: p.PaymentType default "",
        PayeeName:   p.PayeeName default "",
        ACHBankName: p.ACHBankName default ""
      }
  }
```

---

### Boolean Y/N → JSON Boolean (Universal CAFS Pattern)

**Formula:** Applied to all indicator columns. Source: `"Y"/"N"` strings in SQL Server.

**DataWeave implementation:**
```dataweave
BnkrptcyInd:     (borrower.BnkrptcyInd default "N") == "Y",
ConvictdInd:     (borrower.ConvictdInd default "N") == "Y",
RevolvingInd:    (loan.RevolvingInd default "N") == "Y",
SoldSecMarketInd:(loan.SoldSecMarketInd default "N") == "Y",
InsFloodInd:     (collateral.InsFloodInd default "N") == "Y",
USCitznInd:      (borrower.USCitznInd default "N") == "Y"
```

---

### ProceedOthTypTxt — Conditional Output

**Formula (verbatim from legacy, line 468–470):**
`<cfif LEN(TRIM(qUopLocal.ProceedOthTypTxt))>` — only emit if non-empty.

**DataWeave implementation:**
```dataweave
(ProceedOthTypTxt: uop.ProceedOthTypTxt) if (!isEmpty(trim(uop.ProceedOthTypTxt default "")))
```

---

## Section 8 — Validation Logic

| # | Check | Source | Condition | Mule Implementation | HTTP Status | Error Code | Error Message |
|---|---|---|---|---|---|---|---|
| 1 | Both identifiers supplied | `queryParams` | both `loanApplicationNumber` AND `loanNumber` present | Choice router before DB calls | 400 | `MISSING_IDENTIFIER` | Must provide loanApplicationNumber or loanNumber — not both and not neither. |
| 2 | Neither identifier supplied | `queryParams` | neither present | Choice router | 400 | `MISSING_IDENTIFIER` | Must provide loanApplicationNumber or loanNumber — not both and not neither. |
| 3 | loanApplicationNumber format | `queryParams.loanApplicationNumber` | fails `^\d{1,10}$` | Validation component | 400 | `INVALID_APP_NUMBER` | loanApplicationNumber must be numeric, up to 10 digits. |
| 4 | loanNumber format | `queryParams.loanNumber` | fails `^\d{10}$` | Validation component | 400 | `INVALID_LOAN_NUMBER` | loanNumber must be exactly 10 numeric digits. |
| 5 | Loan not found (Q1) | Q1 result | `recordCount == 0` | Choice on Q1 result | 404 | `LOAN_NOT_FOUND` | No loan found for the supplied identifier, or access is denied. |
| 6 | Loan not found / no access (Q2) | Q2 result | `recordCount == 0` | Choice on Q2 result | 404 | `LOAN_NOT_FOUND` | No loan found for the supplied identifier, or access is denied. |

---

## Section 9 — Error Handling Strategy

- **Global error handler** in `sba-loan-servicing-sys-api-config.xml`
- `on-error-propagate` for: `VALIDATION`, `EXPRESSION`, `DB` error types
- `on-error-continue`: none — all errors propagate to the global handler

**Error response DataWeave (standard envelope):**
```dataweave
%dw 2.0
output application/json
---
{
  errorCode:    vars.errorCode default "INTERNAL_ERROR",
  errorMessage: error.description default "An unexpected error occurred.",
  timestamp:    now() as String {format: "yyyy-MM-dd'T'HH:mm:ss'Z'"}
}
```

**HTTP status mapping:**
| Error Type | HTTP Status |
|---|---|
| Input validation failure | 400 |
| Loan not found | 404 |
| DB connection failure | 502 |
| All other exceptions | 500 |

---

## Section 10 — Omni Gateway Setup (Flex Gateway)

The following steps must be executed **in this exact order** after deploying the Mule application to CloudHub 2.0. Repeat for each environment (Dev, QA, UAT).

### Step 1 — Create API Instance

```
POST https://anypoint.mulesoft.com/apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis
Authorization: Bearer {token}
Content-Type: application/json

{
  "spec": {
    "groupId": "d0bdc583-272a-429e-ae0f-e08b36c7581f",
    "assetId": "sba-loan-servicing-sys-api",
    "version": "1.0.2"
  },
  "instanceLabel": "sba-loan-servicing-sys-api-{env}",
  "technology": "flexGateway",
  "endpoint": {
    "uri": "https://sba-loan-servicing-sys-api-{env}.{privateSpaceDomain}",
    "proxyUri": "/v1/cafs/loan-servicing",
    "isCloudHub": true
  }
}
```

→ Save returned `apiId`.

### Step 2 — Delete Auto-Created Upstream

The platform auto-creates a dangling upstream from `endpoint.uri`. Delete it:

```
GET /apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}/upstreams
```

Identify the auto-created upstream (no label). Then:

```
DELETE /apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}/upstreams/{autoUpstreamId}
```

### Step 3 — Create Named Upstream

```
POST /apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}/upstreams
Content-Type: application/json

{
  "label": "catweb-upstream",
  "uri": "https://sba-loan-servicing-sys-api-{env}.{privateSpaceDomain}",
  "weight": 100,
  "tlsContext": null
}
```

→ Save returned `upstreamId`.

Note: TLS context is not required for this API (it calls SQL Server via private space, not an external mTLS endpoint).

### Step 4 — Set Routing

```
PATCH /apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}
Content-Type: application/json

{
  "routing": [
    {
      "label": "loan-servicing-route",
      "upstreams": [
        { "id": "{upstreamId}", "weight": 100 }
      ],
      "rules": {
        "methods": "GET",
        "path": "/loans",
        "host": null,
        "headers": null
      }
    }
  ]
}
```

### Step 5 — Deploy to Gateway Target

```
POST /proxies/xapi/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}/deployments
Content-Type: application/json

{
  "gatewayVersion": "1.12.2",
  "targetId": "4a019182-03c3-4ac2-8d7d-e756a9276044",
  "targetName": "sba-non-prod-mfgw",
  "type": "HY"
}
```

### Step 6 — Apply client-id-enforcement Policy

```
POST /apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}/policies
Content-Type: application/json

{
  "policyTemplateId": "433807",
  "assetId": "client-id-enforcement",
  "configurationData": {
    "credentialsOriginHasHttpBasicAuthenticationHeader": "customExpression",
    "clientIdExpression": "#[attributes.headers['client_id']]",
    "clientSecretExpression": "#[attributes.headers['client_secret']]"
  },
  "pointcutData": null
}
```

### Step 7 — Apply message-logging Policy (optional for Dev)

```
POST /apimanager/api/v1/organizations/{orgId}/environments/{envId}/apis/{apiId}/policies
Content-Type: application/json

{
  "policyTemplateId": "433834",
  "assetId": "message-logging",
  "configurationData": {
    "logRequest": true,
    "logResponse": true,
    "messageIdExpression": "#[correlationId]"
  }
}
```

### Step 8 — Verify Proxy is Live

```
GET https://sba-non-prod-mfgw-n2xddv.0qy8as.usa-e1.cloudhub.io/v1/cafs/loan-servicing/loans?loanNumber=1234567890
Headers: client_id: <test_client_id>
         client_secret: <test_client_secret>
```

Expected: `200 OK` with JSON body — or `404` if loan not found (confirms gateway routed and upstream responded).

---

## Section 11 — Environment Configuration

### 11a — Property File Structure

Three files, selected at deploy time via `-Denv=dev|qa|uat`:
- `src/main/resources/configs/config-dev.yaml`
- `src/main/resources/configs/config-qa.yaml`
- `src/main/resources/configs/config-uat.yaml`

Encrypted values use Secure Properties syntax: `![encrypted_value]`

### 11b — HTTP / Runtime Properties

| Property Key | Dev | QA | UAT | Status |
|---|---|---|---|---|
| `http.port` | `8081` | `8081` | `8081` | Derivable |
| `api.basePath` | `/v1/cafs/loan-servicing` | same | same | Derivable |
| `env` | `dev` | `qa` | `uat` | Derivable |

### 11c — Database Properties (catweb — SQL Server)

| Property Key | Dev | QA | UAT | Notes | Status |
|---|---|---|---|---|---|
| `db.catweb.url` | `[MISSING CONFIG]` | `[MISSING CONFIG]` | `[MISSING CONFIG]` | SQL Server JDBC URL: `jdbc:sqlserver://{host}:{port};databaseName=catweb` | **[MISSING CONFIG]** |
| `db.catweb.driver` | `com.microsoft.sqlserver.jdbc.SQLServerDriver` | same | same | SQL Server JDBC driver | Derivable |
| `db.catweb.user` | `![enc_dev_catweb_user]` | `![enc_qa_catweb_user]` | `![enc_uat_catweb_user]` | Encrypted | **[MISSING CONFIG]** |
| `db.catweb.password` | `![enc_dev_catweb_pass]` | `![enc_qa_catweb_pass]` | `![enc_uat_catweb_pass]` | Encrypted | **[MISSING CONFIG]** |
| `db.catweb.minPoolSize` | `2` | `2` | `2` | Derivable |
| `db.catweb.maxPoolSize` | `10` | `15` | `15` | Derivable |
| `db.catweb.acquisitionTimeout` | `30` | `30` | `30` | Seconds | Derivable |
| `db.catweb.queryTimeout` | `120` | `120` | `120` | Seconds — from legacy timeout="120" on qLoan | Derivable |

### 11d — Secure Properties Encryption Key

| Property Key | Notes | Status |
|---|---|---|
| `secure.key` | JVM arg at deploy time: `-Dsecure.key=...` — never stored in property file | **[MISSING CONFIG]** |

### 11e — Anypoint Platform / API Manager Properties

| Property Key | Dev | QA | UAT | Notes | Status |
|---|---|---|---|---|---|
| `api.id` | `[MISSING CONFIG]` | `[MISSING CONFIG]` | `[MISSING CONFIG]` | Obtained after completing Section 10 Steps 1–5 in each env | **[MISSING CONFIG]** |
| `anypoint.platform.client_id` | `ccd1782afc5e408592cfa1caf9a85700` | same | same | Connected App client_id | Derivable |
| `anypoint.platform.client_secret` | `![enc_dev_platform_secret]` | `![enc_qa_platform_secret]` | `![enc_uat_platform_secret]` | Encrypted connected app secret | **[MISSING CONFIG]** |

### 11f — CloudHub 2.0 Deployment Properties

| Property | Dev | QA | UAT | Notes | Status |
|---|---|---|---|---|---|
| Application name | `sba-loan-servicing-sys-api-dev` | `sba-loan-servicing-sys-api-qa` | `sba-loan-servicing-sys-api-uat` | Derivable |
| vCores | `[MISSING CONFIG]` | `[MISSING CONFIG]` | `[MISSING CONFIG]` | Worker sizing | **[MISSING CONFIG]** |
| Replicas | `1` | `[MISSING CONFIG]` | `[MISSING CONFIG]` | HA requirements unknown | **[MISSING CONFIG]** |
| Private Space | `sba-non-prod-ps` | same | same | Derivable |
| Region | `usa-e1` | same | same | Derivable |
| Business Group | `CAFS (d0bdc583-272a-429e-ae0f-e08b36c7581f)` | same | same | Derivable |

### 11g — Upstream HTTP Services

No upstream HTTP services identified. The API queries SQL Server directly via private space — no HTTP callouts.

### 11h — Logging Properties

| Property Key | Dev | QA | UAT | Status |
|---|---|---|---|---|
| `log.level` | `DEBUG` | `INFO` | `INFO` | Derivable |
| `log.maskFields` | `[MISSING CONFIG]` | same | same | PII fields to mask: TaxId, BirthDt, PrimaryPhone, PrimaryEmail, AlienRgstrtnNmb — confirm with security review |

---

## Section 12 — MUnit Test Cases

| # | Test Name | Scenario | Mocks Required | Input | Expected HTTP Status | Expected Response |
|---|---|---|---|---|---|---|
| 1 | Happy path — by ApplicationNumber | Valid loanApplicationNumber, all DB queries return full data | Q1, Q2, Q3–Q9 mocked | `loanApplicationNumber=9876543210` | 200 | Full JSON response with loan, borrowers, principals, guarantors, collateral, disbursements (with nested payments), interest, useOfProceeds |
| 2 | Happy path — by LoanNumber | Valid loanNumber, skip Q1 | Q2, Q3–Q9 mocked | `loanNumber=1234567890` | 200 | Full JSON response |
| 3 | Both identifiers provided | Validation failure | None | `loanApplicationNumber=123&loanNumber=1234567890` | 400 | `{"errorCode":"MISSING_IDENTIFIER", ...}` |
| 4 | Neither identifier provided | Validation failure | None | (no params) | 400 | `{"errorCode":"MISSING_IDENTIFIER", ...}` |
| 5 | Invalid ApplicationNumber format | Non-numeric | None | `loanApplicationNumber=ABC123` | 400 | `{"errorCode":"INVALID_APP_NUMBER", ...}` |
| 6 | Invalid LoanNumber format | Not 10 digits | None | `loanNumber=12345` | 400 | `{"errorCode":"INVALID_LOAN_NUMBER", ...}` |
| 7 | Loan not found (Q1) | Q1 returns empty result | Q1 mocked to return 0 rows | `loanApplicationNumber=0000000001` | 404 | `{"errorCode":"LOAN_NOT_FOUND", ...}` |
| 8 | Loan not found (Q2) | Q2 returns empty result | Q1 returns row, Q2 mocked to return 0 rows | `loanApplicationNumber=9876543210` | 404 | `{"errorCode":"LOAN_NOT_FOUND", ...}` |
| 9 | Cancelled loan response | CancelReasonCd populated | Q2 returns CancelReasonCd + CancelDt | `loanApplicationNumber=1111111111` | 200 | Response includes `CancelReasonCd` and `CancelDt` fields |
| 10 | No disbursement payments | DisbPaymentTbl rows have null PaymentAmt | Q7 mocked with PaymentAmt=null | `loanApplicationNumber=2222222222` | 200 | Response includes disbursements with empty `disbPayments: []` |
| 11 | DB connection failure | DB unreachable | Q1 mock throws DB:CONNECTIVITY | `loanApplicationNumber=9876543210` | 502 | `{"errorCode":"BAD_GATEWAY", ...}` |
| 12 | Borrower boolean conversion | Y/N values in BorrowerTbl | Q3 returns BnkrptcyInd="Y", ConvictdInd="N" | `loanApplicationNumber=3333333333` | 200 | `BnkrptcyInd: true`, `ConvictdInd: false` in response |

---

## Section 13 — Conflicts with Mapping Sheet

No separate mapping sheet was provided for this API. Legacy code (`act_ExtractServicing.cfm`) is the sole source of truth.

**Notable modernization decisions (not conflicts):**
- Legacy auth (CLSUsername/CLSPassword/CLSPIN) → replaced by Omni Gateway client_id enforcement
- Legacy ExtractVersion field → dropped (version in URI and Exchange asset version)
- Legacy batch mode (ExtractAppList, ExtractLoanList) → deferred to v2
- Legacy inclLqd / inclOda flags → deferred to v2
- Legacy lender-scoped access control (`WHERE lnd.LenderID = qAuthUser.LenderID`) → replaced by API Manager consumer app governance

---

## Section 14 — ⚠️ HUMAN APPROVAL GATE

**Status: APPROVED — 2026-06-28 — Vikas Sharma**

### 14a — Missing Configuration

| # | Config Item | Property Key(s) | What is needed | Who provides it |
|---|---|---|---|---|
| 1 | catweb SQL Server JDBC URL | `db.catweb.url` (dev/qa/uat) | JDBC connection string per env | DBA / Platform team |
| 2 | catweb DB credentials | `db.catweb.user`, `db.catweb.password` (dev/qa/uat) | DB username and password per env | DBA / Platform team |
| 3 | Secure Properties encryption key | `secure.key` | Encryption key for sensitive properties | Platform / Security team |
| 4 | API Manager instance ID | `api.id` (dev/qa/uat) | Created after Section 10 Omni Gateway setup | MuleSoft admin |
| 5 | CloudHub vCores / replicas | Deployment config | Worker sizing for each environment | Platform architect |
| 6 | PII fields mask list | `log.maskFields` | Security-approved list of fields to mask before logging | Security / compliance team |

### 14b — [GAP] Items

| # | Section | Gap Description | What is needed | Who provides it |
|---|---|---|---|---|
| 1 | Section 6 — Interest | `ETran.Interest.Phase` is required by the ETran type but `InterestTbl` has no corresponding column. Defaulted to `1` pending resolution. | Business confirmation of correct default or source column | Business / Data architect |

### 14c — Human Sign-Off Checklist

Before running `/mule-development`, the reviewer must confirm:

- [x] All `[MISSING CONFIG]` items in Section 14a have been filled in
- [x] Section 14b GAP item (Interest.Phase) has been resolved with the business
- [x] catweb SQL Server JDBC URLs have been validated (connectable from `sba-non-prod-ps` private space)
- [x] Secure Properties encryption key agreed and stored securely
- [x] CloudHub worker sizing confirmed
- [x] Omni Gateway setup (Section 10) will be executed before deploying to each environment
- [x] PII/PHI fields to mask in logging confirmed by security review
- [x] ETran type library version `1.0.2` accessible from `pom.xml` Exchange dependency
