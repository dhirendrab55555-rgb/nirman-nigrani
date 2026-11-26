"""Link a tender to a contractor (spec 3.2).

Contractor names come from tender results / SPPP work orders / comparison charts (L1).
Names are normalised (strip "M/s", punctuation, case, Ltd/Pvt Ltd) and matched to the PWD
registered-contractor list. One contractor_id per normalised firm name.
"""
from __future__ import annotations

from dataclasses import dataclass

from rapidfuzz import fuzz, process

from .normalise import contractor_id_for, normalise_firm


@dataclass
class Contractor:
    id: str
    normalised_name: str
    display_name: str
    registration_no: str | None = None
    klass: str | None = None
    district: str | None = None
    debarred: bool = False
    debar_source_url: str | None = None
    source_url: str | None = None

    def to_dict(self) -> dict:
        return {
            "id": self.id, "normalised_name": self.normalised_name, "display_name": self.display_name,
            "registration_no": self.registration_no, "class": self.klass, "district": self.district,
            "debarred": self.debarred, "debar_source_url": self.debar_source_url, "source_url": self.source_url,
        }


class ContractorRegistry:
    def __init__(self, registered: list[dict] | None = None, threshold: int = 92):
        self.by_norm: dict[str, Contractor] = {}
        self.threshold = threshold
        for r in registered or []:
            self.add_registered(r)

    def add_registered(self, r: dict) -> Contractor | None:
        norm = r.get("normalised_name") or normalise_firm(r.get("display_name"))
        if not norm:
            return None
        c = self.by_norm.get(norm)
        if c is None:
            c = Contractor(id=contractor_id_for(norm), normalised_name=norm, display_name=r.get("display_name") or norm,
                           source_url=r.get("source_url"))
            self.by_norm[norm] = c
        c.registration_no = c.registration_no or r.get("registration_no")
        c.klass = c.klass or r.get("class")
        c.district = c.district or r.get("district")
        return c

    def resolve(self, raw_name: str | None, source_url: str | None = None) -> tuple[Contractor | None, float]:
        """Return (contractor, match_score 0-1). Unknown firms get a new id (score 0 = unregistered)."""
        norm = normalise_firm(raw_name)
        if not norm:
            return None, 0.0
        if norm in self.by_norm:
            return self.by_norm[norm], 1.0
        if self.by_norm:
            hit = process.extractOne(norm, list(self.by_norm), scorer=fuzz.token_sort_ratio, score_cutoff=self.threshold)
            if hit:
                return self.by_norm[hit[0]], hit[1] / 100.0
        c = Contractor(id=contractor_id_for(norm), normalised_name=norm, display_name=raw_name.strip(), source_url=source_url)
        self.by_norm[norm] = c
        return c, 0.0

    def mark_debarred(self, debarred_rows: list[dict]) -> int:
        n = 0
        for d in debarred_rows:
            norm = d.get("firm_norm") or normalise_firm(d.get("firm"))
            if not norm:
                continue
            target = self.by_norm.get(norm)
            if target is None and self.by_norm:
                hit = process.extractOne(norm, list(self.by_norm), scorer=fuzz.token_sort_ratio, score_cutoff=95)
                target = self.by_norm[hit[0]] if hit else None
            if target:
                target.debarred = True
                target.debar_source_url = d.get("source_url")
                n += 1
        return n

    def all(self) -> list[Contractor]:
        return list(self.by_norm.values())
