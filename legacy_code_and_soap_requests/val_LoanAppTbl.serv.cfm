<!---
AUTHOR:				Steve Seaquist, Trusted Mission Solutions, Inc, for the US Small Business Administration. 
DATE:				01/31/2017. 
DESCRIPTION:		Does uniquely Servicing stuff for val_LoanAppTbl. Shared stuff belongs in val_LoanAppTbl. 
					Named it val_LoanAppTbl.serv (rather than val_LoanGntyTbl), so that they would appear next to 
					each other, be more easily opened together, etc, much like act_step4validate.serv. 
NOTES:

	When UseNewAugmentationForServicing is true, we don't go through bld_ETranArray_augment_servicing, so we don't 
	build ValGroups there. We do something better here (build AppFlgs.Val variables). So anyway, all of the following 
	is done only if we're in Servicing (OracleSchemaName is "loan") and works just as well with old augmentation. 

	Note that injctn, procd and spcpurps can set AppFlgs.ValAppl too. But at the time val_LoanAppTbl includes this 
	file, all it cares about for validation groups is whether or not to validate fields IN LOANGNTYTBL. (So what if 
	injctn rows were given??? The user still doesn't want to read error messages about stuff they didn't enter into 
	LoanGntyTbl, right?) We just let the other table types also set AppFlgs.ValAppl (or AppFlgs.ValInt) in their own 
	sweet time. No hurry. From val_LoanAppTbl's point of view, AppFlgs.ValAppl is more what it needs to know now. 

INPUT:				Variables scope:	CurrTblRow, actual column names, ErrMsg, AppFlgs.Val___ (all "No"). 
OUTPUT:				Variables scope:	CurrTblRow, actual column names, ErrMsg, AppFlgs.Val___ (some "Yes"). 
REVISION HISTORY:	04/08/2026, JS:		CADEV-3852/3851: ETRAN-Serv: Support expansion of ITL program in ETRAN Servicing API
										Added LoanAppITLQualCat, TypOfOwnrshpChng in Variables.ColumnsAllowed
					11/16/2023, FM:	    CADEV-2860: Updated the text 'ERROR' from display msg when trying to reinstate a fully canceled loan that's in the LoanServe FundQueue.
                    10/30/2023, FM:	    CADEV-2860: Removed the text 'ERROR' from display msg when trying to reinstate a fully canceled loan that's in the LoanServe FundQueue. 
                    10/24/2023, FM:	    CADEV-2860: Added SP and condition to display msg when trying to reinstate a fully canceled loan that's in the LoanServe FundQueue. 
                    08/17/2022, SRS:	CLSCON-121: Added LoanGnty1201ElctrncStmtInd to ColumnsAllowed for DCI loans.
					04/26/2022, NS> 	CAOPS-1286 Added XmlPrTrace for debugging cancel issue
					04/04/2022, NS:     CAOPS-1120 Changed "is not" to CompareNoCase(), did not work as expected in CF2021.
					02/03/2021, NS:     SODSTORY-447   Added support for LoanGntyPayrollChngInd
					01/27/2021, NS:     (SODSTORY-423) Added validation to prevent cancellation if loan has a forgiveness record in DB.
					10/28/2020, NS:     SODSTORY-64/CAFSOPER-3687 Added error messages when user cancells/terminates cancelled loan
					08/19/2020, SMJ:	(CARESACT-625) Added support for forgiveness method
					06/09/2020, SMJ:	(CARESACT-520) Disallowed non SBA users from reinstating loans.
					05/20/2020, SMJ:	(CARESACT-298) Allowed apps in Research Status ("1.9") to be cancelled.
					04/07/2020, KP:		(CARESACT-66) Added Average Monthly Payroll field (LOANAPPMONTHPAYROLL) for PPP loans.
					03/28/2020, SMJ:	CAFSOPER-3547: Added DCI to list of Disaster Direct Processing Methods.
					07/15/2019, CAL:	OPSMDEV-2204 support for  correspondence language. added getLoanGnty.LoanGntyCorrespLangCD
					07/12/2018, SL:		OPSMDEV-1871: Added ACHBnkNm and ACHDepositorNm to allowed columns for borrower.
					01/22/2018, PD:		OPSMDEV:1644, Added LoanAppAmortMoIntQty and LoanAppRevlMoIntQty to allow Amortizing term and Revolving term for  SBX loans in both origination and servicing.
					01/09/2018, VRVK:	OPSMDEV 1571: Added LoanBusEstDt in allowed columns of ColNmsThatSetValProj.
					12/13/2017,	KP:		OPSMDEV 1588: Added functionality for Voluntary termination and reinstate for Status code 2.
					12/02/2017, SL:		OPSMDEV-1598: Added LoanMailAddrsInvldInd to allowed columns.
					11/24/2017, VRVK:	OPSMDEV-1569, Added LoanBusEstDt in allowed columns.
					06/30/2017, SRS:	CAFSOPER-NNI: Since TblNmSubstrings is no longer used in act_predelete_servicing, 
										got rid of creating it here. (The problem is, if Loan has only action="locate", 
										this file isn't executed, and TblNmSubstrings won't get built, causing a crash.) 
					06/21/2017, SMJ:	OPSMDEV-1359: Fixed bug where SpcPurpCds wouldn't save because ListNewSpcPurps 
										wasn't updated. 
					06/15/2017, VRVK:	OPSMDEV-1359: Add support for export countries 
					05/12/2017, SRS:	CAFSOPER-798: Gave all non-SMP loans the ability to update LoanCollatInd, 
										including direct loans, which used to be prevented from that update. 
					05/01/2017, SRS:	OPSMDEV-1341: Added 5 names to ColNmsThatSetValAppl. 
					02/09/2017, SRS:	OPSMDEV-1341: Original implementation. Cannibalized only those parts of 
										bld_ETranArray_augment_servicing that still needed to exist after the much 
										easier "new augmentation" has done everything else for us. (In other words, 
										this was not a wholesale edit starting from a copy.)  
