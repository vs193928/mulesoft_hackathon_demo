<!---
AUTHOR:				Steve Seaquist, Trusted Mission Solutions, Inc, for the US Small Business Administration.
DATE:				08/06/2013.
DESCRIPTION:		Saves LoanAppTbl data.
NOTES:

	BRANCHING STRUCTURE OF act_tablename FILES FOR "NEW AUGMENTATION" (expansion of "UpdatingAnExistingApp"):

		(cfif OracleSchemaName is "loan")
			1st branch: Servicing, Servicing2, ...
		(cfelseif UpdatingAnExistingApp)
			2nd branch: OrigUpdate, Underwriting, ...
		(cfelse)
			3rd branch: Originate, Originate2, Originate3, OrigScore, ...
		(/cfif)

	OR (if the insert procedure and identifier are the same in Origination):

		(cfif OracleSchemaName is "loan")
			1st branch: Servicing, Servicing2, ...
		(cfelseif UpdatingAnExistingApp
			and (Variables.CurrTblRow.Action is not "insert"))
			2nd branch: OrigUpdate, Underwriting, ... update and delete
		(cfelse)
			3rd branch: Originate, Originate2, Originate3, OrigScore, ...
						plus OrigUpdate, Underwriting, ... insert
		(/cfif)

	The reason for this is possible future expansion. It might seem as though we should lead with UpdatingAnExistingLoan.
	And the way we initialize UpdatingAnExistingLoan, yes, that would be equivalent. But what if someday we allow manual
	input of loans from an external underwriting authority? In that case, we could reach the 3rd branch from doing a
	Servicing input action (loan action="insert"). By structuring the 1st branch with (cfif OracleSchemaName is "loan"),
	we GUARANTEE that we're in the loanapp schema for both the 2nd and 3rd branches.

	In other words, XML PROCESSING DEFAULTS TO THE LOANAPP SCHEMA. We don't EVER want to enter the 2nd or 3rd branches
	with OracleSchemaName set to loan. Hence the first conditional has to be (cfif OracleSchemaName is "loan").

	Second branching structure: If UpdatingAnExisting app with action="insert" would do the exact same thing as Originate
	would do, it's completely okay to combine them as shown as the second branching structure. But if something happens
	that makes OrigUpdate/Underwriting insert different from Originate insert, we have to fall back to the first branching
	structure. The second branching structure was first used in act_LoanPrinTbl, which has a complex identical insert.

INPUT:				Variables.ETranStruct (contains e-tran data for 1 loan application).
OUTPUT:				ErrMsg or saving data to the database.

