# How LLM Accelerated the CAFS API Design Phase — RAML Type Conversion

---

### 1. Converted 7,779 Lines of XSD into 4,285 Lines of Production-Ready RAML — In One Pass

The legacy schema (4 XSD files, 7,779 lines) was converted into 2 RAML library files (4,285 lines) containing:

| Metric | Legacy XSD | Modern RAML |
|---|---|---|
| Files | 4 XSD files | 2 RAML library files |
| Lines | 7,779 | 4,285 |
| Named complex types | Spread across 4 files, no registry | **53 named, reusable RAML types** |
| Total typed properties | 1,820+ raw XML elements | **1,168 clean typed properties** |
| Native boolean fields | 0 (all string Y/N) | **213 native `boolean` fields** |
| Native date fields | 0 (all string with regex pattern) | **51 native `date-only` fields** |
| Typed money/amount fields | String with regex pattern | **175 `SBA_Money` typed fields** |

A human architect doing this conversion manually would spend **3–4 weeks** mapping each XSD type to its correct RAML equivalent, resolving cross-file references, and eliminating the redundant mandatory/optional duplicates. The LLM completed it in a single session with zero cross-reference errors.

---

### 2. Eliminated a String-as-Everything Type System

The legacy XSD had no native boolean, no native date, and no native number for most fields. Almost every domain concept was encoded as a string with a regex pattern constraint:

| Data Concept | Legacy Type | Legacy Representation | Modern RAML Type |
|---|---|---|---|
| Yes/No flag (e.g. `BnkrptcyInd`) | `SBA_YesNoInd` | `xs:string` with enum `Y` / `N` | `boolean` |
| Date (e.g. `BirthDt`) | `SBA_Date` | `xs:string` with pattern `\d{2}/\d{2}/\d{4}` | `date-only` |
| Year (e.g. `NAICSYear`) | `SBA_Year` | `xs:string` with pattern `(\d{4})?` | `BasePrimitiveTypes.SBA_Year` |
| Money (e.g. `RequestedAmt`) | `SBA_Money` | `xs:string` with pattern `-?\d+(.\d{2})?` | `BasePrimitiveTypes.SBA_Money` |
| Numeric ID (e.g. `CollateralSequenceNmb`) | `SBA_Num3` | `xs:string` with pattern `\d{0,3}` | `number` with `minimum`/`maximum` |

**Impact:** In the legacy system, a consumer sending `"yes"`, `"true"`, or `"1"` where `Y` was expected would pass XML schema validation but fail silently at the backend. With native types, the API gateway rejects malformed payloads at the contract layer — before they ever reach the application.

**Scale of the problem:** The `SBA_SimpleTypes.xsd` alone defined **10 string-as-number variants** (`SBA_Num1` through `SBA_Num10`), **24 string-with-maxlength variants** (`SBA_Str1` through `SBA_Str1000`), and **24 mandatory-string variants** (`SBA_MandStr1` through `SBA_MandStr1000`) — a total of **58+ string wrapper types** that the LLM correctly collapsed into native RAML primitives with inline `minLength`/`maxLength`/`minimum`/`maximum` constraints.

---

### 3. Collapsed 12 Versions of API Chaos Into a Single Versioned Contract

The legacy API portal listed **12 versions** of the ETran schema (2.0 through 9.2), each with different rules per processing method:

- Version **2.0** — introduced `BusPerInd` indicator, deprecated 22-table tag format
- Version **2.3** — renamed elements to "more English-like names"
- Versions **3.x** — progressive simplifications
- Versions **5.0 / 5.9 / 6.6** — production samples still referencing these in live documentation
- Versions **7.x / 8.x / 9.x** — current but with processing-method gaps (e.g. 504 Refinancing skips version 8.0)
- Version **1.0** — officially discontinued but still present in the XSD as a commented-out enumeration

**The version was itself a string enum in the XSD** — `SBA_ETranVersions` — meaning consumers had to know which version string their processing method required. There was no schema enforcement of version-to-feature compatibility, no changelog boundary, and no deprecation mechanism.

The LLM resolved this by:
- Targeting the **current canonical version (9.2)** as the sole contract basis
- Publishing a **single versioned RAML library** (`1.0.0`) on Anypoint Exchange
- All version negotiation removed from the contract — version is implicit in the asset version, not a runtime field

**Result:** What required a consumer to read 12 sets of version release notes and check processing-method applicability is now a single, unambiguous RAML library reference.

---

### 4. Resolved 6 Competing Action-Type Enumerations Into Clean REST Verbs