--->

<!--- Configuration Parameters: --->

<!---
Keep the values listed alphabetical for ease of visual lookup. Unlike old augmentation, that scanned columnsfromxml, 
and therefore needed lowercase names, the following element names are tested using XmlPrAnyColInXML, which is a case- 
insensitive way to test a whole list. Therefore, THESE lists can be in mixed case for ease of reading and maintenance. 
--->

<cfset Variables.ColNmsThatSetValAppl						= "ACHAcctNmb,"
															& "ACHAcctTypCd,"
															& "ACHBnkNm,"
															& "ACHDepositorNm,"
															& "ACHRtngNmb,"
															& "ACHTinNmb,"
															& "DisbDeadlnDt,"
															& "ForgvnesFreezeTypCd,"
															& "FreezeRsnCd,"
															& "FreezeTypCd,"
															& "IMRtTypCd,"
															& "Loan1201NotcInd,"
															& "LoanAppAdjPrdCd,"
															& "LoanAppAmortMoIntQty,"
															& "LoanAppBaseRt,"
															& "LoanAppCDCClsCostAmt,"
															& "LoanAppCDCFundFeeAmt,"
															& "LoanAppCDCGntyAmt,"
															& "LoanAppCDCNetDbentrAmt,"
															& "LoanAppCDCPrcsFeeAmt,"
															& "LoanAppCDCSeprtPrcsFeeInd,"
															& "LoanAppCDCUndrwtrFeeAmt,"
															& "LoanAppContribAmt,"
															& "LoanAppContribPct,"
															& "LoanAppDisasterCntrlNmb,"
															& "LoanAppFirstDisbDt,"
															& "LoanAppFixVarInd,"
															& "LoanAppInitlIntPct,"
															& "LoanAppInitlSprdOvrPrimePct,"
															& "LoanAppInjctnInd,"
															& "LoanAppIntDtlCd,"<!--- Also sets ValInt. --->
															& "LoanAppMatDt,"
															& "LoanAppMatExtDt,"
															& "LoanAppMoIntQty,"
															& "LoanAppNetEarnInd,"
															& "LoanAppNetExprtAmt,"
															& "LoanAppNm,"
															& "LoanAppOutPrgrmAreaOfOperInd,"
															& "LoanAppParntLoanNmb,"
															& "LoanAppPymtAmt,"
															& "LoanAppRevlMoIntQty,"
															& "LoanAppRqstMatMoQty,"
															& "LoanAppSBAGntyPct,"
															& "LoanAssocDisastrAppNmb,"
															& "LoanAssocDisastrLoanNmb,"
															& "LoanCofsEffDt,"
															& "LoanCollatInd,"
															& "LoanCurrAppvAmt,"
															& "LoanDisastrAppDcsn,"
															& "LoanDisastrAppFeeCharged,"
															& "LoanDisastrAppNmb,"
															& "LoanExprtCntryCd,"
															& "LoanGntyDfrdGrsAmt,"
															& "LoanGntyDfrdMnthsNmb,"
															& "LoanGntyDfrToDt,"
															& "LoanGntyMatStInd,"
															& "LoanGntyNoteDt,"
															& "LoanGntyPayrollChngInd,"
															& "LoanAppMonthPayroll,"
															& "LoanNextInstlmntDueDt,"
															& "LoanPymnInstlmntFreqCd,"
															& "LoanPymtRepayInstlTypCd,"
															& "LoanPymntSchdlFreq,"
															& "LoanPymtInstlmntTypCd,"
															& "LoanPymtTransCd,"
															& "LoanServGrpCd,"<!--- Also sets ValProj. --->
															& "LoanStatCmntCd,"
															& "LoanTotDefMoNmb,"
															& "LoanTotDefNmb,"
															& "LoanTotUndisbAmt,"
															& "LoanTransSeqNmb,"<!--- Not in XML. May be a derived value. --->
															& "SBICLicnsNmb"
															>

<cfset Variables.ColNmsThatSetValInt						= "LoanAppIntDtlCd"><!--- Also sets ValAppl. --->

<cfset Variables.ColNmsThatSetValNonFinOth					= "LoanGntycorrespLangCd,"
															& "LoanMailAddrsInvldInd,"
															& "LoanMailCntryCd,"
															& "LoanMailCtyNm,"
															& "LoanMailPostCd,"
															& "LoanMailStCd,"
															& "LoanMailStNm,"
															& "LoanMailStr1Nm,"
															& "LoanMailStr2Nm,"
															& "LoanMailZip4Cd,"
															& "LoanMailZipCd">

<cfset Variables.ColNmsThatSetValProj						= "EconDevObjctCd,"
															& "LoanAppCDCJobRat,"
															& "LoanAppCurrEmpQty,"
															& "LoanFinanclStmtDueDt,"
															& "LoanFinanclStmtFreqCd,"
															& "LoanFinanclStmtFreqDtlDesc,"
															& "LoanAppFrnchsCd,"
															& "LoanAppFrnchsInd,"
															& "LoanAppFrnchsNm,"
															& "LoanAppJobCreatQty,"
															& "LoanAppJobRqmtMetInd,"
															& "LoanAppJobRtnd,"
															& "LoanAppNewBusCd,"
															& "LoanAppProjCntyCd,"
															& "LoanAppProjCtyNm,"
															& "LoanAppProjStCd,"
															& "LoanAppProjStr1Nm,"
															& "LoanAppProjStr2Nm,"
															& "LoanAppProjStrNmb,"
															& "LoanAppProjStrSfxNm,"
															& "LoanAppProjZipCd,"
															& "LoanAppProjZip4Cd,"
															& "LoanAppPrtLoanNmb,"
															& "LoanAppRuralUrbanInd,"
															& "LoanAppServOfcCd,"
															& "LoanServGrpCd,"<!--- Also sets ValAppl. --->
															& "NAICSCd,"
															& "NAICSYrNmb,"
															& "LoanBusEstDt,"
															& "LoanAppITLQualCat">

