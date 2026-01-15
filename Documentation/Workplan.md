This section is your **DevOps Implementation Blueprint** — a fully detailed **workplan document** that your engineering and DevOps teams can directly execute on.

This plan is structured as:
1️⃣ Environment & Infrastructure Setup
2️⃣ CI/CD & Release Flow
3️⃣ Monitoring, Logging & SLOs
4️⃣ Security & Compliance Automation
5️⃣ Deployment Phases (per service)
6️⃣ Backup, DR & Cost Governance
7️⃣ DevOps Delivery Milestones

---

# 🧭 OVERVIEW

**Goal:**
Deploy a scalable, multi-tenant, DPDP-compliant **Voice AI Platform** on Google Cloud Platform (GCP), integrated with Twilio for outbound calls and OpenAI Realtime models, forming the first phase of the Solar CRM stack.

**Stack Summary**

* Runtime: Cloud Run (stateless containers)
* Datastore: Cloud SQL (Postgres + Timescale), Redis (MemoryStore), BigQuery, Pinecone
* Messaging: Pub/Sub + Dataflow
* Hosting: Firebase Hosting (UI)
* CI/CD: GitHub Actions → Cloud Build → Artifact Registry → Cloud Run
* IaC: Terraform modules per service (GCP resources + IAM)

---

# ⚙️ 1. ENVIRONMENT & INFRASTRUCTURE SETUP

### 1.1 Project & Networking Layout

| Component                   | Description                                                                                |
| --------------------------- | ------------------------------------------------------------------------------------------ |
| **GCP Projects**            | `zircle-ai-prod`, `zircle-ai-staging`, `zircle-ai-dev`                                     |
| **VPC**                     | Shared VPC with 3 subnets: `core`, `services`, `restricted`                                |
| **Private Service Connect** | Used for Cloud SQL, Redis, Pinecone, OpenAI API egress                                     |
| **NAT Gateway**             | For outbound internet calls (Twilio, OpenAI)                                               |
| **VPC Firewall**            | Allow only 443/80/22 within services; deny all ingress from public except Cloud Armor edge |
| **Service Accounts**        | One per microservice; least-privilege IAM via Terraform                                    |
| **KMS**                     | Keyring per project; envelope encryption for PII columns                                   |

**Deliverables**

* Terraform baseline repo: `/infra/envs/{prod,staging,dev}`
* Environment variables via Secret Manager (`OPENAI_KEY`, `TWILIO_SID`, `POSTGRES_PASS`, `JWT_SECRET`)
* Output: `kubeconfig.json` (for internal CI jobs), network diagrams.

---

# 🧱 2. CI/CD PIPELINE DESIGN

### 2.1 Repositories

| Repo                | Purpose                                                     |
| ------------------- | ----------------------------------------------------------- |
| `voice-ai-platform` | Core backend (RTO, Gateway, CRM API, Compliance, Analytics) |
| `zircle-ai-ui`      | Next.js Admin & Ops UI                                      |
| `infra-iac`         | Terraform + environment bootstrap                           |
| `data-pipelines`    | Dataflow & BQ ETL jobs                                      |

### 2.2 GitHub Actions Workflow

**Trigger:** `push` or `merge` to `main`
**Pipeline Steps:**

1. **Build**

   * Docker build & tag (`gcr.io/zircle-ai/<service>:sha`)
   * Run unit & lint tests
2. **Deploy (Staging)**

   * Deploy to Cloud Run (staging)
   * Run smoke test suite (API + model ping)
3. **Promote**

   * Manual approval → deploy to prod with **canary 5% traffic**
   * Monitor SLO metrics for 2 hours
4. **Rollout**

   * Gradual rollout 25% → 50% → 100%
   * Auto-rollback on error budget burn
5. **Tag**

   * Version tag `vYY.MM.build`

**Tools**