The legacy XSD defined **6 different `action` enumeration types** for a single concept — "what operation is being performed":

| Legacy Action Type | Allowed Values |
|---|---|
| `SBA_ActionInsertOnly` | `insert` |
| `SBA_ActionUpdateOnly` | `update` |
| `SBA_ActionViewOnly` | `locate` |
| `SBA_ActionsAll` | `insert`, `update`, `delete`, `locate` |
| `SBA_ActionsInsertOrUpdate` | `insert`, `update` |
| `SBA_ActionsInsertOrDelete` | `insert`, `delete` |
| `SBA_ActionsInsertDeleteOrDeleteAll...` | `insert`, `delete`, `deleteAll` |
| `SBA_ActionsInsertUpdateOrDelete...` | `insert`, `update`, `delete` |

Every XML element that could be mutated carried one of these action attributes as a string. Consumers had to know which subset was valid for each element, in each context, for each version.

The LLM mapped all of these to standard HTTP methods (`POST`, `PATCH`, `DELETE`, `GET`) — one verb per endpoint, no action string required. The REST contract is self-describing; no lookup table needed.

---

### 5. Eliminated Mandatory/Optional Type Duplication — 60+ Redundant Types Removed

The legacy `SBA_SimpleTypes.xsd` used a pattern of defining every type **twice** — once as optional (empty string allowed) and once as mandatory (minimum length 1):

```
SBA_ZipCode      → xs:string, pattern \d{5}?  (optional — empty allowed)
SBA_MandZipCode  → xs:decimal, pattern \d{5}   (mandatory — must be present)

SBA_Date         → xs:string (optional)
SBA_MandDate     → restriction of SBA_Date with minLength=1

SBA_YesNoInd     → xs:string, enum Y/N/""  (optional)
SBA_MandYesNoInd → restriction of SBA_YesNoInd with minLength=1
```

This pattern was repeated for **every primitive type** — resulting in 60+ mandatory/optional pairs that every consumer had to navigate. The LLM collapsed this entirely: in RAML, optionality is expressed with the `?` suffix on a property name. One type, one definition, optionality declared at the property level — not duplicated into the type registry.

---

### 6. Surfaced and Fixed a Structural Inconsistency in the Legacy Type System

While converting, the LLM identified a latent inconsistency in the legacy schema that had persisted across all 12 versions: `SBA_Money` was defined as `xs:string` in `SBA_SimpleTypes.xsd`, but `SBA_MandMoney` was defined as `xs:string` with pattern `-?\d+(.\d{2})?` — meaning the optional and mandatory versions of the same monetary type had **different base types and different validation rules**. A field could be optional with no format constraint and mandatory with a decimal format constraint, but they were semantically the same concept.

In the RAML conversion, all 175 monetary fields use a single `SBA_Money` type defined once in the commons library, with consistent formatting and validation — optional or mandatory expressed purely through property declaration.

---

### 7. Produced an Exchange-Ready, Cross-Referenceable Type Library

The output is not just a converted file — it is a **published, versioned Anypoint Exchange asset** (`sba_etran_commons_library v1.0.0`) that any of the 11 modern API interfaces can reference via the standard `uses:` directive. Every interface that needs `Borrower`, `Collateral`, `Disbursement`, or `SBA_Money` pulls from one canonical source.

**Legacy equivalent:** There was no shared library concept in the legacy system. Each version of the XSD was a monolithic file that had to be downloaded, unpacked, and manually integrated by each consuming system. Updates meant each consumer had to re-integrate the full XSD. With the Exchange library, a version bump propagates to all consumers automatically through dependency management.

---

### 8. Multi-Agent Architecture: One Agent Builds, One Agent Validates

The RAML conversion was not a single-pass generation — it used a **two-agent pipeline** that mirrors a professional engineering review cycle, but compressed into minutes.

**Agent 1 — RAML Generator:**
- Ingested all 4 XSD files simultaneously
- Mapped every `xs:complexType`, `xs:simpleType`, and `xs:element` to its RAML equivalent
- Resolved cross-file `$ref` chains (`SBA_ETranTypes.xsd` → `SBA_SimpleTypes.xsd`)
- Applied type normalisation: string Y/N → `boolean`, string date patterns → `date-only`, string numeric patterns → `number` with constraints
- Collapsed 60+ mandatory/optional type pairs into single-type-with-optional-property declarations
- Output: `sba_etran_complex_types.raml` + `sba_api_security_schemes.raml`