<cfset Variables.ColNmsRestrictedToSBAUsers					= "">
<cfset Variables.ColNmsRestrictedToUndisbursed				= "">

<!--- Set AppFlgs.Val flags. Some may get "Yes" redundantly set in other val_ files too: --->

<cfset Variables.AppFlgs.ValAppl							= XmlPrAnyColInXML(Variables.ColNmsThatSetValAppl)>
<cfset XmlPrTrace("==Variables.AppFlgs.ValAppl: #Variables.AppFlgs.ValAppl#==")>
<cfset Variables.AppFlgs.ValInt								= XmlPrAnyColInXML(Variables.ColNmsThatSetValInt)>
<cfset Variables.AppFlgs.ValNonFinOth						= XmlPrAnyColInXML(Variables.ColNmsThatSetValNonFinOth)>
<cfset Variables.AppFlgs.ValProj							= XmlPrAnyColInXML(Variables.ColNmsThatSetValProj)>

<!---
If <SBALoan> had action="cancel", action="reinstate" or other SBALoan-level attributes, save it as a key of ETranStruct. 
CfxAppAttributes delimits apps/loans in an XML submission with ";". Within an app/loan, attributes are comma-delimited. 
Within an attribute, name and value are delimited by "=". See fStrAppAttrs in /elend/java/etran.java if you're curious. 
--->

<cfif IsDefined("Variables.CfxAppAttributes")>
	<cfset Variables.CfxAppAttributesLen					= ListLen(Variables.CfxAppAttributes, ";", true)>
<cfelse>
	<cfset Variables.CfxAppAttributesLen					= 0>
</cfif>
<cfset Variables.AttributesAllowed							= "action,number">
<cfif Variables.CfxAppAttributesLen ge Variables.ETranStructIdx><!--- If this ETranStruct has <SBALoan> attributes: --->
	<cfset Variables.AppAttributes							= ListGetAt(Variables.CfxAppAttributes, Variables.ETranStructIdx, ';', true)>
	<cfif Len(Variables.AppAttributes) gt 0>
		<cfloop index="Variables.AppAttribute" list="#Variables.AppAttributes#" delimiters=",">
			<cfif Find("=", Variables.AppAttribute) gt 0>
				<cfset Variables.AppAttributeName			= LCase(Trim(ListGetAt(Variables.AppAttribute, 1, "=", true)))>
				<cfset Variables.AppAttributeValue			= LCase(Trim(ListGetAt(Variables.AppAttribute, 2, "=", true)))>
				<cfif NOT IsDefined("IsAlphabetic")>
					<!--- Don't rely on path variables based on system here. --->
					<cfinclude template="/elend/udf/bld_IsAlphabetic.cfm">
				</cfif>
				<!---
				Note: IsAlphabetic has been modified to require length gt 0, like IsNumeric. The number attribute 
				isn't currently in use, but when it is, stop checking IsAlphabetic in the case of value! For now, 
				this throws away the number attribute, while still allowing it in the XML. 
				--->
				<cfif IsAlphabetic(Variables.AppAttributeName) and IsAlphabetic(Variables.AppAttributeValue)>
					<cfif ListFind(Variables.AttributesAllowed, Variables.AppAttributeName) gt 0>
						<cfset Variables.ETranStruct[Variables.AppAttributeName]
															= Variables.AppAttributeValue>
					<cfelse>
						<cfset XmlPrErrMsg	("Unknown SBALoan attribute '#Variables.AppAttributeName#'. "
											&"Cannot process SBALoan ###Variables.ETranStructIdx#.")>
					</cfif>
				</cfif>
			</cfif>
		</cfloop>
	</cfif>
	<cfif StructKeyExists(Variables.ETranStruct, "action")><!--- Presumably due to the cfloop just performed. --->
		<cfif Len(Variables.ETranStruct.action) is 0>
			<cfset Variables.ETranStruct["action"]			= "update">
		<cfelseif ListFind("cancel,reinstate,update,terminate", Variables.ETranStruct.action) is 0>
			<cfset XmlPrErrMsg	("If not given, SBALoan's action attribute is assumed to be 'update'. "
								&"But if given, it must be 'cancel', 'reinstate','terminate' or 'update'. "
								&"Value was '#Variables.ETranStruct.action#'. "
								&"Cannot process SBALoan ###Variables.ETranStructIdx#.")>
		</cfif>
	<cfelse>
		<cfset Variables.ETranStruct["action"]				= "update">
	</cfif>
<cfelse>
	<cfset Variables.ETranStruct["action"]					= "update">
</cfif>

<cfset Variables.ETranStruct["LoanGntyPreTblRowExists"]		= (Variables.AppStruct.LoanGntyTbl.CountPreTbl gt 0)>
<cfset Variables.ETranStruct["number"]						= Variables.LoanAppNmb><!--- Make it easy to look up in the update. --->
<cfset Variables.BusIds										= "">
<cfset Variables.PerIds										= "">

