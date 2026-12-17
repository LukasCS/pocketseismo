"""Opens the built page in headless Chromium (Playwright) and prints what it shows, as JSON on the last line.

Usage: python tools/browser_check.py BASE_URL [--shots DIR]
Needs: pip install playwright, then: python -m playwright install chromium
"""
import json
import sys

from playwright.sync_api import sync_playwright

SHOTS = [
    ("1-real-recording-rjob.png", "?scenario=0&t=end"),
    ("2-simulated-m5-trigger.png", "?scenario=1&t=17"),
    ("3-simulated-m5-result.png", "?scenario=1&t=end"),
    ("4-simulated-m58-95km.png", "?scenario=3&t=end"),
]


def state(page):
    page.wait_for_function("document.getElementById('state').value !== ''")
    return json.loads(page.eval_on_selector("#state", "e => e.value"))


def colours(page):
    return page.evaluate("""() => {
        const c = document.getElementById('traces'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data;
        const seen = new Set();
        for (let i = 0; i < d.length; i += 4 * 7) seen.add((d[i] >> 3) + ',' + (d[i + 1] >> 3) + ',' + (d[i + 2] >> 3));
        return seen.size;
    }""")


def main():
    base = sys.argv[1].rstrip("/") + "/"
    shots = sys.argv[sys.argv.index("--shots") + 1] if "--shots" in sys.argv else None
    errors = []
    out = {}
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page(viewport={"width": 1280, "height": 800})
        page.on("pageerror", lambda e: errors.append(str(e)))
        page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
        page.goto(base + "?scenario=1&t=end")
        s = state(page)
        page.wait_for_timeout(300)
        out["end"] = state(page)
        out["banner"] = page.inner_text("#recorded")
        out["colours"] = colours(page)
        out["foundTable"] = page.inner_text("#found")
        page.goto(base + "?scenario=1")
        state(page)
        page.click("#play")
        page.wait_for_timeout(1500)
        out["afterPlay"] = state(page)
        page.goto(base + "?scenario=1&t=10")
        out["beforeQuake"] = state(page)
        if shots:
            for name, query in SHOTS:
                page.goto(base + query)
                state(page)
                page.wait_for_timeout(300)
                page.screenshot(path=f"{shots}/{name}")
        browser.close()
    out["errors"] = errors
    print(json.dumps(out))


if __name__ == "__main__":
    main()
