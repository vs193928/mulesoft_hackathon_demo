# Exchange Publish Recipe — RAML API Assets

## What worked (proven 2026-06-28)

Publishing a RAML to Exchange v1 requires a ZIP containing the main RAML, its lib/ and examples/,
plus ALL dependency exchange_modules bundled physically inside the ZIP.
Exchange validates the example against all type constraints at upload time.

## Bundle structure (exact)

```
<asset-root>/
  extract-servicing-api.raml         ← mainFile
  lib/
    extract-servicing-types.raml
  examples/
    extract-servicing-response-example.raml   ← must be a validated JSON example
  exchange.json
  exchange_modules/
    d0bdc583-272a-429e-ae0f-e08b36c7581f/
      sba-api-core/1.0.0/
        core.raml
        README.md                    ← required! core.raml references it
        examples/
          HealthResponse.raml
          Http400Response.raml
          ... (all examples from fat ZIP)
      sba_etran_complex_types/1.0.2/
        sba_etran_complex_types.raml
      sba_etran_commons_library/1.0.0/
        sba_etran_commons_library.raml
```

## How to build it (shell commands)

```bash
# 1. Get token
TOKEN=$(curl -s -X POST "https://anypoint.mulesoft.com/accounts/api/v2/oauth2/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials&client_id=ccd1782afc5e408592cfa1caf9a85700&client_secret=f1a8343c755E460C86dAe985aA8B7d8c" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

# 2. Download dependency fat ZIPs from Exchange
curl -s "https://anypoint.mulesoft.com/exchange/api/v2/assets/d0bdc583-.../sba-api-core/1.0.0" \
  -H "Authorization: Bearer $TOKEN" | python3 -c "..." # extract fat-raml-fragment URL
# then curl -o /tmp/sba-api-core-fat.zip <URL>
# repeat for sba_etran_complex_types/1.0.2

# 3. Assemble bundle
mkdir -p /tmp/bundle
# copy main RAML files (from development/servicing-2/sba_elend_servicing_sys_api/)
# unzip fat ZIPs into exchange_modules/ subdirs
# write exchange.json

# 4. Zip and publish
cd /tmp/bundle
zip -r /tmp/asset.zip . --exclude "*.DS_Store"
curl -X POST "https://anypoint.mulesoft.com/exchange/api/v1/assets" \
  -H "Authorization: Bearer $TOKEN" \
  -F "organizationId=d0bdc583-272a-429e-ae0f-e08b36c7581f" \
  -F "groupId=d0bdc583-272a-429e-ae0f-e08b36c7581f" \
  -F "assetId=<asset-id>" \
  -F "version=<semver>" \
  -F "name=<display name>" \
  -F "classifier=raml" \
  -F "apiVersion=v1" \
  -F "mainFile=<main-raml-filename>" \
  -F "asset=@/tmp/asset.zip;type=application/zip"

# 5. Verify
curl -s "https://anypoint.mulesoft.com/exchange/api/v2/assets/d0bdc583-.../<assetId>/<version>" \
  -H "Authorization: Bearer $TOKEN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('status'))"
```

## Critical rules

1. **Always use existing validated RAML** from `development/servicing-2/sba_elend_servicing_sys_api/`
   — do NOT hand-craft a new example from legacy XML. ETran types have strict number/date-only constraints.

2. **Include README.md** from sba-api-core fat ZIP — `core.raml` references it and Exchange will reject without it.

3. **Exchange validates the example JSON** against all type constraints. ETran type gotchas:
   - `NAICSCd` → `number` (not string)
   - `SBAServicingOffice` → `number` (not string)
   - All dates → `date-only` format `"YYYY-MM-DD"` (not ISO datetime)
   - `TypCd`, `SubtypCd`, `MrktValuSourcCd`, `StatusCd` in Collateral → `number`
   - `Interest.Phase` → required `number`
   - `Loan.LoanReason`, `Loan.NonStandardTextSeq` → required `number`
   - `DisbPayment.DisbSeqNmb`, `.PayeeStrtName1`, `.PayeeCityName` → required

4. **Use the fat-raml-fragment ZIP** (not raml-fragment) — it contains all transitive deps.

5. **409 on publish** = version already exists. Automatically bump the patch version (1.0.0 → 1.0.1 → 1.0.2) and retry — no need to ask the user.

## Existing Exchange dependencies (CAFS org)

| Asset | Version | Purpose |
|---|---|---|
| `sba-api-core` | `1.0.0` | Core traits (ClientIdEnforcement, HealthCheck, error types) |
| `sba_etran_complex_types` | `1.0.2` | All ETran domain types (Loan, Borrower, etc.) |
| `sba_etran_commons_library` | `1.0.0` | Base primitive types (SBA_Money, SBA_Year, etc.) |

## Published assets

| Asset ID | Version | Exchange URL |
|---|---|---|
| `sba-loan-servicing-sys-api` | `1.0.0` | Pre-existing |
| `sba-loan-servicing-sys-api` | `1.0.1` | Published 2026-06-28 (hackathon demo — deleted for re-demo) |
| `sba-loan-servicing-sys-api` | `1.0.2` | Published 2026-06-28 (hackathon demo) |
| `sba-loan-servicing-sys-api` | `1.0.3` | **Use this version for next publish** |