REVISION HISTORY:	02/10/2026, JS:		CAOPS-10718 - Fixed Debenture Calculation issue for ErrCd 4308 as a part of CAOPS-10718
					03/14/2025, HA:  CAOPS-7770: Fixed Issue with payment Amount update.
					03/04/2025, TJF: CAOPS-7749: Maturity Date may NOT land on 
					leap year day (2/29).
					12/10/2024,	TJF: (CAOPS-7048) OrigHoldStatusUpdate: Don't update dispostion code if status not R0.git status
					10/21/2024, TJF: CADEV-3360: Adjust LoanAppMatDtBase when maturity calculation changes.
					09/05/2024, TJF: CADEV-3320: Project NAICS, HubZone or RuralUrban trigger different fee recalc SP.
					08/20/2024, TJF: CADEV-3320: Support for AggValidDt.
					01/09/2024, HA: 	CAOPS-4975: Removed cftransaction/commit when nullifying star/dnp dates.
					12/06/2023, TJF: 	CADEV-2999: Set STARSetDspstnCd flag when STAR sets disposition code.
         			11/03/2023, FM: 	CADEV-2980: Added the ability to recalculate the Maturity Date.
          			10/12/2023, TJF : CADEV-2953:	Allow update disposition code when calling OrigHoldStatusUpdate.
          			09/26/2023, HA :	RecvDtSet Prod Issue Fix.
					09/07/2023, FM :	CADEV-2904: Added condition to call sp if NAICSCd changes
                    08/29/2023, HA :	CADEV-2908: Added logic for updating Recieve Date when loan is set to R0.
					08/17/2023, HA :	CADEV-2905: Added Prescore Check logic.
					08/09/2023, TJF:  CADEV-2892: Support for "OrigPrecheck" method
         			05/30/2023, HA :	CADEV-2777: Compliance check done on the eligible processing methods.
					04/03/2023, JS:		CAOPS-3394 - Setting Forced values: LoanAppIntDtlCd = F and LoanIntFixVarInd = F for 504 types loansApp.
					08/17/2022, SRS:	CLSCON-121: Added logic to save LoanGnty1201ElctrncStmtInd if it's "Y" or "N", or else to 
										default to "Y" if not. Affects only PPP, PPS and DCI loans. 
					07/14/2021, CAL:	OPSMDEV-2769  parameterizing regensch flag 
					02/03/2021, NS:     SODSTORY-447   Added support for LoanGntyPayrollChngInd
					10/30/2020, IAC:	Do not set 	<cfset Variables.AppFlgs.ReGenerateSchedule = "Yes"> if loan is being cancelled
					09/08/2020  NS: 	CAFSOPER-3921  Added fix to remove undefined error for comparePaymentData.recordcount.
					08/24/2020, SMJ:	CARESACT-625	Added support for Forgiveness method
					07/02/2020, CAL:     CARESACT-600/601  support for free change of demographic info rules.
					06/12/2020, KP:		CARESACT - 511 Added support for the Voluntary terminate for PPP loans.
					06/06/2020, SL: 	OPSMDEV-2457 Added code to compare existing payment data vs passing in payment data.
													when diff, set ReGenerateSchedule to true. This is for program code X and H.
					04/08/2020, KP:		(CARESACT-66) Added Average Monthly Payroll field (LOANAPPMONTHPAYROLL) for PPP loans.
					04/07/2020, SRS:	CARESACT-SMM: Fixed action="cancel", which hasn't been working since the 04/17/2017 
										edit for new augmentation in Servicing. Also fixed action="reinstate" (same code). 
					02/26/2020, ML:		OPMSDEV-2409, 2410 Added two new indicators.
					12/17/2019, SRS,SMJ:CAFSOPER-3297:	Don't let 504s go to PR status. Also, don't let them go to AP if their 
										PrcsMthdCd requires documents (or else they'll go from AP to FD without docs). 
					08/15/2019, SRS:	OPSMDEV-2270:	Lender Match calls to OrigScore initiated by the borrower default to 
										StatCd "NA", PrcsMthdCd "TBD" and UndrwritngBy NULL. 
					09/28/2018, SMJ:	OPSMDEV-1885:	Added call to retreive HubZone Indicator for project address. 
					03/14/2018, NS: 	CAFSOPER-1499 Fixed issue with Increase/Decrease amount related to LoanGntyPreInsTSP being skipped. 
										Added check for Variables.AppFlgs.ValAppl. 
					03/13/2018, VR:		OPSMDEV- 1664: Calculating Urban/Rural Indicator in Orig/Serv using criteria used by Census.gov 
					03/09/2018, NS: 	CAFSOPER-1453 1.Removed SL changes for 1644 (only in DEV). 
										2.Fixed issue with loan status, Outst.Balance and Undisbursed Amount not changed 
					01/24/2017,	KP:		OPSMDEV 1588: Added functionality for Voluntary termination and reinstate for Status code 2. 
					12/02/2017, SL:		OPSMDEV-1598: Added LoanMailAddrsInvldInd to support invalid mailing address function. 
					05/11/2017, SRS&SL:	CAFSOPER-806: "ADStatusExistsForThisAppType" logic. (SRS) Discovery and testing (SL). 
					01/31/2017, SRS&SL:	OPSMDEV-1341: Changes to support "new augmentation" with 5.0 in Servicing. (SRS)
										OPSMDEV-1385: Changes to support EconDevObjctCd in older XML versions. (SL)
					09/07/2016, SMJ:	OPSMDEV-984: Added a check to pull the new Vendor Name before updating LoanAppTbl.
					08/17/2016, SRS:	OPSMDEV-857: Track AppResults.LoanAppSBARcmndAmt, separately from LoanAppRqstAmt.
										Initialized more AppResults when UpdatingAnExistingApp (overlooked in 6/10 change).
					06/10/2016, SRS:	OPSMDEV-857: Changes to support "new augmentation", a full augmentation in
										loanapp, possibly calling UpdTSPs when UpdatingAnExistingApp. Also fixed a problem
										not setting LoanAppRecvDt, caused by moving SetLoanAppRecvDt logic to routing.
					03/02/2016, SRS:	LoanAppUpdTSP Identifier 19 doesn't reset LoanAppRecvDt, so removed code that
										gave the false impression that it did. Turns out, the call to LoanAppInfoInsCSP
										was what actually set LoanAppRecvDt, but now we need it to be optional. (See also
										OPSMDEV-857, above, which fixed the only situation that can't wait till routing.)
					10/05/2015, SMJ:	Added the new field LoanAppLspHqLocId in order to track LSP loans.
					11/03/2014, SRS:	Added support for OrigUpdate by reusing Underwriting's code.
					10/02/2014, SRS:	New way to leave an app in IP status (Inputs.LeaveInIPStatus), replaces setting
										Inputs.TryToValidate to "No".
					03/27/2014, SRS:	Added ValGroup.NonFinOth to Servicing, which (like ValGroup.Proj) updates directly
										to LoanGntyTbl (no Pre). NonFinOth initially contains only LoanMail columns. This
										comment was not released at that time, so include it with the next revision.
					02/20/2014, SRS:	Added IntDtlCdChangeFound logic when MethodName is "Underwriting".
					01/24/2014, SRS:	Fixed the prechecks of interest columns, so that 3.3x won't crash on their absence.
										Added new AppVals value LoanTransSeqNmb (returned by LoanGntyPreInsTSP).
					01/08/2014, NS&SS:	Modified support to display for "Credit Score" button"(parameter methods list) based
										on processing method and approval amount. (NS) Got rid of UnderUpdAugData in favor
										of more straight-forward and reliable columnsfromxml technique. (SS)
					12/17/2013, SRS:	Interest Detail changes for ETranVersionHasOldInterest (versions less than 3.7).
					09/25/2013, SRS:	Reworked parameters from IMPrmtrTbl, so had to rename PrcsMthdReqLqdCr.
					08/06/2013, SRS:	XML rewrite (multiple save points, improved sharing, new fundscontrol, etc).
										(Cannibalized old ver, stripped out presave val_ code, relocated to step3save.)
										No need to check SaveMe/TxnErr at this level anymore (handled by act_CurrTblRow).
										Started supporting 3.4i (Underwriting) correctly for the first time.
					04/09/2013, SRS:	PrtAgrmtSelTSP, Identifier 15, is the new way to get UndrwritingBy. This changed
										the number of columns in ArrayHoldPrtAgrmts. Added the call to Identifier 15.
					03/08/2013, SRS:	Corrected a problem we had with (112508.42 - 118800) + 6291.57.
					12/05/2012 -		Switched to getting DirectAuth from GetPrcsMthdUndrwritngBy (new way to do it).
					01/15/2013, SRS:	Made setting first disbursement imply setting 1201 notice indicator.
					11/05/2012, SRS:	Fixed Underwriting's handling of PrcsMthdCd and inference of PrgmCd. (PrcsMthdCd is
										not allowed in version 3.4i XML.)
					09/12/2012, SRS:	Remove Zip+4 if it's invalid.
					08/17/2012, SRS:	If Servicing XML specifies <Loan action="locate">, disable FormatETranErrMsg with
										a new parameter just added, Variables.FeemDisabled (now called XmlPrErrMsgDisabled).
					07/12/2012, SRS:	In Servicing, if a Disaster Direct loan's spread over prime or initial interest rate
										is given, but the other one isn't, calculate the missing one.
					04/24/2012 -
					06/20/2012, SRS:	Per RDW, got rid of Origination's DelegatedLender logic in favor of DirectAuth logic.
										Added new inferred fields for Servicing that got disbursements and disbursement
										payments working.
					04/09/2012, SRS:	Added support for saving project information in Servicing.
					04/02/2012, NNI:	Removed inferrence of eligibility answers.
					01/12/2012, SRS:	Added Servicing support to "DPB,DPH,DPO" (disaster direct), which was basically just
										not setting the Origination defaults. Also, per Ron Whalen, got rid of inferred Use
										of Proceeds in Origination. (DCMS must give us Use of Proceeds, same as everyone.)
										Also, per RDW, remove code to infer payment amount. (Now they have to give it.)
					11/08/2011 -
					01/04/2012, SRS:	Nailing down code to infer new eligibility from old eligibility. Got rid of some
										debug code that was messing us up in production. Added support for "DPB,DPH,DPO"
										(disaster direct).
					03/09/2011, SRv:	Deriving RecovInd using SpcPurpsTbl.
					02/14/2011, NNI:	Added support for new eligibility structure (required for LAI processing method).
					01/10/2011, SRS:	Added Servicing code to prevent ValidateGntyFinCSP if <Loan action="locate">.
					01/05/2011, NNI:	Modified code to remove inference of RECV special purpose based on short-term recovery guaranty percentage.
					11/29/2010, SRv&NNI:Added support for 503 pool origination.
					09/29/2010, NNI:	Check if date is valid before performing a datacompare.
					08/05/2010, SRS:	Changes to get Servicing working just for DFC (who will be sending us just payment
										amount, initial interest rate and/or spread over prime). Replaced a query of queries
										with (cfloop query="allPrgmCd"). Disallowed Servicing update if Pre row exists.
					04/08/2010, NNI:	Fixed query to get the base rates(temp).
					03/08/2010, NNI:	Modifed code to reverse recovery special purpose logic.
					02/18/2010, SRS:	Added code to override Origination loan name with Variables.AppVals.AppName
										(primary borrower business name).
					11/17/2009, SRS:	Added dbutils and other code for conversion to Oracle.
					10/01/2009, NNI:	Modified code to use PrcsMthdCd of IMRtTyp table to determine applicable rate.
					06/26/2009, SRS:	Added saving AppVals.PrcsMthdCd.
					05/07/2009, SRS:	Added code to allow Underwriting to edit an existing application.
					04/08/2009, NNI:	Added code to check for the short term logic only in case of Prgrm A Loans.
					04/05/2009, NNI:	Added logic to mark short term RAGntyPct Loans as recovery act loans.
					03/25/2009, NNI:	Fixed bug in check for MatMoShortTermMax.
					02/25/2009, NNI:	Added support for new loans falling under RA by setting the RecovInd.
								SRS:	Added inference of SpcPurpsLoanCd = "NRAL" (= **NOT** a Recovery Act Loan).
					03/02/2009, NNI:	Added support for the new appropriation indicator column in LoanAppTbl.
					01/23/2009, NNI:	Modified getBaseRt query to include LIBOR rate.
					01/07/2009, NNI:	Modified code to make WSJ default rate type for both fixed and variable interest rates.
					05/06/2008, NNI:	Replaced Jaguar Method calls with stored procedure calls.
					12/01/2005, NNI:	Added code for including the log_SleQuery.cfm and log_SleCatch.cfm files.
					10/31/2005, DKC:	Added LoanAppSourcTypCd = 1 (For XML).
					08/05/2005, DKC:	In Servicing, new validations are added for Sum of Disbursements and Use of Proceeds.
										Steve added for Disbursements and I did for USe of Proceeds.
					08/01/2005, DKC:	Rewrote the call to LoanGntyUpdCSP using spc_LoanGntyUpdCSP.control.cfm.
					05/18/2005, DKC:	Added stored procedure calls for servicing.
					02/11/2005, DKC:	Added calls to Translate UDFs.
					01/13/2005, SRS:	Eliminated the ungraceful (and unprofessional) crash when PrcsMthdCd is not given.
					08/11/2004, SRS:	Calculate payment amount if not given, as dataentry does.
					07/30/2004, SRS:	Moved /applications/etran/ to /etranshared. Renamed all act_presave_LoanIncmpXXXTbl
										files to act_LoanXXXTbl. Made files database neutral (loan or loanapp).
					07/16-20/2004, SRS:	Added call to spc_sbaref_FrnchsSelTSP.cfm so we don't have to retrieve entire table.
										Also added GetAsManyDiagnosticsAsPossible logic, so that we don't lose earlier TxnErr.
										Added LogAct to the call to spc_sbaref_Zip5CdSelTSP to prevent misdirected diagnostic.
					07/12/2004, SRS:	Added JavaCast to both parameters of getPartnerById. Used identifier 22 on the call
										to spc_sbaref_NAICSSelTSP.cfm.
					06/25/2004, SRS:	Added ability to leave any app in IP status and not call validation. Set invalid
										codes to nullstring instead of raising a presave validation error.
					05/17/2004, SRS:	Convert to using stored procedures.
					08/19/2003, GRG:	Implement Web Services logic.
					08/07/2003, HMB:	Initialized Variables.LoanAppRecvDt for LoanIncmpAppInfoInsCSP.
					07/22/2003, SMM:	Replaced replaced CFSTOREDPROC with CFINCLUDE for LoanIncmpAppInfoInsCSP.
										Replaced double-quotes on cfquery name="getNaics".
					09/17/2002, SRS:	Removed "Incmp" from tablename feedback to user.
					09/10/2002, JBB:	Removed references to ValE validations.
					07/26/2002, SRS:	When an SBA user is uploading an original e-tran, LocId is mandatory, but when the
										CanAppAdmin user is restarting an e-tran, LocId should NOT be required.
					07/11/2002, SRS:	Added CFTRY/CFCATCH logic to stored procedure.
					05/15/2002, SRS:	Don't accept Received Date in e-tran file. Instead use system date (DateTimeNow).
										Adapted to new Stored Procedure LoanIncmpAppInfoInsCSP. Eliminated partner name,
										address, PrtId and FIRS in favor of the call to getPartnerById (if SbaUser).
					03/27/2002, SRS:	Adapted to new ValE files.
					01/04/2002, SRS:	Don't validate franchise code unless given.
					12/26/2001, SRS:	Renamed LoanAppStatPrtId to PrtId to adapt to database changes.
					10/19-22/2001, SRS:	Added support for LoanAppRuralUrbanInd and LoanAppSBARcmndAmt. Note that
										LoanAppSBARcmndAmt is not in the e-tran file, but saved as LoanAppRqstAmt,
										so that LowDoc loans will pass ValidateLoanCSP.
					09/25/2001, SRS:	Removed CFINCLUDE of act_preload_codetables, which is now being CFINCLUDE'd
										in act_etrancontents, so that it can be done only once per upload.
										Added Ability to infer PrtId, FIRS and lender info from LocId (if SbaUser).
										Added NAICS and franchise code validation.
					09/19/2001, SMS:	Removed prequalified application indicator.
					09/12/2001, SMS:	Used Pre-load code tables to validate constraints.
					09/05/2001, RDW:	Added LoanAppNetExprtAmt & BusExprtInd.
					09/01/2001, RDW:	Correct DataField references to reflect current spellings.
					08/28/2001, RN:		Added LoanAppPrtAppNmb to stored procedure call.
					08/15/2001, RN:		Removed LoanAppCDCTotAmt and LoanAppCDCSubTotAmt. Added LoanAppCDCNetDbentrAmt,
										LoanAppEPCInd and LoanAppCDCSeprtPrcsFeeInd. Renamed LoanAppInitlSprdOvrWSJPct to
										LoanAppInitlSprdOvrPrimePct, LoanAppPrinAndIntOrPrinInd to LoanAppFullAmortPymtInd,
										LoanAppCDCResrvAmt to LoanAppCDCGntyAmt, and VarRtSourceCd to IMRtTypCd.
					02/14/2001, SRS:	Loan Orig. V2.1.3: Fixed a PrtId bug where the user is a lender.
					02/07/2001, SRS:	Loan Orig. V2.1.3: Adapted to database changes.
					12/15/2000, SRS:	Moved just about every e-tran file to the new etran subdirectory.
										Added this comment header.
--->

<cfset XmlPrTrace	(Variables.CurrTblNmSubstring & Variables.CurrIdx, "Files")><!--- (if we're tracing files) --->

<cfset Variables.ServUpdatingAppl							=
															(	(Variables.OracleSchemaName is "loan")
															and	Variables.AppFlgs.ValAppl
															)>

<cfset Variables.ADStatusExistsForThisAppType				=	(	(Variables.OracleSchemaName is not "loan")
																and	(ListFindNoCase("A,R,E",Variables.AppVals.PrgmCd) gt 0)
																and	(Variables.AppFlgs.DirectAuth eq false)
																)>
<cfset Variables.ETranTblData.LocId							= Variables.AppVals.LocId><!--- Set in val_LoanAppPrtTbl. --->
<cfset Variables.ETranTblData.PrtId							= Variables.AppVals.PrtId>				<!--- Ditto. --->
<cfset Variables.LocId										= Variables.AppVals.LocId>				<!--- Ditto. --->
<cfset Variables.PrtId										= Variables.AppVals.PrtId>				<!--- Ditto. --->
<cfset Variables.LoanAppLspHqLocId							= Variables.AppVals.LoanAppLspHqLocId /><!--- Ditto. --->
<cfset Variables.LoanAppPrtNm								= Variables.AppVals.LoanAppPrtNm>		<!--- Ditto. --->
<cfset Variables.LoanAppPrtStr1								= Variables.AppVals.LoanAppPrtStr1>		<!--- Ditto. --->
<cfset Variables.LoanAppPrtStr2								= Variables.AppVals.LoanAppPrtStr2>		<!--- Ditto. --->
<cfset Variables.LoanAppPrtCtyNm							= Variables.AppVals.LoanAppPrtCtyNm>	<!--- Ditto. --->
<cfset Variables.LoanAppPrtStCd								= Variables.AppVals.LoanAppPrtStCd>		<!--- Ditto. --->
<cfset Variables.LoanAppPrtZipCd							= Variables.AppVals.LoanAppPrtZipCd>	<!--- Ditto. --->
<cfset Variables.LoanAppPrtZip4Cd							= Variables.AppVals.LoanAppPrtZip4Cd>	<!--- Ditto. --->
<cfset Variables.LoanAppPrtTaxId							= Variables.AppVals.LoanAppPrtTaxId>	<!--- Ditto. --->
<cfset Variables.RecovInd									= Variables.AppVals.RecovInd><!--- Set in val_LoanSpcPurpsTbl. --->
<cfset Variables.RetStat									= 0>
<cfset Variables.RetTxt										= "">
<cfset Variables.LoanAppCreatUserId							= Variables.Inputs.CLSUsername>
<cfset Variables.AddlComplNullDataSet       				= "NO"><!---Nullifying STAR and DNP Dates--->
<cfset Variables.RecvDateSet        						= "NO"> <!---Update LoanAppRecvDt when routing to R0 --->
<cfif Variables.OracleSchemaName is "loan"><!--- See NOTES in comment header, above. Servicing, Servicing2, ...: --->

	<cfset Variables.AppVals.FinInstrmntTypInd				= Variables.FinInstrmntTypInd>
	<cfset Variables.AppVals.LoanAppNmb						= Variables.LoanAppNmb>
	<cfif Variables.UseNewAugmentationForServicing>
		<cfset Variables.AppVals.ServCurrAppvAmtOld			= Variables.AppStruct.LoanGntyTbl.LoanCurrAppvAmt>
	<cfelse>
		<cfset Variables.AppVals.ServCurrAppvAmtOld			= Variables.ETranStruct.GetGntyAndProj.LoanCurrAppvAmt>
	</cfif>
	<cfif Len(Variables.AppVals.AppName) gt 0>				<cfset Variables.LoanAppNm	= Variables.AppVals.AppName></cfif>
  	<cfset Variables.cfprname								= "LoanGntyUpdCSP">

	<cfswitch expression="#Variables.ETranStruct.action#">
	<cfcase value="cancel">
		<cfset Variables.LoanCurrAppvAmt					= 0><!--- This is what actually does the cancel, not LoanStatCd. --->
		<cfset Variables.LoanStatCd							= 4>
		<cfset Variables.LoanStatDt							= Variables.DateTimeNow>
		<cfset Variables.ServUpdatingAppl					= "Yes">
	</cfcase>

	<cfcase value="terminate">
	
		<!--- CARESACT - 511 --->
		<!---<cfset Variables.LogAct				= "retrieve PrcsMthdUseAltVolTerm">
		<cfset Variables.Identifier			= 11>
		<cfset Variables.IMPrmtrId			= "PrcsMthdUseAltVolTerm">
		<cfset Variables.cfprname			= "GetPrcsMthdUseAltVolTerm">
		<cfinclude template="#spcn('IMPrmtrSelTSP','loanapp')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsg	("Serious Database Error")>
		<cfelse>
			<cfset Variables.PrcsMthdUseAltVolTerm	= ValueList(GetPrcsMthdUseAltVolTerm.LoanParmVlu)>
		</cfif>--->
		<!--- CARESACT - 511 --->


		<!--- This is what actually does the cancel, not LoanStatCd. --->
		<cfset Variables.LoanStatDt							= Variables.DateTimeNow>
		<cfset Variables.ServUpdatingAppl					= "Yes">
		<cfif Variables.LoanStatCd IS 2 >
			<!---<cfif (ListFind(Variables.PrcsMthdUseAltVolTerm,Variables.PrcsMthdCd))>
					<cfset Variables.LoanCurrAppvAmt					= 0><!--- This is what actually does the cancel, not LoanStatCd. --->
					<cfset Variables.LoanStatCd							= 4>
					<cfset Variables.ETranStruct.action					= "cancel" />
			<cfelse>--->
					<cfset Variables.LoanStatCd						= 10>
					<cfset Variables.Identifier						= "0">
					<cfset Variables.LoanAppNmb						= Variables.CurrAppID>
					<cfset Variables.LoanAppCreatUserId 			= Variables.OrigUserID>
					<cfset Variables.cfprname						= "getTermination">
					<cfset Variables.LogAct							= "Get Voluntary Termination: ">
					<cfinclude template="#spcn('LOANSRVSVTUPDCSP')#">
					<cfif Variables.TxnErr>
						<cfset Variables.SaveMe 					= "No">
					</cfif>
			<!---</cfif>--->
		</cfif>
	</cfcase>

	<cfcase value="reinstate">
	<CFIF Variables.LoanStatCd IS 10><!---Checking for Voluntary termination--->
		<cfset Variables.LoanStatCd							= 2>
		<cfset Variables.Identifier							= "0">
		<cfset Variables.LoanAppNmb							= Variables.CurrAppID>
		<cfset Variables.LoanAppCreatUserId 				= Variables.OrigUserID>
		<cfset Variables.cfprname							= "getReinstate">
		<cfset Variables.LogAct								= "Get Reinstate Information: ">
		<cfinclude template="#spcn('LOANSRVSVTUPDCSP')#">
		<cfif Variables.TxnErr>
			<cfset Variables.SaveMe 						= "No">
		</cfif>
	<cfelse>
		<!--- Find this loan's previous status (as act_reinstate does): --->
		<cfset Variables.cfprname							= "GetPrevStat">
		<!--- LoanAppNmb already set. --->
		<!---<CFIF Variables.LoanStatCd IS 4.0>--->
		<cfset Variables.Identifier							= 12>
		<!---<CFELSE>
		<cfset Variables.Identifier							= 13>
		</CFIF>--->
		<!---<cfset Variables.Identifier					= 12>--->
		<cfset Variables.LogAct								= "get previous status for reinstatement">
		<cfinclude template="#spcn('LoanTransSelTSP')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
		<cfelseif GetPrevStat.RecordCount is 0>
			<cfset XmlPrErrMsg	("Unable to perform requested action. "
								& "Could not find previous status to be reinstated.")><!--- Also sets SaveMe to "No". --->
		<cfelse>
			<cfset Variables.LoanStatCd						= GetPrevStat.LoanStatCd>
			<cfset Variables.LoanStatDt						= GetPrevStat.LoanStatDt>
			<cfset Variables.LoanCurrAppvAmt				= GetPrevStat.LoanCurrAppvAmt>
			<cfset Variables.LoanTotUndisbAmt				= GetPrevStat.LoanCurrAppvAmt><!--- In case ELIPS trashed it. --->
			<cfset Variables.ServUpdatingAppl				= "Yes">
		</cfif>
		</CFIF><!--- For Voluntary Termination --->
	</cfcase>
	<cfdefaultcase><!--- General case, doing updates: --->
		<cfif	IsDefined("Variables.ETranStruct.ArrayTblDisb")
			or	IsDefined("Variables.ETranStruct.ArrayTblDisbPmt")>
			<!--- All disbursements force GntyPre changes (at a minimum, outstanding balance will change). --->
			<cfset Variables.ServUpdatingAppl				= "Yes">
			<cfif Variables.AppVals.ServTotDisbAmt			le Variables.LoanTotUndisbAmt>
				<cfset Variables.LoanTotUndisbAmt			= Variables.LoanTotUndisbAmt
															- Variables.AppVals.ServTotDisbAmt>
			<cfelse>
				<cfset XmlPrErrMsg	("Cannot disburse "
									& DollarFormat(Variables.AppVals.ServTotDisbAmt)
									& ", because it's more than the total amount left to be disbursed "
									& DollarFormat(Variables.LoanTotUndisbAmt)
									& ".")>
			</cfif>
			<!---
			NOTE: LoanOutBalAmt and LoanOutBalDt are not allowed in XML. So the following values could only have
			come from augmentation (that is, from the database):
			--->
			<cfif Len(Variables.LoanOutBalAmt)				is 0><!--- Should never happen, but it costs little to be sure. --->
				<cfset Variables.LoanOutBalAmt				= 0><!--- Don't crash on the following addition. --->
			</cfif>
			<cfset Variables.LoanOutBalAmt					= Variables.LoanOutBalAmt
															+ Variables.AppVals.ServTotDisbAmt>
			<cfset Variables.LoanOutBalDt					= Variables.DateTimeNow>
			<!---
			NOTE: LoanStatCd is also not allowed in XML. So the following LoanStatCd also could only have come from
			the database. Therfore, this means "if the loan is CURRENTLY in undisbursed status" (set new status):
			--->
			<cfif Variables.LoanStatCd is "1.0">
				<!--- First disbursement sets 2.0: --->
				<cfset Variables.LoanStatCd					= "2.0">
				<cfset Variables.LoanStatDt					= Variables.DateTimeNow>
				<cfset Variables.Loan1201NotcInd			= "1"><!--- Per RDW --->
				<!--- Although compared as a date/time object, FirstDisbDt is saved as a string: --->
				<cfif	(Len(Variables.AppVals.FirstDisbDt)	gt 0)
					and	IsDate(Variables.AppVals.FirstDisbDt)>
					<cfset Variables.LoanAppFirstDisbDt		= Variables.AppVals.FirstDisbDt>
				<cfelse>
					<cfset Variables.LoanAppFirstDisbDt		= Variables.DateTimeNow>
				</cfif>
			</cfif><!--- /stat 1.0 --->
		</cfif><!--- /ETransStruct contains disbursement info --->
	</cfdefaultcase>
	</cfswitch><!--- /Variables.ETranStruct.action --->
	<cfset Variables.AppResults.LoanAppStatCd				= Trim(Variables.LoanStatCd)>
	<cfswitch expression="#Variables.action#">
	<cfcase value="delete"><!--- Should never happen. Should be prevented in augmentation. --->
		<!---
		LoanGntyDelCSP does not exist and probably never will, because we don't do deletes in the loan schema.
		So this causes a crash, which is better than silently doing nothing.
		--->
		<cfset Variables.Identifier							= "999"><!--- In case s.p. ever exists, make sure it does nothing. --->
		<cfset Variables.LogAct								= "delete guaranty information">
		<cfinclude template="#spcn('LoanGntyDelCSP')#">
	</cfcase>
	<cfcase value="insert"><!--- Should never happen. Should be prevented in augmentation. --->
		<!---
		LoanGntyInsCSP does not exist. LoanGntyInsTSP exists, because it's needed to copy from loanapp to loan,
		but not CSP. So this causes a crash, which is better than silently doing nothing.
		--->
		<cfset Variables.Identifier							= "999"><!--- In case s.p. ever exists, make sure it does nothing. --->
		<cfset Variables.LogAct								= "save guaranty information">
		<cfinclude template="#spcn('LoanGntyInsCSP')#">
	</cfcase>
	<cfcase value="locate,update">
	    
		<!--- IF THE MATURITY DATE AND/OR LOAN TERM IS PASSED - BEGINS --->
		<cfset Variables.LoanAppMatDtChgd					= "N">
	    <cfset Variables.LoanCurrMatMoQtyChgd				= "N">

			<!--- Get the original Maturity Date and original Loan Term --->
			<cfset Variables.LoanAppMatDtNotChanged				= ""><!--- Default  Original Maturity Date --->
			<cfset Variables.LoanCurrMatMoQtyNotChanged			= ""><!--- Default  Original Loan Term --->
			<cfset i											= 0>
			<cfset Variables.cfpra								=
					[
						["getOrigLoanGnty",		++i]
					]>
			<cfset Variables.LogAct								= "retrieve the original values associated with the loan">
			<cfinclude template="#spcn('LoanGntyInfoSelCSP')#">
			<cfif Variables.TxnErr>
				<cfset Variables.SaveMe 						= "No">
			<cfelse>
				<cfset XmlPrTrace("LoanGntyInfoSelCSP")>
			</cfif>
			
			<cfset Variables.LoanAppMatDtNotChanged			= getOrigLoanGnty.LoanAppMatDt><!--- Original Maturity Date --->
			<cfset Variables.LoanCurrMatMoQtyNotChanged	= getOrigLoanGnty.LoanCurrMatMoQty><!--- Original Loan Term --->
			<cfset XmlPrTrace("ExistingMaturityDt: " & DateFormat(Variables.LoanAppMatDtNotChanged, "mm/dd/yyyy"))>
			<cfset XmlPrTrace("ExistingLoanTerm: " & DateFormat(Variables.LoanCurrMatMoQtyNotChanged, "mm/dd/yyyy"))>

			<!--- Default MaturityDt and LoanTerm to existing value if user passes in blank --->
			<cfif (NOT IsDefined("Variables.LoanAppMatDt")) OR Trim(Variables.LoanAppMatDt) is "">
				<cfset Variables.LoanAppMatDt = Variables.LoanAppMatDtNotChanged>
			</cfif>
			<cfif (NOT IsDefined("Variables.LoanAppRqstMatMoQty")) OR Trim(Variables.LoanAppRqstMatMoQty) is 0>
				<cfset Variables.LoanAppRqstMatMoQty = Variables.LoanCurrMatMoQtyNotChanged>
			</cfif>

			<!--- Check if the Maturity Date or Loan Term changed --->
			<cfif Len(Variables.LoanAppMatDt)>
				<cfif Variables.LoanAppMatDtNotChanged NEQ Variables.LoanAppMatDt>			   
					<cfset Variables.LoanAppMatDtChgd				= "Y">
				</cfif>
			</cfif>
			<cfif Len(Variables.LoanAppRqstMatMoQty)>
				<cfif Variables.LoanCurrMatMoQtyNotChanged NEQ Variables.LoanAppRqstMatMoQty>			   
					<cfset Variables.LoanCurrMatMoQtyChgd			= "Y">
				</cfif>
			</cfif>
			<cfset XmlPrTrace("MatDtChgd: #Variables.LoanAppMatDtChgd#")>
			<cfset XmlPrTrace("TermChgd: #Variables.LoanCurrMatMoQtyChgd#")>


	    <CFIF (IsDefined("Variables.LoanAppMatDt") AND Len(Variables.LoanAppMatDt) AND Variables.LoanAppMatDtChgd is "Y") 
				 OR (IsDefined("Variables.LoanAppRqstMatMoQty") AND Len(Variables.LoanAppRqstMatMoQty) AND Variables.LoanCurrMatMoQtyChgd is "Y")>
		   <cfif (Variables.PrgmCd NEQ "E" OR Variables.FinInstrmntTypInd EQ "N")>
        
				<cfset Variables.NewMaturityDate                    = DateFormat(Variables.LoanAppMatDt,"mm/dd/yyyy")><!--- New Maturity Date. This is the value that's passed in the api --->
				<cfset Variables.NewLoanTerm                        = Variables.LoanAppRqstMatMoQty><!--- New Loan Term. This is the value that's passed in the api --->
				<cfset Variables.LoanAppMatDtBase					= ""><!--- Holds the date the LoanAppMatDt is based on--->

				<!--- 
					10/17/2024 - Check how the maturity date calculation should be done. 
					Under specific circumstances, the Note Date should be used as basis for 
					calculation. Else in most scenarios, the Fund Date should be used.
					
					LoanAppMatDtDriver determines which column should "drive" the calculation.
					(IE, should we prioritize the given Maturity Date or Loan Term?)
				--->
				<cfif (IsDefined("Variables.PrgmCd") AND Variables.PrgmCd is "H") 
					AND (IsDefined("Variables.LoanGntyMatStInd") AND Variables.LoanGntyMatStInd is "N")
					AND (IsDefined("Variables.LoanGntyNoteDt") AND Len(Variables.LoanGntyNoteDt))>
					<cfset XmlPrTrace("Base: NoteDt")>
					<cfset Variables.LoanAppMatDtBase		= Variables.LoanGntyNoteDt>
					<cfset Variables.LoanAppMatDtDriver	= "LoanTerm">
				<cfelse>
					<cfset XmlPrTrace("Base: FundDt")>
					<cfset Variables.LoanAppMatDtBase		= getOrigLoanGnty.LoanAppFundDt>
					<cfset Variables.LoanAppMatDtDriver	= "MaturityDt">
				</cfif>
				<cfset XmlPrTrace("Driver: #Variables.LoanAppMatDtDriver#")>

				<!--- 
					Below, recalculate the Maturity Date and Loan Term.
					Different logic is used depending on the LoanAppMatDtDriver.
				--->

        <!--- Only the Maturity Date changed.  --->
				<cfif Variables.LoanAppMatDtChgd EQ 'Y' AND Variables.LoanCurrMatMoQtyChgd EQ 'N'>       
					<cfif Variables.LoanAppMatDtDriver is "MaturityDt">
						<!--- 
							Calculate the Loan Term using the user-provided NewMaturityDate. 
						--->
				  	<cfset Variables.LoanAppRqstMatMoQty			= DateDiff("M",Variables.LoanAppMatDtBase,Variables.NewMaturityDate)>	

					<cfelseif Variables.LoanAppMatDtDriver is "LoanTerm">
						<!--- 
							Use existing Loan Term to calculate the Maturity Date. 
							If the calculated (CalcMatDt) and user-provided (NewMaturityDate) 
							dates don't match, throw an error.
						--->
						<cfset Variables.CalcMatDt = DateFormat(DateAdd("M",Variables.LoanCurrMatMoQtyNotChanged,Variables.LoanAppMatDtBase),"mm/dd/yyyy")>

						<cfif DateCompare(Variables.NewMaturityDate, Variables.CalcMatDt) is 0>
							<!--- dates match --->
							<cfset Variables.LoanAppMatDt = Variables.NewMaturityDate>
						<cfelse>
							<cfset XmlPrErrMsg("Maturity Date (#Variables.NewMaturityDate#) does not match that which is calculated by existing Loan Term (#Variables.CalcMatDt#).")>
						</cfif>

					</cfif><!--- /Variables.LoanAppMatDtDriver is "LoanTerm" --->
				</cfif><!--- /Maturity Date changed. --->


				<!--- Only the Loan Term changed. --->
				<cfif Variables.LoanAppMatDtChgd EQ 'N' AND Variables.LoanCurrMatMoQtyChgd EQ 'Y'>
					<!--- 
						Calculate the Maturity Date using the user-provided NewLoanTerm,
						regardless of LoanAppMatDtDriver. 
					--->
					<cfset Variables.LoanAppMatDt	= DateFormat(DateAdd("M",Variables.NewLoanTerm,Variables.LoanAppMatDtBase),"mm/dd/yyyy")>	
				</cfif>


				<!--- The Maturity Date and Loan Term changed. --->
				<cfif Variables.LoanAppMatDtChgd EQ 'Y' AND Variables.LoanCurrMatMoQtyChgd EQ 'Y'>
					<cfif Variables.LoanAppMatDtDriver is "MaturityDt">
						<!--- 
							Save the user-provided Maturity Date (NewMaturityDate).
							Also, use it to calculate the the Loan Term.
						---> 
						<cfset Variables.LoanAppRqstMatMoQty			= DateDiff("M",Variables.LoanAppMatDtBase,Variables.NewMaturityDate)>
						<cfset Variables.LoanAppMatDt						= DateFormat(Variables.NewMaturityDate,'mm/dd/yyyy')>	

					<cfelseif Variables.LoanAppMatDtDriver is "LoanTerm">
						<!--- 
							Save the user-provided Loan Term (NewLoanTerm).
							Also, use it to calculate the Maturity Date. If the calculated 
							(CalcMatDt) and user-provided (NewMaturityDate) dates don't match, 
							throw an error.
						---> 
						<cfset Variables.LoanAppRqstMatMoQty 	= Variables.NewLoanTerm>
						<cfset Variables.CalcMatDt 						= DateFormat(DateAdd("M",Variables.NewLoanTerm,Variables.LoanAppMatDtBase),"mm/dd/yyyy")>

						<cfif DateCompare(Variables.NewMaturityDate, Variables.CalcMatDt) is 0>
							<!--- dates match --->
							<cfset Variables.LoanAppMatDt = Variables.NewMaturityDate>
						<cfelse>
							<cfset XmlPrErrMsg("Maturity Date provided (#Variables.NewMaturityDate#) does not match that which is calculated by new Loan Term (#Variables.CalcMatDt#).")>
						</cfif>

					</cfif><!--- /Variables.LoanAppMatDtDriver is "LoanTerm" --->					   		   
				</cfif><!--- /Maturity Date and Loan Term changed. --->
				<cfset XmlPrTrace("NewMaturityDt: #Variables.LoanAppMatDt#")>

				<!--- CAOPS-7749: Maturity Date may NOT land on leap year day (2/29) --->
				<cfif Month(Variables.LoanAppMatDt) is 2 and Day(Variables.LoanAppMatDt) is 29>
					<cfset Variables.LoanAppMatDt = DateFormat(DateAdd("d", -1, Variables.LoanAppMatDt), "mm/dd/yyyy")>
					<cfset XmlPrTrace("Leap year adjustment: #Variables.LoanAppMatDt#")>
				</cfif>

        <!--- Save the Maturity Date --->
				<cfset Variables.TempIdentifier = Variables.Identifier><!--- Save the original value for the identifier --->
        <cfset Variables.Identifier						= 48>					
				<cfinclude template="#spcn('LoanGntyUpdTSP')#">			
				<cfif Variables.TxnErr>
				    <cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save the Maturity Date.")>
				<cfelse>
					<cfset XmlPrTrace("LoanGntyUpdTSP - Maturity Date saved.")>
                </cfif>
                <cfset Variables.Identifier = Variables.TempIdentifier><!--- Reset back to original value for the identifier ---> 

		   </cfif>
        </CFIF>
		<!--- IF THE MATURITY DATE AND/OR LOAN TERM IS PASSED - ENDS --->

		


		<!---
		Variables.ServUpdatingAppl means that <Loan> XML set AppFlgs.ValAppl, or ETranStruct.action is "cancel" or "reinstate" 
		(which changes LoanStatCd), or there are disbursements (which bumps outstanding balance). So basically, it means 
		"something changed that must be written to LoanGntyPreTbl": 
		--->
		<cfif Variables.AppFlgs.WritingGntyPre or Variables.ServUpdatingAppl>
			<!--- Variables.LoanAppNmb is already set--->
			<cfif	(ListFindNoCase("cancel,terminate,reinstate", Variables.ETranStruct.action) is 0)
				and	Variables.AppFlgs.ValDisb>
				<!--- If disbursements are present, treat entire transaction as a disbursement: --->
				<cfset Variables.ActnCd							= "DS">
				<cfset Variables.AppVals.ActnCd					= "DS">
			<cfelse>
				<!--- Otherwise, the general case for financials update (or status update) is FQ: --->
				<cfset Variables.ActnCd							= "FQ">
				<cfset Variables.AppVals.ActnCd					= "FQ">
			</cfif>
			<cfif Variables.UseNewAugmentationForServicing>
				<cfset Variables.Identifier						= "4">
			<cfelse>
				<cfset Variables.Identifier						= "0">
			</cfif>
			<cfif ( (Variables.ETranStruct.action NEQ "terminate" AND Variables.LoanStatCd NEQ 10) AND (Variables.LoanStatCd NEQ 2) )
					OR Variables.AppFlgs.ValDisb OR Variables.AppFlgs.ValAppl><!--- For voluntary termination, Disbursements or Loan changes--->
				<cfset Variables.LoanAppCreatUserId				= Variables.Inputs.CLSUsername>
				<cfset Variables.LoanAppCreatDt					= DateFormat(Now(),"mm/dd/yyyy")>
				<cfset Variables.LastUpdtUserId					= Variables.Inputs.CLSUsername>
				<cfset XmlPrTrace	("LoanGntyPreInsTSP #Variables.Identifier# actn #Variables.ActnCd# stat #Variables.LoanStatCd#")>
				<cfset Variables.LogAct							= "update loan guaranty information">
				<cfinclude template="#spcn('LoanGntyPreInsTSP', 'loan')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrTrace	("GntyPreIns err")>					
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
				<cfelse>
					<cfset XmlPrTrace	("GntyPreIns ok")>
					<cfset Variables.AppResults.LoanAppNm		= Variables.LoanAppNm>
					<cfset Variables.AppResults.LoanNmb			= Variables.LoanNmb>
					<cfif IsDefined("Variables.LoanTransSeqNmb")><!--- TEMP, until FC web service released to production. --->
						<cfset Variables.AppVals.LoanTransSeqNmb= Variables.LoanTransSeqNmb>
					</cfif><!--- TEMP, until FC web service released to production. --->
					<cfset Variables.AppVals.ServCurrAppvAmtNew	= Variables.LoanCurrAppvAmt>
				</cfif>
			</cfif><!--- For Voluntary termination--->
		</cfif>
		<!--- Extra step for Setting LoanMailAddrsInvldInd value: only SBA user can set this flag to Y --->
		<cfif NOT Variables.SBAUser>
			<cfset Variables.LoanMailAddrsInvldInd = "">
		</cfif>

		
		
		<!--- CARESACT-66/updated by 448 --->
		<cfif ListFind("PPP,PPS",Variables.PrcsMthdCd) gt 0>
			<!--- updates data except LoanAppMonthPayroll and LoanGntyPayrollChngInd since original values will be validated against values in pretbl --->	
			<cfset Variables.LoanAppNmb							= Variables.CurrAppID>
			<cfparam name="Variables.LoanGnty1201ElctrncStmtInd" default="Y"><!--- CLSCON-121: If user hasn't chosen a value yet, default is now "Y". --->
			<cfset Variables.AppFlgs.ValAppl					= "Yes">
			<cfset Variables.Identifier							= "12">
			<cfset Variables.cfprname							= "UpdateLoanGnty">
			<cfset Variables.LogAct								= "update loan guaranty">
			<cfinclude template="#spcn('LOANGNTYUPDTSP','loan')#">
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
			</cfif>
		<!--- CARESACT-66 --->
		<cfelseif Variables.PrcsMthdCd					 		is "DCI">
			<cfset Variables.EStmtIndOnTheDatabase
				=  Variables.AppStruct.LoanGntyTbl.LoanGnty1201ElctrncStmtInd><!--- From bld_XmlExtract_queries.serv = Servicing augmentation. --->
			<cfif	IsDefined ("Variables.LoanGnty1201ElctrncStmtInd")
				and	(ListFind("Y,N", Variables.LoanGnty1201ElctrncStmtInd) gt 0)><!--- If valid value in XML/JSON. --->
				<cfset  Variables.EStmtIndShouldBe				= Variables.LoanGnty1201ElctrncStmtInd>
			<cfelse>
				<cfset  Variables.EStmtIndShouldBe				= "Y">
			</cfif>
			<cfif Variables.EStmtIndShouldBe is not Variables.EStmtIndOnTheDatabase><!--- If the same, don't bother saving to database. --->
				<cfset Variables.LoanAppNmb						= Variables.CurrAppID>
				<cfset Variables.LoanGnty1201ElctrncStmtInd		=  Variables.EStmtIndShouldBe>
				<cfset Variables.AppFlgs.ValAppl				= "Yes">
				<cfset Variables.Identifier						= "33"><!--- (Updates ONLY LoanGnty1201ElctrncStmtInd.) --->
				<cfset Variables.cfprname						= "UpdateLoanGntyToo">
				<cfset Variables.LogAct							= "update electronic statement indicator">
				<cfinclude template="#spcn('LOANGNTYUPDTSP','loan')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
				</cfif>
			</cfif>
		</cfif>
		<cfif Variables.AppFlgs.ValProj OR Variables.LOANAPPNETEXPRTAMT NEQ "">
			<!--- Variables.LoanAppNmb is already set--->
			<cfset Variables.LoanAppRuralUrbanInd				= "U">
			<cfset Variables.ZipCd4								= "">
			<cfset Variables.ZipCd5								= "">
			<cfif IsDefined("Variables.LoanAppProjZipCd")>
				<cfset Variables.ZipCd5								= Variables.LoanAppProjZipCd>
				<cfif IsDefined("Variables.LoanAppProjZip4Cd") AND (Len(Variables.LoanAppProjZip4Cd) IS 4) AND IsNumeric(Variables.LoanAppProjZip4Cd)>
					<cfset Variables.ZipCd4								= Variables.LoanAppProjZip4Cd>
				</cfif>
			<cfelse>
				<cfset Variables.Identifier						= "12">
				<cfset Variables.cfprname						= "getZipCd5">
				<cfset Variables.LogAct							= "get zip code">
				<cfinclude template="#spcn('LOANGNTYPROJSELTSP', 'loan')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
				<cfelse>
					<cfset Variables.ZipCd5							= getZipCd5.LoanAppProjZipCd>
					<cfset Variables.ZipCd4							= getZipCd5.LoanAppProjZip4Cd>
				</cfif>
			</cfif>
			<cfif Len(Variables.ZipCd5) gt 0>
				<cfset XmlPrTrace("ProjZip5Cd: #Variables.ZipCd5#")>
				<cfset Variables.Identifier		= "14">
				<cfif Len(Variables.ZipCd4) gt 0>
					<cfset XmlPrTrace("ProjZip4Cd: #Variables.ZipCd4#")>
					<cfset Variables.Identifier	= "12">
				</cfif>
				<cfset Variables.cfpra 							= "">
				<cfset Variables.cfprname						= "getRuralUrbanInd">
				<cfset Variables.LogAct							= "get rural urban indicator">
				<cfinclude template="#spcn('ZipCdSelTSP', 'sbaref')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
				<cfelseif IsDefined("getRuralUrbanInd.RecordCount") AND getRuralUrbanInd.RecordCount gt 0>
					<cfif getRuralUrbanInd.Urind NEQ "">
						<cfset Variables.LoanAppRuralUrbanInd			= getRuralUrbanInd.Urind>
					<cfelse>
						<cfset Variables.LoanAppRuralUrbanInd			= "U">
					</cfif>
				<cfelse>
					<cfset Variables.LoanAppRuralUrbanInd				= "U">
				</cfif>
			</cfif>
			<cfset XmlPrTrace("R/U: #Variables.LoanAppRuralUrbanInd#")>
			
			<!--- Calling Hubzone lookup to set location and zone variables --->
			<cfset Variables.street							= Variables.LoanAppProjStr1Nm>
			<cfset Variables.city							= Variables.LoanAppProjCtyNm>
			<cfset Variables.state							= Variables.LoanAppProjStCd>
			<cfset Variables.zip							= Variables.LoanAppProjZipCd>
			<cfset Variables.LoanAppProjZip4CdTmp			= Variables.LoanAppProjZip4Cd>
			<cfset Variables.LoanAppProjZip4Cd				= "">
			<cfinclude template="#Variables.SysFuncsURL#/get_HubzoneFromAddress.cfm">
			<cfset Variables.LoanAppProjGeoCd				= Variables.GEOCD>
			<cfset Variables.LoanAppHubZoneInd				= Variables.HUBZONEIND>				<!---	HUB zone	--->
			<cfset Variables.LoanAppOppZoneInd 				= Variables.OppZoneInd>		
			<cfset Variables.LoanAppCBRSInd 				= Variables.CBRSInd>
			
			<cfset Variables.LoanAppProjLat					= Variables.censusLat>
			<cfset Variables.LoanAppProjLong				= Variables.censusLon>
			<cfif isDefined("Variables.ESRILoanAppProjZip4Cd") AND Len(Variables.ESRILoanAppProjZip4Cd)>
				<cfset Variables.LoanAppProjZip4Cd			= Variables.ESRILoanAppProjZip4Cd>  
			<cfelse>
				<cfset Variables.LoanAppProjZip4Cd			= Variables.LoanAppProjZip4CdTmp>
			</cfif>
			<cfset XmlPrTrace	("Variables.ESRILoanAppProjZip4Cd: #Variables.ESRILoanAppProjZip4Cd#")>

			<!--- Get the original NAICSCd/RuralUrban/Hubzone value before the new value is saved in the database - BEGINS --->
			<cfset Variables.NAICSCdNotChanged						= "">	
			<cfset Variables.LoanAppRuralUrbanIndOrig			= "">	
			<cfset Variables.LoanAppHubZoneIndOrig				= "">
			<cfset Variables.LoanAppRuralUrbanIndChanged	= false>	
			<cfset Variables.LoanAppHubZoneIndChanged			= false>

			<cfif IsDefined("Variables.NAICSCd")
				 OR IsDefined("Variables.LoanAppRuralUrbanInd")
				 OR IsDefined("Variables.LoanAppHubZoneInd")>
			    <cfset Variables.cfpra								= ArrayNew(2)>
			    <cfset i											= 0>
				<cfset i = i + 1><cfset Variables.cfpra[i][1]		= "getLoanGnty">	<cfset Variables.cfpra[i][2] = i>
				<cfset i = i + 1><cfset Variables.cfpra[i][1]		= "getNaicsCd">		<cfset Variables.cfpra[i][2] = i>
				<cfset i = i + 1><cfset Variables.cfpra[i][1]		= "getGntyProj">	<cfset Variables.cfpra[i][2] = i>
				<cfset Variables.LogAct							= "retrieve all information associated with the loan">
				<cfinclude template="#spcn('LoanGntyProjInfoSelCSP', 'loan')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to retrieve the original NAICSCd.")>
				</cfif>

				<cfif getLoanGnty.RecordCount>
					<cfset Variables.PrgmCd 							= getLoanGnty.PrgmCd>
					<cfset Variables.LoanAppSBAGntyPct  	= getLoanGnty.LoanCurrSBAGntyPct>
					<cfset Variables.LoanCurrAppvAmt 			= getLoanGnty.LoanCurrAppvAmt>
					<cfset Variables.LoanLastAppvDt 			= getLoanGnty.LoanLastAppvDt>
					<cfset Variables.LoanAppRqstMatMoQty  = getLoanGnty.LoanCurrMatMoQty>
					<cfset Variables.LoanAppRecvDt 				= getLoanGnty.LoanAppRecvDt>
					<cfset Variables.LoanAppFundDt 				= getLoanGnty.LoanAppFundDt>
					<cfset Variables.LoanStatCd		 				= getLoanGnty.LoanStatCd>
					<cfset Variables.LoanStatDt 					= getLoanGnty.LoanStatDt>
											
				  <cfif getNaicsCd.RecordCount>                 
					  <cfset Variables.NAICSCdNotChanged				= getNaicsCd.NAICSCd>            
				  </cfif>	
					<cfif getGntyProj.RecordCount> 	
						<cfset Variables.LoanAppRuralUrbanIndOrig		= getGntyProj.LoanAppRuralUrbanInd>	
						<cfset Variables.LoanAppHubZoneIndOrig			= getGntyProj.LoanAppHubZoneInd> 
					</cfif>
				</cfif>	

				<cfif Variables.LoanAppRuralUrbanInd NEQ Variables.LoanAppRuralUrbanIndOrig>
					<cfset Variables.LoanAppRuralUrbanIndChanged	= true>
				</cfif>
				<cfif Variables.LoanAppHubZoneInd NEQ Variables.LoanAppHubZoneIndOrig>
					<cfset Variables.LoanAppHubZoneIndChanged			= true>
				</cfif>

				<cfset ArrayClear(Variables.cfpra)>
                <cfset Variables.cfpra								= "">			
			</cfif>
			<!--- Get the original NAICSCd/RuralUrban/Hubzone value before the new value is saved in the database - ENDS --->
			<cfset Variables.Identifier						= 1>
			<cfset Variables.LoanAppCreatUserId				= Variables.Inputs.CLSUsername>
			<!---  Variables.LoanAppCreatDt is not an input parameter to the stored procedure. --->
			<cfset Variables.LogAct							= "update project information">
			<cfinclude template="#spcn('LoanSrvsNonFinUpdCSP', 'loan')#">
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
			</cfif>

			<!--- If the NAICsCd was changed, call the stored procedure to recalculate the fee BEGINS --->
			<cfif Variables.NAICSCd NEQ Variables.NAICSCdNotChanged>
				<cfset XmlPrTrace("proj naics recomputefee")>
				<!--- Variables.LoanAppNmb is already set--->
				<cfset Variables.LoanTransTypCd  			= 15>
				<cfset Variables.LoanAppCreatUserId  	= Variables.LoanAppCreatUserId>
				<!--- 
					LOANGNTYFINANUPDCSP requires additional inputs (set above): 
						PrgmCd
						LoanAppSBAGntyPct
						LoanCurrAppvAmt
						LoanLastAppvDt
						LoanAppRqstMatMoQty
						LoanAppRecvDt
						LoanAppFundDt
						LoanStatCd
						LoanStatDt
				--->
				<cfinclude template="#spcn('LOANGNTYFINANUPDCSP', 'loan')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to run the naics recalculate sp.")>
				</cfif>
			<!--- Otherwise if HubZone or RuralUrban indicators changed, call LOANGNTYFEERECALCCSP to recalculate the fee --->
			<cfelseif Variables.LoanAppRuralUrbanIndChanged OR Variables.LoanAppHubZoneIndChanged>
				<cfset XmlPrTrace("RU/HZ recomputefee")>
				<cfset Variables.LASTUPDTUSERID  = Variables.LoanAppCreatUserId>
				<cfinclude template="#spcn('LOANGNTYFEERECALCCSP', 'loan')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to run the RU/HZ recalculate sp.")>
				</cfif>
			</cfif>
			<!--- If the NAICsCd was changed, call the stored procedure to recalculate the fee ENDS --->
		</cfif>
		<cfif Variables.AppFlgs.ValNonFinOth>
			<!--- Compare mailing address data to see if "any" of the mailing address field got changed, if Y, clear the invalid mailing address flag. --->
			<cfset Variables.cfprname						= "UpdtMailAddr">
			<cfset Variables.LoanAppCreatUserId				= Variables.Inputs.CLSUsername>
			<cfset Variables.LogAct							= "compare and update update non-financial information">
			<cfinclude template="#spcn('LOANMailAddrsUpdCsp', 'loan')#">
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
			</cfif>
		</cfif>
		<!--- If an older XML version has EconDevObjctCd, let act_LoanEconDevObjctChldTbl handle it. --->
		<cfif XmlPrAnyColInXML("EconDevObjctCd")><!--- No "WithValue" because included code must do deleteall if nullstring or new value. --->
			<cfinclude template="act_LoanEconDevObjctChldTbl.cfm">
		</cfif>


		<cfif Variables.Inputs.MethodName eq "Forgiveness">
			
			<cfset Variables.LoanAppCreatUserId 		= Variables.Inputs.CLSUsername />
			<cfset Variables.Identifier					= "38">
			<cfset Variables.cfprname					= "ignored">
			<cfset Variables.LogAct						= "update disposition">
			<cfinclude template="#spcn('LOANGNTYUPDTSP','loan')#">
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("error trying to #Variables.LogAct#.")>
			<cfelse>
				<cfset XmlPrTrace	("Dspstn ok")>
			</cfif>
		</cfif>

	</cfcase>
	</cfswitch>
	<!--- Skip this if the loan is being cancelled  IAC 10/30/2020 --->
	<cfif Variables.LoanStatCd EQ 4>
		<cfset Variables.AppFlgs.ReGenerateSchedule = "No"><!--- Just in case is is not previously defined --->
	<cfelse>
	<!--- compare payment related fields to see if we need to run script to re-generate payment schedule --->
	<cfif Variables.LoanStatCd GTE 2 AND (Variables.PrgmCd IS "X" OR Variables.PrgmCd IS "H")>
		<cfset Variables.Identifier				= "5">
		<cfset Variables.LogAct					= "compare new payment data to gnty tble">
		<cfset Variables.cfprname				= "comparePaymentData">
		<cfinclude template="#spcn('LOANGNTYPRESELTSP')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
		</cfif>
		<!---- getting the parameter value to regenerate schedule ---->
		<cfset Variables.Identifier			= 11>
		<cfset Variables.IMPrmtrId			= "AutoRegenSchdlInd">
		<cfset Variables.cfprname			= "GetAutoRegenSchdlIndValue">
		<cfinclude template="#spcn('IMPrmtrSelTSP','loanapp')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsg	("Serious Database Error when retritiving parameter value for AutoRegenSchdlInd")>
		</cfif>
		
		<cfif isDefined("comparePaymentData.recordcount") and NOT comparePaymentData.recordcount>
			<cfif IsDefined('GetAutoRegenSchdlIndValue.LoanParmVlu')>
				<cfset Variables.AppFlgs.ReGenerateSchedule = GetAutoRegenSchdlIndValue.LoanParmVlu>
			</cfif>
		</cfif>
	</cfif>
	</cfif>
	<cfset XmlPrTrace ("Variables.AppFlgs.ReGenerateSchedule: #Variables.AppFlgs.ReGenerateSchedule#")>
	
