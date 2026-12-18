"""Browser test of the lost submit watchdog (#672, #1053).

    python3 test/js/submit_watch_test.py

Loads assets/js/submit_watch.js in headless Chrome with a small play form and a fake
liveSocket. A submit that the server acknowledges and that then sees a
disconnect does not show "Not sent, try again". A submit that never reaches
the server shows it. The input and the / button lock after submit serialization,
and unlock when submit_received arrives while data-busy stays "false".
"""
import pathlib, sys
from playwright.sync_api import sync_playwright

source = (pathlib.Path(__file__).parents[2] / "assets/js/submit_watch.js").read_text()
source = source.replace("export function watchSubmits", "window.watchSubmits = function watchSubmits")

PAGE = """
<div data-phx-main>
  <p id="submit-not-sent" hidden>Not sent, try again</p>
  <form id="action-form" data-busy="false">
    <button id="slash-open" type="button">/</button>
    <input name="message" value="look">
    <button id="act-button" type="submit">Write</button>
  </form>
  <button id="pick" phx-click="pick_clarification">Pick</button>
</div>
"""

STATE = """() => ({
  input: document.querySelector('input[name=message]').disabled,
  slash: document.querySelector('#slash-open').disabled,
  button: document.querySelector('#act-button').disabled,
  notice: !document.querySelector('#submit-not-sent').hidden,
})"""

failures = []


def check(name, ok, detail=None):
    print(("ok   " if ok else "FAIL ") + name, "" if ok else detail)
    if not ok:
        failures.append(name)


def setup(page, connected=True):
    page.set_content(PAGE)
    page.evaluate("document.querySelector('#action-form').addEventListener('submit', (e) => e.preventDefault())")
    page.evaluate("(c) => { window.liveSocket = {connected: c, isConnected() { return this.connected }} }", connected)
    page.add_script_tag(content=source)
    page.evaluate("window.watchSubmits()")


def disconnect(page):
    page.evaluate("""() => {
      window.liveSocket.connected = false;
      document.querySelector('[data-phx-main]').classList.add('phx-error');
    }""")
    page.wait_for_timeout(100)


with sync_playwright() as p:
    browser = p.chromium.launch(executable_path="/usr/bin/google-chrome")
    page = browser.new_page()

    # 1. Bubble-phase submit listeners (like LiveView on window/document) must
    # see the player's text in FormData before controls lock.
    setup(page)
    page.evaluate("""() => {
      window.seen = {doc: null, win: null};
      document.addEventListener('submit', (e) => {
        window.seen.doc = new FormData(e.target).get('message');
      });
      window.addEventListener('submit', (e) => {
        window.seen.win = new FormData(e.target).get('message');
      });
    }""")
    page.click("#act-button")
    page.wait_for_timeout(50)
    seen = page.evaluate("window.seen")
    s = page.evaluate(STATE)
    check("bubble-phase submit listener sees message in FormData", seen["doc"] == "look" and seen["win"] == "look", seen)
    check("submit locks the input, the / button and Write", s["input"] and s["slash"] and s["button"], s)
    page.evaluate("""() => {
      document.querySelector('#action-form').dataset.busy = 'true';
      window.dispatchEvent(new CustomEvent('phx:submit_received'));
    }""")
    disconnect(page)
    page.wait_for_timeout(500)
    s = page.evaluate(STATE)
    check("acknowledged submit then disconnect shows no notice", not s["notice"], s)
    check("acknowledged submit then disconnect keeps the lock to the server", s["input"], s)

    # 2. Refused/empty submit: submit_received arrives while data-busy stays "false".
    setup(page)
    page.click("#act-button")
    page.wait_for_timeout(50)
    s = page.evaluate(STATE)
    check("refused submit locks controls at first", s["input"] and s["slash"] and s["button"], s)
    page.evaluate("window.dispatchEvent(new CustomEvent('phx:submit_received'))")
    s = page.evaluate(STATE)
    check("submit_received with data-busy=false unlocks controls", not s["input"] and not s["slash"] and not s["button"] and not s["notice"], s)

    # 3. Deferred lock does not re-lock after an immediate unlock in the same turn.
    setup(page)
    page.evaluate("""() => {
      const form = document.querySelector('#action-form');
      form.dispatchEvent(new Event('submit', {bubbles: true, cancelable: true}));
      window.dispatchEvent(new CustomEvent('phx:submit_received'));
    }""")
    page.wait_for_timeout(50)
    s = page.evaluate(STATE)
    check("immediate submit_received with data-busy=false prevents deferred lock", not s["input"] and not s["slash"] and not s["button"], s)

    setup(page)
    page.click("#act-button")
    disconnect(page)
    page.wait_for_timeout(500)
    s = page.evaluate(STATE)
    check("disconnect before the acknowledgement is not a lost submit yet", not s["notice"] and s["input"], s)

    setup(page)
    page.click("#act-button")
    page.wait_for_timeout(500)
    s = page.evaluate(STATE)
    check("submit with no acknowledgement waits", not s["notice"] and s["input"], s)

    setup(page, connected=False)
    page.click("#act-button")
    page.wait_for_timeout(200)
    s = page.evaluate(STATE)
    check("submit while disconnected shows the notice", s["notice"], s)
    check("submit while disconnected unlocks the input", not s["input"] and not s["button"], s)

    setup(page)
    page.click("#pick")
    page.evaluate("""() => {
      document.querySelector('#action-form').dataset.busy = 'true';
      window.dispatchEvent(new CustomEvent('phx:submit_received'));
    }""")
    disconnect(page)
    s = page.evaluate(STATE)
    check("acknowledged clarification pick then disconnect shows no notice", not s["notice"], s)

    browser.close()

print("failures:", failures)
sys.exit(1 if failures else 0)