<cfif Variables.ETranVersionHasOldInterest<!--- Set in act_parse_RequestData. --->
	and	(Variables.AppStruct.LoanIntDtlTbl.RecordCount		gt 1)
	and	(Variables.ETranStruct.action						is "update")>
	<cfset XmlPrErrMsg	("Servicing request ###Variables.ETranStructIdx# (SBA App Number #Variables.LoanAppNmb#, Loan Number #Variables.LoanNmb#) "
						& "has more than one phase of interest. "
						& "(This could happen if the loan were edited in the web page interface for example.) "
						& "This change was submitted via XML version #Variables.CfxETranVersionOrig#, "
						& "which can be used only on loans with one phase of interest. "
						& "To update this loan, you must use XML version 3.7 or higher.")>
</cfif>

<!--- The following should have been set by bld_VariablesScopeFromCurrTblRow (but save in case needed): 
<cfset Variables.LoanPurchsdInd								= Variables.AppStruct.LoanGntyTbl.LoanPurchsdInd>
<cfset Variables.LoanStatCd									= Variables.AppStruct.LoanGntyTbl.LoanStatCd>
<cfset Variables.PrcsMthdCd									= Variables.AppStruct.LoanGntyTbl.PrcsMthdCd>
<cfset Variables.PrgmCd										= Variables.AppStruct.LoanGntyTbl.PrgmCd>
--->
<cfset Variables.AppVals.PrcsMthdCd							= Variables.AppStruct.LoanGntyTbl.PrcsMthdCd>
<cfset Variables.AppVals.ServCurrAppvAmtNew					= Variables.AppStruct.LoanGntyTbl.LoanCurrAppvAmt>
<cfset Variables.AppVals.ServCurrAppvAmtOld					= Variables.AppStruct.LoanGntyTbl.LoanCurrAppvAmt>
<cfset Variables.AppVals.ServCurrLoanStatCd					= Variables.AppStruct.LoanGntyTbl.LoanStatCd>
<cfset Variables.AppVals.ServCurrPrgmCd						= Variables.AppStruct.LoanGntyTbl.PrgmCd>

<cfset Variables.AppVals.PB_BusPerInd						= "">
<cfset Variables.AppVals.PB_TaxId							= "">
<cfset Variables.NumberOfPBsThisApp							= 0>
<cfloop query="Variables.AppStruct.LoanBorrTbl">
	<!--- Identifier 38 requires LoanBorrActvInactInd = 'A', so no need to check that too: --->
	<cfif Variables.AppStruct.LoanBorrTbl.LoanBusPrimBorrInd is "Y">
		<cfset Variables.AppVals.PB_BusPerInd				= Variables.AppStruct.LoanBorrTbl.BorrBusPerInd>
		<cfset Variables.AppVals.PB_TaxId					= Variables.AppStruct.LoanBorrTbl.TaxId>
		<cfset Variables.NumberOfPBsThisApp					= Variables.NumberOfPBsThisApp + 1>
		<!--- Do not cfbreak! Checking for multiple Primary Borrowers! --->
	</cfif>
</cfloop>
<cfif Variables.NumberOfPBsThisApp is not 1>
	<!--- Ignore whether borrower array exists. (Could be an attempt to fix the Primary Borrower problem.) --->
	<cfif		(	StructKeyExists	(Variables.ETranStruct, "ArrayTblAssoc")
				and	IsArray			(Variables.ETranStruct.ArrayTblAssoc)
				and (ArrayLen		(Variables.ETranStruct.ArrayTblAssoc) gt 0)
				)
		or		(	StructKeyExists	(Variables.ETranStruct, "ArrayTblGuar")
				and	IsArray			(Variables.ETranStruct.ArrayTblGuar)
				and (ArrayLen		(Variables.ETranStruct.ArrayTblGuar) gt 0)
				)
		or		(	StructKeyExists	(Variables.ETranStruct, "ArrayTblPrin")
				and	IsArray			(Variables.ETranStruct.ArrayTblPrin)
				and (ArrayLen		(Variables.ETranStruct.ArrayTblPrin) gt 0)
				)>
		<!--- Use XmlPrErrMsg to prevent updates from occurring that we cannot presave-validate: --->
		<cfif Variables.NumberOfPBsThisApp is 0>
			<cfset XmlPrErrMsg	("This loan doesn't have a primary borrower! "
								&"Cannot update this loan's associates, guarantors or principals until this problem is resolved. ")>
		<cfelse>
			<cfset XmlPrErrMsg	("More than one primary borrower found! "
								&"Cannot update this loan's associates, guarantors or principals until this problem is resolved. ")>
		</cfif>
	<cfelse>
		<!--- Use XmlPrWarnMsg to allow other updates. (Could be an attempt to fix the Primary Borrower problem.) --->
		<cfif Variables.NumberOfPBsThisApp is 0>
			<cfset XmlPrWarnMsg	("This loan doesn't have a primary borrower. ")>
		<cfelse>
			<cfset XmlPrWarnMsg	("More than one primary borrower found. ")>
		</cfif>
	</cfif>
</cfif>

<!--- Determine status/disbursement info: --->

<cfset Variables.AppVals.ServDisbDescription				= "undisb"><!--- Current state of disbursement on the database. --->
<cfset Variables.SumDisbAmt									= 0><!--- Temporary variable, used only here. --->
<cfloop query="Variables.AppStruct.LoanDisbTbl">
	<cfif IsNumeric(Variables.AppStruct.LoanDisbTbl.LoanDisbAmt)>
		<cfset Variables.SumDisbAmt							= Variables.AppStruct.LoanDisbTbl.LoanDisbAmt>
	</cfif>
</cfloop>
<cfif Variables.SumDisbAmt is 0><!--- Overridden by LoanStatCd 1.0. --->
	<cfset Variables.AppVals.ServDisbDescription			= "undisb">
