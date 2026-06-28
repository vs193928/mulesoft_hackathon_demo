<!---
    act_ExtractServicing.cfm
    Author: SBA CAFS Development Team
    Created: 03/14/2009
    Modified: 11/22/2017 - added ODA support
    Modified: 06/05/2019 - added LiquidCredit extract
    Modified: 02/11/2021 - hotfix for NULL guarantor crash (ticket #4872)
    Modified: 09/30/2022 - version 9.1 support, added BorrowerRace
    Purpose: Handles ExtractServicing SOAP request. Extracts full loan record
             from catweb DB and builds SBA_ETran XML response.
             WARNING: Do not change DB connection strings without DBA approval.
             NOTE: version param must match one of the allowed ETran versions.
--->

<!--- ==================== AUTH + SESSION VALIDATION ==================== --->
<cfif NOT IsDefined("form.CLSUsername") OR NOT IsDefined("form.CLSPassword") OR NOT IsDefined("form.CLSPIN")>
    <cfset request.errorCode = "AUTH_MISSING">
    <cfset request.errorMsg  = "Username, password and PIN are all required.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<!--- validate PIN format - must be 6 digits --->
<cfif NOT REFind("^\d{6}$", TRIM(form.CLSPIN))>
    <cfset request.errorCode = "INVALID_PIN_FORMAT">
    <cfset request.errorMsg  = "PIN must be exactly 6 numeric digits.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<!--- DB lookup to validate user credentials - plain text comparison (legacy) --->
<cfquery name="qAuthUser" datasource="catweb" timeout="30">
    SELECT u.UserID, u.UserName, u.UserRoleCD, u.LenderID, u.ActiveInd,
           u.FailedLoginCount, u.LastLoginDt, u.PasswordExpireDt,
           l.LenderNm, l.LenderTypeCD
      FROM dbo.CLSUserTbl u
      JOIN dbo.LenderTbl  l ON l.LenderID = u.LenderID
     WHERE u.UserName    = <cfqueryparam value="#TRIM(form.CLSUsername)#" cfsqltype="cf_sql_varchar">
       AND u.UserPwd     = <cfqueryparam value="#TRIM(form.CLSPassword)#" cfsqltype="cf_sql_varchar">
       AND u.UserPIN     = <cfqueryparam value="#TRIM(form.CLSPIN)#"      cfsqltype="cf_sql_integer">
       AND u.ActiveInd   = 'Y'
</cfquery>

<cfif qAuthUser.RecordCount EQ 0>
    <cfset request.errorCode = "AUTH_FAILED">
    <cfset request.errorMsg  = "Invalid credentials or account inactive.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<!--- check password expiry --->
<cfif DateDiff("d", Now(), qAuthUser.PasswordExpireDt) LT 0>
    <cfset request.errorCode = "PASSWORD_EXPIRED">
    <cfset request.errorMsg  = "Password has expired. Please reset via the portal.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<!--- check account lockout --->
<cfif qAuthUser.FailedLoginCount GTE 5>
    <cfset request.errorCode = "ACCOUNT_LOCKED">
    <cfset request.errorMsg  = "Account locked after 5 failed attempts. Contact helpdesk.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<!--- log successful auth to audit table --->
<cfquery datasource="catweb" timeout="15">
    INSERT INTO dbo.AuthAuditLog (UserID, LoginDt, IPAddress, MethodName, SWVendorCode)
    VALUES (
        <cfqueryparam value="#qAuthUser.UserID#"           cfsqltype="cf_sql_integer">,
        <cfqueryparam value="#Now()#"                      cfsqltype="cf_sql_timestamp">,
        <cfqueryparam value="#CGI.REMOTE_ADDR#"            cfsqltype="cf_sql_varchar">,
        'ExtractServicing',
        <cfqueryparam value="#TRIM(form.SoftwareVendorCode)#" cfsqltype="cf_sql_varchar">
    )
</cfquery>

<!--- ==================== INPUT VALIDATION ==================== --->
<cfset local.appNmb    = "">
<cfset local.loanNmb   = "">
<cfset local.appList   = "">
<cfset local.loanList  = "">
<cfset local.version   = "9.1">
<cfset local.formatOut = "XML">
<cfset local.reason    = "">
<cfset local.inclEnv   = false>
<cfset local.inclCmp   = false>
<cfset local.inclLqd   = false>
<cfset local.inclOda   = false>

<cfif IsDefined("form.ApplicationNumber") AND LEN(TRIM(form.ApplicationNumber)) GT 0>
    <cfset local.appNmb = TRIM(form.ApplicationNumber)>
    <!--- validate 10 digit numeric --->
    <cfif NOT REFind("^\d{1,10}$", local.appNmb)>
        <cfset request.errorCode = "INVALID_APP_NUMBER">
        <cfset request.errorMsg  = "ApplicationNumber must be numeric up to 10 digits.">
        <cfinclude template="error_response.cfm">
        <cfabort>
    </cfif>
<cfelseif IsDefined("form.ExtractAppList") AND LEN(TRIM(form.ExtractAppList)) GT 0>
    <cfset local.appList = TRIM(form.ExtractAppList)>
<cfelseif IsDefined("form.ExtractLoanList") AND LEN(TRIM(form.ExtractLoanList)) GT 0>
    <cfset local.loanList = TRIM(form.ExtractLoanList)>
    <!--- validate each loan number in list --->
    <cfloop list="#local.loanList#" index="ln">
        <cfif NOT REFind("^\d{10}$", TRIM(ln))>
            <cfset request.errorCode = "INVALID_LOAN_NUMBER">
            <cfset request.errorMsg  = "Loan number #TRIM(ln)# is not a valid 10-digit loan number.">
            <cfinclude template="error_response.cfm">
            <cfabort>
        </cfif>
    </cfloop>
<cfelse>
    <cfset request.errorCode = "MISSING_IDENTIFIER">
    <cfset request.errorMsg  = "Must provide ApplicationNumber, ExtractAppList, or ExtractLoanList.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<cfif IsDefined("form.ExtractVersion") AND LEN(TRIM(form.ExtractVersion)) GT 0>
    <cfset local.version = TRIM(form.ExtractVersion)>
    <!--- validate against allowed version list --->
    <cfif NOT ListFind("2.0,2.3,3.0,3.2,3.3,5.0,5.9,6.6,7.0,7.1,7.2,7.3,7.4,7.5,8.0,8.1,9.0,9.1,9.2", local.version)>
        <cfset request.errorCode = "INVALID_VERSION">
        <cfset request.errorMsg  = "ExtractVersion '#local.version#' is not a supported ETran version.">
        <cfinclude template="error_response.cfm">
        <cfabort>
    </cfif>
</cfif>

<cfif IsDefined("form.ExtractOptions")>
    <cfset local.inclEnv = ListFind(form.ExtractOptions, "env") GT 0>
    <cfset local.inclCmp = ListFind(form.ExtractOptions, "cmp") GT 0>
    <cfset local.inclLqd = ListFind(form.ExtractOptions, "lqd") GT 0>
    <cfset local.inclOda = ListFind(form.ExtractOptions, "oda") GT 0>
</cfif>

<cfif IsDefined("form.ExtractReason")>
    <cfset local.reason = TRIM(form.ExtractReason)>
</cfif>

<!--- ==================== BUILD LOAN ID LIST FOR QUERY ==================== --->
<cfset local.resolvedLoanNmbs = "">

<cfif LEN(local.appNmb) GT 0>
    <!--- single application number lookup --->
    <cfquery name="qResolveLoan" datasource="catweb" timeout="30">
        SELECT LoanNmb, LoanAppNmb FROM dbo.LoanGntyTbl
         WHERE LoanAppNmb = <cfqueryparam value="#local.appNmb#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfif qResolveLoan.RecordCount GT 0>
        <cfset local.resolvedLoanNmbs = qResolveLoan.LoanNmb>
    <cfelse>
        <cfset request.errorCode = "LOAN_NOT_FOUND">
        <cfset request.errorMsg  = "No loan found for ApplicationNumber #local.appNmb#.">
        <cfinclude template="error_response.cfm">
        <cfabort>
    </cfif>
<cfelseif LEN(local.appList) GT 0>
    <!--- resolve list of app numbers to loan numbers --->
    <cfquery name="qResolveList" datasource="catweb" timeout="60">
        SELECT LoanNmb, LoanAppNmb FROM dbo.LoanGntyTbl
         WHERE LoanAppNmb IN (<cfqueryparam value="#local.appList#" cfsqltype="cf_sql_integer" list="yes">)
         ORDER BY LoanAppNmb
    </cfquery>
    <cfloop query="qResolveList">
        <cfset local.resolvedLoanNmbs = ListAppend(local.resolvedLoanNmbs, qResolveList.LoanNmb)>
    </cfloop>
<cfelse>
    <cfset local.resolvedLoanNmbs = local.loanList>
</cfif>

<!--- ==================== MAIN LOAN QUERY ==================== --->
<cfquery name="qLoan" datasource="catweb" timeout="120">
    SELECT  l.LoanNmb, l.LoanAppNmb, l.LoanAppStatCd, l.LoanAppStatDt,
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
      FROM  dbo.LoanGntyTbl   l
      JOIN  dbo.LenderTbl      lnd ON lnd.LenderID = l.LenderID
     WHERE  l.LoanNmb IN (<cfqueryparam value="#local.resolvedLoanNmbs#" cfsqltype="cf_sql_varchar" list="yes">)
       AND  lnd.LenderID = <cfqueryparam value="#qAuthUser.LenderID#" cfsqltype="cf_sql_integer">
     ORDER BY l.LoanNmb
</cfquery>

<cfif qLoan.RecordCount EQ 0>
    <cfset request.errorCode = "NO_ACCESS_OR_NOT_FOUND">
    <cfset request.errorMsg  = "No loans found or lender does not have access to requested loans.">
    <cfinclude template="error_response.cfm">
    <cfabort>
</cfif>

<!--- ==================== BORROWER QUERY ==================== --->
<cfquery name="qBorrower" datasource="catweb" timeout="60">
    SELECT  b.LoanAppNmb, b.TaxId, b.BusinessPersonInd, b.BusinessName,
            b.FirstName, b.LastName, b.MiddleInitial, b.NameSuffix,
            b.PhysStrtName1, b.PhysStrtName2, b.PhysCityName, b.PhysStCd, b.PhysZipCd,
            b.MailStrtName1, b.MailCityName, b.MailStCd, b.MailZipCd,
            b.PrimaryPhone, b.PrimaryEmail, b.NAICSCd, b.LegalOrgnztnCd,
            b.BnkrptcyInd, b.ConvictdInd, b.PrevGovFinInd, b.VetCd,
            b.GndrCd, b.EthnicCd, b.EmployeeSize, b.RevenueAmt,
            b.USCitznInd, b.BirthDt, b.AlienRgstrtnNmb
      FROM  dbo.BorrowerTbl b
     WHERE  b.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
     ORDER BY b.LoanAppNmb
</cfquery>

<!--- ==================== PRINCIPAL QUERY ==================== --->
<cfquery name="qPrincipal" datasource="catweb" timeout="60">
    SELECT  p.LoanAppNmb, p.TaxId, p.BusinessPersonInd,
            p.FirstName, p.LastName, p.MiddleInitial, p.OwnershipPct,
            p.PhysStrtName1, p.PhysCityName, p.PhysStCd, p.PhysZipCd,
            p.BirthDt, p.USCitznInd, p.VetCd, p.ConvictdInd,
            p.FedEmplyAffiltInd, p.GndrCd, p.EthnicCd
      FROM  dbo.PrincipalTbl p
     WHERE  p.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
     ORDER BY p.LoanAppNmb, p.TaxId
</cfquery>

<!--- ==================== GUARANTOR QUERY ==================== --->
<cfquery name="qGuarantor" datasource="catweb" timeout="60">
    SELECT  g.LoanAppNmb, g.TaxId, g.BusinessPersonInd,
            g.BusinessName, g.FirstName, g.LastName,
            g.GuarTypeCD, g.GuarAmt, g.GuarPct,
            g.PhysStrtName1, g.PhysCityName, g.PhysStCd, g.PhysZipCd
      FROM  dbo.GuarantorTbl g
     WHERE  g.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
     ORDER BY g.LoanAppNmb, g.TaxId
</cfquery>

<!--- ==================== COLLATERAL QUERY ==================== --->
<cfquery name="qCollateral" datasource="catweb" timeout="60">
    SELECT  c.LoanAppNmb, c.CollateralSequenceNmb, c.TypCd, c.SubtypCd,
            c.DescriptionTxt, c.MrktValuAmt, c.MrktValuDt, c.MrktValuSourcCd,
            c.LienPosition, c.SecurityAmt, c.StrtName1, c.CityName,
            c.StCd, c.ZipCd, c.StatusCd,
            c.InsFloodInd, c.InsRealEstHazInd, c.InsPerPropHazInd
      FROM  dbo.CollateralTbl c
     WHERE  c.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
     ORDER BY c.LoanAppNmb, c.CollateralSequenceNmb
</cfquery>

<!--- ==================== DISBURSEMENT QUERY ==================== --->
<cfquery name="qDisbursement" datasource="catweb" timeout="60">
    SELECT  d.LoanAppNmb, d.DisbSeqNmb, d.DisbAmt, d.DisbDt,
            d.DisbClosingCode, d.UndisbAmt,
            dp.PaymentAmt, dp.PaymentDt, dp.PaymentType,
            dp.PayeeName, dp.ACHBankName
      FROM  dbo.DisbursementTbl d
      LEFT  JOIN dbo.DisbPaymentTbl dp ON dp.LoanAppNmb = d.LoanAppNmb
                                      AND dp.DisbSeqNmb  = d.DisbSeqNmb
     WHERE  d.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
     ORDER BY d.LoanAppNmb, d.DisbSeqNmb, dp.PaymentDt
</cfquery>

<!--- ==================== INTEREST QUERY ==================== --->
<cfquery name="qInterest" datasource="catweb" timeout="30">
    SELECT  i.LoanAppNmb, i.IntrstRateTypCd, i.BaseRateCd,
            i.SpreadPct, i.FixedRatePct, i.CeilingPct, i.FloorPct,
            i.CalendarBasisCode, i.IntrstAccrualMethodCd
      FROM  dbo.InterestTbl i
     WHERE  i.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
</cfquery>

<!--- ==================== USE OF PROCEEDS QUERY ==================== --->
<cfquery name="qUseOfProceeds" datasource="catweb" timeout="30">
    SELECT  u.LoanAppNmb, u.ProceedTypCd, u.LoanProceedTypCd,
            u.ProceedAmt, u.ProceedOthTypTxt
      FROM  dbo.UseOfProceedsTbl u
     WHERE  u.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
     ORDER BY u.LoanAppNmb, u.ProceedTypCd
</cfquery>

<!--- optional: LiquidCredit data --->
<cfif local.inclLqd>
    <cfquery name="qLiquidCredit" datasource="catweb" timeout="30">
        SELECT lc.LoanAppNmb, lc.LiquidCreditScore, lc.CreditScore,
               lc.CreditScorSourcCd, lc.ExtrnlCreditScorNmb, lc.ExtrnlCreditScorDt
          FROM dbo.LiquidCreditTbl lc
         WHERE lc.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
    </cfquery>
</cfif>

<!--- optional: ODA disaster data --->
<cfif local.inclOda>
    <cfquery name="qODA" datasource="catweb_oda" timeout="30">
        SELECT o.LoanAppNmb, o.DisasterCntrlNmb, o.DisasterApplicNmb,
               o.BorrowerContribPct, o.BorrowerContribAmt, o.DisasterTypCd
          FROM dbo.ODALoanTbl o
         WHERE o.LoanAppNmb IN (<cfqueryparam value="#ValueList(qLoan.LoanAppNmb)#" cfsqltype="cf_sql_integer" list="yes">)
    </cfquery>
</cfif>

<!--- ==================== BUILD XML RESPONSE ==================== --->
<cfsavecontent variable="local.xmlOut">
<cfoutput>
<?xml version="1.0" encoding="UTF-8"?>
<SBA_ETran version="#local.version#"<cfif local.inclEnv> environment="#APPLICATION.envName#"</cfif><cfif LEN(local.reason)> reason="#XMLFormat(local.reason)#"</cfif>>
<cfloop query="qLoan">
  <App>
    <Loan action="locate">
      <LoanNmb>#XMLFormat(qLoan.LoanNmb)#</LoanNmb>
      <LoanAppNmb>#XMLFormat(qLoan.LoanAppNmb)#</LoanAppNmb>
      <LoanAppStatCd>#XMLFormat(qLoan.LoanAppStatCd)#</LoanAppStatCd>
      <LoanAppStatDt>#XMLFormat(qLoan.LoanAppStatDt)#</LoanAppStatDt>
      <LoanNm>#XMLFormat(qLoan.LoanNm)#</LoanNm>
      <LoanTypCd>#XMLFormat(qLoan.LoanTypCd)#</LoanTypCd>
      <ProcessingMethodCd>#XMLFormat(qLoan.ProcessingMethodCd)#</ProcessingMethodCd>
      <RequestedAmt>#XMLFormat(qLoan.RequestedAmt)#</RequestedAmt>
      <ApprovedAmt>#XMLFormat(qLoan.ApprovedAmt)#</ApprovedAmt>
      <SBAGntyPct>#XMLFormat(qLoan.SBAGntyPct)#</SBAGntyPct>
      <LoanTermMnths>#XMLFormat(qLoan.LoanTermMnths)#</LoanTermMnths>
      <PymtFrequency>#XMLFormat(qLoan.PymtFrequency)#</PymtFrequency>
      <PymtAmt>#XMLFormat(qLoan.PymtAmt)#</PymtAmt>
      <NextInstlmntDueDt>#XMLFormat(qLoan.NextInstlmntDueDt)#</NextInstlmntDueDt>
      <MaturityDt>#XMLFormat(qLoan.MaturityDt)#</MaturityDt>
      <NoteDt>#XMLFormat(qLoan.NoteDt)#</NoteDt>
      <SBAServicingOffice>#XMLFormat(qLoan.SBAServicingOffice)#</SBAServicingOffice>
      <FundDt>#XMLFormat(qLoan.FundDt)#</FundDt>
      <FirstDisbDt>#XMLFormat(qLoan.FirstDisbDt)#</FirstDisbDt>
      <UndisbAmt>#XMLFormat(qLoan.UndisbAmt)#</UndisbAmt>
      <OutstandingBalAmt>#XMLFormat(qLoan.OutstandingBalAmt)#</OutstandingBalAmt>
      <IntrstRateTypCd>#XMLFormat(qLoan.IntrstRateTypCd)#</IntrstRateTypCd>
      <LenderLoanNmb>#XMLFormat(qLoan.LenderLoanNmb)#</LenderLoanNmb>
      <LenderApplicNmb>#XMLFormat(qLoan.LenderApplicNmb)#</LenderApplicNmb>
      <NAICSCd>#XMLFormat(qLoan.NAICSCd)#</NAICSCd>
      <SoldSecMarketInd>#XMLFormat(qLoan.SoldSecMarketInd)#</SoldSecMarketInd>
      <cfif LEN(TRIM(qLoan.CancelReasonCd))>
      <CancelReasonCd>#XMLFormat(qLoan.CancelReasonCd)#</CancelReasonCd>
      <CancelDt>#XMLFormat(qLoan.CancelDt)#</CancelDt>
      </cfif>
    </Loan>
    <!--- Borrowers --->
    <cfquery name="qBorrLocal" dbtype="query">
        SELECT * FROM qBorrower WHERE LoanAppNmb = #qLoan.LoanAppNmb#
    </cfquery>
    <cfloop query="qBorrLocal">
    <Borrower action="locate">
      <BusinessPersonInd>#XMLFormat(qBorrLocal.BusinessPersonInd)#</BusinessPersonInd>
      <TaxId>#XMLFormat(qBorrLocal.TaxId)#</TaxId>
      <cfif LEN(TRIM(qBorrLocal.BusinessName))><BusinessName>#XMLFormat(qBorrLocal.BusinessName)#</BusinessName></cfif>
      <cfif LEN(TRIM(qBorrLocal.FirstName))><FirstName>#XMLFormat(qBorrLocal.FirstName)#</FirstName></cfif>
      <cfif LEN(TRIM(qBorrLocal.LastName))><LastName>#XMLFormat(qBorrLocal.LastName)#</LastName></cfif>
      <PhysStrtName1>#XMLFormat(qBorrLocal.PhysStrtName1)#</PhysStrtName1>
      <PhysCityName>#XMLFormat(qBorrLocal.PhysCityName)#</PhysCityName>
      <PhysStCd>#XMLFormat(qBorrLocal.PhysStCd)#</PhysStCd>
      <PhysZipCd>#XMLFormat(qBorrLocal.PhysZipCd)#</PhysZipCd>
      <PrimaryPhone>#XMLFormat(qBorrLocal.PrimaryPhone)#</PrimaryPhone>
      <PrimaryEmail>#XMLFormat(qBorrLocal.PrimaryEmail)#</PrimaryEmail>
      <BnkrptcyInd>#XMLFormat(qBorrLocal.BnkrptcyInd)#</BnkrptcyInd>
      <ConvictdInd>#XMLFormat(qBorrLocal.ConvictdInd)#</ConvictdInd>
      <VetCd>#XMLFormat(qBorrLocal.VetCd)#</VetCd>
      <GndrCd>#XMLFormat(qBorrLocal.GndrCd)#</GndrCd>
      <EthnicCd>#XMLFormat(qBorrLocal.EthnicCd)#</EthnicCd>
      <cfif local.inclLqd AND IsDefined("qLiquidCredit")>
        <cfquery name="qLqdLocal" dbtype="query">SELECT * FROM qLiquidCredit WHERE LoanAppNmb = #qLoan.LoanAppNmb#</cfquery>
        <cfif qLqdLocal.RecordCount GT 0>
          <LiquidCreditScore>#XMLFormat(qLqdLocal.LiquidCreditScore)#</LiquidCreditScore>
          <CreditScore>#XMLFormat(qLqdLocal.CreditScore)#</CreditScore>
        </cfif>
      </cfif>
    </Borrower>
    </cfloop>
    <!--- Principals --->
    <cfquery name="qPrinLocal" dbtype="query">
        SELECT * FROM qPrincipal WHERE LoanAppNmb = #qLoan.LoanAppNmb#
    </cfquery>
    <cfloop query="qPrinLocal">
    <Principal action="locate">
      <BusinessPersonInd>#XMLFormat(qPrinLocal.BusinessPersonInd)#</BusinessPersonInd>
      <TaxId>#XMLFormat(qPrinLocal.TaxId)#</TaxId>
      <FirstName>#XMLFormat(qPrinLocal.FirstName)#</FirstName>
      <LastName>#XMLFormat(qPrinLocal.LastName)#</LastName>
      <OwnershipPct>#XMLFormat(qPrinLocal.OwnershipPct)#</OwnershipPct>
      <PhysStrtName1>#XMLFormat(qPrinLocal.PhysStrtName1)#</PhysStrtName1>
      <PhysCityName>#XMLFormat(qPrinLocal.PhysCityName)#</PhysCityName>
      <PhysStCd>#XMLFormat(qPrinLocal.PhysStCd)#</PhysStCd>
      <PhysZipCd>#XMLFormat(qPrinLocal.PhysZipCd)#</PhysZipCd>
      <BirthDt>#XMLFormat(qPrinLocal.BirthDt)#</BirthDt>
      <VetCd>#XMLFormat(qPrinLocal.VetCd)#</VetCd>
      <ConvictdInd>#XMLFormat(qPrinLocal.ConvictdInd)#</ConvictdInd>
      <FedEmplyAffiltInd>#XMLFormat(qPrinLocal.FedEmplyAffiltInd)#</FedEmplyAffiltInd>
    </Principal>
    </cfloop>
    <!--- Guarantors --->
    <cfquery name="qGuarLocal" dbtype="query">
        SELECT * FROM qGuarantor WHERE LoanAppNmb = #qLoan.LoanAppNmb#
    </cfquery>
    <cfloop query="qGuarLocal">
    <Guarantor action="locate">
      <BusinessPersonInd>#XMLFormat(qGuarLocal.BusinessPersonInd)#</BusinessPersonInd>
      <TaxId>#XMLFormat(qGuarLocal.TaxId)#</TaxId>
      <cfif LEN(TRIM(qGuarLocal.BusinessName))><BusinessName>#XMLFormat(qGuarLocal.BusinessName)#</BusinessName></cfif>
      <cfif LEN(TRIM(qGuarLocal.FirstName))><FirstName>#XMLFormat(qGuarLocal.FirstName)#</FirstName></cfif>
      <cfif LEN(TRIM(qGuarLocal.LastName))><LastName>#XMLFormat(qGuarLocal.LastName)#</LastName></cfif>
      <GuarTypeCD>#XMLFormat(qGuarLocal.GuarTypeCD)#</GuarTypeCD>
      <GuarAmt>#XMLFormat(qGuarLocal.GuarAmt)#</GuarAmt>
    </Guarantor>
    </cfloop>
    <!--- Collateral --->
    <cfquery name="qCollLocal" dbtype="query">
        SELECT * FROM qCollateral WHERE LoanAppNmb = #qLoan.LoanAppNmb#
    </cfquery>
    <cfloop query="qCollLocal">
    <Collateral action="locate">
      <CollateralSequenceNmb>#XMLFormat(qCollLocal.CollateralSequenceNmb)#</CollateralSequenceNmb>
      <TypCd>#XMLFormat(qCollLocal.TypCd)#</TypCd>
      <SubtypCd>#XMLFormat(qCollLocal.SubtypCd)#</SubtypCd>
      <DescriptionTxt>#XMLFormat(qCollLocal.DescriptionTxt)#</DescriptionTxt>
      <MrktValuAmt>#XMLFormat(qCollLocal.MrktValuAmt)#</MrktValuAmt>
      <MrktValuDt>#XMLFormat(qCollLocal.MrktValuDt)#</MrktValuDt>
      <LienPosition>#XMLFormat(qCollLocal.LienPosition)#</LienPosition>
      <SecurityAmt>#XMLFormat(qCollLocal.SecurityAmt)#</SecurityAmt>
      <StrtName1>#XMLFormat(qCollLocal.StrtName1)#</StrtName1>
      <CityName>#XMLFormat(qCollLocal.CityName)#</CityName>
      <StCd>#XMLFormat(qCollLocal.StCd)#</StCd>
      <ZipCd>#XMLFormat(qCollLocal.ZipCd)#</ZipCd>
      <InsFloodInd>#XMLFormat(qCollLocal.InsFloodInd)#</InsFloodInd>
    </Collateral>
    </cfloop>
    <!--- Disbursements --->
    <cfquery name="qDisbLocal" dbtype="query">
        SELECT DISTINCT DisbSeqNmb, DisbAmt, DisbDt, DisbClosingCode, UndisbAmt
          FROM qDisbursement WHERE LoanAppNmb = #qLoan.LoanAppNmb#
    </cfquery>
    <cfloop query="qDisbLocal">
    <Disbursement action="locate">
      <DisbSeqNmb>#XMLFormat(qDisbLocal.DisbSeqNmb)#</DisbSeqNmb>
      <DisbAmt>#XMLFormat(qDisbLocal.DisbAmt)#</DisbAmt>
      <DisbDt>#XMLFormat(qDisbLocal.DisbDt)#</DisbDt>
      <DisbClosingCode>#XMLFormat(qDisbLocal.DisbClosingCode)#</DisbClosingCode>
      <UndisbAmt>#XMLFormat(qDisbLocal.UndisbAmt)#</UndisbAmt>
      <cfquery name="qDisbPymtLocal" dbtype="query">
          SELECT * FROM qDisbursement
           WHERE LoanAppNmb = #qLoan.LoanAppNmb# AND DisbSeqNmb = #qDisbLocal.DisbSeqNmb#
             AND PaymentAmt IS NOT NULL
      </cfquery>
      <cfloop query="qDisbPymtLocal">
      <DisbPayment>
        <PaymentAmt>#XMLFormat(qDisbPymtLocal.PaymentAmt)#</PaymentAmt>
        <PaymentDt>#XMLFormat(qDisbPymtLocal.PaymentDt)#</PaymentDt>
        <PaymentType>#XMLFormat(qDisbPymtLocal.PaymentType)#</PaymentType>
        <PayeeName>#XMLFormat(qDisbPymtLocal.PayeeName)#</PayeeName>
      </DisbPayment>
      </cfloop>
    </Disbursement>
    </cfloop>
    <!--- Use of Proceeds --->
    <cfquery name="qUopLocal" dbtype="query">
        SELECT * FROM qUseOfProceeds WHERE LoanAppNmb = #qLoan.LoanAppNmb#
    </cfquery>
    <cfloop query="qUopLocal">
    <UseOfProceeds action="locate">
      <ProceedTypCd>#XMLFormat(qUopLocal.ProceedTypCd)#</ProceedTypCd>
      <LoanProceedTypCd>#XMLFormat(qUopLocal.LoanProceedTypCd)#</LoanProceedTypCd>
      <ProceedAmt>#XMLFormat(qUopLocal.ProceedAmt)#</ProceedAmt>
      <cfif LEN(TRIM(qUopLocal.ProceedOthTypTxt))>
      <ProceedOthTypTxt>#XMLFormat(qUopLocal.ProceedOthTypTxt)#</ProceedOthTypTxt>
      </cfif>
    </UseOfProceeds>
    </cfloop>
    <!--- ODA block --->
    <cfif local.inclOda AND IsDefined("qODA")>
      <cfquery name="qOdaLocal" dbtype="query">SELECT * FROM qODA WHERE LoanAppNmb = #qLoan.LoanAppNmb#</cfquery>
      <cfif qOdaLocal.RecordCount GT 0>
      <BorrowerContrib action="locate">
        <DisasterCntrlNmb>#XMLFormat(qOdaLocal.DisasterCntrlNmb)#</DisasterCntrlNmb>
        <DisasterApplicNmb>#XMLFormat(qOdaLocal.DisasterApplicNmb)#</DisasterApplicNmb>
        <BorrowerContribPct>#XMLFormat(qOdaLocal.BorrowerContribPct)#</BorrowerContribPct>
        <BorrowerContribAmt>#XMLFormat(qOdaLocal.BorrowerContribAmt)#</BorrowerContribAmt>
      </BorrowerContrib>
      </cfif>
    </cfif>
  </App>
</cfloop>
</SBA_ETran>
</cfoutput>
</cfsavecontent>

<!--- ==================== RETURN RESPONSE ==================== --->
<cfif local.inclCmp>
    <!--- strip whitespace between tags --->
    <cfset local.xmlOut = REReplace(local.xmlOut, ">[\s\r\n]+<", "><", "ALL")>
</cfif>

<cfheader name="Content-Type" value="text/xml; charset=UTF-8">
<cfoutput>#local.xmlOut#</cfoutput>
