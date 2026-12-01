# ShopFast — Data Retention Policy (draft)

**Version:** 0.1 · **Owner:** Robin Fraitot (Data Owner) · **Approved by DPO on:** 2026-12-01 · **Review:** every 12 months

## 1. Purpose and scope
This policy implements GDPR art. 5.1(e) *storage limitation*: personal data must not be kept longer than needed for the purpose collected.  
It covers ShopFast production PostgreSQL (`raw`, `analytics`, `governance`), marketing exports, support tools, dbt/DuckDB analytics copies, CSV/OpenRefine work files, application logs and database backups.  
It does **not** replace the RoPA or the classification matrix; it sets *how long* and *what happens at the end*. Early erasure (art. 17) follows `erasure_runbook.md` and may shorten these periods except where a legal hold or legal obligation applies.

## 2. Retention schedule
| Data category | Example tables | Retention period | Starts from | Legal or business reason | Action at the end (delete / anonymise / archive) |
|---|---|---|---|---|---|
| Customer account | raw.customers, analytics.customers | Active account + **2 years** after last login/order, or immediate on valid art. 17 | Account closure or last activity | Contract performance; minimise idle profiles | **Delete** identity; cascade/anonymise linked personal fields |
| Orders & invoices | raw.orders, raw.payments, raw.order_items, analytics.orders | **10 years** | Invoice / payment date | FR legal obligation (commercial books / tax) | **Anonymise** customer link & card fragments; keep amounts/status or archive sealed |
| Support tickets | raw.support_tickets | **3 years** after ticket closed (DSAR evidence anonymised up to **5 years**) | Ticket closure / DSAR close date | Contract + legitimate interest (quality, disputes) | **Anonymise** free text then delete; never keep clear PII in notes |
| Marketing lists | raw.marketing_campaign_export, analytics.v_marketing_audience | Until consent withdrawn, or **2 years** without engagement | Consent date or last campaign open/click | Art. 6(1)(a) consent; purpose limitation | **Delete** from list immediately on withdraw/DSAR |
| Analytics aggregates | marts / dbt aggregates | Indefinite if **k≥5** and no direct identifiers; else same as source | Aggregation job date | Statistics / product improvement (no longer personal if anon) | Publish only k-anon exports; **suppress** small groups; rebuild after source purge |
| Logs & backups | DB backups, app/access logs, `governance.erasure_log` | Backups **90 days** rolling; access logs **12 months**; erasure_log **5 years** | Backup/log creation | Integrity, security, accountability | Expire/overwrite backups; erasure_log keeps **no PII** (request_id, actions, counts only) |

## 3. Legal hold
Deletion/anonymisation jobs are **suspended** when: pending customer dispute or chargeback, tax/audit request, police/judicial order, or active DSAR needing evidence.  
**Who decides:** DPO (legal assessment) + Data Owner (systems impact). Custodian records hold in `governance.erasure_log` / ticket with hold id, scope, start date — **no unnecessary PII**.  
Hold lifted only by written DPO clearance; then resume normal schedule.

## 4. Roles (RACI)
| Activity | Data Owner | DPO | Custodian (DB/eng) | Steward (domain) | Security |
|---|---|---|---|---|---|
| Define retention periods | **R** | **A**/C | C | C | I |
| Approve policy / exceptions | C | **A** | I | C | C |
| Run purge / anonymise jobs | I | I | **R** | C | C |
| Check evidence / sample audits | C | **A** | C | **R** (spot checks) | C |
| Legal hold on/off | C | **A**/**R** | R (execute) | I | I |

R = Responsible, A = Accountable, C = Consulted, I = Informed.

## 5. Evidence
Proof that the policy runs:
- Scheduled job logs (date, table, rows deleted/anonymised, operator) in `governance.erasure_log` style — **no name/email/phone/address**
- Quarterly steward sample: random accounts closed > retention → confirm absence in raw + analytics + marketing
- Annual DPO review of this schedule vs RoPA
- `test_access.py` / RBAC still green after purges (least privilege unchanged)
- For DSARs: completed runbook + verification queries attached to the request id