<cfelse><!--- Overridden by LoanStatCd 2.0+. --->
	<cfset Variables.AppVals.ServDisbDescription			= "partial">
	<!---
	LoanStatCd doesn't distinguish partially disbursed from fully disbursed. Once there's a disbursement, it's disbursed 
	as far as sbaref.LoanStatCdTbl is concerned. But for some reason, val_LoanPrtCmntTbl disallows update if fully disbursed. 
	So **WE** need to distinguish fully disbursed from partial, even if LoanStatCd can't. If you need to group "partial" 
	and "fully", the easy way is to say this: (cfif Variables.AppVals.ServDisbDescription is not "undisb"). 
	--->
	<cfif Variables.SumDisbAmt ge Variables.AppVals.ServCurrAppvAmtOld>
		<cfset Variables.AppVals.ServDisbDescription		= "fully">
	</cfif>
</cfif>

<!--- But in actuality, "disbursed"-or-not is currently based on loan status, even if it's wrong: --->

<cfif		Variables.LoanStatCd is 1>
	<cfset Variables.AppVals.ServDisbDescription			= "undisb">
<cfelseif	Variables.LoanStatCd ge 2>
	<!---
	The previously calculated "fully" has to be unaffected by status-based disbursement criteria. We still need to distinguish 
	fully disbursed from partial, so that val_LoanPrtCmntTbl can disallow update in the case of fully. 
	--->
	<cfif Variables.AppVals.ServDisbDescription is not "fully">
		<cfset Variables.AppVals.ServDisbDescription		= "partial">
	</cfif>
</cfif>

<cfset Variables.PrcsMthdCdIsDirect							= (ListFind(Variables.PrcsMthdDirectSet, Variables.AppVals.PrcsMthdCd) gt 0)>
<cfset Variables.SBAServiced								= Variables.PrcsMthdCdIsDirect
															or (Right(Variables.LoanPurchsdInd, 1) is "S")>
<cfset Variables.AppFlgs.ServUpdAppvAmtAllowed				= (	Variables.SBAUser
															or	(Variables.AppVals.ServDisbDescription is "undisb")
															or	(Variables.ETranStruct.Action is "terminate")
															or	(Variables.ETranStruct.Action is "reinstate")
															or	(Variables.UndrwritngBy is "LNDR")
															)><!--- Used here and in procd. --->
<cfset Variables.AppFlgs.ServUpdAuthLtrAllowed				= (	Variables.SBAUser
															or	(Variables.AppVals.ServDisbDescription is "undisb")
															)><!--- Used here and in many other val files. --->
															
<cfif not Variables.SBAUser>
	<!--- ArrayLimitLocIdsServ is built in init subdirectory's act_login_roles. --->
	<cfif ArrayFind(Variables.ArrayLimitLocIdsServ, Variables.AppStruct.LoanGntyTbl.LocId) is 0>
		<cfset XmlPrErrMsg	("For servicing request #ETranStructIdx# of #ArrayLen(Variables.ETranArray)#, "
							& "you do not have enough rights to update the loan.")>
	</cfif>
</cfif>

<cfif ( Variables.ETranStruct.action is "terminate" ) and not ( Variables.CanWriteServicing )>
	<cfset XmlPrErrMsg	("For servicing request #ETranStructIdx# of #ArrayLen(Variables.ETranArray)#, "
							& "you do not have enough rights to update the loan.")>
</cfif>

<cfif ( Variables.ETranStruct.action is "reinstate" ) and not ( Variables.SBAUser and Variables.CanWriteServicing )>
	<cfset XmlPrErrMsg	("For servicing request #ETranStructIdx# of #ArrayLen(Variables.ETranArray)#, "
							& "you do not have enough rights to update the loan.")>
</cfif>


<cfloop query="allPrgmCd">
			<cfif allPrgmCd.PrcsMthdCd is Variables.PrcsMthdCd>
				<cfset Variables.PrgmCd						= allPrgmCd.PrgrmCd>
				<cfbreak><!--- Take the first value we see for this processing method. --->
			</cfif>
</cfloop>
<!--- When any other user other than 7A is trying to terminate the loan this shows up --->
<cfif ( Variables.ETranStruct.action is "terminate" ) and ( Variables.PrgmCd is not "A" )>
	<cfset XmlPrErrMsg	("For servicing request #ETranStructIdx# of #ArrayLen(Variables.ETranArray)#, "
							& "Voluntary termination is limited to 7A loans only.")>
</cfif>

<cfif (Variables.ETranStruct.action					is "cancel") 
	  and (Left(Variables.LoanStatCd, 2) is "1.") or (Left(Variables.LoanStatCd, 2) eq "2.")>
	<!--- we need to validate if loan can be cancelled prior to any updates --->
	<cfset Variables.TransInd					    = "1">
	<cfset Variables.VALIDATIONTYP     				= "S">
	<cfset Variables.cfpraIdx						= 0>
	<cfset Variables.cfpra							=
	[
	["Variables.GetErrs",							++cfpraIdx],
	["Variables.GetWarns",							++cfpraIdx]
	]>
	<cfset Variables.LogAct							= "validate if loan can be cancelled">
	<cfinclude template="#spcn('ValidateCnclLoanCsp')#">					
	<cfif GetErrs.recordcount>
		<cfset XmlPrErrMsg	("ERROR. #GetErrs.ErrTxt#")>
		<cfset XmlPrTrace	("presave ec: #GetErrs.ErrCd#")>
	</cfif>
	<cfset Variables.cfpra								= "">
