Here’s a single, engineering-ready document that consolidates the **final tech architecture** for the Voice AI outbound agent (built first) and how it slots into your Solar CRM. It’s GCP-first, multi-tenant, DPDP-compliant, and optimized for low-latency conversational calling in India with Twilio.

---

# 0) Objectives & Non-Functional Requirements

* **Primary goal:** Automated outbound qualification of social-media leads; seamless handoff to human reps.
* **Latency:** conversational turn ≤ **350 ms** p95 (user stops → AI starts speaking).
* **Availability:** **99.9%** platform SLO (voice runtime ≥ 99.5%).
* **Scale:** burst to **10k concurrent** calls; sustained **1k CPS** campaign spikes with graceful degradation.
* **Data residency:** `asia-south1` (India) primary; DPDP compliant; purpose-bound storage; retention policies.
* **Security:** SSO/MFA; least-privilege IAM; RLS on Postgres; envelope encryption via KMS.
* **Observability:** end-to-end tracing across Telephony → ASR/LLM/TTS; SLO burn alerts; replayable call sessions.

---

# 1) High-Level Logical Architecture

```mermaid
flowchart LR
  A[Admin/Ops UI (Next.js)] -- OIDC/JWT --> G[API Gateway + WAF (Cloud Armor)]
  U[Lead Sources (Meta/Google/Web)] --> H[Lead Ingest Service]
  H --> P[(Postgres/RLS)]
  G --> B[Backend Microservices (Cloud Run)]
  subgraph Backend Services
    B1[Tenant Config & RBAC]
    B2[Lead/CRM Service]
    B3[Script & Persona Service]
    B4[Compliance & Auditing]
    B5[Scheduler & Handoff]
    B6[Analytics & A/B]
    B7[Summarization & Scoring]
    B8[Training Orchestrator]
    B9[Realtime Orchestrator (RTO)]
  end
  T[Twilio (SIP/Programmable Voice)] --- R[Realtime Gateway (Duplex WS/RTP)]
  R --> B9
  B9 <--> V1[ASR/LLM/TTS (OpenAI Realtime)]
  B9 <--> K[Knowledge/RAG (Pinecone + GCS Docs)]
  B9 --> Q[(Redis/Memorystore)]
  B9 --> E[(Pub/Sub Events)]
  E --> D[Dataflow/Workers]
  D --> W[(BigQuery Warehouse)]
  D --> S[(GCS: audio, transcripts)]
  B1 & B2 & B3 & B4 & B5 & B6 & B7 --> P
  A -. live monitor .-> B6
```

---

# 2) Core Components (Service-by-Service)

## 2.1 API Gateway & Edge

* **GCP API Gateway + Cloud Armor (WAF)**: JWT verification, IP allowlists, rate-limits, CORS.
* **OIDC/SAML SSO** via Google Workspace/Azure AD. Short-lived JWTs with `tenant_id`, `role`.

## 2.2 Frontends

* **Admin & Ops UI (Next.js + Tailwind + shadcn/ui)** on Firebase Hosting + CDN.

  * **AI Agent Setup** (Persona, Org Info, Pitch Templates, Workflow Builder).
  * **AI Call Monitor** (live tiles, transcript snippets, sentiment).
  * **Lead Detail → AI Interaction** panel (summary, transcript, consent, confidence).
  * **Analytics & A/B** dashboards (Looker Studio or custom charts).

## 2.3 Tenant Config & RBAC Service

* Multi-tenant registry; entitlements; feature flags.
* Roles: `ORG_ADMIN`, `SALES_MANAGER`, `ANALYST`, `QA`, `AGENT`, `READ_ONLY`.
* Stores call windows, consent copy, locale packs, DNC lists.

## 2.4 Lead/CRM Service

* Social lead ingest (Meta/Google) via webhooks.
* Lead state machine: `NEW → DIALING → CONTACTED → QUALIFIED/UNQUALIFIED/RETRY`.
* Human handoff creation (assignment + CRM activity + notifications).
* Optional connectors (Salesforce/Zoho/HubSpot) pluggable later.

## 2.5 Script & Persona Service

* **Versioned** script graphs (nodes/edges + conditions).
* Persona & voice settings (tone sliders, locale, accent).
* Template library (Bill Saver / Rooftop Feasibility / Battery Add-on) with placeholders:
  `{{company_name}}`, `{{starting_price}}`, `{{region_subsidy}}`, `{{cta_link}}`.

## 2.6 Compliance & Auditing Service

* DPDP consent policies, call recording toggles, retention rules.
* DNC scrubbing, call-window enforcement.
* Consent receipts & **access audit logs** (playbacks/transcript views).

