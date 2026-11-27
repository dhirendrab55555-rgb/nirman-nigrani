"""Polite HTTP client shared by every source module.

Rules enforced here (spec Section 5 and 2.3):
  * max 1 request every 2 seconds per host (configurable, never lower than 2 s)
  * a clear, honest User-Agent
  * robots.txt is honoured (RFC 9309 semantics: 4xx -> allow, 5xx/unreachable -> disallow)
  * pages that show a captcha or a login form are detected and NOT processed
    (we never fill, solve or bypass a captcha, and never log in)
Every request is written to the SourceLog.
"""
from __future__ import annotations

import time
import urllib.robotparser
from dataclasses import dataclass, field
from urllib.parse import urlparse

import requests

from .source_log import SourceLog

USER_AGENT = (
    "RajasthanNirmanNigraniBot/0.1 (+public-interest transparency research; "
    "public pages only; contact: see repository README)"
)
MIN_INTERVAL_S = 2.0

CAPTCHA_MARKERS = (
    "captcha",
    "g-recaptcha",
    "hcaptcha",
    "enter the characters",
    "provide captcha",
)
LOGIN_MARKERS = (
    'type="password"',
    "type='password'",
    "sso.rajasthan.gov.in",
    "sign in with sso",
)


class FetchBlocked(Exception):
    """Raised when a page must not be (or could not be) processed."""

    def __init__(self, url: str, reason: str):
        super().__init__(f"{reason}: {url}")
        self.url = url
        self.reason = reason


def looks_like_captcha(html: str) -> bool:
    low = html.lower()
    return any(m in low for m in CAPTCHA_MARKERS)


def looks_like_login(html: str) -> bool:
    low = html.lower()
    return any(m in low for m in LOGIN_MARKERS)


@dataclass
class PoliteSession:
    log: SourceLog
    min_interval_s: float = MIN_INTERVAL_S
    timeout_s: float = 30.0
    user_agent: str = USER_AGENT
    _last_hit: dict = field(default_factory=dict)
    _robots: dict = field(default_factory=dict)
    session: requests.Session = field(default_factory=requests.Session)
    # Optional HTTP(S)/SOCKS proxies, used ONLY for public GETs to hosts in proxy_hosts
    # (Rajasthan govt portals refuse non-Indian IPs). TLS verification always stays on and
    # no credentials or API keys are ever sent through a proxy.
    proxies: list = field(default_factory=list)
    proxy_hosts: tuple = (".rajasthan.gov.in",)
    _proxy_idx: int = 0

    def __post_init__(self) -> None:
        if self.min_interval_s < MIN_INTERVAL_S:
            raise ValueError("min_interval_s may not be below 2 seconds (spec Section 5)")
        self.session.headers.update({"User-Agent": self.user_agent, "Accept-Language": "en-IN,en;q=0.8,hi;q=0.6"})

    # ---- rate limit -------------------------------------------------
    def _wait(self, host: str) -> None:
        last = self._last_hit.get(host)
        if last is not None:
            delta = time.monotonic() - last
            if delta < self.min_interval_s:
                time.sleep(self.min_interval_s - delta)
        self._last_hit[host] = time.monotonic()

    # ---- robots.txt -------------------------------------------------
    def _use_proxy(self, host: str) -> bool:
        return bool(self.proxies) and any(host.endswith(h) for h in self.proxy_hosts)

    def _send(self, method, url, host, params=None, data=None):
        """One polite request; with proxies, rotate to the next proxy on a network error."""
        tries = len(self.proxies) if self._use_proxy(host) else 1
        last_exc = None
        for _ in range(max(1, tries)):
            self._wait(host)
            kw = {}
            if self._use_proxy(host):
                px = self.proxies[self._proxy_idx % len(self.proxies)]
                kw["proxies"] = {"http": px, "https": px}
            try:
                return self.session.request(method, url, params=params, data=data,
                                            timeout=self.timeout_s, verify=True, **kw)
            except requests.RequestException as exc:
                last_exc = exc
                if self._use_proxy(host):
                    self.log.add(url, None, 0, f"proxy failed, rotating: {type(exc).__name__}")
                    self._proxy_idx += 1
        raise last_exc

    def allowed(self, url: str) -> bool:
        p = urlparse(url)
        base = f"{p.scheme}://{p.netloc}"
        if base not in self._robots:
            rp = urllib.robotparser.RobotFileParser()
            robots_url = base + "/robots.txt"
            try:
                r = self._send("GET", robots_url, p.netloc)
                status = r.status_code
                if 400 <= status < 500:
                    rp.parse([])  # no robots.txt -> everything allowed
                elif status >= 500:
                    rp.parse(["User-agent: *", "Disallow: /"])
                else:
                    rp.parse(r.text.splitlines())
                self.log.add(robots_url, status, 0, "robots.txt")
            except requests.RequestException as exc:
                rp.parse(["User-agent: *", "Disallow: /"])
                self.log.add(robots_url, None, 0, f"robots.txt unreachable -> treated as disallow ({type(exc).__name__})")
            self._robots[base] = rp
        return self._robots[base].can_fetch(self.user_agent, url)

    # ---- fetch --------------------------------------------------------
    def get(self, url: str, *, params=None, allow_captcha_page: bool = False) -> requests.Response:
        return self._request("GET", url, params=params, allow_captcha_page=allow_captcha_page)

    def post(self, url: str, *, data=None) -> requests.Response:
        return self._request("POST", url, data=data)

    def _request(self, method, url, params=None, data=None, allow_captcha_page=False):
        if not self.allowed(url):
            self.log.add(url, None, 0, "skipped: disallowed by robots.txt (or robots unreachable)")
            raise FetchBlocked(url, "robots_disallow_or_unreachable")
        host = urlparse(url).netloc
        try:
            r = self._send(method, url, host, params=params, data=data)
        except requests.RequestException as exc:
            self.log.add(url, None, 0, f"unreachable_host: {type(exc).__name__}: {str(exc)[:160]}")
            raise FetchBlocked(url, "unreachable_host") from exc
        text = r.text or ""
        self.log.add(r.url, r.status_code, 0, "fetched")
        if looks_like_login(text):
            self.log.add(r.url, r.status_code, 0, "skipped: login page (not scraped)")
            raise FetchBlocked(url, "login_required")
        if looks_like_captcha(text) and not allow_captcha_page:
            self.log.add(r.url, r.status_code, 0, "skipped: captcha present (never bypassed)")
            raise FetchBlocked(url, "captcha_required")
        return r
