"""CTP 4 - Exercise 3: pseudonymisation is not anonymisation.
Part A: an UNSALTED hash of an email can be reversed by anyone who has a list of emails.
Part B: k-anonymity of a 'harmless' export (postal code + birth year + tier).
"""
import hashlib
import hmac
import os
import re
from pathlib import Path

import pandas as pd

DATA = Path(
    "/Users/robinfraitot/Desktop/ING3/Data Management and ethics/datagov/shopfast-kit/data"
)

c = pd.read_csv(DATA / "customers.csv", dtype=str).drop_duplicates()
c["email"] = c["email"].str.strip().str.lower()
c = c[c["email"].notna()].copy()

# ---------- Part A ----------
c["email_sha256"] = c["email"].map(lambda e: hashlib.sha256(e.encode()).hexdigest())

# A1: HMAC with a secret kept outside Git (env var, else local training default)
SECRET = os.environ.get("SHOPFAST_HMAC_SECRET", "local-training-secret-not-for-prod").encode()
c["email_hmac"] = c["email"].map(
    lambda e: hmac.new(SECRET, e.encode(), hashlib.sha256).hexdigest()
)

leaked = pd.read_csv(DATA / "marketing_campaign_export.csv", dtype=str)
lookup = {
    hashlib.sha256(e.strip().lower().encode()).hexdigest(): e
    for e in leaked["email"].dropna()
}
reid_plain = int(c["email_sha256"].map(lookup).notna().sum())
print(f"Part A - re-identified with a list of {len(lookup)} emails: plain SHA-256 = {reid_plain}")

# A2: same dictionary attack against HMAC (attacker still only has plain emails → SHA-256)
reid_hmac = int(c["email_hmac"].map(lookup).notna().sum())
print(
    f"Part A - same attack on email_hmac: re-identified = {reid_hmac} "
    "(attacker cannot match without the secret key)"
)

# ---------- Part B ----------
c["birth_year"] = c["birth_date"].map(
    lambda v: int(re.search(r"(\d{4})", str(v)).group(1))
    if re.search(r"(\d{4})", str(v))
    else None
)
qi = ["postal_code", "birth_year", "loyalty_tier"]
k = c.groupby(qi)["customer_id"].transform("count")
print(f"Part B - {int((k == 1).sum())} of {len(c)} rows are unique (k=1) on {qi}")


def report_k(df, cols, label):
    kk = df.groupby(cols)["customer_id"].transform("count")
    n = len(df)
    print(
        f"  {label}: k=1 → {int((kk == 1).sum())}/{n} "
        f"({100 * (kk == 1).mean():.1f}%); "
        f"k<5 → {int((kk < 5).sum())}/{n} "
        f"({100 * (kk < 5).mean():.1f}%); "
        f"min_k={int(kk.min())}, median_k={int(kk.median())}"
    )
    return kk


# B1: department (2-digit) + birth decade
export = c.dropna(subset=["birth_year", "postal_code", "loyalty_tier"]).copy()
export["department"] = export["postal_code"].str.replace(r"\D", "", regex=True).str[:2]
export["birth_decade"] = (export["birth_year"] // 10) * 10
qi1 = ["department", "birth_decade", "loyalty_tier"]
k1 = report_k(export, qi1, "B1 dept+decade+tier")

# B2: country instead of department
qi2 = ["country", "birth_decade", "loyalty_tier"]
k2 = report_k(export, qi2, "B2 country+decade+tier")

# B3: suppress remaining k < 5
kept = export.loc[k2 >= 5].copy()
lost = len(export) - len(kept)
print(
    f"Part B3 - suppress k<5 on {qi2}: lost {lost}/{len(export)} rows "
    f"({100 * lost / len(export):.1f}%); kept {len(kept)} "
    f"({100 * len(kept) / len(export):.1f}%)"
)
k3 = report_k(kept, qi2, "B3 after suppress")
print(
    "Still useful? Yes for coarse country×decade×tier stats; "
    "no for rare segments or local targeting."
)
