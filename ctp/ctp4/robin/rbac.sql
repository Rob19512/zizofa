-- CTP 4 - Exercise 2: least-privilege access for ShopFast jobs
-- Run as shopfast_admin after 00_setup_analytics.sql
-- Check with: python test_access.py

-- 1. Group roles = jobs, not people
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'analyst')      THEN CREATE ROLE analyst NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'marketing')    THEN CREATE ROLE marketing NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'data_science') THEN CREATE ROLE data_science NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'support_fr')   THEN CREATE ROLE support_fr NOLOGIN; END IF;
END $$;
GRANT analyst TO ana; GRANT marketing TO mkt; GRANT data_science TO ds; GRANT support_fr TO sup_fr;

-- 2. Lock down raw; open analytics schema to the 4 jobs
REVOKE ALL ON SCHEMA raw FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA raw FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA raw FROM ana, mkt, ds, sup_fr, analyst, marketing, data_science, support_fr;
GRANT USAGE ON SCHEMA analytics TO analyst, marketing, data_science, support_fr;

-- Default: nobody reads base analytics tables via PUBLIC
REVOKE ALL ON TABLE analytics.customers FROM PUBLIC;
REVOKE ALL ON TABLE analytics.orders FROM PUBLIC;
REVOKE ALL ON TABLE analytics.customers FROM ana, mkt, ds, analyst, marketing, data_science;
REVOKE ALL ON TABLE analytics.orders FROM ana, mkt, ds, analyst, marketing, data_science, support_fr, sup_fr;

-- 3. Masked customers (+ orders) for analysts
CREATE OR REPLACE VIEW analytics.v_customers_masked AS
SELECT
    customer_id,
    left(first_name, 1) AS first_initial,
    regexp_replace(email, '^(.).*(@.*)$', '\1***\2') AS email_masked,
    country_code,
    loyalty_tier,
    (birth_year / 10) * 10 AS birth_decade
FROM analytics.customers;

GRANT SELECT ON analytics.v_customers_masked TO analyst;
GRANT SELECT ON analytics.orders TO analyst;

-- 4. Marketing: consented audience only, campaign columns only
CREATE OR REPLACE VIEW analytics.v_marketing_audience AS
SELECT
    customer_id,
    first_name,
    email,
    country_code,
    loyalty_tier
FROM analytics.customers
WHERE has_marketing_consent IS TRUE;

GRANT SELECT ON analytics.v_marketing_audience TO marketing;

-- 5. Data science: salted-hash id + order features (no clear customer_id)
CREATE OR REPLACE VIEW analytics.v_ds_churn_features AS
SELECT
    encode(
        sha256(convert_to(c.customer_id::text || ':shopfast-training-salt', 'UTF8')),
        'hex'
    ) AS customer_pseudo_id,
    c.country_code,
    c.loyalty_tier,
    (c.birth_year / 10) * 10 AS birth_decade,
    count(o.order_id) AS n_orders,
    coalesce(sum(o.total_amount_eur), 0)::numeric(12, 2) AS total_spent_eur,
    max(o.order_date) AS last_order_date
FROM analytics.customers c
LEFT JOIN analytics.orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.country_code, c.loyalty_tier, c.birth_year;

GRANT SELECT ON analytics.v_ds_churn_features TO data_science;

-- 6. Support FR: limited columns + RLS (France only)
GRANT SELECT (customer_id, first_name, last_name, phone, country_code)
    ON analytics.customers TO support_fr;

ALTER TABLE analytics.customers ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS support_fr_france_only ON analytics.customers;
CREATE POLICY support_fr_france_only ON analytics.customers
    FOR SELECT
    TO support_fr
    USING (country_code = 'FR');
