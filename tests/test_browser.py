"""Браузер: на LAN IP JS не падает, вкладки модулей рисуются."""
from __future__ import annotations

import os

import pytest
from playwright.sync_api import sync_playwright

URL_127 = os.environ.get("UI_URL_127", "http://127.0.0.1:8080")
URL_LAN = os.environ.get("UI_URL_LAN", "")
HAS_LAN = bool(URL_LAN and URL_LAN != URL_127)
BOTH_URLS = [URL_127] + ([URL_LAN] if HAS_LAN else [])

skip_no_lan = pytest.mark.skipif(not HAS_LAN, reason="UI_URL_LAN not set or equals localhost")


def _page_state(url: str) -> dict:
    errors: list[str] = []
    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        page = browser.new_page()
        page.on("pageerror", lambda exc: errors.append(str(exc)))
        page.goto(url, wait_until="networkidle", timeout=30_000)
        state = page.evaluate(
            """() => ({
                tabs: document.querySelectorAll('#module-tabs button').length,
                tagline: document.getElementById('site-tagline')?.textContent || '',
                gallery: document.querySelectorAll('#gallery img').length,
                secure: window.isSecureContext,
            })"""
        )
        browser.close()
    return {"errors": errors, **state}


@pytest.mark.parametrize("url", BOTH_URLS)
def test_module_tabs_render(url: str) -> None:
    s = _page_state(url)
    assert not s["errors"], f"JS errors: {s['errors']}"
    assert s["tabs"] >= 2, f"tabs={s['tabs']}"
    assert s["tagline"], "tagline empty — config не загрузился"


@skip_no_lan
def test_lan_not_secure_context() -> None:
    s = _page_state(URL_LAN)
    assert s["secure"] is False