## 2.7 Scheduler & Handoff Service

* Books human callback/site-visit slots (Google/Microsoft calendars).
* Sends follow-ups (WhatsApp Cloud API/SMS) with templated messages.
* Assignment engine (round-robin, skill-based routing roadmap).

## 2.8 Analytics & A/B Service

* Real-time KPIs: connect %, qualification %, avg talk time, handoff success %.
* Phrase heatmaps, objection library, sentiment trends.
* Experiment definitions and uplift computation.

## 2.9 Summarization & Scoring Service

* Post-call worker: condenses transcript → `summary`, `qualification_score`, `sentiment`.
* Appends structured `slots_json` and outcomes to lead.

## 2.10 Training Orchestrator

* Human-in-the-loop QA tagging, suggested prompt/script improvements.
* Safe-promotion pipeline: lint (claims), sandbox calls, canary rollout, auto-rollback.

## 2.11 Realtime Gateway (Duplex Media)

* Bridges Twilio RTP/SIP to Realtime WS (bi-directional).
* **Barge-in**: keeps ASR running during TTS; cuts audio on user interruption.
* Jitter buffer, DTX/Opus handling; MOS estimation feed.

## 2.12 Realtime Orchestrator (RTO)

* Per-call **state machine** (consent → qualifiers → pitch → CTA → close).
* **Tool router** for structured actions:

  * `calc_savings`, `check_offer`, `schedule_meeting`, `crm_update`,
  * `send_followup_sms`, `mark_qualified`, `handoff_now`.
* **Guardrails**: locale policy, consent gate, claim verifier (against RAG snippets).
* **Hot caches**: persona preamble, objection macros, CTA templates in Redis.

## 2.13 Knowledge/RAG Layer

* **Pinecone** per-tenant namespace; doc embeddings from PDFs/FAQs/offers on GCS.
* Retrieval middleware with citation snippets; allow-listed claims → reduces hallucinations.

---

# 3) Data & Storage

* **OLTP:** Cloud SQL **Postgres** (HA, PITR) + **Timescale** for time-series metrics.

  * RLS enforced with `tenant_id` + `role`.
* **Cache:** Redis (MemoryStore) for call session state, token buckets, pre-baked prompts.
* **Warehouse:** **BigQuery** for BI, cohort and A/B analytics.
* **Object Storage:** **GCS** for audio, redacted transcripts (JSON), exports (Parquet).
* **Vector DB:** **Pinecone** for embeddings (per-tenant).
* **Events Backbone:** **Pub/Sub** topics for call events, lead lifecycle, analytics.

### 3.1 Core Tables (condensed)

* `tenants(id, name, region, plan, settings_json)`
* `users(id, tenant_id, email, role, sso_provider, disabled)`
* `leads(id, tenant_id, source, phone, locale, status, score, meta_json)`
* `scripts(id, tenant_id, version, graph_json, status, ab_experiment_id)`
* `calls(id, tenant_id, lead_id, script_version, start_ts, end_ts, outcome, quality_score, consent_flag)`
* `call_events(id, call_id, ts, type, payload_json)` // ASR partials, intents, tool_calls
* `transcripts(call_id, redacted_text, summary, sentiment, slots_json)`
* `consents(id, tenant_id, lead_id, call_id, statement, granted, ts)`
* `dnc(tenant_id, phone, source, added_ts)`
* `assignments(id, tenant_id, lead_id, assignee_user_id, type, due_ts, status)`
* `experiments(id, tenant_id, name, variants_json, status, metrics_json)`
* `audit_access(id, tenant_id, actor_user_id, resource, action, ts, meta_json)`

---

# 4) Event Model (Pub/Sub Topics)

* `call.events.raw` – low-level media/ASR/LLM/TTS markers.
* `call.events.semantic` – intents, slot updates, sentiment pulses.
* `lead.lifecycle` – created, updated, qualified, lost, handoff_created.
* `analytics.ingest` – denormalized call/lead snapshots for BQ.
* `training.labels` – QA tags, missteps, retrain suggestions.

**Schema rule:** all events include `tenant_id`, `call_id`, `lead_id` (when applicable), `ts`, and `v` (schema version).

---

# 5) Realtime Call Flow & Latency Budget

**Target:** ≤ **350 ms** p95 for a single turn (user → AI begins speaking).

1. **Audio in** (RTP) → **ASR partials**: 80–120 ms
2. **Early intent detection** in RTO: 30–60 ms (slot store + guardrails + tool hints)
3. **LLM turn planning** (`gpt-realtime`): 80–120 ms (with hot caches + pre-fetched RAG)
4. **TTS synth start**: 60–90 ms; stream first chunk; keep barge-in enabled
5. **Network + jitter** allowances: 30–50 ms