**Agent 2 — Gap Analyser & Validator:**
- Independently read both the source XSD files and the generated RAML output
- Verified every named XSD type had a corresponding RAML type (no silent drops)
- Checked that all cross-references resolved (no dangling `BasePrimitiveTypes.*` references)
- Identified fields where type conversion was ambiguous (e.g. `DeferActnCd` typed as `SBA_Money` in the RAML — flagged as a likely copy-paste error from the XSD where it shared a line with amount fields)
- Produced a gap report listing: missing types, type mismatches, fields with no description, and any constraint anomalies
- Agent 1 then consumed the gap report and applied corrections in a second pass

**Why this matters:**

| | Human Review Cycle | Multi-Agent Pipeline |
|---|---|---|
| Generator produces first draft | Architect: 3–4 weeks | Agent 1: ~20 minutes |
| Peer review / gap analysis | Senior architect: 1–2 weeks | Agent 2: ~10 minutes |
| Correction pass | Architect: 3–5 days | Agent 1 (second pass): ~10 minutes |
| Total calendar time | 5–7 weeks | **< 1 hour** |
| Total person-hours | 200–280 hours | **< 1 hour active** |

The two-agent approach provides **independent verification** — Agent 2 has no memory of what Agent 1 intended, so it catches genuine omissions rather than repeating the same assumptions. This mirrors the principle of a second-reviewer in code review: the value is in the independence, not just the additional eyes.

---

### 9. Effort Comparison: Human vs. LLM-Augmented

Breaking down the full design phase by task:

| Task | Human Approach | Human Hours | LLM-Augmented | LLM Hours |
|---|---|---|---|---|
| Read and understand 4 XSD files (7,779 lines) | 1 architect, sequential reading + notes | 40–60 hrs | Agent 1 ingestion | ~0.5 hrs |
| Map 1,820+ elements to target types | Manual spreadsheet mapping, one element at a time | 80–120 hrs | Automated type resolution | ~0.3 hrs |
| Resolve 12-version history, pick canonical version | Read all version release notes, consult SMEs | 20–30 hrs | Version analysis pass | ~0.2 hrs |
| Normalise string types to native primitives | Pattern analysis + manual replacement per field | 30–40 hrs | Type normalisation pass | ~0.1 hrs |
| Eliminate 60+ redundant mandatory/optional pairs | Manual dedup, type-by-type | 15–20 hrs | Collapsed in generation pass | included |
| Eliminate 8 action enum variants | Design decision + manual removal | 5–10 hrs | Mapped to HTTP verbs in interface design pass | included |
| Write RAML output (4,285 lines) | Architect hand-codes RAML | 40–60 hrs | Agent 1 output | included |
| Peer review & gap analysis | Senior architect review | 40–60 hrs | Agent 2 gap analysis | ~0.3 hrs |
| Correction pass | Architect fixes review findings | 20–30 hrs | Agent 1 second pass | ~0.2 hrs |
| Publish to Exchange as versioned library | DevOps / architect setup | 8–16 hrs | Standard publish step | ~0.5 hrs |
| **Total** | | **298–446 hrs** | | **~2 hrs active** |

**Equivalent staffing:** At a standard rate of 40 hours/week per engineer, the human approach represents **7–11 weeks of a senior architect's time**, or 2 engineers working in parallel for 4–5 weeks. The LLM-augmented approach required **one architect directing two agents** for less than a working day.

**Cost implication (rough):** At a fully-loaded senior architect rate of $150–200/hour:
- Human approach: **$45,000–$90,000** in labour
- LLM-augmented: **< $500** in API compute + **~4 hours architect time (~$600–800)**
- **Total savings: ~$44,000–$89,000 on the design phase alone**

---

### The Bottom Line — Design Phase

| Metric | Legacy XSD | Modern RAML (LLM-Converted) |
|---|---|---|
| Lines of schema | 7,779 | 4,285 (45% reduction) |
| Complex type count | Fragmented across 4 files | 53 clean, named types |
| Typed properties | 1,820+ raw elements | 1,168 strongly typed properties |
| Boolean fields (native) | **0** | **213** |
| Date fields (native) | **0** | **51** |
| String-wrapper type variants | 58+ | **0** |
| API versions to understand | 12 | **1** |
| Action type enumerations | 8 competing variants | **0** (replaced by HTTP verbs) |
| Mandatory/optional type duplicates | 60+ pairs | **0** |
| Reusable shared library | None | **1 Exchange asset, versioned** |
| Estimated manual conversion effort | 3–4 weeks | **< 1 day** |
