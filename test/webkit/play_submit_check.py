"""WebKit check of the lost submit watchdog on the play page (#672).

    python3 test/webkit/play_submit_check.py <base_url> <cookie_file> <session_id> <shot_dir> [--strict]

Needs the server of test/webkit/serve.exs and a play session id. The check
drops the "send_message" frame on the LiveView socket, so the submit never
reaches the server. On a phone (390x844) the input must unlock and show
"Not sent, try again" within about 35 seconds. A normal submit must keep
the notice hidden. Prints one JSON report; with --strict it exits 1 when a
check fails.
"""
import json, sys, time
from playwright.sync_api import sync_playwright

base, cookie_file, session_id, shots = sys.argv[1:5]
strict = "--strict" in sys.argv
cookie = open(cookie_file).read().strip()
report, failures = {}, []


def check(name, ok, detail=None):
    report[name] = {"ok": bool(ok), "detail": detail}
    if not ok:
        failures.append(name)


def drop_submits(ws):
    server = ws.connect_to_server()

    def from_page(message):
        text = message if isinstance(message, str) else message.decode("utf-8", "ignore")
        if '"send_message"' in text:
            report.setdefault("dropped", []).append(text[:200])
            return
        server.send(message)

    ws.on_message(from_page)
    server.on_message(lambda message: ws.send(message))


STATE = """
() => {
  const input = document.querySelector('#action-form input[name=message]');
  const button = document.querySelector('#act-button');
  const notice = document.querySelector('#submit-not-sent');
  return {
    input_disabled: input.disabled, input_readonly: input.readOnly,
    button_disabled: button.disabled, button_text: button.textContent.trim(),
    notice_shown: !!notice && !notice.hidden, notice_text: notice ? notice.textContent.trim() : null,
  };
}
"""

with sync_playwright() as p:
    browser = p.webkit.launch()
    phone = p.devices["iPhone 13"]

    # 1. A normal submit: the server answers, so the notice stays hidden.
    ctx = browser.new_context(**phone)
    ctx.add_cookies([{"name": "_ex_tales_forge_key", "value": cookie, "url": base}])
    page = ctx.new_page()
    page.goto(f"{base}/play/{session_id}")
    page.wait_for_selector("#action-form input[name=message]:not([disabled])")
    page.fill("#action-form input[name=message]", "look around")
    page.click("#act-button")
    page.wait_for_selector("#action-form input[name=message]:not([disabled])", timeout=60000)
    time.sleep(1)
    s = page.evaluate(STATE)
    check("normal submit keeps the notice hidden", not s["notice_shown"], s)
    ctx.close()

    # 2. A dropped submit: the input unlocks with "Not sent, try again".
    ctx = browser.new_context(**phone)
    ctx.add_cookies([{"name": "_ex_tales_forge_key", "value": cookie, "url": base}])
    ctx.route_web_socket("**/live/websocket*", drop_submits)
    page = ctx.new_page()
    page.goto(f"{base}/play/{session_id}")
    page.wait_for_selector("#action-form input[name=message]:not([disabled])")
    page.fill("#action-form input[name=message]", "look around")
    started = time.time()
    page.click("#act-button")
    time.sleep(1)
    s = page.evaluate(STATE)
    check("dropped submit locks the input at first", s["button_disabled"], s)
    page.screenshot(path=f"{shots}/phone-dropped-waiting.png")

    shown = False
    while time.time() - started < 45:
        if page.evaluate(STATE)["notice_shown"]:
            shown = True
            break
        time.sleep(0.5)
    elapsed = round(time.time() - started, 1)
    s = page.evaluate(STATE)
    check("dropped submit was dropped", len(report.get("dropped", [])) >= 1, report.get("dropped"))
    check("dropped submit shows the notice", shown, elapsed)
    check("notice text", s["notice_text"] == "Not sent, try again", s["notice_text"])
    check("input unlocked", not s["input_disabled"] and not s["input_readonly"], s)
    check("button unlocked", not s["button_disabled"], s)
    check("button reads Write", s["button_text"] == "Write", s["button_text"])
    check("notice after about 35 s", 34 <= elapsed <= 40, elapsed)
    page.screenshot(path=f"{shots}/phone-not-sent.png")
    browser.close()

report["failures"] = failures
print(json.dumps(report, indent=2))
sys.exit(1 if strict and failures else 0)
