"""source_log(id, url, fetched_at, http_status, records_found, notes) -- spec Section 7."""
from __future__ import annotations

import csv
import json
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path


@dataclass
class SourceLogEntry:
    id: int
    url: str
    fetched_at: str
    http_status: int | None
    records_found: int
    notes: str


class SourceLog:
    def __init__(self) -> None:
        self.entries: list[SourceLogEntry] = []

    def add(self, url: str, http_status: int | None, records_found: int, notes: str = "") -> SourceLogEntry:
        e = SourceLogEntry(
            id=len(self.entries) + 1,
            url=url,
            fetched_at=datetime.now(timezone.utc).isoformat(timespec="seconds"),
            http_status=http_status,
            records_found=records_found,
            notes=notes,
        )
        self.entries.append(e)
        return e

    def set_records(self, url: str, n: int) -> None:
        """Update records_found on the most recent entry for this url."""
        for e in reversed(self.entries):
            if e.url == url:
                e.records_found = n
                return

    def to_rows(self) -> list[dict]:
        return [asdict(e) for e in self.entries]

    def write(self, out_dir: Path) -> None:
        out_dir.mkdir(parents=True, exist_ok=True)
        rows = self.to_rows()
        (out_dir / "source_log.json").write_text(json.dumps(rows, indent=2, ensure_ascii=False), encoding="utf-8")
        with open(out_dir / "source_log.csv", "w", newline="", encoding="utf-8") as fh:
            w = csv.DictWriter(fh, fieldnames=["id", "url", "fetched_at", "http_status", "records_found", "notes"])
            w.writeheader()
            w.writerows(rows)

    def zero_count_alerts(self) -> list[SourceLogEntry]:
        """Spec 13: alert when record counts drop to zero."""
        return [e for e in self.entries if e.records_found == 0 and "robots.txt" not in e.notes]