**Barge-in handling:** VAD + keyword triggers; truncate TTS buffer → brief acknowledge → answer.

---

# 6) External Integrations

* **Telephony:** Twilio (Programmable Voice). DLT/CLI registration; NDNC scrubbing.
* **Lead Sources:** Meta Lead Ads / Google Lead Form → webhook → Lead Ingest Service.
* **Calendars:** Google/Microsoft for human callbacks and site visits.
* **Messaging:** WhatsApp Cloud API/SMS for confirmations/reminders.
* **CRMs:** Salesforce/Zoho/HubSpot adapters (optional, behind interfaces).
* **Auth:** Google Workspace / SAML IdP for SSO.

---

# 7) LLM Placement (by function)

| Function                              | Model                                         | Mode             |
| ------------------------------------- | --------------------------------------------- | ---------------- |
| Live conversation                     | **OpenAI Realtime** / Realtime-mini           | Streaming duplex |
| Guardrails/policy prompts             | Prompt patterns + allow-listed claims checker | Inline in RTO    |
| Post-call summary/score               | **GPT-4-Turbo**                               | Async worker     |
| Template generation (admin)           | GPT-4-Turbo / 4o-mini                         | Sync API         |
| RAG answers (offers, subsidies)       | GPT-4-Turbo + Pinecone                        | Streaming hybrid |
| Batch analytics (phrases, objections) | GPT-4o-mini                                   | Nightly batch    |

---

# 8) Security, Privacy & Compliance (DPDP-Ready)

* **Identity:** SSO/MFA; short-lived JWTs; device posture checks for admin access.
* **Authorization:** RLS for tenant isolation; API gateway policy for route-level scopes.
* **Encryption:** TLS 1.2+; at-rest via KMS; field-level encryption for PII (phones, emails).
* **Consent:** Mandatory AI disclosure; per-call consent receipts; recording toggle per tenant.
* **DNC:** NDNC/DND scrub; hard stop outside call windows by locale.
* **Redaction:** PAN/Aadhaar/UPI detection; redact before warehouse ingestion.
* **Retention:** e.g., audio 90d, transcripts 180d, aggregated analytics retained; per-tenant overrides.
* **Audit:** Immutable access logs; exportable trails.

---

# 9) Observability & Ops

* **Tracing:** OpenTelemetry across Realtime Gateway ↔ RTO ↔ LLM/Tools ↔ DB.
* **Metrics:**

  * Conversational: turn latency, barge-in %, interruption recovery, sentiment drift.
  * Telephony: connect %, AMD, MOS, jitter/loss.
  * Biz: qualification %, handoff success %, SLA to human callback.
* **Alerts:** SLO burn rate, connect-rate drops, spike in consent failures, no-RAG hits, Twilio error codes.
* **Replays:** Deterministic replays (audio + events) to test new scripts/models.
* **Runbooks:** incident playbooks for Twilio failures, model timeouts, DB throttling, Pub/Sub backlog.

---

# 10) Deployment Topology & Environments

* **Compute:** Cloud Run (min instances warm for Realtime Gateway & RTO); autoscale on concurrency.
* **Network:** VPC with Private Service Connect for DB; egress via NAT; Cloud Armor at edge.
* **Data:** Cloud SQL Postgres (HA), Memorystore Redis, BigQuery, GCS, Pinecone managed.
* **CI/CD:** GitHub Actions/Cloud Build → Artifact Registry → Cloud Run with canary (5%→25%→100%).
* **Envs:** `dev` (ephemeral), `staging` (DLT sandbox numbers), `prod` (DLT registered).

---

# 11) Public/Private APIs (initial set)

**Lead Ingest**

* `POST /leads/webhook/meta`
* `POST /leads/webhook/google`

**AI Control**

* `POST /ai/trigger-call {lead_id}`
* `GET /ai/calls?tenant_id=&status=&limit=`
* `WS /ai/monitor` (live tiles feed)

**Config**

* `GET/POST /ai/config/persona`
* `GET/POST /ai/config/script` (versioned graph)
* `POST /ai/config/templates/activate`

**Handoff & Scheduling**

* `POST /handoff/assign {lead_id}`
* `POST /schedule/callback {lead_id, timeslot}`

**Analytics**

* `GET /analytics/kpis?range=`
* `GET /analytics/ab?experiment_id=`

All requests require JWT with `tenant_id` and `role` scopes; idempotency keys for POSTs.

---

# 12) Testing & Quality Gates

