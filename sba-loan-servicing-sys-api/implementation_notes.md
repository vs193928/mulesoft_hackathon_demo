# Implementation Notes — sba-loan-servicing-sys-api

Generated from: `implementation_plan.md` (APPROVED 2026-06-28)

---

## Decisions Made During Code Generation

1. **DB Connector type — Generic, not SQL Server native**
   Used `db:generic-connection` with `com.microsoft.sqlserver.jdbc.SQLServerDriver` rather than a Mule-native SQL Server connection type. This matches the reference pom pattern and gives explicit control over the JDBC URL (host, port, database name) as separate config properties.

2. **Scatter-Gather variable scoping**
   Each Scatter-Gather route stores its query result in a named variable (`vars.borrowers`, `vars.principals`, etc.) immediately after the `db:select`. The `build-response.dwl` reads exclusively from `vars.*` — never from `payload` — to avoid scatter-gather result merging conflicts.

3. **resolvedLoanAppNmb fallback in Q2 path**
   When `loanNumber` is the input (Q1 skipped), `vars.resolvedLoanAppNmb` is initialised to `null` before Q2. After Q2 returns, it is set to `payload[0].LoanAppNmb`. The DataWeave expression `vars.resolvedLoanAppNmb default payload[0].LoanAppNmb` handles both paths cleanly.

4. **Interest.Phase defaulted to 1**
   Per Section 14b GAP resolution: `InterestTbl` has no `Phase` column. Hardcoded `Phase: 1` in `build-response.dwl` with an inline comment marking the gap resolution.

5. **Error types**
   Custom error types `APP:BAD_REQUEST` and `APP:NOT_FOUND` are used for business-logic errors (validation, loan not found). These are caught by specific `on-error-propagate` handlers in the global error handler, returning 400 and 404 respectively.

6. **MUnit `expectedErrorType`**
   Tests TC03–TC07 use `expectedErrorType` on the `<munit:test>` element to assert that a specific error is raised. This is the correct MUnit 3.x pattern for testing flows that raise errors.

7. **CancelReasonCd / CancelDt conditional emission**
   Implemented exactly per legacy `cfif LEN(TRIM(qLoan.CancelReasonCd))` using DataWeave `(!isEmpty(loan.CancelReasonCd default ""))`. Both fields are omitted entirely when CancelReasonCd is empty — not set to null.

8. **ProceedOthTypTxt conditional emission**
   Implemented exactly per legacy `cfif LEN(TRIM(qUopLocal.ProceedOthTypTxt))` using DataWeave `(!isEmpty(trim(u.ProceedOthTypTxt default "")))`.

---

## Dependencies Required (already in pom.xml)

| GroupId | ArtifactId | Version | Scope |
|---|---|---|---|
| `org.mule.modules` | `mule-apikit-module` | `1.11.16` | mule-plugin |
| `org.mule.connectors` | `mule-http-connector` | `1.11.1` | mule-plugin |
| `org.mule.connectors` | `mule-db-connector` | `1.14.14` | mule-plugin |
| `org.mule.connectors` | `mule-sockets-connector` | `1.2.7` | mule-plugin |
| `com.mulesoft.modules` | `mule-secure-configuration-property-module` | `1.2.7` | mule-plugin |
| `com.microsoft.sqlserver` | `mssql-jdbc` | `12.4.2.jre11` | jar (sharedLibrary) |
| `com.mulesoft.munit` | `munit-runner` | `3.3.0` | mule-plugin / test |
| `com.mulesoft.munit` | `munit-tools` | `3.3.0` | mule-plugin / test |

**Exchange dependency** (RAML spec):
- `d0bdc583-272a-429e-ae0f-e08b36c7581f:sba-loan-servicing-sys-api:1.0.2:raml:zip`

---

## Missing Config to Fill Before Running

The following placeholders in the YAML config files must be replaced before deploying:

| File | Key | What is needed |
|---|---|---|
| `config-dev.yaml` | `db.catweb.url` | JDBC URL for catweb SQL Server dev instance |
| `config-qa.yaml` | `db.catweb.url` | JDBC URL for catweb SQL Server QA instance |
| `config-uat.yaml` | `db.catweb.url` | JDBC URL for catweb SQL Server UAT instance |
| `config-dev.yaml` | `api.id` | API Manager instance ID after Omni Gateway setup (Section 10) |
| `config-qa.yaml` | `api.id` | API Manager instance ID for QA |
| `config-uat.yaml` | `api.id` | API Manager instance ID for UAT |
| `config-*-secure.yaml` | All `![enc_*]` values | Encrypt actual credentials with secure.key before deploying |

`secure.key` is passed as a JVM arg at deploy time: `-Dsecure.key=<key>` — never stored in a file.

---

## CloudHub 2.0 Deployment

```bash
# Deploy to Dev (Anypoint CLI v4)
anypoint-cli-v4 runtime-mgr application deploy \
  --environment "Dev" \
  --businessGroup "CAFS" \
  --runtime "4.11.2" \
  --workers 1 \
  --workerSize "0.1 vCores" \
  --region "usa-e1" \
  --property "env=dev" \
  --property "secure.key=<SECURE_KEY>" \
  sba-loan-servicing-sys-api-dev \
  target/sba-loan-servicing-sys-api-1.0.0-SNAPSHOT-mule-application.jar
```

After deployment, complete Omni Gateway setup per `implementation_plan.md` Section 10.

---

## Test Coverage

12 MUnit test cases covering:
- TC01: Happy path by loanApplicationNumber (full data)
- TC02: Happy path by loanNumber (Q1 skipped, RevolvingInd Y→true)
- TC03: Both identifiers → 400 MISSING_IDENTIFIER
- TC04: Neither identifier → 400 MISSING_IDENTIFIER
- TC05: Invalid loanApplicationNumber format → 400 INVALID_APP_NUMBER
- TC06: Invalid loanNumber format → 400 INVALID_LOAN_NUMBER
- TC07: Q1 returns no rows → 404 LOAN_NOT_FOUND
- TC08: Q2 returns no rows → 404 LOAN_NOT_FOUND
- TC09: Cancelled loan — CancelReasonCd + CancelDt emitted
- TC10: Null PaymentAmt → empty disbPayments array
- TC11: DB connectivity failure → 502
- TC12: Y/N boolean conversion (BnkrptcyInd Y→true, ConvictdInd N→false, SoldSecMarketInd Y→true)
