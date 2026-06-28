<!---
AUTHOR:				Steve Seaquist, Base Technologies, Inc, for the US Small Business Administration. 
DATE:				08/14/2013
DESCRIPTION:		Funding for Servicing. Moved Servicing computation of guaranty fee to act_ValidateLoanCSP.serv. 
NOTES:				None. 
INPUT:				None. 
OUTPUT:				None. 
REVISION HISTORY: 	01/27/2025, HA:		CADEV-3435 setting ReGenerateSchedule to No when the loan is in HAP
					08/03/2023, TJF:	CADEV-2861: Added Variables.NoFundsAvailable flag, which sets ResultInd "N" in 
                    step9results when no funds are available. 
          			03/03/2023, HA:		CAOPS-3200 Commented out the payment amount set to 0 when there is a deferement in the futurerepaytbl.
					09/16/2021, SRS:	CAFSOPER-4432, formerly SODSTORY-886, combining 2 cftransactions: Removed cftransaction 
										tags so that the cfinclude that executes this file can be moved to act_process_request. 
										This allows Servicing funds control to be in the same cftransaction that wrote PreTbl rows. 
										Had to reindent and add comments to make the code more readable and maintainable. 
					07/28/2021, CAL:	OPSMDEV-2769: Taking deferments into consideration for schedule when increase/decrease. 
					06/30/2021, NS:		CAFSOPER-4328 Added DB error transaction control for LoanPrcsPndLoanCSP. 
					05/24/2021, NS:		SODSTORY-886: Combined two transactions in one.
					06/08/2020, SL:		OPSMDEV-2457: Run regenerate payment schedule scripts when ReGenerateSchedule flag is Yes
					12/13/2017, KP:		OPSMDEV 1588: Added functionality for Voluntary termination and reinstate for Status code 2.
					03/26/2014, SRS:	Don't try to calculate FundingTransId if FundingUsesWebService is false. 
					01/16/2014, SRS:	Added transaction control for better step-restartability ("MoveQueue"). Added 
										TRANSACTION_ID parameter to the Funding Web Service call. 
					12/13/2013, SRS:	Added cfinvokearguments for USER_NAME and USER_PASSWORD. 
					08/14/2013, SRS:	Original implementation. 
--->

<!--- Loan-specific conditions that affect what gets done: --->

<cfset Variables.FundingTransId								= ""><!--- Only used in Servicing, so define here. --->
<cfif Variables.AppVals.FinInstrmntTypInd					is "N">
	<cfset Variables.TryToFundCheckThisApp					= "No"><!--- Notes are not funds-checked. --->
	<cfset XmlPrTrace	("note (no fc)")>
<cfelse>
	<cfset XmlPrTrace	(LCase(Variables.AppVals.ActnCd))>
	<cfswitch expression="#Variables.AppVals.ActnCd#">
	<cfcase value="DS,MQ">
		<cfset Variables.TryToFundCheckThisApp				= "No"><!--- Only funding queue gets funds-checked. --->
	</cfcase>
	<cfcase value="FQ">
		<cfif Variables.Inputs.FundingUsesWebService>
			<!--- IsNumeric also checks length greater than 0, so we don't have to. --->
			<cfif	IsNumeric(Variables.AppResults.LoanNmb)
				and	IsNumeric(Variables.AppVals.LoanTransSeqNmb)>
				<!--- Only situation where TryToFundCheckThisApp could be "Yes", so okay to format FundingTransId here: --->
				<cfset Variables.FundingTransId				= Variables.AppResults.LoanNmb
															& "-"
															& NumberFormat(Variables.AppVals.LoanTransSeqNmb,"0000")>
			<cfelse>
				<cfset Variables.TryToFundCheckThisApp		= "No">
				<cfset Variables.TryToFundMoveThisApp		= "No">
				<cfset Variables.ErrMsg						= "INTERNAL ERROR: There was insufficient information to build "
															& "the funds request. The following information may help: "
															& "LoanNumber '#Variables.AppResults.LoanNmb#' "
															& "(#IsNumeric (Variables.AppResults.LoanNmb)#), "
															& "TransactNr '#Variables.AppVals.LoanTransSeqNmb#' "
															& "(#IsNumeric (Variables.AppVals.LoanTransSeqNmb)#). ">
				<cfset Variables.TxnErr						= "Yes">
				<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error building servicing funds request.")>
			</cfif>
		</cfif>
	</cfcase>
	<cfdefaultcase>
		<cfset Variables.TryToFundCheckThisApp				= "No"><!--- Only funding queue gets funds-checked. --->
		<cfset Variables.TryToFundMoveThisApp				= "No"><!--- Only DS and FQ get moved from GntyPre to Gnty. --->
		<cfset XmlPrTrace	("(not ds/fq/mq)")>
	</cfdefaultcase>
	</cfswitch>
