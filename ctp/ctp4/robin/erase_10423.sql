-- CTP 4 - Erasure DSAR-2026-014 (accounts 10423 + 11233)
-- Run as shopfast_admin. One transaction. Log has NO name/email/phone/address.
-- Legal keep: orders/payments/order_items anonymised (FR accounting ~10 years).

BEGIN;

CREATE SCHEMA IF NOT EXISTS governance;

CREATE TABLE IF NOT EXISTS governance.erasure_log (
    log_id          bigserial PRIMARY KEY,
    request_id      text        NOT NULL,
    executed_at     timestamptz NOT NULL DEFAULT now(),
    executed_by     text        NOT NULL,
    account_id      text,                 -- internal id only (not name/email)
    action          text        NOT NULL, -- DELETE | ANONYMISE | KEEP_NOTE
    target_table    text        NOT NULL,
    rows_affected   integer     NOT NULL DEFAULT 0,
    note            text        NOT NULL  -- operational, no PII
);

-- Working set: both ShopFast accounts for this DSAR (no PII in this temp table)
CREATE TEMP TABLE _dsar_accounts ON COMMIT DROP AS
SELECT customer_id::text AS account_id
FROM raw.customers
WHERE customer_id IN ('10423', '11233');

-- Prove both accounts found before mutating
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM _dsar_accounts;
  IF n <> 2 THEN
    RAISE EXCEPTION 'DSAR-2026-014 expected 2 accounts, found %', n;
  END IF;
END $$;

INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, account_id, 'KEEP_NOTE', 'raw.customers', 0,
       'Account identified for erasure; identity row will be deleted'
FROM _dsar_accounts;

-- 1) Marketing list: DELETE (consent withdrawn / erasure)
WITH d AS (
  DELETE FROM raw.marketing_campaign_export m
  USING _dsar_accounts a
  WHERE m.customer_id = a.account_id
  RETURNING m.customer_id
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, customer_id, 'DELETE', 'raw.marketing_campaign_export', 1,
       'Removed from marketing export; campaigns must stop'
FROM d;

-- 2) Support tickets: ANONYMISE free text + customer_id (keep ticket shell for audit of request)
WITH u AS (
  UPDATE raw.support_tickets t
  SET message = '[REDACTED under DSAR-2026-014]',
      agent_notes = CASE
          WHEN agent_notes IS NULL OR btrim(agent_notes) = '' THEN agent_notes
          ELSE '[REDACTED under DSAR-2026-014]'
      END,
      subject = 'Erasure / support record anonymised',
      customer_id = 'ANON-DSAR-2026-014'
  FROM _dsar_accounts a
  WHERE t.customer_id = a.account_id
  RETURNING t.ticket_id, a.account_id AS old_account
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, old_account, 'ANONYMISE', 'raw.support_tickets', count(*),
       'Ticket text + customer_id anonymised; ticket_id retained for process evidence'
FROM u
GROUP BY old_account;

-- 3) Payments: clear card_last4 (restricted PII); KEEP amounts/status for accounting
WITH u AS (
  UPDATE raw.payments p
  SET card_last4 = NULL
  WHERE p.order_id IN (
      SELECT o.order_id FROM raw.orders o
      JOIN _dsar_accounts a ON o.customer_id = a.account_id
  )
  AND p.card_last4 IS NOT NULL AND btrim(p.card_last4) <> ''
  RETURNING p.payment_id, p.order_id
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, NULL, 'ANONYMISE', 'raw.payments', count(*),
       'card_last4 cleared; payment rows kept for legal accounting retention'
FROM u;

-- 4) Orders: ANONYMISE customer link (KEEP order facts 10y FR commercial books)
WITH u AS (
  UPDATE raw.orders o
  SET customer_id = 'ANON-DSAR-2026-014'
  FROM _dsar_accounts a
  WHERE o.customer_id = a.account_id
  RETURNING o.order_id, a.account_id AS old_account
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, old_account, 'ANONYMISE', 'raw.orders', count(*),
       'customer_id replaced by ANON-DSAR-2026-014; order kept (Code de commerce ~10y)'
FROM u
GROUP BY old_account;

-- order_items: KEEP as-is (no direct customer PII; linked via anonymised orders)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, NULL, 'KEEP_NOTE', 'raw.order_items', count(*),
       'Line items kept with anonymised parent orders for accounting'
FROM raw.order_items
WHERE order_id IN (SELECT order_id FROM raw.orders WHERE customer_id = 'ANON-DSAR-2026-014');

-- 5) Analytics copies
WITH d AS (
  DELETE FROM analytics.customers c
  WHERE c.customer_id IN (10423, 11233)
  RETURNING c.customer_id
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, customer_id::text, 'DELETE', 'analytics.customers', 1,
       'Removed analytics identity copy'
FROM d;

WITH u AS (
  UPDATE analytics.orders o
  SET customer_id = -2026014   -- synthetic anon sentinel (not a real customer_id)
  WHERE o.customer_id IN (10423, 11233)
  RETURNING o.order_id, o.customer_id
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, NULL, 'ANONYMISE', 'analytics.orders', count(*),
       'analytics order customer_id set to sentinel -2026014'
FROM u;

-- 6) DELETE identity rows in raw.customers (both accounts)
WITH d AS (
  DELETE FROM raw.customers c
  USING _dsar_accounts a
  WHERE c.customer_id = a.account_id
  RETURNING c.customer_id
)
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
SELECT 'DSAR-2026-014', current_user, customer_id, 'DELETE', 'raw.customers', 1,
       'Account profile deleted'
FROM d;

-- Outside DB (noted in log only): CSV kit files, DuckDB/dbt, OpenRefine, backups — purge/re-export job required
INSERT INTO governance.erasure_log (request_id, executed_by, account_id, action, target_table, rows_affected, note)
VALUES
('DSAR-2026-014', current_user, NULL, 'KEEP_NOTE', 'filesystem_exports', 0,
 'CSV/OpenRefine/dbt DuckDB copies must be purged or regenerated by data steward'),
('DSAR-2026-014', current_user, NULL, 'KEEP_NOTE', 'backups_and_logs', 0,
 'Existing backups expire by retention; next backup cycle must not restore erased PII');

COMMIT;

-- Verification (run after commit)
-- Expect 0 identity hits:
SELECT 'raw.customers' AS loc, count(*) FROM raw.customers WHERE customer_id IN ('10423','11233')
UNION ALL SELECT 'raw.customers_email', count(*) FROM raw.customers WHERE lower(email) = 'camille.rousseau@orange.fr'
UNION ALL SELECT 'analytics.customers', count(*) FROM analytics.customers WHERE customer_id IN (10423,11233)
UNION ALL SELECT 'marketing', count(*) FROM raw.marketing_campaign_export WHERE customer_id IN ('10423','11233')
UNION ALL SELECT 'tickets_old_ids', count(*) FROM raw.support_tickets
        WHERE customer_id IN ('10423','11233')
UNION ALL SELECT 'tickets_clear_pii', count(*) FROM raw.support_tickets
        WHERE customer_id = 'ANON-DSAR-2026-014'
          AND (message ILIKE '%Camille%' OR coalesce(agent_notes,'') ILIKE '%1991%')
UNION ALL SELECT 'orders_anon', count(*) FROM raw.orders WHERE customer_id = 'ANON-DSAR-2026-014';

SELECT request_id, executed_at, account_id, action, target_table, rows_affected, note
FROM governance.erasure_log
WHERE request_id = 'DSAR-2026-014'
ORDER BY log_id;
