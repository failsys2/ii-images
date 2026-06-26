"""API smoke: localhost и LAN IP отдают одно и то же."""
from __future__ import annotations

import os

import httpx
import pytest

URL_127 = os.environ.get("UI_URL_127", "http://127.0.0.1:8080")
URL_LAN = os.environ.get("UI_URL_LAN", "")
HAS_LAN = bool(URL_LAN and URL_LAN != URL_127)
BOTH_URLS = [URL_127] + ([URL_LAN] if HAS_LAN else [])

skip_no_lan = pytest.mark.skipif(not HAS_LAN, reason="UI_URL_LAN not set or equals localhost")


@pytest.fixture(scope="module")
def client() -> httpx.Client:
    with httpx.Client(timeout=15.0) as c:
        yield c


def _config(client: httpx.Client, base: str) -> dict:
    r = client.get(f"{base}/api/config")
    r.raise_for_status()
    return r.json()


def test_ui_reachable(client: httpx.Client) -> None:
    r = client.get(f"{URL_127}/")
    assert r.status_code == 200
    assert "ii-images" in r.text


def test_config_has_modules(client: httpx.Client) -> None:
    cfg = _config(client, URL_127)
    assert "gen" in cfg["modules"]
    assert "upgrade" in cfg["modules"]
    assert cfg["site"].get("tagline")
    assert cfg["queue"].get("max_recent", 0) >= 1
    assert cfg["behavior"].get("translate_prompts") is True


def test_thumb_404_for_missing(client: httpx.Client) -> None:
    r = client.get(f"{URL_127}/api/thumb/gen/output/nonexistent.png")
    assert r.status_code == 404


@skip_no_lan
def test_lan_url_configured() -> None:
    assert URL_LAN != URL_127


@skip_no_lan
def test_config_identical_127_and_lan(client: httpx.Client) -> None:
    a = _config(client, URL_127)
    b = _config(client, URL_LAN)
    assert set(a["modules"]) == set(b["modules"])
    assert a["site"] == b["site"]
    assert a["queue"]["max_size"] == b["queue"]["max_size"]


def test_static_no_cache(client: httpx.Client) -> None:
    r = client.get(f"{URL_127}/static/app.js")
    assert r.status_code == 200
    assert "no-cache" in r.headers.get("cache-control", "")


@pytest.mark.parametrize("base", BOTH_URLS)
def test_html_versioned_assets(client: httpx.Client, base: str) -> None:
    html = client.get(f"{base}/").text
    assert "app.js?v=" in html
    assert "style.css?v=" in html