</cfif>

<!--- Initialize the inputs to LoanSrvsPrcsPndLoanCSP here, in case Note bypasses funds-check: --->

<cfset Variables.LoanAppNm									= Variables.AppResults.LoanAppNm>
<cfset Variables.LoanAppNmb									= Variables.AppVals.LoanAppNmb>
<cfset XmlPrTrace("App #Variables.LoanAppNmb#")><!--- In Scheduled Task, may be first trace of LoanAppNmb. --->

<cfset Variables.FundingChange								= "">
<cfif	Variables.SaveMe
	and	Variables.TryToFundCheckThisApp
	and	IsNumeric(Variables.AppVals.ServCurrAppvAmtNew)
	and	IsNumeric(Variables.AppVals.ServCurrAppvAmtOld)>
	<cfset Variables.LoanCurrAppvDeltaAmt					= Variables.AppVals.ServCurrAppvAmtNew
															- Variables.AppVals.ServCurrAppvAmtOld>
	<cfset Variables.LoanCurrAppvDeltaAmt					= Round(Variables.LoanCurrAppvDeltaAmt * 100) / 100>
	<cfif IsDefined("Variables.ETranStruct.action")><!--- For now, this happens only if request was XML. --->
		<cfswitch expression="#Variables.ETranStruct.action#">
		<cfcase value="cancel">
			<cfset Variables.FundingChange					= "DECREASE">
		</cfcase>
		<cfcase value="terminate">
			<cfset Variables.FundingChange					= "DECREASE">
		</cfcase>
		<cfcase value="reinstate">
			<cfset Variables.FundingChange					= "INCREASE">
		</cfcase>
		<!--- No cfdefaultcase. Rather than duplicate all the code below, just fall through and use the code below. --->
		</cfswitch>
	</cfif>
	<cfif Len(Variables.FundingChange) is 0>
		<cfif Variables.LoanCurrAppvDeltaAmt				gt 0>
			<cfset Variables.FundingChange					= "INCREASE">
		<cfelseif Variables.LoanCurrAppvDeltaAmt			lt 0>
			<cfset Variables.FundingChange					= "DECREASE">
			<!---
			There's a fundamental difference between the new funding stored procedures and the new funding web service 
			with regard to decreases and cancellations. The web service always wants the difference to be a positive 
			number. The stored procedures want it to remain negative. Therefore: 
			--->
			<cfif Variables.Inputs.FundingUsesWebService>
				<cfset Variables.LoanCurrAppvDeltaAmt		= 0 - Variables.LoanCurrAppvDeltaAmt>
			</cfif>
		</cfif>
	</cfif>
	<cfset XmlPrTrace("'#Variables.FundingChange#'")>
	<cfif Len(Variables.FundingChange) is 0><!--- Should happen only if DeltaAmt is 0 (Old and New are the same). --->
		<cfset XmlPrTrace	("appvamt new=old")>
		<cfset Variables.TryToFundCheckThisApp				= "No"><!--- No need to check funds. --->
	</cfif>