<cfelseif Variables.UpdatingAnExistingApp><!--- See NOTES in comment header, above. OrigUpdate, Underwriting, ...: --->

	<!---
	Variables.LoanAppNmb used to get set to nullstring here somehow, probably in bld_VariablesScopeFromCurrTblRow.
	But since we're currently in UpdatingAnExistingApp, we have a VERY convenient way to restore it:
	--->
	<cfset Variables.CurrAppID								= Variables.Inputs.ApplicationNumber>
	<cfset Variables.LoanAppNmb								= Variables.Inputs.ApplicationNumber>
	<!--- Set values inferred/determined in presave after val_LoanAppTbl: --->
	<cfif Len(Variables.AppVals.AppName) gt 0>
		<cfset Variables.LoanAppNm							= Variables.AppVals.AppName>
	</cfif>
	<!--- Theoretically, this belongs in val_LoanAppTbl, but for some reason, we don't set it until just now: --->
	<cfset Variables.LoanAppSBARcmndAmt						= Variables.LoanAppRqstAmt>
	<!--- Do the saves (separate for now, but maybe someday combine into a CSP): --->
	<cfset Variables.LoanAppCreatUserId						= Variables.Inputs.CLSUsername>
	<cfif Variables.NewLoanAppEtranVenNm>
		<cfset Variables.LoanAppEtranVenNm					= Variables.Inputs.SoftwareVendorName />
	</cfif>
	<cfset XmlPrTrace	("updating app #Variables.LoanAppNmb#")>
	<cfset Variables.Identifier								= "25">
	<cfset Variables.LogAct									= "update the application">
	<cfinclude template="#spcn('LoanAppUpdTSP')#">


  <!--- CADEV-2953 - Allow Update Disposition Code when OrigHoldStatusUpdate --->
  <cfif Variables.Inputs.MethodName eq "OrigHoldStatusUpdate">
    <cfset Variables.STARSetDspstnCd     		= "No">
		<cfset Variables.DoLoanAppDspstnUpdate = "No">
		<cfparam name="Variables.DisplaySaveMsg" default="">
		
		<!--- We only allow FDR to update the Disposition Code if LoanAppTbl.StatCd is "R0" --->
		<cfif Variables.StatCd is "R0">
			<cfset Variables.DoLoanAppDspstnUpdate = "Yes">
		<cfelse>
			<cfset XmlPrTrace("Loan in #Variables.StatCd# status, SKIP Dispostion Code")>
			<cfset Variables.STARSetDspstnCd = "Yes">
			<cfset Variables.DisplaySaveMsg  = "Request received. This loan is no longer in compliance review status, so the disposition code may not be updated.">
		</cfif>

		<cfif Variables.DoLoanAppDspstnUpdate>
			<!--- Check Existing Disposition Code --->
			<cfset Variables.Identifier					 = "0">
			<cfset Variables.cfprname					   = "chkDspstn">
			<cfset Variables.LogAct						   = "check disposition">
			<cfinclude template="#spcn('LoanAppSelTsp','loanapp')#">
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("error trying to #Variables.LogAct#.")>
			<cfelse>
				<cfset Variables.ExistingDspstnStatCd = chkDspstn.DspstnStatCd>
			</cfif>

			<!--- 
				If FDR passes us a NULL or 7 Disposition Code, that means they did find any hold codes to apply to the loan.
				However, if the Disposition Code is already 8 in the DB ("8" indicating the loan has an issue), 
				we DON'T want to overwrite!

				* DON'T nullify the Disposition Code if it's 8
				* DO set Variables.STARSetDspstnCd to indicate we still received a response from FDR
			--->
			<cfif (Trim(Variables.DspstnStatCd) is "" OR Trim(Variables.DspstnStatCd) is 7)
				AND (Trim(Variables.ExistingDspstnStatCd) is 8 )>
				<cfset Variables.STARSetDspstnCd        = "Yes">
				<cfset Variables.DisplaySaveMsg	 				= "Disposition set">

			<cfelse><!--- else, set Disposition Code from FDR --->
				
				<cfset Variables.Identifier					 = "41">
				<cfset Variables.cfprname					   = "ignored">
				<cfset Variables.LogAct						   = "update disposition">
				<cfinclude template="#spcn('LoanAppUpdTSP','loanapp')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("error trying to #Variables.LogAct#.")>
				<cfelse>
					<cfset XmlPrTrace	("Dspstn ok")>
					<cfset Variables.DisplaySaveMsg	 				= "Disposition set">
					
					<cfif (isDefined("Variables.STARVendorName") 
						AND Variables.Inputs.SoftwareVendorName is Trim(Variables.STARVendorName))>
						<cfset Variables.STARSetDspstnCd        = "Yes">
					</cfif>
				</cfif>
			</cfif>
		</cfif><!--- /Variables.DoLoanAppDspstnUpdate --->
  </cfif><!--- /Variables.Inputs.MethodName eq "OrigHoldStatusUpdate" --->


	<!--- CAOPS-3394 - Setting Forced values: LoanAppIntDtlCd = F and LoanIntFixVarInd = F --->
	<cfif Variables.PrgmCd is "E"><!--- Augmented if UpdatingAnExistingApp, inferred from PrcsMthdCd (above) otherwise. --->
		<cfset Variables.LoanAppIntDtlCd       = "F">
		<cfif Variables.AppVals.FinInstrmntTypInd				is not "N"><!--- PrgmCd "E" Notes can have variable interest. --->
			<cfset Variables.LoanIntFixVarInd       = "F">
		</cfif>		
	</cfif>
	<!--- CAOPS-3394 End --->

	<!--- If an older XML version has EconDevObjctCd, let act_LoanEconDevObjctChldTbl handle it. --->

	<cfif XmlPrAnyColInXML("EconDevObjctCd")><!--- No "WithValue" because included code must do deleteall if nullstring or new value. --->
		<cfinclude template="act_LoanEconDevObjctChldTbl.cfm">
	</cfif>

	<cfset Variables.Identifier								= "0">
	<cfset Variables.LogAct									= "update repayment information">
	<cfinclude template="#spcn('LoanPymntUpdTSP')#"><!--- No CreatUserId or LastUpdtUserId! --->

	<cfset Variables.LastUpdtDt								= Variables.DateTimeNow>
	<cfset Variables.LoanAppProjCreatUserId					= Variables.Inputs.CLSUsername>
	<cfset XmlPrTrace	("proj")>

	<cfset Variables.LoanAppRuralUrbanInd					= "U">
	<cfset Variables.ZipCd4									= "">
	<cfset Variables.ZipCd5									= "">
	<cfif IsDefined("Variables.LoanAppProjZipCd")>
		<cfset Variables.ZipCd5								= Variables.LoanAppProjZipCd>
		<cfif IsDefined("Variables.LoanAppProjZip4Cd") AND (Len(Variables.LoanAppProjZip4Cd) IS 4) AND IsNumeric(Variables.LoanAppProjZip4Cd)>
			<cfset Variables.ZipCd4							= Variables.LoanAppProjZip4Cd>
		</cfif>
	<cfelse>
		<cfset Variables.Identifier							= "12">
		<cfset Variables.cfprname							= "getZipCd5">
		<cfset Variables.LogAct								= "get zip code">
		<cfinclude template="#spcn('LoanAppProjSelTSP', 'loan')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
		<cfelse>
			<cfset Variables.ZipCd5							= getZipCd5.LoanAppProjZipCd>
			<cfset Variables.ZipCd4							= getZipCd5.LoanAppProjZip4Cd>
		</cfif>
	</cfif>
	<cfif Len(Variables.ZipCd5) gt 0>
		<cfset Variables.Identifier		= "14">
		<cfif Len(Variables.ZipCd4) gt 0>
			<cfset Variables.Identifier	= "12">
		</cfif>
		<cfset Variables.cfprname							= "getRuralUrbanInd">
		<cfset Variables.LogAct								= "get rural urban indicator">
		<cfinclude template="#spcn('ZipCdSelTSP', 'sbaref')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
		<cfelseif getRuralUrbanInd.RecordCount gt 0>
			<cfif getRuralUrbanInd.Urind NEQ "">
				<cfset Variables.LoanAppRuralUrbanInd		= getRuralUrbanInd.Urind>
			<cfelse>
				<cfset Variables.LoanAppRuralUrbanInd		= "U">
			</cfif>
		<cfelse>
			<cfset Variables.LoanAppRuralUrbanInd			= "U">
		</cfif>
	</cfif>

	<!--- Calling Hubzone lookup to set location and zone variables --->
	<cfset Variables.street									= Variables.LoanAppProjStr1Nm>
	<cfset Variables.city									= Variables.LoanAppProjCtyNm>
	<cfset Variables.state									= Variables.LoanAppProjStCd>
	<cfset Variables.zip									= Variables.LoanAppProjZipCd>
	<cfset Variables.LoanAppProjZip4CdTmp					= Variables.LoanAppProjZip4Cd>
	<cfset Variables.LoanAppProjZip4Cd						= "">
	<cfinclude template="#Variables.SysFuncsURL#/get_HubzoneFromAddress.cfm">
	<cfset Variables.LoanAppProjGeoCd						= Variables.GEOCD>
	<cfset Variables.LoanAppHubZoneInd						= Variables.HUBZONEIND>							<!---	HUB zone	--->
	<cfset Variables.LoanAppOppZoneInd 						= Variables.OppZoneInd>		
	<cfset Variables.LoanAppCBRSInd 						= Variables.CBRSInd>
	
	<cfset Variables.LoanAppProjLat							= Variables.censusLat>
	<cfset Variables.LoanAppProjLong						= Variables.censusLon>
	<cfif isDefined("Variables.ESRILoanAppProjZip4Cd") AND Len(Variables.ESRILoanAppProjZip4Cd)>
		<cfset Variables.LoanAppProjZip4Cd					= Variables.ESRILoanAppProjZip4Cd>  
	<cfelse>
		<cfset Variables.LoanAppProjZip4Cd					= Variables.LoanAppProjZip4CdTmp>
	</cfif>
	<cfset XmlPrTrace	("Variables.ESRILoanAppProjZip4Cd: #Variables.ESRILoanAppProjZip4Cd#")>

	<cfset Variables.Identifier								= "11">
	<cfset Variables.LogAct									= "update the project address">
	<cfinclude template="#spcn('LoanAppProjUpdTSP')#">

	<cfset Variables.LastUpdtDt								= Variables.DateTimeNow>
	<cfset Variables.LoanAppPrtCreatUserId					= Variables.Inputs.CLSUsername>
	<cfset XmlPrTrace	("lender")>
	<cfset Variables.Identifier								= "14">
	<cfset Variables.LogAct									= "update editable lender information">
	<cfinclude template="#spcn('LoanAppPrtUpdTSP')#">

	<cfif not Variables.TxnErr>
		<cfset Variables.AppResults.LoanAppNm				= Variables.LoanAppNm>
		<cfset Variables.AppResults.LoanAppNmb				= Variables.LoanAppNmb>
		<cfif Variables.Inputs.MethodName is "Underwriting"><!--- Underwriting methods get it from database: --->
			<cfset Variables.AppResults.LoanAppRqstAmt		= Variables.AppStruct.LoanAppTbl.LoanAppRqstAmt>
		<cfelse><!--- OrigUpdate methods, which have MethodName Originate, could get it from database or XML: --->
			<cfset Variables.AppResults.LoanAppRqstAmt		= Variables.LoanAppRqstAmt>
		</cfif>
		<cfset Variables.AppResults.LoanAppSBARcmndAmt		= Variables.LoanAppSBARcmndAmt><!--- Set above, possibly from XML. --->
		<cfset Variables.AppResults.LoanAppStatCd			= Variables.StatCd>
		<cfset Variables.AppResults.PrcsMthdCd				= Variables.PrcsMthdCd>
		<cfset Variables.AppVals.LoanAppNmb					= Variables.LoanAppNmb>
		<cfset Variables.AppVals.LoanAppRcnsdrtnInd			= Variables.LoanAppRcnsdrtnInd>
		<cfset Variables.AppVals.LoanAppRqstAmt				= Variables.LoanAppRqstAmt>
		<cfset Variables.CurrAppID							= Variables.LoanAppNmb>
		<cfset XmlPrTrace	("app")>
	</cfif>

  <!--- CADEV-3850: "OrigUpdate" exception for LX --->
  <cfif Variables.Inputs.MethodNamePhysical is "OrigUpdate" 
    and Variables.Inputs.LeaveInIPStatus
    and Variables.IsLXLoan>
		<!---
      Introduced for LX Loans: 
      leave the application in "IP" status during OrigUpdate.
		--->
		<cfset Variables.StatCd							          = "IP">
		<!--- <cfset Variables.TryToValidateThisApp		  = "No"> --->
		<cfset Variables.TryToSupplementThisApp		    = "No">
		<cfset Variables.TryToRouteThisApp				    = "No">
		<cfset Variables.TryToComplianceExportThisApp	= "No">
		<cfset Variables.TryToExportThisApp			      = "No">
		<cfset Variables.TryToFundThisApp					    = "No">
  </cfif>
  <!--- /CADEV-3850 --->

