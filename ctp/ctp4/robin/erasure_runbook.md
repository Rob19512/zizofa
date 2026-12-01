# Erasure runbook — request DSAR-2026-014 (Camille Rousseau)

**Deadline:** one month from receipt (GDPR art. 12.3) → **2026-12-31** (request dated 2026-12-01)  
**Owner of the decision:** Robin Fraitot (product / data owner) · **DPO informed on:** 2026-12-01 · **Executed by (custodian):** Robin Fraitot (`shopfast_admin`)

## 1. Identify the person (all accounts!)
| System / table | How we searched | IDs found |
|---|---|---|
| raw.customers | `customer_id IN ('10423')` + same email `camille.rousseau@orange.fr` + name match Camille/Rousseau | **10423**, **11233** (duplicate account, same email/phone/address) |
| analytics.customers | same numeric ids | 10423, 11233 |
| raw.orders / payments / order_items | by both customer_ids | 9 orders, 9 payments, 15 order_items |
| raw.support_tickets | by customer_id | 2 tickets (10423) |
| raw.marketing_campaign_export | by customer_id / email | 1 row (10423, spring_2026) |

## 2. Inventory of her data
| Where | What | Action: DELETE / ANONYMISE / KEEP | Legal reason if kept | Rows |
|---|---|---|---|---|
| raw.customers | full profile (both accounts) | DELETE | — | 2 |
| raw.orders | order facts | ANONYMISE (`customer_id` → `ANON-DSAR-2026-014`) | Legal obligation — FR commercial books ~10 years (Code de commerce) | 9 |
| raw.payments | amounts/status; `card_last4` | ANONYMISE (`card_last4` cleared) + KEEP rows | Same accounting obligation | 9 (5 cards cleared) |
| raw.order_items | line items | KEEP | No direct identity; needed with anonymised orders | 15 |
| raw.support_tickets | message / agent_notes / subject | ANONYMISE text + anon customer_id | Process evidence of DSAR; content no longer personal | 2 |
| raw.marketing_campaign_export | email campaign row | DELETE | Consent withdrawn / erasure — stop marketing | 1 |
| analytics.customers | typed copy | DELETE | — | 2 |
| analytics.orders | typed copy | ANONYMISE (sentinel `-2026014`) | Mirror of legal keep | 9 |
| analytics views | masked / marketing / ds | auto-empty for her after base delete | — | 0 left |
| CSV files, exports, OpenRefine, dbt DuckDB | kit copies / projects | KEEP_NOTE → steward purge / regenerate | Must not re-import erased PII | n/a |
| Backups and logs | DB backups, app logs | KEEP until backup TTL; no restore of PII | Integrity / security; expire by retention policy | n/a |

## 3. Execution (SQL file name, date, who)
- File: `erase_10423.sql`
- Date: **2026-12-01**
- Who: Robin Fraitot as `shopfast_admin`
- Proof: `governance.erasure_log` for `DSAR-2026-014` (15+ rows, **no name/email/phone/address**)
- Output saved: `erase_10423_output.txt`

## 4. Verification (queries proving nothing is left, Presidio re-scan)
- `raw.customers` for ids 10423/11233 → **0**
- email `camille.rousseau@orange.fr` in raw.customers → **0**
- marketing export → **0**
- analytics.customers → **0**
- support ticket free text → placeholders only; Presidio re-scan on redacted text → **clean**
- anonymised orders → **9** under `ANON-DSAR-2026-014`

## 5. Answer to the customer (5 lines: what was deleted, what is kept and why, until when)
Hello Camille — we processed your GDPR art. 17 request DSAR-2026-014 (both ShopFast accounts linked to your email).  
We deleted your customer profiles and removed you from marketing lists; you will receive no further promotional emails.  
We anonymised your support messages (PII removed) and cleared card fragments on payments.  
We must keep anonymised order and payment records for our legal accounting obligation in France, for up to **10 years** from each transaction, without your name, email, phone or address.  
Copies in older backups expire under our retention schedule; tell us if you need anything else.
