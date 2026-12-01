"""CTP 4 - Exercise 1b: find + redact PII in free text with Microsoft Presidio."""
from pathlib import Path

import pandas as pd
from presidio_analyzer import AnalyzerEngine
from presidio_analyzer.nlp_engine import NlpEngineProvider
from presidio_analyzer.predefined_recognizers import PhoneRecognizer
from presidio_anonymizer import AnonymizerEngine
from presidio_anonymizer.entities import OperatorConfig

HERE = Path(__file__).resolve().parent
DATA = Path(
    "/Users/robinfraitot/Desktop/ING3/Data Management and ethics/datagov/shopfast-kit/data/support_tickets.csv"
)

# 1. Small English model (fits 8 GB laptops).
nlp = NlpEngineProvider(
    nlp_configuration={
        "nlp_engine_name": "spacy",
        "models": [{"lang_code": "en", "model_name": "en_core_web_sm"}],
    }
).create_engine()
analyzer = AnalyzerEngine(nlp_engine=nlp, supported_languages=["en"])

# TODO 2: ShopFast also sells in Belgium and Spain.
print("Default phone regions:", PhoneRecognizer().supported_regions)
analyzer.registry.add_recognizer(PhoneRecognizer(supported_regions=["BE", "ES"]))

# Tuned entities per column (TODO 4): drop DATE_TIME noise (order ids / timestamps
# already in structured cols) on message; keep richer set on agent_notes.
ENTITIES_BY_COL = {
    "message": ["PERSON", "EMAIL_ADDRESS", "PHONE_NUMBER", "IBAN_CODE", "CREDIT_CARD", "LOCATION"],
    "agent_notes": [
        "PERSON",
        "EMAIL_ADDRESS",
        "PHONE_NUMBER",
        "IBAN_CODE",
        "CREDIT_CARD",
        "DATE_TIME",
        "LOCATION",
    ],
}

df = pd.read_csv(DATA, dtype=str).fillna("")
anonymizer = AnonymizerEngine()
operators = {
    "DEFAULT": OperatorConfig("replace", {"new_value": "<REDACTED>"}),
    "PERSON": OperatorConfig("replace", {"new_value": "<PERSON>"}),
    "EMAIL_ADDRESS": OperatorConfig("replace", {"new_value": "<EMAIL>"}),
    "PHONE_NUMBER": OperatorConfig("replace", {"new_value": "<PHONE>"}),
    "IBAN_CODE": OperatorConfig("replace", {"new_value": "<IBAN>"}),
    "CREDIT_CARD": OperatorConfig("replace", {"new_value": "<CARD>"}),
    "DATE_TIME": OperatorConfig("replace", {"new_value": "<DATE>"}),
    "LOCATION": OperatorConfig("replace", {"new_value": "<LOCATION>"}),
}

hits = []
redacted_rows = []
for _, row in df.iterrows():
    out = row.to_dict()
    for col, entities in ENTITIES_BY_COL.items():
        results = analyzer.analyze(
            text=row[col], language="en", entities=entities, score_threshold=0.4
        )
        for r in results:
            hits.append(
                {
                    "ticket_id": row["ticket_id"],
                    "column": col,
                    "entity": r.entity_type,
                    "text": row[col][r.start : r.end],
                    "score": round(r.score, 2),
                }
            )
        if results:
            out[col] = anonymizer.anonymize(
                text=row[col], analyzer_results=results, operators=operators
            ).text
    redacted_rows.append(out)

hits_df = pd.DataFrame(hits)
hits_df.to_csv(HERE / "pii_findings.csv", index=False)
print(hits_df.groupby(["column", "entity"]).size().to_string())
print(f"\nTotal findings: {len(hits_df)}")

redacted = pd.DataFrame(redacted_rows)
redacted.to_csv(HERE / "support_tickets_redacted.csv", index=False)
print(f"Wrote {HERE / 'support_tickets_redacted.csv'} ({len(redacted)} rows)")
