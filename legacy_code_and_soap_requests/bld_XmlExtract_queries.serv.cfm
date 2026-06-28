<!---
AUTHOR:				Steve Seaquist, Solutions By Design 2, Inc, for the US Small Business Administration.
DATE:				07/02/2014.
DESCRIPTION:		Does all of the selects for Servicing, based on incoming variables-scope parameters.
NOTES:				Will probably be replaced someday soon by a stored procedure call.
INPUT:				Variables.AppArray[Idx], Variables.LoanAppNmb, Variables.bXES_ErrMsg.
OUTPUT:				Query objects in Variables.AppArray[Idx], possible errors in Variables.bXES_ErrMsg.
REVISION HISTORY:	06/18/2025, TJF: 	CADEV-3555: Add LoanBusSpcOwnrshpTbl to ExtractSelCSP.
					01/22/2025, JS:		CADEV-3326 - Adding non standard text in terms and conditions. Adding new cursor LoanNonStdTxtTbl from Loan.ExtractSelCSP.
					07/08/2024, JCO		CADEV-3137: Support for wcp table
					02/21/2024, JS:		FTADEV-873 - Added BlanketLienTbl for Blanket Lien associated with Collateral type 99
					01/29/2024, JCO:	CADEV-3065: Add LoanBusSpcOwnrshpTbl to ExtractSelCSP
					07/28/2021, CAL:	OPSMDEV-2827: Added new table FutureRePayTbl
					05/28/2021, JS:		SODSTORY-416: Loan Authorization - Use of proceed sub
					02/10/2021, SMJ:	SODSTORY-575: Fixed bug where LoanAppNmb might not exist if using LoanNmb
					08/20/2020, SMJ:	CARESACT-625: Added LoanHldStatTbl for new Forgiveness Method
					12/16/2019, SL:		OPSMDEV-2347: Added DefrmntHistryTbl for version 6.0 support
					07/30/2018, CAL:	OPSMDEV-1881: Added LoanAGNTTBL and LoanAGNTFeeDTLTbl for version 5.7 support
					06/30/2017, SMJ:	OPMSDEV-1359: Added support for LoanExprtCntryTbl
					03/17/2017, SRS:	OPSMDEV-1385: Added support for 1-to-many relationship of LoanGntyTbl
										to EconDevObjctCd via the new LoanEconDevObjctChldTbl.
					05/11/2016, SRS:	OPSMDEV-857: "New augmentation" added test before trying to use
										bXES_LimitLocIdsServ, which allows this file to be used in new
										augmentation (not just for XML Extracts). Added new response variable
										bXES_ErrMsgQuery that new augmentation can use in error messages.
					02/25/2015, SRS:	Added LoanBorrRaceTbl (out of alphabetical order, end of Variables.crpra).
					07/02/2014, SRS:	Original implementation. Got rid of all DBTypeIsSybase references. (Committing to
										Oracle. Getting rid of dead code.)
--->

<cfset Variables.LogNmb 							= ( IsDefined("Variables.LoanAppNmb") ? "#Variables.LoanAppNmb#" : "#Variables.LoanNmb#") />

<cfparam name="Variables.bXES_Done"							default="No">
<cfparam name="Variables.bXES_ErrMsg"						default="">
<cfparam name="Variables.bXES_ErrMsgBase"					default="">
<cfset Variables.bXES_ErrMsgQuery							= "">