</cfif>
<cfset XmlPrTrace	("act valu: #Variables.ETranStruct.action#")>
<cfset XmlPrTrace	("stat before valu: #Variables.LoanStatCd#")>
<cfset XmlPrTrace	('CompNoCs cond valu: #CompareNoCase(Left(trim(Variables.LoanStatCd), 2), "1.")#')>


<!--- Check to see if the #Variables.LoanAppNmb# is in Loan.LoanGntyPreTbl and ActnCd=FQ (the loanapp is in the FundQueue) 
      Recordcount = 1, if loan app nbr found
	  Recordcount = 0, if loan app nbr IS not found --->
 <cfset Variables.TempIdentifier							 = Variables.Identifier>
 <cfset Variables.Identifier							     = "0">
 <cfset Variables.cfprname							         = "GetReinstate">
 <cfset Variables.LogAct								     = "Check if loan app number in Loan.LoanGntyPreTbl">
 <cfinclude template="#spcn('LOANGNTYPREFQCOUNTCSP','loan')#"> 
 <cfif Variables.TxnErr>
	<cfset XmlPrErrMsg	("ERROR. Data not retrieved.")>
 </cfif>
<cfset Variables.Identifier							         = Variables.TempIdentifier>
 

<cfif		(Variables.ETranStruct.action					is "cancel")
	and	 CompareNoCase(Left(trim(Variables.LoanStatCd), 2), "1.") neq 0><!--- Only allow status 1.X loans to be cancelled. Previos expression with "is not" did not work in CF2021, changed to CompareNoCase() --->
		<cfif Variables.LoanStatCd eq "4.0">		
			<cfset XmlPrErrMsg	("ERROR. Loan is already cancelled.")>
		<cfelseif Variables.LoanStatCd eq "10.0">				
				<cfset XmlPrErrMsg	("ERROR. Cannot cancel a terminated loan.")>
		<cfelse>
			<cfset XmlPrErrMsg	("ERROR. Cannot cancel a disbursed loan.")>
		</cfif>
<cfelseif		(Variables.ETranStruct.action					is "terminate")
	and		(Variables.LoanStatCd							is not "2.0")>
	<cfset XmlPrErrMsg	("ERROR. Cannot terminate a non-disbursed loan.")>
<cfelseif	(Variables.ETranStruct.action					is "reinstate")
	and		(
				(Variables.LoanStatCd							is not "4.0")
			and	(Variables.LoanStatCd							is not "10.0")
			)>
	<cfset XmlPrErrMsg	("ERROR. Cannot reinstate a loan that hasn't been cancelled.")>
<cfelseif (Variables.ETranStruct.action	is "reinstate") 
	and	  (GetReinstate.Recordcount eq 1)><!--- The "Cancelled loan" (loan app number) is in Loan.LoanGntyPreTbl and ActnCd=FQ (the loan app number is in the FundQueue), display error msg  --->
	 <cfset XmlPrErrMsg	("Reinstatement has been accepted, stored and added to the queue, but has not been completed. Awaiting allocation of funds.")>
</cfif>

<cfset Variables.ETranStruct["ListOldSpcPurps"]				= ValueList(Variables.AppStruct.LoanSpcPurpsTbl.SpcPurpsLoanCd)><!--- never altered --->
<cfset Variables.ETranStruct["ListNewSpcPurps"]				= ""><!--- will be altered --->

<!---
WritingGntyPre means that <Loan> XML set AppFlgs.ValAppl, or that ETranStruct.action is "cancel" or "reinstate" 
(which changes LoanStatCd), or there are disbursements (which bumps outstanding balance and may change status). 
So basically, it means "something changed that must be written to LoanGntyPreTbl with ActnCd FQ or DS": 
--->

<cfset Variables.AppFlgs.WritingGntyPre						= (	Variables.AppFlgs.ValAppl
															or	(ListFindNoCase("cancel,reinstate,terminate", Variables.ETranStruct.action) gt 0)
															or	StructKeyExists(Variables.ETranStruct, "ArrayTblDisb")
															or	StructKeyExists(Variables.ETranStruct, "ArrayTblDisbPmt")
															)>
<cfset XmlPrTrace("==Variables.AppFlgs.WritingGntyPre: #Variables.AppFlgs.WritingGntyPre#==")>
<!---
WritingPreProcd means that <Loan> XML set AppFlgs.ValAppl and we are NOT doing disbursements which would set 
ActnCd to DS. So basically, it means "something changed that must be written to LoanGntyPreTbl with ActnCd FQ": 
--->

<cfset Variables.AppFlgs.WritingPreProcd					= (	Variables.AppFlgs.ValAppl
															and	(ListFindNoCase("cancel,reinstate,terminate", Variables.ETranStruct.action) is 0)
															and	(not StructKeyExists(Variables.ETranStruct, "ArrayTblDisb"))
															and	(not StructKeyExists(Variables.ETranStruct, "ArrayTblDisbPmt"))
															)>

<!--- ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed --->
<!--- ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed --->
<!--- ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed ***** ColumnsAllowed --->

