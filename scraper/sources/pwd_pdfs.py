"""PWD Rajasthan disclosure PDFs (e.g. "List of A Class Registered Contractors").

Hosted on jankalyanfile.rajasthan.gov.in. We extract firm name, registration number,
class and district ONLY. Proprietor mobile numbers / home addresses are dropped even when
present in the public PDF (spec Section 10).
"""
from __future__ import annotations

import io
import re

import pdfplumber

from ..normalise import clean_text, normalise_firm
from ..polite_http import PoliteSession

DROP_COLUMN_HINTS = ("mobile", "phone", "contact", "address", "email", "pan", "aadhaar")

_HEAD_ALIASES = {
    "firm": ("name of firm", "firm name", "name of contractor", "contractor name", "name of the firm", "firm"),
    "registration_no": ("registration no", "regn no", "reg no", "registration number", "regd no", "reg. no"),
    "class": ("class",),
    "district": ("district",),
    "proprietor": ("proprietor", "owner"),
}


def _map_header(cells: list[str | None]) -> dict[int, str] | None:
    mapping: dict[int, str] = {}
    for i, c in enumerate(cells):
        h = (clean_text(c) or "").lower()
        if any(d in h for d in DROP_COLUMN_HINTS):
            continue
        for key, aliases in _HEAD_ALIASES.items():
            if any(a in h for a in aliases) and key not in mapping.values():
                mapping[i] = key
                break
    return mapping if "firm" in mapping.values() else None


def parse_contractor_tables(tables: list[list[list[str | None]]], source_url: str, default_class: str | None = None) -> list[dict]:
    out = []
    mapping = None
    for table in tables:
        for row in table:
            if not row:
                continue
            m = _map_header(row)
            if m:
                mapping = m
                continue
            if not mapping:
                continue
            rec = {k: clean_text(row[i]) if i < len(row) else None for i, k in mapping.items()}
            firm = rec.get("firm")
            if not firm or re.fullmatch(r"\d+", firm):
                continue
            out.append({
                "display_name": firm,
                "normalised_name": normalise_firm(firm),
                "registration_no": rec.get("registration_no"),
                "class": rec.get("class") or default_class,
                "district": rec.get("district"),
                "source_url": source_url,
            })
    return out


def parse_pdf_bytes(data: bytes, source_url: str, default_class: str | None = None) -> list[dict]:
    tables = []
    with pdfplumber.open(io.BytesIO(data)) as pdf:
        for page in pdf.pages:
            tables.extend(page.extract_tables() or [])
    return parse_contractor_tables(tables, source_url, default_class)


def fetch_contractor_pdf(sess: PoliteSession, url: str, default_class: str | None = "A") -> list[dict]:
    r = sess.get(url)
    rows = parse_pdf_bytes(r.content, r.url, default_class)
    sess.log.set_records(url, len(rows))
    return rows