* **Unit:** dialog branching, slot capture, consent enforcement, DNC gates.
* **Integration:** Meta → Ingest → Auto-dial → Outcome write → Handoff create.
* **Performance:** 1k concurrent calls; p95 turn latency < 350 ms; barge-in cut < 200 ms.
* **Security:** RLS queries, JWT tamper, secret scoping, rate-limit/DoS tests.
* **Compliance:** redaction accuracy; opt-out/DNC flows; retention expiry jobs.
* **A/B Harness:** synthetic personas (busy, skeptical, low-SNR) for regression.

---

# 13) Failure Modes & Fallbacks

* **Telephony failure:** switch number pool/provider; queue retries; user notification banner in Ops UI.
* **ASR timeout:** reprompt once → escalate to human; mark partial transcript.
* **LLM slow/failed:** send cached skeleton reply; keep call alive; then resync.
* **TTS stall:** truncate buffer, retry synth once; if fail, apologize + handoff.
* **DB contention:** back-pressure via Pub/Sub; drop to essential writes only (call outcomes).
* **RAG miss:** restrict to safe, generic responses; log “no-RAG” counter.

---

# 14) Rollout & Promotion Pipeline (Safety-First)

1. **Static lint:** claim verifier vs knowledge base; consent check; profanity filter.
2. **Sandbox calls:** synthetic + internal staff calls; CTS (quality) ≥ threshold.
3. **Canary:** 5% traffic for 24h; watch SLOs & complaint rate.
4. **Progressive:** 25% → 50% → 100%; auto-rollback on SLO burn.
5. **Post-mortems:** templated RCA with action items.

---

# 15) Capacity & Cost Guardrails (initial)

* **Concurrency:** Realtime Gateway target 200 streams/instance; scale out linear.
* **Redis sizing:** session state + hot prompts; plan for 1–2 GB at 1k active calls.
* **BQ partitioning:** daily; clustering by `tenant_id`, `call_date`.
* **Budget alerts:** per-tenant and per-env; disable auto-dial if budget cap hit.

---

# 16) Phase Mapping to Architecture (8-week plan)

* **W1:** Twilio + Realtime loop (RTO, barge-in, consent logs).
* **W2:** Lead ingest → auto-dial → outcomes persisted.
* **W3:** Admin templates (persona/pitch/workflow) live; per-tenant configs.
* **W4:** Human handoff + scheduling + follow-ups.
* **W5:** AI Ops console + lead detail AI panel.
* **W6:** Compliance hardening (DPDP, DNC, redaction, audit UI).
* **W7:** Analytics, A/B, quality scoring + reporting.
* **W8:** Load/chaos tests, fallbacks, auto-rollback → GA.

---

# 17) Open Configuration Defaults (proposed)

* **Retry policy:** 3 attempts over 48h at local windows (11:00, 17:00).
* **Qualification threshold:** score ≥ **0.70** → auto-handoff.
* **Retention:** audio **90d**, transcripts **180d**, analytics aggregates retained.
* **Launch locales:** EN + HI (add ML/TN per tenant demand).
* **Handoff SLA target:** **≤ 4 hours** from AI qualification.

---

## Appendix A — Tool Contracts (RTO tool-use)

```json
// schedule_meeting
{
  "name": "schedule_meeting",
  "input_schema": {
    "type": "object",
    "properties": {
      "lead_id": {"type":"string"},
      "type": {"enum":["human_callback","site_visit"]},
      "slot_iso": {"type":"string"}
    },
    "required":["lead_id","type","slot_iso"]
  }
}

// crm_update
{
  "name":"crm_update",
  "input_schema":{
    "type":"object",
    "properties":{
      "lead_id":{"type":"string"},
      "summary":{"type":"string"},
      "status":{"enum":["qualified","unqualified","retry"]}
    },
    "required":["lead_id","summary","status"]
  }
}
```

## Appendix B — Outcome Payload (from RTO → CRM)

```json
{
  "lead_id": "L123",
  "call_id": "C456",
  "outcome": "qualified",
  "qualification_score": 0.82,
  "slots": {"bill_range":"4000-6000","roof_type":"flat"},
  "next_action": {"type":"human_callback","time":"2025-10-27T11:00:00+05:30"},
  "summary": "Interested in ~5kW; prefers EMI; callback tomorrow 11am.",
  "consent": {"spoken": true, "recording_on": true, "text_version": "v1-hi-en"},
  "metrics": {"avg_turn_latency_ms": 290, "interruptions": 3, "sentiment": "positive"}
}
```

---

This is the **authoritative architecture** your engineering team can implement against. 