* GitHub Actions → Cloud Build deploys via `gcloud run deploy`
* `skaffold.yaml` for reproducible builds
* Notifications to Slack (#devops-alerts)

---

# 📡 3. MONITORING, LOGGING, AND SLO MANAGEMENT

### 3.1 Observability Stack

| Layer          | Tool                        | Purpose                                          |
| -------------- | --------------------------- | ------------------------------------------------ |
| **Metrics**    | Cloud Monitoring            | SLO dashboards & burn alerts                     |
| **Logs**       | Cloud Logging + Log Router  | Structured JSON logs by service                  |
| **Tracing**    | OpenTelemetry + Cloud Trace | Cross-service spans (`call_id`, `lead_id`)       |
| **Dashboards** | Looker Studio + Grafana     | Visual KPIs (AI calls, latency, MOS, conversion) |

### 3.2 Key SLOs

| Metric                 | Target       | Alert Rule                       |
| ---------------------- | ------------ | -------------------------------- |
| Turn latency (ASR→TTS) | ≤ 350 ms p95 | 10-min avg > 400 ms (critical)   |
| Call connect success   | ≥ 95%        | 1h avg < 90% (warning)           |
| Consent compliance     | 100%         | Any violation (critical)         |
| API availability       | 99.9%        | Error rate > 0.1%                |
| Data pipeline lag      | ≤ 5 min      | Lag > 10 min triggers ops ticket |

### 3.3 Log Standards

```json
{
  "tenant_id": "T123",
  "call_id": "C456",
  "lead_id": "L789",
  "severity": "INFO",
  "event": "LLM_RESPONSE",
  "latency_ms": 292,
  "outcome": "qualified"
}
```

* Centralized sink → BigQuery (`logs_bq_sink`)
* Alerting via Cloud Monitoring policies + Slack

---

# 🔒 4. SECURITY & COMPLIANCE AUTOMATION

| Area                   | Implementation                                                                        |
| ---------------------- | ------------------------------------------------------------------------------------- |
| **IAM**                | Terraform-managed service accounts, per-role IAM; no broad editor rights              |
| **RLS Enforcement**    | Automatic SQL migrations to enforce `tenant_id` filters                               |
| **Encryption**         | All disks & backups encrypted with CMEK (KMS)                                         |
| **Secrets Management** | GCP Secret Manager; auto-rotation every 60 days                                       |
| **API Security**       | JWT validation at gateway; IP whitelist for Twilio webhooks                           |
| **DNC & DPDP**         | Scheduled Pub/Sub job nightly to refresh NDNC database; consent text stored versioned |
| **Audit Trails**       | Every transcript or recording access logged with user ID + timestamp                  |
| **Compliance Scanner** | Cloud Asset Inventory → check for misconfigured IAM weekly                            |
| **Pen Tests**          | Run quarterly; baseline after first GA release                                        |

---

# 🚀 5. DEPLOYMENT PHASES (SERVICE-BY-SERVICE)

### PHASE 1 — CORE INFRA + REALTIME CALL LOOP

**Services:**

* `realtime-gateway`, `realtime-orchestrator`, `lead-ingest`, `postgres`, `redis`, `pubsub`

**Steps:**

1. Provision Twilio numbers, register DLT headers.
2. Deploy Gateway on Cloud Run (min 3 instances warm).
3. Configure load balancer + HTTPS endpoint.
4. Run synthetic call tests → confirm full ASR→LLM→TTS path.
5. Deploy Cloud SQL + Redis (private IP).
6. Configure Pub/Sub topics (`call.events.raw`, `lead.lifecycle`).

✅ **Deliverable:** 1 end-to-end outbound AI call within 300 ms latency average.

---

### PHASE 2 — SUMMARIZATION + CRM SYNC

**Services:**

* `summarizer-worker`, `lead-service`, `compliance-service`, `scheduler`

**Steps:**

1. Deploy summarization worker (Pub/Sub subscriber → GPT-4-Turbo).
2. Write results into `lead_outcome` table.
3. Enable retry queues for failed summarizations.
4. Configure scheduler → Google Calendar API connection (OAuth).
5. Add webhook to notify human rep.

✅ **Deliverable:** Summarized outcomes + calendar booking visible in staging CRM.

---

### PHASE 3 — ADMIN AI CONFIG & WORKFLOW BUILDER

**Services:**

* `script-service`, `persona-service`, `template-service`, `admin-ui`

**Steps:**

1. Deploy Admin UI to Firebase Hosting.
2. Connect to backend via API Gateway.
3. Enable file upload (FAQ, offers) → GCS.
4. Build RAG embedding job → Pinecone index.
5. Integrate model endpoints for template generation (`gpt-4-turbo`).

✅ **Deliverable:** Org admin can create and test a custom AI pitch end-to-end.

---

### PHASE 4 — HANDOFF + NOTIFICATIONS

**Services:**

* `handoff-service`, `notification-service`

**Steps:**

1. Implement WhatsApp Cloud API connector.
2. Configure outbound webhook to CRM front-end for updates.
3. Deploy “Assignment Engine” worker (round-robin logic).
4. Run human callback test flow.

✅ **Deliverable:** Human rep receives lead handoff + WhatsApp confirmation sent to customer.

---

### PHASE 5 — COMPLIANCE + MONITORING

**Services:**

* `compliance-service`, `audit-log-service`, `dataflow-job`, `grafana-dashboard`

**Steps:**

1. Enforce DNC scrubbing; block outside calling hours.
2. Run redaction Dataflow pipeline (regex for PII masking).
3. Build Grafana + Cloud Monitoring dashboards.
4. Enable audit sink (to BigQuery `audit_logs`).

✅ **Deliverable:** Live compliance dashboard with zero violations in test set.

---

### PHASE 6 — ANALYTICS, A/B, SCALE

**Services:**

* `analytics-service`, `experiment-service`, `dataflow-pipeline`

**Steps:**

1. Deploy Dataflow pipeline → BigQuery tables.
2. Add experiment configuration endpoint.
3. Simulate 1000 concurrent calls; validate autoscaling.
4. Run canary deployment for new script variant.

✅ **Deliverable:** 1k concurrent calls stable; A/B results visible in dashboard.

---

# 🧩 6. BACKUP, DR, AND COST GOVERNANCE

| Area                        | Implementation                                             |
| --------------------------- | ---------------------------------------------------------- |
| **Database**                | Cloud SQL automated backups daily + PITR (7 days)          |
| **Storage**                 | GCS object versioning + lifecycle policy (delete >180d)    |
| **Redis**                   | 2-node HA, daily snapshots                                 |
| **BQ / Analytics**          | Partitioned + region locked (no external copy)             |
| **Disaster Recovery**       | Infra redeploy via Terraform; warm standby in `asia-east1` |
| **Cost Alerts**             | Cloud Billing alerts + Slack; per-project budgets          |
| **Auto Shutdown (Staging)** | Nightly scheduler to scale down non-prod resources         |

---

# 🛠️ 7. DEVOPS DELIVERABLES & TIMELINE

| Week         | Deliverables                                                      | DevOps Focus                |
| ------------ | ----------------------------------------------------------------- | --------------------------- |
| **Week 0**   | Project setup, Terraform baseline, IAM, VPC, Secrets, CI skeleton | Infra + Security            |
| **Week 1**   | Twilio integration, Cloud Run deploys, Pub/Sub, Postgres live     | Runtime & Networking        |
| **Week 2**   | Redis, Summarization worker, BigQuery init, Monitoring baseline   | Data & Monitoring           |
| **Week 3**   | Admin UI hosting, GCS + Pinecone connections                      | Frontend Infra              |
| **Week 4**   | Scheduler + Calendar APIs, WhatsApp integration                   | Ext. API + Notifications    |
| **Week 5**   | Compliance rules, redaction job, audit logs                       | Security & Governance       |
| **Week 6**   | Grafana dashboards, autoscale tuning                              | Observability & Performance |
| **Week 7–8** | Load test, DR drill, cost alerts, GA sign-off                     | Reliability & Ops readiness |

---

# 📋 8. DELIVERY CHECKLIST FOR DEVOPS SIGN-OFF

✅ Terraform infrastructure applied & validated
✅ All secrets in GCP Secret Manager (no hard-coded creds)
✅ CI/CD tested across `dev → staging → prod`
✅ Cloud Armor/WAF policies active
✅ Logging & trace correlation confirmed
✅ RLS + encryption verified in Postgres
✅ Backups & retention jobs passing
✅ Billing & cost monitoring alerts configured
✅ SLO dashboards live and tracked
✅ Load test report signed off

---

# 🧠 Final Notes

* **Model keys rotation** every 30 days (OpenAI, Pinecone).
* **Twilio DLT compliance** → maintain documentation under `/compliance/telecom/`.
* **Disaster recovery test** quarterly (failover Cloud SQL + Cloud Run redeploy).
* **Incident Response Plan** → predefine severity levels & Slack channels (#sev1-ai, #sev2-telephony).
* **Feature flags** via ConfigMap in Cloud Run (`AI_AUTO_DIAL_ENABLED`, `HUMAN_HANDOFF_ENABLED`).


