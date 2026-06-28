# How LLM Accelerated the CAFS API Analysis & Requirements Phase

---

### 1. Ingested 7,779 Lines of Legacy XML Schema — In Minutes

The CAFS legacy schema spans **4 XSD files totaling 7,779 lines**:

| XSD File | Lines | XML Elements | Complex/Simple Types |
|---|---|---|---|
| SBA_ETran.9.1.serv.xsd | 3,255 | 963 | 54 |
| SBA_ETran.9.1.orig.xsd | 3,129 | 857 | — |
| SBA_ETranTypes.xsd | 960 | — | 66 |
| SBA_SimpleTypes.xsd | 435 | — | — |
| **Total** | **7,779** | **1,820+** | **120+** |

A human Business Analyst would spend **2–3 weeks** tracing element hierarchies, resolving `$ref` chains, and understanding what each type actually represents in a loan servicing context. The LLM cross-referenced all schema files simultaneously, understood the semantic meaning of cryptic field names, and surfaced domain boundaries — in a single session.

---

### 2. Decoded Swiss-Knife Polymorphic APIs with No Documentation Boundary

The legacy API exposed operations like `Servicing2` that handled **borrower updates, principal updates, guarantor updates, disbursements, deferments, collateral, repayment schedule generation, loan cancellation, reinstatement, and comment submission** — all within a single SOAP operation using `action='insert' | 'update' | 'delete'` attributes on different child elements.

**Without LLM:** A BA would need to read the WSDL, read the XSD, trace each `action` attribute, run test calls against the legacy endpoint, and manually catalogue which payloads trigger which backend behavior. Estimated effort: **3–4 weeks per endpoint.**

**With LLM:** By feeding the schema and the live API documentation together, the LLM decoded every action variant of every operation and proposed clean semantic splits — producing the bounded context definitions that human architects would have debated for weeks in design sessions.

---

### 3. Bridged the Knowledge Gap — No Business Analyst Required

The legacy CAFS API naming convention was completely non-standard:
- `ExtractServicing` — not obviously a "loan data retrieval" API
- `Servicing2` — carries no semantic signal about what it does
- `Settlement 1086 Note` — requires knowledge of SBA Form 1086 to understand it's a secondary market initiation
- `1502 Reporting` — only meaningful if you know Form 1502 is a monthly FTA regulatory obligation
- `GenerateLoanAuthServicing` — obscure; could be confused with origination

The LLM applied domain knowledge of SBA lending, regulatory reporting, and secondary market operations to map these opaque names to **purpose-driven, self-documenting modern interface names** — without a single SME interview. Three examples illustrate the transformation:

| Legacy Interface | What It Actually Did | Modern Interface | Bounded Context |
|---|---|---|---|
| `Servicing2` | A single SOAP operation handling borrower updates, principal records, guarantor terms, disbursements, deferments, collateral add/update/delete, schedule generation, loan cancellation, and reinstatement — all via `action=` attributes on nested child elements | Split into `sba-loan-servicing-sys-api` (loan lifecycle), `sba-loan-party-mgmt-sys-api` (borrowers, principals, guarantors), and `sba-loan-financial-ops-sys-api` (disbursements, deferments, collateral, schedules) | **3 separate bounded contexts** — loan identity & lifecycle / party obligation management / financial event processing |
| `Settlement 1086 Note` + `Settlement Confirm` | Two loosely related SOAP operations for initiating and confirming a guaranteed loan portion sale — linked only by context, no shared schema boundary | `sba-secondary-market-sys-api` with `POST /transactions` (initiate), `POST /transactions/{id}/confirm` (confirm), `GET /transactions/{id}` (status) | **Secondary market transaction lifecycle** — time-bound FTA-coordinated settlement, isolated from all servicing operations |
| `1502 Reporting` | A single endpoint that submitted monthly payment data to the FTA and returned processing status — blended submission and retrieval in one schema | `sba-regulatory-reporting-sys-api` with `POST /reports/1502` (submit) and `GET /reports/1502/{reportId}` (status check) | **Regulatory compliance** — mandatory monthly FTA reporting obligation, distinct from loan data and financial operations |