<cfset Variables.ColumnsAllowed								= "LoanAppNmb,LoanNmb"><!--- Always allowed. --->
<!--- Per SMM, disallow other updates if cancelling or reinstating a loan: --->
<cfif	(ListFindNoCase("cancel,reinstate,terminate", Variables.ETranStruct.action) is 0)
	and	(Variables.CurrTblRow.action is not "locate")><!--- When locating, updates are also not allowed. --->
	<cfset Variables.ColumnsAllowed							&= ",LoanAppNm"
															&  ",LoanAppProjCntyCd"
															&  ",LoanAppProjCtyNm"
															&  ",LoanAppProjStCd"
															&  ",LoanAppProjStrNmb"
															&  ",LoanAppProjStr1Nm"
															&  ",LoanAppProjStrSfxNm"
															&  ",LoanAppProjStr2Nm"
															&  ",LoanAppProjZip4Cd"
															&  ",LoanAppProjZipCd"
															&  ",LoanAppRuralUrbanInd"
															&  ",LoanBusEstDt"
															&  ",LoanGntycorrespLangCd"
															&  ",LoanMailAddrsInvldInd"
															&  ",LoanMailCntryCd"
															&  ",LoanMailCtyNm"
															&  ",LoanMailPostCd"
															&  ",LoanMailStCd"
															&  ",LoanMailStNm"
															&  ",LoanMailStr1Nm"
															&  ",LoanMailStr2Nm"
															&  ",LoanMailZip4Cd"
															&  ",LoanMailZipCd"
															&  ",LoanAppAmortMoIntQty"
															&  ",LoanAppRevlMoIntQty"><!--- Always updatable. --->
	<cfif Variables.PrcsMthdCd is not "DPH"><!--- Borrower Persons don't have NAICSCd. --->
		<cfset Variables.ColumnsAllowed						&= ",NAICSCd">
	</cfif>
	<!--- CARESACT - 66 --->
	<cfif listFind("PPP,PPS", Variables.PrcsMthdCd) gt 0>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppMonthPayroll">
		<cfset Variables.ColumnsAllowed						&= ",LoanGntyPayrollChngInd">		
	<cfelseif Variables.PrcsMthdCd is "DCI">
		<cfset Variables.ColumnsAllowed						&= ",LoanGnty1201ElctrncStmtInd">
	</cfif>
	<!--- CARESACT - 66 --->
	<cfif ListFind("DPB,DPH,DPO,DCI,ILP,MLD", Variables.PrcsMthdCd) is 0>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppCurrEmpQty"
															&  ",LoanAppJobCreatQty"
															&  ",LoanAppJobRtnd"
															&  ",LoanAppNewBusCd">
		<cfif NOT Variables.PrcsMthdCdIsDirect><!--- Probably equivalent to outer cfif. --->
			<cfset Variables.ColumnsAllowed					&= ",LoanAppFrnchsCd"
															&  ",LoanAppFrnchsInd"
															&  ",LoanAppFrnchsNm">
		</cfif>
		<cfif Variables.PrgmCd IS "E">
			<cfset Variables.ColumnsAllowed					&= ",LoanAppJobRqmtMetInd"
															&  ",LoanAppCDCJobRat"
															&  ",EconDevObjctCd">
		</cfif>
	</cfif>
	<!--- CADEV-3852/3851 --->
	<cfif ListFindNoCase("ITR,CAT", Variables.PrcsMthdCd)>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppITLQualCat"
															&  ",LoanAppNetExprtAmt"
															&  ",TypOfOwnrshpChng">
	</cfif>	
	<!---
	SBA-Serviced can do these only on first disbursement, but everyone else can enter them anytime.
	I don't yet have the criteria to determine SBA-Serviced, so using SBAUser for now. SRS 5/24/2012
	Special (possibly temporary) exception, allow repayment terms for Disaster Direct. SRS 7/17/2012
	Also, LoanStatCmntCd is not yet in columns.txt, but no harm done.
	--->
	<cfif (NOT Variables.SBAServiced) or (Variables.AppVals.ServDisbDescription is "undisb")
		or ((ListFind("DPB,DPH,DPO,DCI", PrcsMthdCd) gt 0) and SBAUser)>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppPymtAmt"
															&  ",LoanNextInstlmntDueDt"
															&  ",LoanPymnInstlmntFreqCd"
															&  ",LoanPymntSchdlFreq"
															&  ",LoanStatCmntCd">
	</cfif>
	<cfif NOT Variables.PrcsMthdCdIsDirect>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppPrtLoanNmb">
		<cfif Variables.PrcsMthdCd is not "SMP">
			<cfif Variables.SBAUser or (Variables.AppVals.ServDisbDescription is "undisb")>
				<cfset Variables.ColumnsAllowed				&= ",LoanAppSBAGntyPct">
			</cfif>
		</cfif>
	</cfif>
	<cfif	(ListFind("MLD,SMP", Variables.PrcsMthdCd) gt 0)
		and	(Variables.AppVals.ServDisbDescription is "undisb")>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppInjctnInd">
	</cfif>
	<cfif	(ListFind("DPB,DPH,DPO,DCI", Variables.PrcsMthdCd) gt 0)
		and	Variables.SBAUser>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppNetEarnInd">
		<cfif Variables.AppVals.ServDisbDescription is "undisb">
			<cfset Variables.ColumnsAllowed					&= ",LoanAppBaseRt">
		</cfif>
	</cfif>
	<cfif Variables.PrcsMthdCd is not "SMP">
		<cfset Variables.ColumnsAllowed						&= ",LoanCollatInd">
	</cfif>
	<cfif Variables.PrgmCd is "E">
		<!--- Probably incomplete list. Many haven't been added to columns.txt for db = loan yet. --->
		<cfset Variables.ColumnsAllowed						&= ",LoanAppCDCGntyAmt"
															&  ",LoanAppCDCSeprtPrcsFeeInd">
	</cfif>
	<cfif Variables.SBAUser>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppServOfcCd">
	</cfif>
	<cfif Variables.AppFlgs.ServUpdAuthLtrAllowed><!--- SBAUser or LoanStatCd 1.0. --->
		<!--- AuthLetter columns updatable by lender only if undisbursed. Otherwise, only by SBAUser. --->
		<cfset Variables.ColumnsAllowed						&= ",AddtnlLocAcqLmtInd"
															&  ",ARMMarTypInd"
															&  ",ARMMarCeilRt"
															&  ",ARMMarFloorRt"
															&  ",BulkSaleLawComplyInd"
															&  ",CompsLmtAmt"
															&  ",CompsLmtInd"
															&  ",EscrowAcctRqrdInd"
															&  ",FixAssetAcqLmtAmt"
															&  ",FixAssetAcqLmtInd"
															&  ",FrnchsFeeDefInd"
															&  ",FrnchsFeeDefMonNmb"
															&  ",FrnchsLendrSameOppInd"
															&  ",FrnchsRecrdAccsInd"
															&  ",FrnchsTermNotcInd"
															&  ",LateChgAftDayNmb"
															&  ",LateChgFeePct"
															&  ",LateChgInd"
															&  ",LoanGntyMatStInd"
															&  ",LoanGntyNoteDt"
															&  ",LoanPymtRepayInstlTypCd"
															&  ",NetEarnClauseInd"
															&  ",NetEarnPymntOverAmt"
															&  ",NetEarnPymntPct"
															&  ",PymntBegnMoNmb"
															&  ",PymntDayNmb"
															&  ",PymntIntOnlyBegnMoNmb"
															&  ",PymntIntOnlyDayNmb"
															&  ",PymntIntOnlyFreqCd"
															&  ",StIntRtReductnInd"
															&  ",StIntRtReductnPrgmNm">
	</cfif>
	<cfif Variables.AppFlgs.ServUpdAppvAmtAllowed><!--- SBAUser, or LoanStatCd 1.0, or lender-underwritten. --->
		<cfset Variables.ColumnsAllowed						&= ",IMRtTypCd"
															&  ",LoanAppAdjPrdCd"
															&  ",LoanAppDisasterCntrlNmb"
															&  ",LoanAppFixVarInd"
															&  ",LoanAppIntDtlCd"
															&  ",LoanAppInitlIntPct"
															&  ",LoanAppInitlSprdOvrPrimePct"
															&  ",LoanAppSBAGntyPct"
															&  ",LoanCurrAppvAmt">
	</cfif>
	<cfif	Variables.SBAUser
		or	(ListFind("1.0,2.0,2.1,2.2,2.3,3.0", Variables.LoanStatCd) gt 0)>
		<!--- DisbDeadLnDt not in columns.txt yet. But when it is, should obey same rules as mat. --->
		<cfset Variables.ColumnsAllowed						&= ",DisbDeadLnDt"
															&  ",LoanAppRqstMatMoQty"
															&  ",LoanAppMatDt"
															&  ",LoanAppMatExtDt">
	</cfif>
	<cfif (ListContains(Variables.PrcsMthd7ExprtSet, Variables.PrcsMthdCd)) OR (Variables.ETranStruct.ListOldSpcPurps is "EXPT")>
		<!--- Checking for Processing methods which have Export Indicator 'Y'. --->
		<cfset Variables.ColumnsAllowed						&= ",LoanAppNetExprtAmt"
															&  ",LoanExprtCntryCd">
	</cfif>
	<!--- None of these are in columns.txt yet. Save for when they are:
	<cfset Variables.ColumnsAllowed							&= ",LoanAppMoIntQty"
															&  ",LoanPymtTransCd"
															&  ",FreezeRsnCd"
															&  ",FreezeTypCd">
	<cfif Variables.SBAUser>
		<cfset Variables.ColumnsAllowed						&= ",LoanServGrpCd">
	</cfif>
	<cfif NOT Variables.PrcsMthdCdIsDirect>
		<cfset Variables.ColumnsAllowed						&= ",LoanAppPrtLoanNmb"
															&  ",LoanSrvsLocId">
	</cfif>
	<cfif (NOT Variables.PrcsMthdCdIsDirect)				or (Variables.PrcsMthdCd is "ILP")>
		<cfset Variables.ColumnsAllowed						&= ",ACHAcctNmb"
															&  ",ACHRtngNmb"
															&  ",ACHAcctTypCd"
															&  ",ACHTinNmb">
	</cfif>
	<cfif Variables.SBAServiced>
		<cfset Variables.ColumnsAllowed						&= ",Loan1201NotcInd">
	</cfif>
	Not even SBAUser can change FirstDisbDt after disb:
	<cfif Variables.AppVals.ServDisbDescription is "undisb">
		<cfset Variables.ColumnsAllowed						&= ",LoanAppFirstDisbDt">
	</cfif>
	--->
</cfif><!--- /Neither cancel nor reinstate (SBALoan level) nor "locate" (Loan level). --->
<cfif Variables.Inputs.MethodName eq "HoldStatusUpdate">
	<!--- Override columns allowed for forgiveness --->
	<cfset Variables.ColumnsAllowed							= "LoanAppNmb,LoanNmb,DspstnStatCd" />
</cfif>
<cfif XmlPrAnyColNotAllowedInXML(Variables.ColumnsAllowed)>
	<cfif NOT IsDefined("ListToEnglishWithAndOr")>
		<cfinclude template="#Variables.LibUdfURL#/bld_ListToEnglishUDFs.cfm">
	</cfif>
	<cfset XmlPrErrMsg	("Saw '#Variables.XmlPrAnyColNotAllowedColName#'. "
						& "But based on loan status (#Variables.LoanStatCd#), processing method (#Variables.PrcsMthdCd#), "
						& "user permissions, etc, #TranslateCol('LoanGntyTbl', Variables.XmlPrAnyColNotAllowedColName)# "
						& "is not allowed. The only elements this Loan element can currently contain are: "
						& ListToEnglishWithAndOr(TranslateColList("LoanGntyTbl", Variables.ColumnsAllowed))
						& ".")>
</cfif>