<cfelse><!--- See NOTES in comment header, above. Originate, Originate2, Originate3, OrigScore, ...: --->
	<!--- Save the app: --->

	<!--- CAOPS-3394 - Setting Forced values: LoanAppIntDtlCd = F and LoanIntFixVarInd = F --->
	<cfif Variables.PrgmCd is "E"><!--- Augmented if UpdatingAnExistingApp, inferred from PrcsMthdCd (above) otherwise. --->
		<cfset Variables.LoanAppIntDtlCd       = "F">
		<cfif Variables.AppVals.FinInstrmntTypInd				is not "N"><!--- PrgmCd "E" Notes can have variable interest. --->
			<cfset Variables.LoanIntFixVarInd       = "F">
		</cfif>		
	</cfif>
	<!--- CAOPS-3394 End --->

	<!--- Theoretically, these belong in val_LoanAppTbl, but for some reason, we don't set them until just now: --->
	<cfset Variables.LoanAppSBARcmndAmt						= Variables.LoanAppRqstAmt>
	<cfset Variables.LoanAppSourcTypCd						= 1><!--- XML --->
	<cfif Variables.Inputs.LeaveInIPStatus or IsDefined("Variables.CLS.Roles.LoanOrigBorrower")><!--- IsDefined catches borrower-submissions other than OrigScore. --->
		<!---
		OriginateFileUpload, OriginateRestart and OrigScore can request leaving the app in IP status. For the first two, 
		this happens only in our own testing, or possibly a lender's testing, to just copy the XML data into an app. But 
		anyway, we have to leave app in IP status. Because of up-front status checking, IP status will intrinsically 
		prevent Supplement, Route, Export and Fund steps from being done, but explictly preventing them is faster: 
		--->
		<cfif IsDefined("Variables.CLS.Roles.LoanOrigBorrower")>
			<cfset Variables.StatCd							= "NA"><!---  = "New Application" = pre-"IP". --->
		<cfelse>
			<cfset Variables.StatCd							= "IP">
		</cfif>
		<cfset Variables.TryToValidateThisApp				= "No">
		<cfset Variables.TryToSupplementThisApp				= "No"><!--- act_process_request reinstates "Yes" for OrigScore. --->
		<cfset Variables.TryToRouteThisApp					= "No">
		<cfset Variables.TryToExportThisApp					= "No">
		<cfset Variables.TryToFundThisApp					= "No">
	<cfelse>
		<!---
		StatCd "PR" means "pending requests to LiquidCredit (possible)" and "pending routing". We don't need to go through
		supplement or route code later if DUNS and/or LqdCrTotScr were provided in the XML. So this saves a lot of I/O:
		--->
		<cfif Variables.AppVals.PB_BusPerInd				is "P">
			<cfset Variables.NeedStatCdToLookupDUNS			= "No"><!--- Persons don't have a DUNS. --->
		<!---
		SMJ 01/27/2021 - Always lookup duns even if exists to prevent some businesses from originating PPP loans
		<cfelseif	(Len(Variables.AppVals.PBBDuns)			is 9)
			and		IsNumeric(Variables.AppVals.PBBDuns)>
			<cfset Variables.NeedStatCdToLookupDUNS			= "No"><!--- Looks like we have a good DUNS. ---> 
		--->
		<cfelse>
			<cfset Variables.NeedStatCdToLookupDUNS			= "Yes"><!--- Need to go to PR status to get DUNS. --->
		</cfif>
		<cfif	StructKeyExists		(Variables.PrmtrStructPrcsMthdReqLqdCrAmts,Variables.AppVals.PrcsMthdCd)
			and	(	(NOT IsNumeric	(Variables.PrmtrStructPrcsMthdReqLqdCrAmts[Variables.AppVals.PrcsMthdCd]))
				or	(Variables.AppVals.LoanAppRqstAmt lte Variables.PrmtrStructPrcsMthdReqLqdCrAmts[Variables.AppVals.PrcsMthdCd])
				)>
			<cfset Variables.NeedStatCdToCreditScore		= "Yes"><!--- Credit score not required. --->
		<cfelse><!--- Don't check LqdCrTotScr. Defer decision to route step: --->
			<cfset Variables.NeedStatCdToCreditScore		= "No"><!--- Need to go to PR status to get/check credit score. --->
		</cfif>
		<!---Compliance check starts here--->
		<!---Eligible Processing Methods Compliance check --->
		<cfset Variables.PrcsMthdRqrCompCheck        = "No">
		 <cfloop query="getPrcsMthdComp">
			<cfif getPrcsMthdComp.PrcsMthdCd EQ Variables.PrcsMthdCd>
				<cfset Variables.PrcsMthdRqrCompCheck         = "Yes"> <!--- Compliance check --->
				<cfbreak>
          	</cfif>
		 </cfloop>
		<!---get the allowed PrcsMthd for seconnd time STAR/DNP Check--->
		 <cfset Variables.AddlCmplDnp        = "No">
		 <cfloop query="getPrcsMthdCmplDnp">
			<cfif getPrcsMthdCmplDnp.PrcsMthdCd EQ Variables.PrcsMthdCd AND getPrcsMthdCmplDnp.LoanParmVlu EQ "Y">
				<cfset Variables.AddlCmplDnp         = "Yes"> 
				<cfbreak>
          	</cfif>
		 </cfloop>
		<cfset Variables.AddlCmplStar        = "No">
		 <cfloop query="getPrcsMthdCmplStar">
			<cfif getPrcsMthdCmplStar.PrcsMthdCd EQ Variables.PrcsMthdCd AND getPrcsMthdCmplStar.LoanParmVlu EQ "Y">
				<cfset Variables.AddlCmplStar         = "Yes"> 
				<cfbreak>
          	</cfif>
		 </cfloop>
	<!--- Additional check for SBA-underwritten Submitting back from AD or Precheck after compliance check --->
		<cfset Variables.LogAct										= "set up the ""E-Tran Array""">
		<cfset Variables.cfprname									= "getActvCompCodes">
		<cfset Variables.Identifier									= "13">
		<cfinclude template="#spcn('SchdlTaskSelCSP')#">
		<cfif Variables.TxnErr>
			<cfset Variables.SaveMe									= "No">
		</cfif>
		<cfset Variables.isPassedCompliance  = "Yes">
		<!--- Checking for active Compliance codes --->
		<cfif (isDefined("getActvCompCodes.ActvComplCds") and isBoolean(getActvCompCodes.ActvComplCds)) AND getActvCompCodes.ActvComplCds>
			<cfset Variables.isPassedCompliance  = "No">
		<!--- Should never happen. DSPSTNSTATCD 8 should be cleared the same time compliance codes are cleared --->
		<cfelseif (isDefined("getActvCompCodes.Dspstn8") and isBoolean(getActvCompCodes.Dspstn8)) AND getActvCompCodes.Dspstn8>
			<cfset Variables.isPassedCompliance  = "No">				
		</cfif>
		<!--- Checking if compliance check is Completed --->
		<cfset Variables.ComplianceResponse = "No">
		<cfif (isDefined("getActvCompCodes.RecvComplResp") and isBoolean(getActvCompCodes.RecvComplResp)) AND getActvCompCodes.RecvComplResp>
			<cfset Variables.ComplianceResponse = "Yes">
		</cfif>
		<cfset Variables.LOANAPPPRESCRIND = getActvCompCodes.LOANAPPPRESCRIND>
		<!---Compliance check Ends here--->
		<cfif Variables.NeedStatCdToLookupDUNS or Variables.NeedStatCdToCreditScore>
			<cfif	(Variables.PrgmCd						is "E")
				and	Variables.NeedStatCdToLookupDUNS
				and	(not Variables.NeedStatCdToCreditScore)>
				<!--- Per SMM, allow PrgmCd "E" to go to StatCd AD or AP if all they need is a DUNS. --->
				<cfif Variables.ADStatusExistsForThisAppType>
					<cfif Variables.PrcsMthdRqrCompCheck AND not Variables.ComplianceResponse> <!--- Compliance check --->
						<cfset Variables.StatCd					= "R0">
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
					<cfelseif Variables.PrcsMthdRqrCompCheck AND Variables.LOANAPPPRESCRIND EQ "D" AND Variables.ComplianceResponse AND Variables.isPassedCompliance>
						<!--- Routing of Loans coming after Pre-Check --->
						<cfset Variables.ChangeStatusTo			= "R0"><!--- Go to R0. --->
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
						<cfset Variables.AddlComplNullDataSet   = "Yes"><!---Nullifying STAR and DNP Dates--->
					<cfelse>
						<cfset Variables.StatCd					= "AD">
					</cfif>
				<cfelse>
					<cfif Variables.PrcsMthdRqrCompCheck AND not Variables.ComplianceResponse> <!--- Compliance check --->
						<cfset Variables.StatCd					= "R0">
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
					<cfelseif Variables.PrcsMthdRqrCompCheck AND Variables.LOANAPPPRESCRIND EQ "D" AND Variables.ComplianceResponse AND Variables.isPassedCompliance>
						<!--- Routing of Loans coming after Pre-Check --->
						<cfset Variables.ChangeStatusTo			= "R0"><!--- Go to R0. --->
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
						<cfset Variables.AddlComplNullDataSet   = "Yes"><!---Nullifying STAR and DNP Dates--->
					<cfelse>
						<cfset Variables.StatCd					= "AP">
					</cfif>
				</cfif>
			<cfelse>
				<cfset Variables.StatCd						= "PR">
			</cfif>
		<cfelseif Variables.ADStatusExistsForThisAppType>
					<cfif Variables.PrcsMthdRqrCompCheck AND not Variables.ComplianceResponse> <!--- Compliance check --->
						<cfset Variables.StatCd					= "R0">
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
					<cfelseif Variables.PrcsMthdRqrCompCheck AND Variables.LOANAPPPRESCRIND EQ "D" AND Variables.ComplianceResponse AND Variables.isPassedCompliance>
						<!--- Routing of Loans coming after Pre-Check --->
						<cfset Variables.ChangeStatusTo			= "R0"><!--- Go to R0. --->
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
						<cfset Variables.AddlComplNullDataSet   = "Yes"><!---Nullifying STAR and DNP Dates--->
					<cfelse>
						<cfset Variables.StatCd					= "AD">
					</cfif>
		<cfelse>
					<cfif Variables.PrcsMthdRqrCompCheck AND not Variables.ComplianceResponse> <!--- Compliance check --->
						<cfset Variables.StatCd					= "R0">
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
					<cfelseif Variables.PrcsMthdRqrCompCheck AND Variables.LOANAPPPRESCRIND EQ "D" AND Variables.ComplianceResponse AND Variables.isPassedCompliance>
						<!--- Routing of Loans coming after Pre-Check --->
						<cfset Variables.ChangeStatusTo			= "R0"><!--- Go to R0. --->
						<cfset Variables.RecvDateSet        	= "Yes"><!---Updating Receive Date--->
						<cfset Variables.AddlComplNullDataSet   = "Yes"><!---Nullifying STAR and DNP Dates--->
					<cfelse>
						<cfset Variables.StatCd					= "AP">
					</cfif>
		</cfif>
		<cfset XmlPrTrace ("NeedStatCdToLookupDUNS #Variables.NeedStatCdToLookupDUNS#")>
		<cfset XmlPrTrace ("NeedStatCdToCreditScore #Variables.NeedStatCdToCreditScore#")>
	</cfif>
	
		<!---Nullifying LoanApppreprcstbl and Inserting into LoanAudtpreprcstbl--->
	<cfif Variables.AddlComplNullDataSet> 
			<cfif Variables.SaveMe>
				<cfset Variables.LogAct						= "Insert Compliance Response to the Audit Tbl">
				<cfinclude template="#spcn('LOANAUDTPREPRCSINSTSP', 'loanapp')#">

				<!--- Check for existing record in PrePrcsTbl --->
				<cfset Variables.Identifier = 0>
				<cfset Variables.LoanAppNmb = Variables.AppResults.LoanAppNmb>
				<cfset Variables.cfprname   = "getExistingPrePrcs">
				<cfset Variables.LogAct		  = "get existing PrePrcsTbl record">
				<cfinclude template="#spcn('LOANAPPPREPRCSSELTSP', 'loanapp')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsg("Error when trying to #Variables.LogAct#..#Variables.ErrMsg#")>
				</cfif>

				<cfif isDefined("getExistingPrePrcs.recordcount") AND getExistingPrePrcs.recordcount>
					<!--- Re-Set Existing Dates --->
					<cfset Variables.STARUpldDt = getExistingPrePrcs.STARUpldDt>
					<cfset Variables.DNPUpldDt  = getExistingPrePrcs.DNPUpldDt>
					<cfset Variables.STARRecvDt = getExistingPrePrcs.STARRecvDt>
					<cfset Variables.DNPRecvDt  = getExistingPrePrcs.DNPRecvDt>
					<cfset Variables.AggValidDt = getExistingPrePrcs.AggValidDt>
				</cfif>

				<cfif Variables.AddlCmplDnp EQ "Yes">
					<cfset Variables.dnprecvdt					= "">
					<cfset Variables.dnpuplddt					= "">
				</cfif>
				<cfif Variables.AddlCmplStar EQ "Yes">
					<cfset Variables.starrecvdt					= "">
					<cfset Variables.staruplddt					= "">
				</cfif>
				<cfset Variables.AggValidDt 					= "">
				<cfset Variables.LogAct						= "Update Compliance Response Dates">
				<cfinclude template="#spcn('LOANAPPPREPRCSUPDTSP', 'loanapp')#">
					<cfif Variables.TxnErr>
						<cfset XmlPrErrMsg	("ERROR. Unable to Insert/Delete Compliance Response.")>
						<cfset XmlPrTrace	(Variables.ErrMsg)>
					</cfif>
			</cfif>
		</cfif>
	<!--- Trace locased StatCd, visually different to show tentative nature. "What StatCd will be if app validates." --->
	<cfset XmlPrTrace	(LCase(Variables.StatCd))>
	<cfif Len(Variables.AppVals.AppName) gt 0>				<cfset Variables.LoanAppNm	= Variables.AppVals.AppName>
	<cfelse><!--- Diagnostic name, diff from "New App": ---><cfset Variables.LoanAppNm	= "Primary Borrower Name Unknown"></cfif>
	<cfset Variables.Identifier								= "0">
	<cfset Variables.LoanAppNmb								= ""><!--- Initialize OUTPUT parameter to prevent multi-app artifacts. --->
	<cfset Variables.LoanAppRecvDt							= ""><!--- Assure LoanAppRecvUpdCSP sets RecvDt, not LoanAppInfoInsCSP. --->
	<cfset Variables.LoanAppRuralUrbanInd					= "U">
	<cfset Variables.ZipCd4									= "">
	<cfset Variables.ZipCd5									= "">
	<cfif IsDefined("Variables.LoanAppProjZipCd")>
		<cfset Variables.ZipCd5								= Variables.LoanAppProjZipCd>
		<cfif IsDefined("Variables.LoanAppProjZip4Cd") AND (Len(Variables.LoanAppProjZip4Cd) IS 4) AND IsNumeric(Variables.LoanAppProjZip4Cd)>
			<cfset Variables.ZipCd4							= Variables.LoanAppProjZip4Cd>
		</cfif>
	</cfif>
	<cfif Len(Variables.ZipCd5) gt 0>
		<cfset Variables.Identifier		= "14">
		<cfif Len(Variables.ZipCd4) gt 0>
			<cfset Variables.Identifier	= "12">
		</cfif>
			<cfset Variables.cfprname							= "getRuralUrbanInd">
			<cfset Variables.LogAct								= "get rural urban indicator">
			<cfinclude template="#spcn('ZipCdSelTSP', 'sbaref')#">
				<cfif Variables.TxnErr>
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
				<cfelseif getRuralUrbanInd.RecordCount gt 0>
					<cfif getRuralUrbanInd.Urind NEQ "">
						<cfset Variables.LoanAppRuralUrbanInd			= getRuralUrbanInd.Urind>
					<cfelse>
						<cfset Variables.LoanAppRuralUrbanInd			= "U">
					</cfif>
				<cfelse>
					<cfset Variables.LoanAppRuralUrbanInd				= "U">
				</cfif>
	</cfif>
	
	<!--- Calling Hubzone lookup to set location and zone variables --->
	<cfset Variables.street									= Variables.LoanAppProjStr1Nm>
	<cfset Variables.city									= Variables.LoanAppProjCtyNm>
	<cfset Variables.state									= Variables.LoanAppProjStCd>
	<cfset Variables.zip									= Variables.LoanAppProjZipCd>
	<cfset Variables.LoanAppProjZip4CdTmp					= Variables.LoanAppProjZip4Cd>
	<cfset Variables.LoanAppProjZip4Cd						= "">
	<cfinclude template="#Variables.SysFuncsURL#/get_HubzoneFromAddress.cfm">
	<cfset Variables.LoanAppProjGeoCd						= Variables.GEOCD>
	<cfset Variables.LoanAppHubZoneInd						= Variables.HUBZONEIND>							<!---	HUB zone	--->
	<cfset Variables.LoanAppOppZoneInd 						= Variables.OppZoneInd>		
	<cfset Variables.LoanAppCBRSInd 						= Variables.CBRSInd>
	<cfset Variables.LoanAppProjLat							= Variables.censusLat>
	<cfset Variables.LoanAppProjLong						= Variables.censusLon>
	<cfif isDefined("Variables.ESRILoanAppProjZip4Cd") AND Len(Variables.ESRILoanAppProjZip4Cd)>
		<cfset Variables.LoanAppProjZip4Cd					= Variables.ESRILoanAppProjZip4Cd>  
	<cfelse>
		<cfset Variables.LoanAppProjZip4Cd					= Variables.LoanAppProjZip4CdTmp>
	</cfif>
	<cfset XmlPrTrace	("Variables.ESRILoanAppProjZip4Cd: #Variables.ESRILoanAppProjZip4Cd#")>
	<cfset Variables.LogAct									= "save application information">
	<cfinclude template="#spcn('LoanAppInfoInsCSP')#">		<!--- Has Variables.LoanAppNmb as an OUTPUT parameter. --->