<cfelse>
	<cfset Variables.TryToFundCheckThisApp					= "No">
</cfif>

<cfif Variables.SaveMe AND (Variables.TryToFundCheckThisApp OR Variables.TryToFundMoveThisApp)>

	<!---
	CHECK FUNDING AND/OR MOVE GNTYPRE TABLES. CHECK FUNDING AND/OR MOVE GNTYPRE TABLES. 
	CHECK FUNDING AND/OR MOVE GNTYPRE TABLES. CHECK FUNDING AND/OR MOVE GNTYPRE TABLES. 
	CHECK FUNDING AND/OR MOVE GNTYPRE TABLES. CHECK FUNDING AND/OR MOVE GNTYPRE TABLES. 
	--->

	<cfif Variables.TryToFundCheckThisApp>

		<!---
		CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. 
		CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. 
		CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. CHECK FUNDING. 
		--->

		<cfset Variables.LoanTransChngLoanAmt				= Variables.LoanCurrAppvDeltaAmt>
		<cfset Variables.FundUpdInd							= "F"><!--- F for normal fund request, S for elips sync which must be approved. --->
		<!---
		TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. 
		TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. 
		TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. TEMPORARILY, THROW ERROR. 
		<cfset Variables.FundUpdInd							= "T">
		--->
		<cfset Variables.LoanAppCreatUserId					= Variables.Inputs.CLSUsername>
		<cfset Variables.LoanAppCreatDt						= DateFormat(Now(),"mm/dd/yyyy")>
		<cfset Variables.RetStat							= ""><!--- LoanSrvsRqstFundCSP output parameter. --->
		<cfset Variables.RetTxt								= ""><!--- LoanSrvsRqstFundCSP output parameter. --->
		<cfset Variables.cfprname							= "Ignored">
		<cfset Variables.LogAct								= "determine whether funding is available">
		<cfset Variables.ErrMsg								= ""><!--- Probably already is "", because SaveMe is "Yes". --->

		<cfif Variables.Inputs.FundingUsesWebService>

			<!---
			FundingUsesWebService. FundingUsesWebService. FundingUsesWebService. FundingUsesWebService. 
			FundingUsesWebService. FundingUsesWebService. FundingUsesWebService. FundingUsesWebService. 
			FundingUsesWebService. FundingUsesWebService. FundingUsesWebService. FundingUsesWebService. 
			--->

			<cftry>
				<cfset Variables.TickCountFundCheckStart	= GetTickCount()>
				<cfset Variables.SoFarSinceRequestStart		= NumberFormat(
																(	Variables.TickCountFundCheckStart
																-	Variables.TickCountRequestStart) / 1000,
																"0.000")>
				<cfset Variables.CurrDateTimeFundCheckStart	= Now()>
				<cfset Variables.DispDateTimeFundCheckStart	= DateFormat(Variables.CurrDateTimeFundCheckStart, "yyyy-mm-dd")
															& " "
															& TimeFormat(Variables.CurrDateTimeFundCheckStart, "HH:mm:ss")
															& "."
															& NumberFormat(
																TimeFormat(Variables.CurrDateTimeFundCheckStart, "l"), 
																"000")><!--- "l" returns milliseconds without leading zeroes. --->
				<cfset XmlPrTrace	("after #Variables.SoFarSinceRequestStart# fundws rqst at #Variables.DispDateTimeFundCheckStart#")>
				<cfset XmlPrTrace	("(#Variables.FundingWSDLURL#, "
									& "#Variables.FundingWSMethod#, "
									& "#Variables.FundingWSTimeout#, "
									& "#Variables.FundingWSUsername#, "
									& "#Variables.FundingChange#, "
									& "#Variables.AppResults.LoanNmb#, "
									& "#Variables.LoanCurrAppvDeltaAmt#, "
									& "#Variables.AppVals.ServCurrAppvAmtNew#)", "VeryDetailed")>
				<cfinvoke	webservice						= "#Variables.FundingWSDLURL#"
							refreshWSDL						= "#Variables.FundingWSDLRefresh#"
							method							= "#Variables.FundingWSMethod#"
							username						= "#Variables.FundingWSUsername#"
							password						= "#Variables.FundingWSPassword#"
							timeout							= "#Variables.FundingWSTimeout#"
							returnvariable					= "Variables.FundsResponseXML">
					<cfinvokeargument name="USER_NAME"					value="#Variables.FundingWSUsername#">
					<cfinvokeargument name="USER_PASSWORD"				value="#Variables.FundingWSPassword#">
					<cfinvokeargument name="TRANSACTION_ID"				value="#Variables.FundingTransId#">
					<cfinvokeargument name="TRANSACTION_TYPE"			value="#Variables.FundingChange#">
					<cfinvokeargument name="TRANSACTION_DATE"			value="#Now()#">
					<cfinvokeargument name="APPLICATION_NUMBER"			value="">
					<cfinvokeargument name="LOAN_NUMBER"				value="#Variables.AppResults.LoanNmb#">
					<cfinvokeargument name="FUND_TYPE"					value="">
					<cfinvokeargument name="LOAN_TYPE"					value="">
					<cfinvokeargument name="PROCESSING_METHOD_CODE"		value="">
					<cfinvokeargument name="SUBPROGRAM_CODE"			value="">
					<cfinvokeargument name="SPECIAL_PURPOSE_CODE"		value="">
					<cfinvokeargument name="LOAN_TRANSACTION_AMOUNT"	value="#Variables.LoanCurrAppvDeltaAmt#">
					<cfinvokeargument name="POST_TRANSACTION_BALANCE"	value="#Variables.AppVals.ServCurrAppvAmtNew#">
				</cfinvoke>
				<cfset Variables.TickCountFundCheckEnd		= GetTickCount()>
				<cfset Variables.TickCountFundCheckTotal	= Variables.TickCountFundCheckEnd
															- Variables.TickCountFundCheckStart>
				<cfset XmlPrTrace	("ws #Variables.TickCountFundCheckTotal#")>
				<cfif IsXML(Variables.FundsResponseXML)>
					<cfset Variables.FundsResponse			= XMLParse(Variables.FundsResponseXML)>
					<cfif IsDefined("Variables.FundsResponse.SBA_FUNDS_CHECK_RESULTS.REQUEST.FUNDS_CHECK_RESULT.XmlText")>
						<!--- Shorten name: --->
						<cfset Variables.ResponseCode		= Variables.FundsResponse.SBA_FUNDS_CHECK_RESULTS.REQUEST.FUNDS_CHECK_RESULT.XmlText>
						<cfif Variables.ResponseCode		is "Y">
							<!--- Success. Don't do anything special. --->
							<cfset XmlPrTrace("ok")>
						<cfelseif Len(Variables.ResponseCode)			gt 0>
							<cfset Variables.TryToFundMoveThisApp		= "No">
							<cfswitch expression="#Variables.ResponseCode#">
							<cfcase value="N">
                <cfset Variables.NoFundsAvailable   = "Yes">
								<cfset XmlPrTrace("no funds")>
                <cfset XmlPrSynopsis("Loan increase not currently available.")>
							</cfcase>
							<cfdefaultcase><!--- E10,E11,E12,E13,E14,E15,E16,E17,E18,E19,E20,E21,F10,F11,F12 --->
								<cfset XmlPrTrace	(Variables.ResponseCode)>
								<cfset Variables.ResponseTwo			= "(unknown)">
								<cfif IsDefined("Variables.FundsResponse.SBA_FUNDS_CHECK_RESULTS.REQUEST.TRANSACT_RESULT_CODE.XmlText")>
									<cfset Variables.ResponseTwo		= Variables.FundsResponse.SBA_FUNDS_CHECK_RESULTS.REQUEST.TRANSACT_RESULT_CODE.XmlText>
								</cfif>
								<cfset Variables.ErrMsg		= "INTERNAL ERROR. An error occurred inside the "
															& "funding web service. The following information may help: "
															& "The web service reported #Variables.ResponseTwo#.">
							</cfdefaultcase>
							</cfswitch>
						<cfelse>
							<cfset Variables.ErrMsg			= "INTERNAL ERROR. An error occurred while trying to call the "
															& "funding web service. The following information may help: "
															& "The response XML did not contain success/failure value.">
						</cfif>
					<cfelse>
						<cfset Variables.ErrMsg				= "INTERNAL ERROR. An error occurred while trying to call the "
															& "funding web service. The following information may help: "
															& "The response XML did not contain success/failure indicator.">
					</cfif>
				<cfelse>
					<cfset Variables.ErrMsg					= "INTERNAL ERROR. An error occurred while trying to call the "
															& "funding web service. The following information may help: "
															& "The response was not valid XML.">
				</cfif>
				<cfcatch type="Any">
					<cfset Variables.ErrMsg					= "INTERNAL ERROR. An error occurred while trying to call the "
															& "funding web service. The following information may help: "
															& "#CFCatch.Message# #CFCatch.Detail#">
					<cfif FindNoCase("Read timed out", Variables.ErrMsg) gt 0><!--- Treat timeout like insufficient funds: --->
						<cfset Variables.ErrMsg							= "">
						<cfset Variables.ResponseCode					= "N">
						<cfset Variables.TryToFundMoveThisApp			= "No">
						<cfset XmlPrTrace	("timeout")>
					</cfif>
				</cfcatch>
			</cftry>
			<cfif Len(Variables.ErrMsg)						gt 0>
				<cfswitch expression="#Variables.FundingChange#">
				<cfcase value="CANCEL,DECREASE">
					<!--- Per RDW, we don't care if these 2 fail. We tried, so don't complain. --->
					<cfset XmlPrTrace	("ws fail")>
					<cfset Variables.ErrMsg					= "">
				</cfcase>
				<cfdefaultcase>
					<cfif IsDefined("Variables.FundsResponseXML")>
						<cfset Variables.ErrMsg				&= " WS Response: """
															& Variables.FundsResponseXML
															& """.">
					</cfif>
					<cfset Variables.TxnErr					= "Yes">
					<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error in servicing funds request.")>
					<cfset Variables.TryToFundMoveThisApp	= "No"><!--- Not that it matters. (SaveMe is now "No".) --->
				</cfdefaultcase>
				</cfswitch>
			</cfif><!--- /Len(Variables.ErrMsg) --->
		<cfelse><!--- /FundingUsesWebService (which was false), so funding uses stored procedures: --->

			<!---
			Funding uses stored procedures. Funding uses stored procedures. Funding uses stored procedures. 
			Funding uses stored procedures. Funding uses stored procedures. Funding uses stored procedures. 
			Funding uses stored procedures. Funding uses stored procedures. Funding uses stored procedures. 
			--->

			<cfset Variables.TickCountFundCheckStart		= GetTickCount()>
			<cfset XmlPrTrace("fundsp rqst")>
			<cfinclude template="#spcn('LoanSrvsRqstFundCSP')#">
			<cfset Variables.TickCountFundCheckEnd			= GetTickCount()>
			<cfset Variables.TickCountFundCheckTotal		= Variables.TickCountFundCheckEnd
															- Variables.TickCountFundCheckStart>
			<cfset XmlPrTrace("sp #Variables.TickCountFundCheckTotal#")>
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error in servicing funds request.")>
				<cfset Variables.SaveMe						= "No">
				<cfset Variables.TryToFundMoveThisApp		= "No">
			<cfelseif Variables.RetStat is "0">
				<cfset XmlPrTrace("ok")>
			<cfelse>
        <cfset Variables.NoFundsAvailable       = "Yes">
				<cfset XmlPrTrace("no funds")>
        <cfset XmlPrSynopsis("Loan increase not currently available.")>
				<cfset Variables.TryToFundMoveThisApp		= "No"><!--- Go no further. --->
			</cfif>
		</cfif><!--- /FundingUsesWebService (or stored procedure) --->
		<cfif Variables.SaveMe and Variables.TryToFundMoveThisApp>
			<!--- No need to re-request funds based on what's currently in the Pre tables. The following prevents that: --->
			<cfset Variables.ActnCd							= "MQ">
			<cfset Variables.cfprname						= "Ignored">
			<cfset Variables.Identifier						= "11">
			<cfset Variables.LogAct							= "add loan to the move queue">
			<cfset XmlPrTrace("LoanGntyPreUpdTSP")>
			<cfinclude template="#spcn('LoanGntyPreUpdTSP')#">
			<cfif Variables.TxnErr>
				<cfset XmlPrErrMsgIfTxnErr("#Variables.Inputs.SubmissionContext# error in queuing loan move.")>
				<cfset Variables.SaveMe						= "No">
				<cfset Variables.TryToFundMoveThisApp		= "No">
			<cfelse>
				<cfset Variables.AppVals.ActnCd				= "MQ">
			</cfif>
		</cfif>
	</cfif><!--- /TryToFundCheckThisApp --->

	<cfif Variables.SaveMe and Variables.TryToFundMoveThisApp>

		<!---
		MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. 
		MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. 
		MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. MOVE GNTYPRE TABLES. 
		--->

		<cfset XmlPrTrace("fundmove")>
		<cfset Variables.cfprname							= "Ignored">
		<cfset Variables.LogAct								= "process pending loan updates">
		<cfinclude template="#spcn('LoanPrcsPndLoanCSP')#">
		<cfif Variables.TxnErr>
			<cfset Variables.SaveMe							= "No">
		<cfelse>
			<cfset XmlPrTrace("LoanPrcsPndLoanCSP")>
		</cfif>
		<!--- get current loan information --->
		<cfquery name="qry_getLoanHAP" datasource="#db#" dbtype="#dbtype#" username="#Variables.username#" password="#Variables.password#">
			select  
			RdcPmtStrtDt,
			RdcPmtEndDt
			from	loan.LOANGNTYTBL
			where	loanappnmb = <cfqueryparam cfsqltype="cf_sql_numeric" value="#Variables.loanappnmb#">
		</cfquery>
		<cfset Variables.TodaysDate		     	=   "#DateFormat( now(), 'MM/dd/yyyy' )#">
		<cfset Variables.reducedPayExist = "No">
		<cfif (IsDefined('qry_getLoanHAP.RdcPmtStrtDt') and qry_getLoanHAP.RdcPmtStrtDt neq "") AND (IsDefined('qry_getLoanHAP.RdcPmtEndDt') and qry_getLoanHAP.RdcPmtEndDt gte Variables.TodaysDate ) >
		<cfset Variables.reducedPayExist = "Yes">
		</cfif>
		<cfif Variables.reducedPayExist >
			<cfset Variables.AppFlgs.ReGenerateSchedule = "No"><!--- Do not regenerate schedule if the loan is in HAP --->
		</cfif>
		<!--- after loanGntyTbl get updated, run script to update payment schedule when the flag is Yes --->
		<cfif Variables.AppFlgs.ReGenerateSchedule> <!--- regenerate schedule --->
		<!---
			<!--- get deferments if any--->
			<cfset Variables.cfprname						= "defermentsdetails">
			<cfset Variables.Identifier						= "5">
			<cfset Variables.LogAct							= "deferments">
			<cfinclude template="#spcn('DEFRMNTHISTRYSELTSP')#">
			<cfif Variables.TxnErr>
				<cfset Variables.SaveMe						= "No">
			<cfelse>
				<cfset XmlPrTrace("DEFRMNTHISTRYSELTSP")>
			</cfif>
			<cfset Variables.deferList						= "">
			<cfif IsDefined("defermentsdetails")>
				<cfloop query="defermentsdetails">
					<cfset L								= DEFRMNTTOTMONMB-1>
					<cfif DEFRMNTTOTMONMB GT 1>
						<cfloop index="y" from="0" to="#L#">
							<cfif len(trim(Variables.deferList))>
								<cfset Variables.deferList	&= ",#dateformat(dateAdd('M',y,defermentsdetails.DEFRMNTSTRTDT),'MM/YYYY')#">
							<cfelse>
								<cfset Variables.deferList	&= "#dateformat(dateAdd('M',y,defermentsdetails.DEFRMNTSTRTDT),'MM/YYYY')#">
							</cfif>
						</cfloop>
					<cfelse>
						<cfif len(trim(Variables.deferList))>
							<cfset Variables.deferList		&= ",#dateformat(defermentsdetails.DEFRMNTENDDT,'MM/YYYY')#">
						<cfelse>
							<cfset Variables.deferList		&= "#dateformat(defermentsdetails.DEFRMNTENDDT,'MM/YYYY')#">
						</cfif>
					</cfif>
				</cfloop><!--- /defermentsdetails loop --->
			</cfif><!--- /IsDefined("defermentsdetails") --->
			 <cfset XmlPrTrace("defermentList: #Variables.deferList#")>--->
			<!-------- clear any previous schedule ------->
			<cfset Variables.IDENTIFIER						= 11>
			<cfinclude template="#spcn('FUTUREREPAYDELTSP')#">
			<cfif Variables.TxnErr>
				<cfset Variables.SaveMe						= "No">
			<cfelse>
				<cfset XmlPrTrace("FUTUREREPAYDELTSP")>
			</cfif>

			<!--- insert new payment schedule --->
			<cfset 	Variables.PYMTEFFDT 					=	DateFormat( Now( ), "mm/dd/yyyy" )> 
			<cfset 	Variables.PYMTAMT						=	Variables.LOANAPPPYMTAMT>
			<cfif Variables.LOANPYMNINSTLMNTFREQCD eq 'X'>
				<cfset Variables.PYMTFREQCD 				= "O">
			<cfelse>
				<cfset	Variables.PYMTFREQCD				= Variables.LOANPYMNINSTLMNTFREQCD>
			</cfif>
			<cfset 	Variables.LOANPYMNTSCHDLFREQ			= Variables.LOANPYMNTSCHDLFREQ>
			<cfset  Variables.PYMTRECVDT					= "">
			<cfset  Variables.PYMTACCMPDT					= "">
			<cfset 	Variables.CREATUSERID					= Variables.Inputs.CLSUsername>
			<cfset	Variables.IDENTIFIER					= 0>
			<cfset	Variables.RETVAL						= 0>

			<cfset startDate								= dateformat(variables.LOANNEXTINSTLMNTDUEDT,'mm/dd/yyyy')>
			<cfset endDate									= dateformat(Variables.LOANAPPMATDT,'mm/dd/yyyy')>
			<cfif (Variables.LOANPYMNINSTLMNTFREQCD eq "M") or (Variables.LOANPYMNINSTLMNTFREQCD eq "X")>
				<cfset Variables.monthIncrement				= 1>
			<cfelseif Variables.LOANPYMNINSTLMNTFREQCD eq "Q">
				<cfset Variables.monthIncrement				= 3>
			<cfelseif Variables.LOANPYMNINSTLMNTFREQCD eq "S">
				<cfset Variables.monthIncrement				= 6>
			<cfelseif Variables.LOANPYMNINSTLMNTFREQCD eq "A">
				<cfset Variables.monthIncrement				= 12>
			</cfif>
			<cfset XmlPrTrace("monthIncrement:#Variables.monthIncrement#")>
			
			<cfset listScheduleFreq							= "">
			<cfif Variables.LOANPYMNINSTLMNTFREQCD eq "X" AND len(Variables.LOANPYMNTSCHDLFREQ)>
				<cfloop from="1" to="#len(Variables.LOANPYMNTSCHDLFREQ)#" index="i" step="2" > 
					<cfset listScheduleFreq					= listAppend(listScheduleFreq,mid(Variables.LOANPYMNTSCHDLFREQ,i,2))>
				</cfloop>	
				<cfset XmlPrTrace("listScheduleFreq: #listScheduleFreq#")>
			</cfif>
			<cfloop condition="startDate LESS THAN OR EQUAL to endDate" >
				<!--- determine if this is a regular schedule or "Other" schedule --->
				<cfif Variables.LoanPymnInstlmntFreqCd EQ "X">
					<cfset Variables.otherMonth				= datePart( 'm', startDate )>
					<cfif Variables.otherMonth lt 10>
						<cfset Variables.otherMonth			= "0#Variables.otherMonth#">
					</cfif>
					<cfif listFind( listScheduleFreq, Variables.otherMonth, "," ) gt 0>
						<!--- if month is in schedule, save payment date --->
						<cfset Variables.PYMTDUEDT			= DateFormat( startDate, "mm/dd/yyyy" )>
					<cfelse>
						<!--- if month NOT in schedule, dont save --->
						<cfset Variables.PYMTDUEDT			= "">
					</cfif>
				<cfelse> 
					<!--- regular schedule --->
					<cfset Variables.PYMTDUEDT				= DateFormat( startDate, "mm/dd/yyyy" )>
				</cfif>
				<!---
				<cfset XmlPrTrace("cal get deferment details if exists #listContains(deferList,dateformat(Variables.PYMTDUEDT,'MM/YYYY'),',')#")>
				--->
				<!---
				<cfif listLen(Variables.deferList) gte 1>
					<cfif listContains(Variables.deferList,dateformat(Variables.PYMTDUEDT,'MM/YYYY'),',')>
						<cfset Variables.PYMTAMT			= '0'>
					</cfif>
				</cfif>
				--->
				<cfif Variables.PYMTDUEDT neq "">
					<cfinclude template="#spcn('FUTUREREPAYINSTSP')#">
					<cfif Variables.TxnErr>
						<cfset Variables.SaveMe				= "No">
						<cfbreak><!--- No sense in trying to insert more future payments once a TxnErr occurs, so break out of loop. --->
					</cfif>
				</cfif>
				<!--- set next payment's date --->
				<cfset startDate							= DateAdd( "m", monthIncrement, startDate )>
				<cfset Variables.PYMTAMT					= Variables.LOANAPPPYMTAMT>
			</cfloop><!--- /startDate less than or equal to endDate --->
		</cfif><!--- /ReGenerateSchedule --->
		<!--- update existing deferments ---->
		<cfif IsDefined('defermentsdetails.recordCount') and (defermentsdetails.recordCount gt 0)>
			<cfset Variables.Amount							= Variables.PYMTAMT>
			<cfset Variables.IDENTIFIER						= 1>
			<cfinclude template="#spcn('DEFRMNTHISTRYUPDTSP')#">
			<cfif Variables.TxnErr>
				<cfset Variables.SaveMe						= "No">
			<cfelse>
				<cfset XmlPrTrace("DEFRMNTHISTRYUPDTSP")>
			</cfif>
		</cfif><!--- /IsDefined('defermentsdetails') and defermentsdetails.recordCount --->
	</cfif><!---/Variables.SaveMe and TryToFundMoveThisApp--->
</cfif><!--- /Variables.SaveMe AND (Variables.TryToFundCheckThisApp OR Variables.TryToFundMoveThisApp) --->