<cfset Variables.Identifier									= 38><!--- Not currently used by ExtractSelCSP, but allow for it. --->
<cfset Variables.LogAct										= "extract XML for loan with app ###Variables.LogNmb#">
<cfset Variables.RetVal										= 0><!--- Output parameter. --->
<!---
Create and destroy cfpra on each pass through the AppList loop. In almost all cases, the AppList contains only one
LoanAppNmb. The overhead of doing this each time in the few cases where it actually is a list is worth it to keep all
database code in one file (maintainability). ++cfpraBldIdx means "pre-increment cfpraBldIdx and use the result".
--->
<cfset Variables.cfpraBldIdx								= 0>
<cfset Variables.cfpra										=
	[<!--- The  AppStruct query name **MUST** be same as it has in the 3rd column of tables.txt. --->
	["Variables.AppStruct.LoanGntyTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanAssocTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanBorrTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanBSTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanCollatTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanCollatLienTbl",				++cfpraBldIdx],
	["Variables.AppStruct.LoanDisbTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanDisbPymtTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanGuarTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanInjctnTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanIntDtlTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanPartLendrTbl",				++cfpraBldIdx],
	["Variables.AppStruct.LoanPrinTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanPrinRaceTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanProcdTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanPrtCmntTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanSpcPurpsTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanBorrRaceTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanFinDataTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanStbyAgrmtDtlTbl",				++cfpraBldIdx],
	["Variables.AppStruct.LoanLmtGntyCollatTbl",			++cfpraBldIdx],
	["Variables.AppStruct.LoanEconDevObjctChldTbl",			++cfpraBldIdx],
	["Variables.AppStruct.LoanExprtCntryTbl",				++cfpraBldIdx],
	["Variables.AppStruct.LoanAgntTbl",						++cfpraBldIdx],
	["Variables.AppStruct.LoanAgntFeeDtlTbl",				++cfpraBldIdx],
	["Variables.AppStruct.DefrmntHistryTbl",				++cfpraBldIdx],
	["Variables.AppStruct.LoanHldStatTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanSubProcdTbl",					++cfpraBldIdx],
	["Variables.AppStruct.FutureRePayTbl",					++cfpraBldIdx],
	["Variables.AppStruct.LoanBorrCntrbtnsTbl",				++cfpraBldIdx],
	["Variables.AppStruct.LoanBusSpcOwnrshpTbl",			++cfpraBldIdx],
	["Variables.AppStruct.LoanAppBlanketLienTbl",			++cfpraBldIdx],
	<!---CADEV-3137--->
	["Variables.AppStruct.LoanWCPInfoTbl",					++cfpraBldIdx],
	<!---CADEV-3326--->
	["Variables.AppStruct.LoanNonStdTxtTbl",			++cfpraBldIdx],
	<!--- CADEV-3548 --->
	["Variables.AppStruct.LoanPerReltnshpTbl",				++cfpraBldIdx]
	]>

<cfinclude template="#spcn('ExtractSelCSP',	'loan')#">
<cfif Variables.TxnErr>
	<cfset Variables.bXES_Done								= "Yes">
	<cfset Variables.bXES_ErrMsg							= Variables.ErrMsg>
	<cfset Variables.bXES_ErrMsgBase						= "">
	<cfset Variables.bXES_ErrMsgQuery						= Variables.LogNmb
															& ": "
															& Variables.ErrMsg>
<cfelseif Variables.RetVal is 0><!--- If count(*) from LoanGntyTbl is 0, all result sets have 1 row. So we MUST check RetVal. --->
	<cfset Variables.bXES_ErrMsgQuery						= Variables.LogNmb
															& ": (not found)">
	<cfset bXES_AppendToErrMsg(Variables.bXES_ErrMsgQuery)>
	<cfset Variables.bXES_Done								= "Yes">
<!--- When called by bld_etran_extract, we don't pass through the same initialization code, hence this: --->
<cfelseif	(	(	StructKeyExists	(Variables,			"Inputs")
				and	StructKeyExists (Variables.Inputs,	"MethodName")
				and					(Variables.Inputs.MethodName			is "ExtractServicing")
				)
			or	(	StructKeyExists	(Variables,			"Inputs")
				and	StructKeyExists (Variables.Inputs,	"MethodNamePhysical")
				and					(Variables.Inputs.MethodNamePhysical	is "ExtractServicing")
				)
			)
	and		Variables.bXES_LimitLocIdsServ
	and		(Len(Variables.AppStruct.LoanGntyTbl.LocId)		gt 0)
	and		(ArrayFind(Variables.ArrayLimitLocIdsServRead, Variables.AppStruct.LoanGntyTbl.LocId) is 0)>
	<cfset Variables.bXES_ErrMsgQuery						= Variables.LogNmb
															& ": (loan not owned by one of your Location IDs)">
	<cfset bXES_AppendToErrMsg(Variables.bXES_ErrMsgQuery)>
<cfelse>
	<cfset Variables.AppStruct.RetVal						= 1>
</cfif>

<!---
Make EXTRA SURE that we always trash Variables.cfpra, which could disrupt other SPC calls that follow. For example,
we could pass through Extract in the case of of an SBA-underwritten app's Export to Hazard. So there really COULD be
SPC file calls after the Extract.
--->
<cfset Variables.cfpra										= "">
