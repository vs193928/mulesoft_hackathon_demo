%dw 2.0
output application/json
var loan = vars.loanResult
var borrowersList = vars.borrowers default []
var principalsList = vars.principals default []
var guarantorsList = vars.guarantors default []
var collateralList = vars.collateral default []
var disbRaw = vars.disbursementsRaw default []
var interestRec = vars.interest default {}
var proceedsList = vars.useOfProceeds default []
---
{
  data: {
    loan: {
      LoanNmb:             loan.LoanNmb default "",
      LoanAppNmb:          loan.LoanAppNmb default "",
      LoanAppStatCd:       loan.LoanAppStatCd default "",
      LoanAppStatDt:       if (loan.LoanAppStatDt != null) (loan.LoanAppStatDt as Date {format: "yyyy-MM-dd"} as String) else null,
      LoanNm:              loan.LoanNm default "",
      LoanTypCd:           loan.LoanTypCd default "",
      ProcessingMethodCd:  loan.ProcessingMethodCd default "",
      RequestedAmt:        loan.RequestedAmt as Number default 0,
      ApprovedAmt:         loan.ApprovedAmt as Number default 0,
      SBAGntyPct:          loan.SBAGntyPct as Number default 0,
      LoanTermMnths:       loan.LoanTermMnths as Number default 0,
      PymtFrequency:       loan.PymtFrequency default "",
      PymtAmt:             loan.PymtAmt as Number default 0,
      NextInstlmntDueDt:   if (loan.NextInstlmntDueDt != null) (loan.NextInstlmntDueDt as Date {format: "yyyy-MM-dd"} as String) else null,
      MaturityDt:          if (loan.MaturityDt != null) (loan.MaturityDt as Date {format: "yyyy-MM-dd"} as String) else null,
      NoteDt:              if (loan.NoteDt != null) (loan.NoteDt as Date {format: "yyyy-MM-dd"} as String) else null,
      SBAServicingOffice:  loan.SBAServicingOffice as Number default 0,
      FundDt:              if (loan.FundDt != null) (loan.FundDt as Date {format: "yyyy-MM-dd"} as String) else null,
      FirstDisbDt:         if (loan.FirstDisbDt != null) (loan.FirstDisbDt as Date {format: "yyyy-MM-dd"} as String) else null,
      UndisbAmt:           loan.UndisbAmt as Number default 0,
      OutstandingBalAmt:   loan.OutstandingBalAmt as Number default 0,
      IntrstRateTypCd:     loan.IntrstRateTypCd default "",
      BaseRateCd:          loan.BaseRateCd default "",
      SpreadPct:           loan.SpreadPct as Number default 0,
      LoanApplicAppvDt:    if (loan.LoanApplicAppvDt != null) (loan.LoanApplicAppvDt as Date {format: "yyyy-MM-dd"} as String) else null,
      LoanEntryDt:         if (loan.LoanEntryDt != null) (loan.LoanEntryDt as Date {format: "yyyy-MM-dd"} as String) else null,
      LenderLoanNmb:       loan.LenderLoanNmb default "",
      LenderApplicNmb:     loan.LenderApplicNmb default "",
      NAICSCd:             loan.NAICSCd as Number default 0,
      NAICSYear:           if (loan.NAICSYear != null) (loan.NAICSYear as Number) else null,
      RuralUrbanInd:       loan.RuralUrbanInd default "",
      RevolvingInd:        (loan.RevolvingInd default "N") == "Y",
      SoldSecMarketInd:    (loan.SoldSecMarketInd default "N") == "Y",
      ReinstatedDt:        if (loan.ReinstatedDt != null) (loan.ReinstatedDt as Date {format: "yyyy-MM-dd"} as String) else null,
      // CancelReasonCd and CancelDt only emitted when non-empty (replicates legacy cfif LEN(TRIM()))
      (CancelReasonCd: loan.CancelReasonCd) if (!isEmpty(loan.CancelReasonCd default "")),
      (CancelDt: loan.CancelDt as Date {format: "yyyy-MM-dd"} as String) if (!isEmpty(loan.CancelReasonCd default "")),
      lender: {
        lenderName:   loan.LenderNm default "",
        lenderTypeCode: loan.LenderTypeCD default "",
        lenderStreet1: loan.LenderStreet1 default "",
        lenderStreet2: loan.LenderStreet2 default "",
        lenderCity:   loan.LenderCity default "",
        lenderState:  loan.LenderState default "",
        lenderZip:    loan.LenderZip default ""
      }
    },
    borrowers: borrowersList map (b) -> {
      BusinessPersonInd: b.BusinessPersonInd default "",
      TaxId:             b.TaxId default "",
      (BusinessName: b.BusinessName) if (!isEmpty(b.BusinessName default "")),
      (FirstName: b.FirstName) if (!isEmpty(b.FirstName default "")),
      (LastName: b.LastName) if (!isEmpty(b.LastName default "")),
      MiddleInitial:     b.MiddleInitial default "",
      NameSuffix:        b.NameSuffix default "",
      PhysStrtName1:     b.PhysStrtName1 default "",
      PhysStrtName2:     b.PhysStrtName2 default "",
      PhysCityName:      b.PhysCityName default "",
      PhysStCd:          b.PhysStCd default "",
      PhysZipCd:         b.PhysZipCd default "",
      MailStrtName1:     b.MailStrtName1 default "",
      MailCityName:      b.MailCityName default "",
      MailStCd:          b.MailStCd default "",
      MailZipCd:         b.MailZipCd default "",
      PrimaryPhone:      b.PrimaryPhone default "",
      PrimaryEmail:      b.PrimaryEmail default "",
      NAICSCd:           b.NAICSCd as Number default 0,
      LegalOrgnztnCd:    b.LegalOrgnztnCd default "",
      BnkrptcyInd:       (b.BnkrptcyInd default "N") == "Y",
      ConvictdInd:       (b.ConvictdInd default "N") == "Y",
      PrevGovFinInd:     (b.PrevGovFinInd default "N") == "Y",
      VetCd:             b.VetCd default "",
      GndrCd:            b.GndrCd default "",
      EthnicCd:          b.EthnicCd default "",
      EmployeeSize:      if (b.EmployeeSize != null) (b.EmployeeSize as Number) else null,
      RevenueAmt:        if (b.RevenueAmt != null) (b.RevenueAmt as Number) else null,
      USCitznInd:        (b.USCitznInd default "N") == "Y",
      BirthDt:           if (b.BirthDt != null) (b.BirthDt as Date {format: "yyyy-MM-dd"} as String) else null,
      AlienRgstrtnNmb:   b.AlienRgstrtnNmb default ""
    },
    principals: principalsList map (p) -> {
      BusinessPersonInd:  p.BusinessPersonInd default "",
      TaxId:              p.TaxId default "",
      FirstName:          p.FirstName default "",
      LastName:           p.LastName default "",
      MiddleInitial:      p.MiddleInitial default "",
      OwnershipPct:       p.OwnershipPct as Number default 0,
      PhysStrtName1:      p.PhysStrtName1 default "",
      PhysCityName:       p.PhysCityName default "",
      PhysStCd:           p.PhysStCd default "",
      PhysZipCd:          p.PhysZipCd default "",
      BirthDt:            if (p.BirthDt != null) (p.BirthDt as Date {format: "yyyy-MM-dd"} as String) else null,
      USCitznInd:         (p.USCitznInd default "N") == "Y",
      VetCd:              p.VetCd default "",
      ConvictdInd:        (p.ConvictdInd default "N") == "Y",
      FedEmplyAffiltInd:  (p.FedEmplyAffiltInd default "N") == "Y",
      GndrCd:             p.GndrCd default "",
      EthnicCd:           p.EthnicCd default ""
    },
    guarantors: guarantorsList map (g) -> {
      BusinessPersonInd: g.BusinessPersonInd default "",
      TaxId:             g.TaxId default "",
      (BusinessName: g.BusinessName) if (!isEmpty(g.BusinessName default "")),
      (FirstName: g.FirstName) if (!isEmpty(g.FirstName default "")),
      (LastName: g.LastName) if (!isEmpty(g.LastName default "")),
      GuarTypeCD:        g.GuarTypeCD default "",
      GuarAmt:           g.GuarAmt as Number default 0,
      GuarPct:           g.GuarPct as Number default 0,
      PhysStrtName1:     g.PhysStrtName1 default "",
      PhysCityName:      g.PhysCityName default "",
      PhysStCd:          g.PhysStCd default "",
      PhysZipCd:         g.PhysZipCd default ""
    },
    collateral: collateralList map (c) -> {
      CollateralSequenceNmb: c.CollateralSequenceNmb as Number default 0,
      TypCd:                 c.TypCd as Number default 0,
      SubtypCd:              c.SubtypCd as Number default 0,
      DescriptionTxt:        c.DescriptionTxt default "",
      MrktValuAmt:           c.MrktValuAmt as Number default 0,
      MrktValuDt:            if (c.MrktValuDt != null) (c.MrktValuDt as Date {format: "yyyy-MM-dd"} as String) else null,
      MrktValuSourcCd:       c.MrktValuSourcCd as Number default 0,
      LienPosition:          c.LienPosition default "",
      SecurityAmt:           c.SecurityAmt as Number default 0,
      StrtName1:             c.StrtName1 default "",
      CityName:              c.CityName default "",
      StCd:                  c.StCd default "",
      ZipCd:                 c.ZipCd default "",
      StatusCd:              c.StatusCd as Number default 0,
      InsFloodInd:           (c.InsFloodInd default "N") == "Y",
      InsRealEstHazInd:      (c.InsRealEstHazInd default "N") == "Y",
      InsPerPropHazInd:      (c.InsPerPropHazInd default "N") == "Y"
    },
    // Q7: group flat LEFT JOIN result by DisbSeqNmb, nest payment rows
    // Filter disbPayments where PaymentAmt IS NOT NULL (replicates legacy sub-query filter)
    disbursements: (disbRaw groupBy $.DisbSeqNmb) pluck (payments, seqNmb) -> {
      DisbSeqNmb:      payments[0].DisbSeqNmb as Number default 0,
      DisbAmt:         payments[0].DisbAmt as Number default 0,
      DisbDt:          if (payments[0].DisbDt != null) (payments[0].DisbDt as Date {format: "yyyy-MM-dd"} as String) else null,
      DisbClosingCode: payments[0].DisbClosingCode default "",
      UndisbAmt:       payments[0].UndisbAmt as Number default 0,
      disbPayments: (payments filter ($.PaymentAmt != null)) map (p) -> {
        PaymentAmt:  p.PaymentAmt as Number,
        PaymentDt:   if (p.PaymentDt != null) (p.PaymentDt as Date {format: "yyyy-MM-dd"} as String) else null,
        PaymentType: p.PaymentType default "",
        PayeeName:   p.PayeeName default "",
        ACHBankName: p.ACHBankName default ""
      }
    },
    interest: {
      IntrstRateTypCd:       interestRec.IntrstRateTypCd default "",
      BaseRateCd:            interestRec.BaseRateCd default "",
      SpreadPct:             interestRec.SpreadPct as Number default 0,
      FixedRatePct:          if (interestRec.FixedRatePct != null) (interestRec.FixedRatePct as Number) else null,
      CeilingPct:            if (interestRec.CeilingPct != null) (interestRec.CeilingPct as Number) else null,
      FloorPct:              if (interestRec.FloorPct != null) (interestRec.FloorPct as Number) else null,
      CalendarBasisCode:     interestRec.CalendarBasisCode default "",
      IntrstAccrualMethodCd: interestRec.IntrstAccrualMethodCd default "",
      // [GAP resolved] ETran.Interest.Phase has no InterestTbl column — defaulted to 1 per business confirmation
      Phase: 1
    },
    // ProceedOthTypTxt only emitted when non-empty (replicates legacy cfif LEN(TRIM()))
    useOfProceeds: proceedsList map (u) -> {
      ProceedTypCd:      u.ProceedTypCd default "",
      LoanProceedTypCd:  u.LoanProceedTypCd default "",
      ProceedAmt:        u.ProceedAmt as Number default 0,
      (ProceedOthTypTxt: u.ProceedOthTypTxt) if (!isEmpty(trim(u.ProceedOthTypTxt default "")))
    }
  },
  meta: {
    requestId:  correlationId,
    timestamp:  now() as String {format: "yyyy-MM-dd'T'HH:mm:ss'Z'"},
    apiVersion: "v1"
  }
}