<!--- CAOPS-10718 - CalcDebentureCSP is moved from val_LoanAppTbl.cfm ------>
	<!--- Forced values: --->
	<cfif ( Not IsDefined("Variables.LoanAppRqstMatMoQty") ) or ( Variables.LoanAppRqstMatMoQty eq "" )>
		<cfset XmlPrSetVal	("LoanAppRqstMatMoQty", 0) />
	</cfif>
	<cfif	(Variables.AppVals.PrgmCd							is "E")
		and	(Len(Variables.LoanAppRqstMatMoQty)					gt 0)
		and	(ListFind(ValidCodesDbentrMatMos, Variables.LoanAppRqstMatMoQty) gt 0)
		and	(Len(Variables.LoanAppCDCNetDbentrAmt)				gt 0)
		and	(Len(Variables.LoanAppCDCClsCostAmt)				gt 0)
		and	(Len(Variables.LoanAppCDCSeprtPrcsFeeInd)			gt 0)><!--- But not LoanAppCDCPrcsFeeAmt (IN OUT). --->
		<cfset Variables.FundDt_Before_CalcDebenture			= ""><!--- Namespaced save/restore. --->
		<cfset Variables.DisbDt_Before_CalcDebenture			= ""><!--- Namespaced save/restore. --->
		<cfif Variables.OracleSchemaName						is "loan">
			<!---
			Per MZ, load LoanGntyTbl values in Servicing. Both will be available, for sure, because of augmentation.
			(Both are in LoanGntySelTSP Identifier 38, so we can trust that their Variables.names exist.) If future XML
			versions allow LoanAppFirstDisbDt to be overridden by XML (in "app" not the output-only "findata", that's okay too.
			We would simply use the new value in that case. Also, LoanAppFirstDisbDt is allowed to be null. In that case,
			use today's date (not null), also per MZ:
			--->
			<cfset Variables.FundDt_Before_CalcDebenture		= Variables.LoanAppFundDt ><!--- Namespaced save/restore. --->
			<cfset Variables.DisbDt_Before_CalcDebenture		= Variables.LoanAppFirstDisbDt><!--- Namespaced save/restore. --->
			<!---  Variables.LoanAppFundDt already loaded by augmentation. --->
			<cfif NOT IsDate(Variables.LoanAppFundDt)><!--- Should never happen, because it came from the database. --->
				<cfset Variables.LoanAppFundDt					= Now()><!--- But prevent crash in CalcDebentureCSP anyway. --->
			</cfif>
			<!---  Variables.LoanAppFirstDisbDt already loaded by augmentation. --->
			<cfif NOT IsDate(Variables.LoanAppFirstDisbDt)><!--- IsDate checks for nullstring, so this might actually happen. --->
				<cfset Variables.LoanAppFirstDisbDt				= Now()>
			</cfif>
		<cfelse>
			<!--- Per MZ, always use today's date (not null) in Origination. Both will be cleared after CalcDebentureCSP: --->
			<cfset Variables.LoanAppFundDt						= Now()>
			<cfset Variables.LoanAppFirstDisbDt					= Now()>
		</cfif>
		<cfif isDefined("Variables.BESM_FoundDEBT")> <!--- Existence implies that DEBT was added --->
			<cfset XmlPrSetVal	("LoanAppCDCPrcsFeeAmt",		"")><!--- Null out if DEBT --->
		</cfif>
		<cfset Variables.LoanAppCDCAdminCostAmt					= ""><!--- Initialize output parameter --->
		<cfset Variables.LoanAppBalToBorrAmt					= ""><!--- Initialize output parameter --->
		<cfset Variables.LoanAppCDCFundFeeAmt					= ""><!--- Initialize output parameter --->
		<cfset Variables.LoanAppCDCGntyAmt						= ""><!--- Initialize output parameter --->
		<cfset Variables.LoanAppCDCGrossDbentrAmt				= ""><!--- Initialize output parameter --->
		<cfset Variables.LoanAppCDCSubTotAmt					= ""><!--- Initialize output parameter --->
		<cfset Variables.LoanAppCDCUndrwtrFeeAmt				= ""><!--- Initialize output parameter --->
		<cfinclude template="#spcn('CalcDebentureCSP', 'loanapp')#"><!--- For both loanapp and loan!!!! --->
		<cfif NOT Variables.TxnErr>
			<cfset XmlPrSetVal	("LoanAppBalToBorrAmt",			Variables.LoanAppBalToBorrAmt		)>
			<cfset XmlPrSetVal	("LoanAppCDCAdminCostAmt",		Variables.LoanAppCDCAdminCostAmt	)>
			<cfset XmlPrSetVal	("LoanAppCDCFundFeeAmt",		Variables.LoanAppCDCFundFeeAmt		)>
			<cfset XmlPrSetVal	("LoanAppCDCGntyAmt",			Variables.LoanAppCDCGntyAmt			)>
			<cfset XmlPrSetVal	("LoanAppCDCGrossDbentrAmt",	Variables.LoanAppCDCGrossDbentrAmt	)>
			<cfset XmlPrSetVal	("LoanAppCDCPrcsFeeAmt",		Variables.LoanAppCDCPrcsFeeAmt		)><!--- (IN OUT) --->
			<cfset XmlPrSetVal	("LoanAppCDCSubTotAmt",			Variables.LoanAppCDCSubTotAmt		)>
			<cfset XmlPrSetVal	("LoanAppCDCUndrwtrFeeAmt",		Variables.LoanAppCDCUndrwtrFeeAmt	)>
		</cfif>
		<cfset Variables.LoanAppFundDt							= Variables.FundDt_Before_CalcDebenture><!--- Namespaced save/restore. --->
		<cfset Variables.LoanAppFirstDisbDt						= Variables.DisbDt_Before_CalcDebenture><!--- Namespaced save/restore. --->
	</cfif>

	<!--- After CalcDebentureCSP call, call to LoanAppUpdTSP to update Debenture values --->
	<cfif ListFind("Originate3", Variables.Inputs.MethodNamePhysical)>
		<cfset Variables.LogAct					  	= "Update Debenture Calc Result">
		<cfset Variables.Identifier					= "0">
		<cfinclude template="#spcn('LoanAppUpdTSP', 'loanapp')#">
		<cfif Variables.TxnErr>
			<cfset XmlPrErrMsgIfTxnErr("Error trying to save Debenture Calc Result to the database.")>
			<cfset Variables.SaveMe 					        = "No">
		</cfif>
	</cfif><!--- /Update CalcDebentureCSP --->
	<!----/CAOPS-10718 -------------------------------------------------------->

	<cfset Variables.Identifier								= "0">
	<cfset Variables.LogAct									= "save repayment information">
	<cfinclude template="#spcn('LoanPymntInsTSP')#"><!--- No CreatUserId or LastUpdtUserId! --->
	<cfif Variables.TxnErr>
		<cfif	(Variables.RetStat							is not 0)
			or	(Variables.RetTxt							is not "")><!--- Output Parms of LoanAppInfoInsCSP and possibly others. --->
			<!---Not a database error.--->
			<cfset XmlPrErrMsg	(Variables.RetTxt)>
		</cfif>
		<cfset Variables.SaveMe								= "No">
	<cfelse>
		<cfset Variables.AppResults.LoanAppNm				= Variables.LoanAppNm>
		<cfset Variables.AppResults.LoanAppNmb				= Variables.LoanAppNmb>
		<cfset Variables.AppResults.LoanAppRqstAmt			= Variables.LoanAppRqstAmt>
		<cfset Variables.AppResults.LoanAppSBARcmndAmt		= Variables.LoanAppSBARcmndAmt><!--- Set above. --->
		<cfset Variables.AppResults.LoanAppStatCd			= Variables.StatCd>
		<cfset Variables.AppResults.PrcsMthdCd				= Variables.PrcsMthdCd>
		<cfset Variables.AppVals.LoanAppNmb					= Variables.LoanAppNmb>
		<cfset Variables.AppVals.LoanAppRcnsdrtnInd			= Variables.LoanAppRcnsdrtnInd>
		<cfset Variables.AppVals.LoanAppRqstAmt				= Variables.LoanAppRqstAmt>
		<cfset Variables.CurrAppID							= Variables.LoanAppNmb>
		<cfset XmlPrTrace	("app")>
	</cfif>
	<!---Updating Receive Date for Compliance review--->
		<cfif Variables.RecvDateSet> 
			<cfif Variables.SaveMe>
				<cfset Variables.LogAct						= "Update Compliance Response Dates">
				<cfset Variables.Identifier					= "5">
        		<cfset Variables.LoanAppRecvDt				= Variables.DateTimeNow>
				<cfset Variables.LoanAppCreatUserId			= Variables.Inputs.CLSUsername>
				<cfset Variables.LogAct						= "set the received date for 504 loans">
				<cfinclude template="#spcn('LoanAppUpdTSP', 'loanapp')#">
					<cfif Variables.TxnErr>
						<cfset XmlPrErrMsg	("ERROR. When trying to #Variables.LogAct#.")>
						<cfset XmlPrTrace	(Variables.ErrMsg)>
					</cfif>
			</cfif>
		</cfif>
	<!---
	The following code really belongs in LoanAppInfoInsCSP, not the LoanAppRecvDt = p_LoanAppRecvDt that's there now.
	It's a copy of what's in act_step6route, adapted to the act_LoanAppTbl context. Keep this code like act_step6route
	until LoanAppInfoInsCSP is upgraded to intelligently call LoanAppRecvUpdCSP based on p_StatCd:
	--->
	<cfif	(NOT Variables.TxnErr)
		and	(NOT Variables.Inputs.LeaveInIPStatus)
		and	(ListFindNoCase("AP,R1,R2,R3", Variables.StatCd) gt 0)>
		<!---
		LoanAppRecvDt was forced to be null just before calling LoanAppInfoInsCSP, so we KNOW it's null now. But
		LoanAppInfoInsCSP doesn't have a RetVal we can test. So it's safer to use LoanAppUpdTSP Identifier 24,
		rather than calling LoanAppRecvUpdCSP ourselves, directly.
		--->
		<cfset Variables.Identifier							= "24">
		<cfset Variables.LoanAppNmb							= Variables.AppVals.LoanAppNmb>
		<cfset Variables.LoanAppRecvDt						= Variables.DateTimeNow>
		<cfset Variables.LoanAppCreatUserId					= Variables.Inputs.CLSUsername>
		<cfset Variables.LogAct								= "set the received date">
		<cfset Variables.RetVal								= ""><!--- Output parameter, indicates RecvDt actually set. --->
		<cfinclude template="#spcn('LoanAppUpdTSP')#">
		<cfset XmlPrErrMsgIfTxnErr	("#Variables.Inputs.SubmissionContext# error when trying to #Variables.LogAct#.")>
		<cfif Variables.RetVal is 1>
			<cfset Variables.AppResults.LoanAppRecvDt		= Variables.LoanAppRecvDt>
			<cfset XmlPrTrace	("recv")>
		</cfif>
	</cfif>

	<!--- act_LqdCrFields does centralized permissions checking, so base cfinclude on seeing tag in XML: --->

	<cfif XmlPrAnyColInXML("LqdCrTotScr")>
		<cfinclude template="act_LqdCrFields.cfm">
	</cfif>

	<!--- If an older XML version has EconDevObjctCd, let act_LoanEconDevObjctChldTbl handle it. --->

	<cfif XmlPrAnyColInXMLWithValue("EconDevObjctCd")><!--- "WithValue" because no need to do insert if given with nullstring. --->
		<cfinclude template="act_LoanEconDevObjctChldTbl.cfm">
	</cfif>

	<!--- Save inferred eligibility codes (only for versions for which we provide this convenience): --->

	<cfif	Variables.SaveMe
		and	(	Variables.InferEligsFromEvalInd
			or (Variables.PrcsMthdCd						is "SMP")
			)>
		<cfif (Variables.LoanAppEligEvalInd is "Y")			or (Variables.PrcsMthdCd EQ "SMP")>
			<cfset Variables.LoanEligInd					= "Y">
		<cfelse>
			<cfset Variables.LoanEligInd					= "N">
		</cfif>
		<cfset Variables.LogAct								= "save application eligibility information">
		<cfset Variables.CreatUserId						= Variables.Inputs.CLSUsername>
		<cfset Variables.Identifier							= "0">
		<cfinclude template="#spcn('LoanAppEligIndInsCSP')#">
		<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
	</cfif>

</cfif><!--- See NOTES in comment header, above. --->
 <!----CAL: CARESACT 600/601 good place to confirm availablity of loan no --->
<cfif Variables.OracleSchemaName is "loan">
		<cfset Variables.Identifier							= 11><!--- Clears **ALL** errs, F and W, for LoanAppNmb. --->
		
		<cfset Variables.LogAct								= "purge ignored validation errors">
		<cfset Variables.cfprname							= "Ignored">
		<cfinclude template="#spcn('LoanGntyValidErrDelTSP','loan')#">
        <cfset Variables.clearedAllValErrWarnings				= "Yes">
        <cfset XmlPrTrace	("cleared all errors in loan ser error tbl","debug")>
        <cfif Variables.TxnErr>
			<cfset Variables.clearedAllValErrWarnings				= "No">
		</cfif>

        	<cfif IsArray(Variables.ArrayXmlPrDbValMsg) AND Arraylen(Variables.ArrayXmlPrDbValMsg) GE 1>
            <!--- insert validation errors into error table as warnings ---->
            	<cfset Variables.Identifier							=0>
			
                <cfset Variables.LogAct								= "insert validation errors in error tbl">
                <cfset Variables.cfprname							= "Ignored">
                <cfset VAriables.ErrTypInd							=	'W'>
                <cfset VAriables.ErrTypCd 							=	  2>
                    <cfloop array='#Variables.ArrayXmlPrDbValMsg#'item="i" index="x">
                        <cfif x GT 1>
                        		<cfset a=i.split("-")>
                       		<cfset Variables.ErrCd							= a[1]>
                            <cfset VAriables.LoanGntyValidErrTxt			= a[2]>
                       	
                            <cfinclude template="#spcn('LOANGNTYVALIDERRINSTSP','loan')#">
                            	<cfset XmlPrTrace	("insert into LOANGNTYVALIDERRINSTSP success","Debug")>
                             <cfif Variables.TxnErr>
                             	<cfset XmlPrTrace	("insert into LOANGNTYVALIDERRINSTSP failed","Debug")>
                             </cfif>
                        </cfif>  
                    </cfloop>
        	</cfif>


<cfelse>
		<cfset Variables.Identifier							= 11><!--- Clears **ALL** errs, F and W, for LoanAppNmb. --->
		<cfset Variables.LoanAppNmb 						= Variables.AppResults.LoanAppNmb>
		<cfset Variables.LogAct								= "purge ignored validation errors">
		<cfset Variables.cfprname							= "Ignored">
		<cfinclude template="#spcn('LoanErrDelTSP','loanapp')#">
        <cfset Variables.clearedAllValErrWarnings				= "Yes">
        <cfset XmlPrTrace	("Cleared **ALL** errs, F and W, for LoanAppNmb","Debug")>
        <cfif Variables.TxnErr>
			<cfset Variables.clearedAllValErrWarnings				= "No">
		</cfif>
        <cfset XmlPrTrace	("at 960  == #IsArray(Variables.ArrayXmlPrDbValMsg)#===#Arraylen(Variables.ArrayXmlPrDbValMsg)#","Debug")>
        	<cfif IsArray(Variables.ArrayXmlPrDbValMsg) AND Arraylen(Variables.ArrayXmlPrDbValMsg) GE 1>
            <!--- insert validation errors into error table as warnings ---->
            	<cfset Variables.Identifier							= 0>
			
                <cfset Variables.LogAct								= "insert validation errors in error tbl">
                <cfset Variables.cfprname							= "Ignored">
                <cfset VAriables.ErrTypInd							=	'W'>
                    <cfloop array='#Variables.ArrayXmlPrDbValMsg#'item="i" index="x">
                        <cfif x GT 1>
                        	<cfset a=i.split("-")>
                       		<cfset Variables.ErrCd			= a[1]>
                            <cfset VAriables.ErrTxt			= a[2]>
                            <cfinclude template="#spcn('LoanErrInsTSP','loanapp')#">
                            	<cfset XmlPrTrace	("insert into LoanErrInsTSP success","Debug ")>
                             <cfif Variables.TxnErr>
                             	<cfset XmlPrTrace	("insert into LoanErrInsTSP failed","Debug")>
                             </cfif>
                        </cfif>  
                    </cfloop>
        	</cfif>
</cfif>

<!--- OrigPrecheck: Set precheck flag and status --->
<cfif ListFind("OrigPrecheck,OrigPrecheckFileUpload,OrigPrecheckRestart", Variables.Inputs.MethodNamePhysical)>
  <cfset Variables.LogAct					  = "Update Status">
  <cfset Variables.Identifier				= "37">
  <cfset Variables.StatCd						= "R0">
  <cfset Variables.LoanAppNmb				= Variables.AppResults.LoanAppNmb>
  <cfset Variables.LogAct						= "Update Status of the loan">
  <cfinclude template="#spcn('LoanAppUpdTSP', 'loanapp')#">
  <cfif Variables.TxnErr>
    <cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error trying to save to the database.")>
    <cfset Variables.AppResults.LoanAppStatCd	= "">
    <cfset Variables.SaveMe 					        = "No">
  <cfelse>
    <cfset XmlPrTrace	("precheck: " & LCase(Variables.StatCd))>
    <cfset Variables.AppResults.LoanAppStatCd	= Variables.StatCd>
  </cfif>
</cfif><!--- /OrigPrecheck --->

 <!--- CADEV-3850: Check for IsLXLoan (New Applications/Existing Loans in Servicing) --->
 <cfif Variables.SaveMe>
  <!--- "IsLXLoan" initialized in bld_GlobalConfigParams.cfm --->
  <cfset Variables.LoanAppNmb		= Variables.AppVals.LoanAppNmb>
  <cfset Variables.Identifier		= "21">
  <cfset Variables.cfprname			= "chkSrc">
  <cfset Variables.LogAct				= "check loan source">
  <cfinclude template="#spcn('LoanAppSelTSP', 'loanapp')#">
  <cfif Variables.TxnErr>
    <cfset XmlPrErrMsg(Variables.ErrMsg)>
  </cfif>
  <cfif isDefined("chkSrc.recordcount")
    and chkSrc.recordcount
    and (isDefined("chkSrc.LoanAppSourcTypCd") and ListFindNoCase("4,5", chkSrc.LoanAppSourcTypCd))> <!--- 4=LX-Web; 5=LX-API --->
    <cfset Variables.IsLXLoan = "Yes">
    <cfset XmlPrTrace("LX-#chkSrc.LoanAppSourcTypCd#")>
  </cfif>
 </cfif>
 <!--- /CADEV-3850 --->


<!--- SBA_ETran versions less than 3.7: --->

<cfif Variables.ETranVersionHasOldInterest><!--- Set in act_parse_RequestData. Means version was less than 3.7. --->
	<cfset Variables.InsertImplicitIntDtlRowFromApp			= "No">
	<cfif	(Variables.OracleSchemaName						is "loan")
		or	Variables.UpdatingAnExistingApp><!--- Insert an IntDtl row only if a value given: --->
		<cfif  XmlPrAnyColInXML("IMRtTypCd,LoanAppAdjPrdCd,LoanAppBaseRt,LoanAppFixVarInd,LoanAppInitlIntPct,LoanAppInitlSprdOvrPrimePct")>
			<cfset Variables.InsertImplicitIntDtlRowFromApp	= "Yes">
		</cfif>
	<cfelse><!--- Origination (save always): --->
		<cfset Variables.InsertImplicitIntDtlRowFromApp		= "Yes">
	</cfif>
	<cfif Variables.InsertImplicitIntDtlRowFromApp>
		<cfset Variables.CreatUserId						= Variables.Inputs.CLSUsername>
		<cfset Variables.Identifier							= "0">
		<!---  Variables.LoanAppNmb							already set, above. --->
		<cfset Variables.LoanIntDtlSeqNmb					= "1">
		<!---  Variables.IMRtTypCd							set in act_CurrTblRow's bld_VariablesScopeFromCurrTblRow. --->
		<cfset Variables.LoanIntAdjPrdCd					= Variables.LoanAppAdjPrdCd>
		<cfset Variables.LoanIntAdjPrdMoNmb					= "">
		<cfset Variables.LoanIntBaseRt						= Variables.LoanAppBaseRt>
		<cfset Variables.LoanIntFixVarInd					= Variables.LoanAppFixVarInd>
		<cfset Variables.LoanIntLoanPartMoNmb				= "">
		<cfset Variables.LoanIntLoanPartPct					= "">
		<cfset Variables.LoanIntRt							= Variables.LoanAppInitlIntPct>
		<cfset Variables.LoanIntPblshdSrcCd					= "">
		<cfset Variables.LoanIntPblshdSrcNm					= "">
		<cfset Variables.LoanIntSprdOvrPct					= Variables.LoanAppInitlSprdOvrPrimePct>
		<cfset Variables.LogAct								= "save interest changes">
		<cfinclude template="#spcn('LoanIntDtlInsTSP')#"><!--- Not a mistake. Same stored procedure name in both schemas. --->
	</cfif>
</cfif>