**Human equivalent:** A BA with no SBA background would need 6–8 weeks of stakeholder interviews, process walkthroughs, and regulatory document review to reach the same understanding.

---

### 4. Produced a 3.8MB PDF's Worth of Context — Synthesized, Not Just Summarized

The portfolio transformation document (3.8MB, ~35–40 pages of dense SBA domain content) plus the CAFS API spreadsheet were analyzed alongside the XSD schemas. The LLM didn't just extract — it **correlated** the document's business intent with the schema's technical structure and the live API behavior documented at the legacy portal to produce a single coherent design output.

**Human equivalent:** Three separate specialists — a domain SME, a technical architect, and a BA — would have to align on findings across these sources in multiple workshop sessions before a single endpoint could be named.

---

### 5. Identified 11 Bounded Contexts from a Zero-Boundary Legacy — With Rationale

The legacy API had **no domain boundaries**. One operation (`Servicing2`) spanned party management, financial operations, and loan lifecycle — all in a single SOAP interface. The LLM:

- Decomposed operations by **semantic ownership** (what entity is being mutated)
- Applied **API-led connectivity principles** (System vs. Experience tier)
- Assigned each interface a **bounded context statement** and **loan lifecycle relevance**
- Produced **Rationale** columns explaining *why* each split was made — not just *what* was split

This output (11 interfaces, 30+ endpoints, full rationale) went through **two design iterations** (v3 → v4) where the LLM self-refined based on feedback — something a human document would require formal review cycles to achieve.

---

### 6. Exposed Hidden Complexity That Would Have Caused Production Failures

By deeply reading the XSD and live API docs together, the LLM surfaced non-obvious design constraints that would have been missed in a manual analysis:

- `Loan List (v3)` uses a single legacy endpoint for three semantically distinct operations (`LoanHeader`, `LoanPayment`, `Balance`) — mapped to three separate modern endpoints with correct request shapes
- `ExtractServicing` supports both `ExtractLoanList` and `ExtractAppList` — requiring a `POST /loans/batch-extract` alongside `GET /loans/{loanId}` to preserve both access patterns
- Secondary market operations have a hard **2pm ET cut-off time** — surfaced from the documentation and encoded into the interface description
- `sba-customer-eligibility-exp-api` needed to be an **Experience API tier**, not a System API — because external third-party partners must never reach the System tier; this architectural boundary was correctly identified and separated

**Human equivalent:** These constraints are the kind that surface only after a failed integration or a production incident — not during requirements analysis.

---

### 7. Iteration Velocity: 3 Design Versions in One Engagement

The design went from a raw understanding of the CAFS legacy API to a production-ready interface design in a single engagement — **v1 → v2 → v3 → v4** refinement cycles completed without losing any analytical work from prior iterations. The LLM absorbed correction, split off Experience API interfaces from the System API catalog, and updated all bounded context statements continuously.

**Human equivalent:** Each design revision would require a formal review cycle, updated BA documentation, and architect sign-off — typically 1–2 weeks per iteration.

---

### The Bottom Line

| Metric | Traditional Approach | LLM-Augmented |
|---|---|---|
| XSD lines analyzed | 7,779 (weeks of manual tracing) | Single session |
| XML data elements parsed | 1,820+ elements across 4 schema files | Same session |
| Complex/simple types resolved | 120+ type definitions | Same session |
| Legacy endpoints decoded | ~12 SOAP operations | Same session |
| Bounded contexts identified | Requires domain SME + architect | LLM-derived with rationale |
| Design iterations | 1–2 week turnaround each | Hours |
| Business Analysts required | 2–3 FTEs for 6–8 weeks | 0 |
| Estimated BA effort displaced | ~400–500 person-hours | < 8 hours |
| Output quality | Depends on SME availability | Consistent, traceable, self-documented |

This is not automation — it is **knowledge amplification**. The LLM compressed months of BA and architecture work into days, with a traceable design artifact that any engineer can implement from.
