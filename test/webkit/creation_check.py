"""WebKit check of the creation page on a phone and a laptop (test/webkit/README.md).

    python3 test/webkit/creation_check.py <base_url> <cookie_file> <shot_dir> <prefix> [--strict]

Needs the server of test/webkit/serve.exs. Prints one JSON report; with
--strict it exits 1 when a check fails.
"""
import json, os, sys, time
from playwright.sync_api import sync_playwright

base, cookie_file, shots, prefix = sys.argv[1:5]
strict = "--strict" in sys.argv
cookie = open(cookie_file).read().strip()
report, failures = {}, []

FAKE_VV = """
(() => {
  const real = window.visualViewport;
  window.__kb = 0;
  const vv = new EventTarget();
  Object.defineProperty(vv, 'height', {get: () => window.innerHeight - window.__kb});
  Object.defineProperty(vv, 'width', {get: () => window.innerWidth});
  Object.defineProperty(vv, 'offsetTop', {get: () => 0});
  Object.defineProperty(vv, 'offsetLeft', {get: () => 0});
  Object.defineProperty(vv, 'pageTop', {get: () => window.scrollY});
  Object.defineProperty(vv, 'scale', {get: () => 1});
  Object.defineProperty(window, 'visualViewport', {get: () => vv});
  window.__openKeyboard = (h) => { window.__kb = h; vv.dispatchEvent(new Event('resize')); vv.dispatchEvent(new Event('scroll')); };
})();
"""

PROBE = """
() => {
  const el = (id) => document.getElementById(id);
  const hit = (id) => {
    const b = el(id); if (!b) return 'missing';
    const r = b.getBoundingClientRect();
    if (r.width === 0) return 'hidden';
    const x = r.left + r.width / 2, y = r.top + r.height / 2;
    if (y < 0 || y > innerHeight || x < 0 || x > innerWidth) return 'offscreen';
    const t = document.elementFromPoint(x, y);
    return t && (t === b || b.contains(t)) ? 'ok' : ('covered by ' + (t ? (t.id || t.className || t.tagName) : 'nothing'));
  };
  const visible = (n) => { const r = n.getBoundingClientRect(); const s = getComputedStyle(n);
    return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none'; };
  const gm = [...document.querySelectorAll('[data-turn="gm"]')];
  const lastGm = gm.length ? gm[gm.length - 1].querySelector('.ms-turn-text').textContent.trim() : null;
  let shown = 0;
  if (lastGm) {
    const probe = lastGm.slice(0, 40);
    for (const n of document.querySelectorAll('[data-turn="gm"] .ms-turn-text, .ms-creation-latest-line'))
      if (visible(n) && n.innerText.includes(probe)) shown++;
  }
  const shell = document.querySelector('.play-shell');
  const scrollers = [...document.querySelectorAll('*')].filter(n => {
    const s = getComputedStyle(n).overflowY; return (s === 'auto' || s === 'scroll') && n.scrollHeight > n.clientHeight + 1
      && !n.classList.contains('ms-creation-latest'); }).map(n => n.id || n.className.split(' ')[0]);
  const foot = el('creation-foot');
  const fr = foot ? foot.getBoundingClientRect() : null;
  const kids = foot ? [...foot.querySelectorAll('#creation-latest, #creation-line, #creation-write, #creation-begin')] : [];
  const overlaps = [];
  for (let i = 0; i < kids.length; i++) for (let j = i + 1; j < kids.length; j++) {
    const a = kids[i].getBoundingClientRect(), b = kids[j].getBoundingClientRect();
    if (a.width && b.width && a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1)
      overlaps.push(kids[i].id + '/' + kids[j].id);
  }
  const line = el('creation-line');
  return {
    write: hit('creation-write'), begin: hit('creation-begin'), input: hit('creation-line'),
    gm_line_shown: shown, scrollers, overlaps,
    room_bg: shell && getComputedStyle(shell).backgroundColor,
    line_font_px: line && parseFloat(getComputedStyle(line).fontSize),
    needed: (el('creation-needed') || {}).innerText,
    foot_bottom: fr && Math.round(fr.bottom), viewport_h: innerHeight, vv_h: visualViewport.height,
    foot_bg: foot && getComputedStyle(foot).backgroundColor,
    line_value: line && line.value, line_disabled: line && line.disabled,
    write_disabled: !!el('creation-write') && (el('creation-write').disabled || !!el('creation-write').closest('[inert]')),
    begin_text: el('creation-begin') && el('creation-begin').innerText,
    status: (el('creation-latest') || {}).innerText,
    turns: [...document.querySelectorAll('[data-turn]')].map(n => n.dataset.turn + ':' + n.innerText.replace(/\\s+/g, ' ').slice(0, 60)),
  };
}
"""

def check(name, cond, info):
    if not cond:
        failures.append(f"{name}: {info}")

def shot(page, name):
    path = f"{shots}/{prefix}-{name}.png"
    page.screenshot(path=path)
    report.setdefault("shots", []).append(path)

GM_COUNT = "document.querySelectorAll('[data-turn=\"gm\"]').length"

def wait_gm(page, before):
    page.wait_for_function(f"{GM_COUNT} > {before} && !document.getElementById('creation-thinking')", timeout=15000)

def start(p, browser, device):
    ctx = browser.new_context(**device)
    ctx.add_cookies([{"name": "_ex_tales_forge_key", "value": cookie, "url": base}])
    ctx.add_init_script(FAKE_VV)
    page = ctx.new_page()
    page.goto(base + "/new/tin_valley")
    page.wait_for_selector("[data-phx-main].phx-connected")
    if page.locator("button[phx-click=turn_page]").count():
        page.click("button[phx-click=turn_page]")
    page.wait_for_selector("#creation-line")
    return ctx, page

STAT = "(parseInt(document.querySelector('#sheet-stat-{0} .ms-slider-thumb').innerText) || 0)"

def stat(page, name):
    return page.evaluate(STAT.format(name))

def step(page, name, direction):
    # One tap on the - (down) or + (up) of a stat; waits for the number to move.
    before = stat(page, name)
    page.click(f"#sheet-stat-{name} .ms-scale-nudge-{direction}")
    page.wait_for_function(STAT.format(name) + f" != {before}", timeout=5000)

def swap(page, giver, taker):
    # Lower one stat (frees a point), raise another (spends it).
    step(page, giver, "down")
    step(page, taker, "up")

def giver(page):
    for name in ["CHA", "INT", "WIS", "CON", "DEX"]:
        if page.locator(f'#sheet-stat-{name} .ms-scale-nudge-down[aria-disabled="false"]').count():
            return name
    raise Exception("no stat can give a point")

def max_str(page):
    for _ in range(18):
        if stat(page, "STR") >= 18:
            break
        swap(page, giver(page), "STR")

SLIDERS = """
() => {
  const sz = (n) => { const r = n.getBoundingClientRect(); return [Math.round(r.width * 10) / 10, Math.round(r.height * 10) / 10]; };
  const thumbs = [...document.querySelectorAll('.ms-slider-thumb')].map(sz);
  const steps = [...document.querySelectorAll('.ms-scale-nudge')].map(sz);
  const tracks = [...document.querySelectorAll('[role=slider]')].map(n => ({
    id: n.id, text: n.getAttribute('aria-valuetext'), now: n.getAttribute('aria-valuenow'),
    min: n.getAttribute('aria-valuemin'), max: n.getAttribute('aria-valuemax')}));
  const hint = [...document.querySelectorAll('#sheet-slider-hint')].map(n => n.innerText.trim());
  const pts = document.getElementById('sheet-points-left');
  const tr = document.querySelector('#sheet-stat-STR-track').getBoundingClientRect();
  const th = document.querySelector('#sheet-stat-STR .ms-slider-thumb').getBoundingClientRect();
  return {thumbs, steps, tracks, hint, points: pts && pts.innerText.replace(/\\s+/g, ' ').trim(),
          left: pts && parseInt(pts.dataset.left), page_w: document.documentElement.scrollWidth,
          thumb_in_row: th.left >= tr.left - th.width / 2 - 1 && th.right <= tr.right + th.width / 2 + 1};
}
"""

def sliders(page, name):
    # PR 1 of the sheet: a 44px thumb with the number and a 44px - and + on
    # every OCEAN and stat slider, role=slider with a value text, one static
    # hint, the points left; the keys and a drag make the same steps.
    page.evaluate("document.getElementById('sheet-carriage').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    shot(page, f"{name}-ocean-sliders")
    page.evaluate("document.getElementById('part-sheet').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    r = page.evaluate(SLIDERS); report[f"{name}-sliders"] = r; shot(page, f"{name}-stat-sliders")
    check(f"{name} 11 sliders", len(r["tracks"]) == 11, len(r["tracks"]))
    check(f"{name} 44px thumbs", len(r["thumbs"]) == 11 and min(min(t) for t in r["thumbs"]) >= 43.5, r["thumbs"])
    check(f"{name} 44px - and +", len(r["steps"]) == 22 and min(min(t) for t in r["steps"]) >= 43.5, r["steps"])
    check(f"{name} value text names a pole", all(t["text"] and (" between " in t["text"] or " rather " in t["text"]) for t in r["tracks"]), r["tracks"])
    check(f"{name} one static hint", r["hint"] == ["Drag the marker, or tap − and +."], r["hint"])
    check(f"{name} points left shown", bool(r["points"]) and r["points"].startswith("Points left:"), r["points"])
    check(f"{name} sliders no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])
    check(f"{name} thumb stays on its row", r["thumb_in_row"], r)

    # The keys: free a point, then ArrowRight raises DEX by one; ArrowLeft goes back.
    step(page, giver(page), "down")
    dex = stat(page, "DEX")
    page.focus("#sheet-stat-DEX-track")
    page.keyboard.press("ArrowRight")
    page.wait_for_function(STAT.format("DEX") + f" == {dex + 1}", timeout=5000)
    page.keyboard.press("ArrowLeft")
    page.wait_for_function(STAT.format("DEX") + f" == {dex}", timeout=5000)

    # A drag of the thumb to the far end of the track: DEX rises by the points left, at most to 18.
    left = page.evaluate(SLIDERS)["left"]
    box = page.locator("#sheet-stat-DEX-track").bounding_box()
    thumb = page.locator("#sheet-stat-DEX .ms-slider-thumb").bounding_box()
    page.mouse.move(thumb["x"] + thumb["width"] / 2, thumb["y"] + thumb["height"] / 2)
    page.mouse.down()
    page.mouse.move(box["x"] + box["width"] * 0.6, thumb["y"] + thumb["height"] / 2, steps=6)
    page.mouse.move(box["x"] + box["width"], thumb["y"] + thumb["height"] / 2, steps=6)
    page.mouse.up()
    want = min(18, dex + left)
    try:
        page.wait_for_function(STAT.format("DEX") + f" == {want}", timeout=5000)
    except Exception:
        pass
    check(f"{name} drag reaches what the points allow", stat(page, "DEX") == want, [stat(page, "DEX"), want, left])
    check(f"{name} thumb matches its number after the drag",
          page.evaluate("document.querySelector('#sheet-stat-DEX-track').dataset.value") == str(want), want)
    shot(page, f"{name}-after-drag")

PARKED = """
() => {
  const box = document.getElementById('sheet-parked');
  if (!box) return {shown: false};
  const buttons = [...box.querySelectorAll('button')].map(b => Math.round(b.getBoundingClientRect().height));
  const rows = [...box.querySelectorAll('li')].map(li => li.innerText.replace(/\\s+/g, ' ').trim());
  return {shown: true, rows, button_heights: buttons, width: Math.round(box.getBoundingClientRect().width), page_w: document.documentElement.scrollWidth};
}
"""

def parked(page, name, keyboard=False):
    # Above the pinned foot (with the keyboard open, little is left above it).
    page.evaluate("document.getElementById('sheet-parked').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    r = {**page.evaluate(PARKED), **page.evaluate(PROBE)}
    report[name] = r
    shot(page, name)
    check(f"{name} shown", r["shown"], r)
    check(f"{name} 44px Discard", r["shown"] and min(r["button_heights"]) >= 44, r.get("button_heights"))
    check(f"{name} no sideways scroll", r.get("page_w", 0) <= page.viewport_size["width"], r.get("page_w"))
    check(f"{name} overlaps", not r["overlaps"], r["overlaps"])

def say(page, text):
    before = page.evaluate(GM_COUNT)
    page.fill("#creation-line", text)
    page.click("#creation-write")
    return before

RIVAL = cookie_file + ".rival"
TYPED = "A line the page must not lose."

UNSAVED = """
() => {
  const line = document.getElementById('creation-line');
  const flash = [...document.querySelectorAll('#flash-group [role=alert], #flash-group .alert')]
    .filter(n => n.innerText.includes('Not saved'))[0];
  const fr = flash && flash.getBoundingClientRect();
  const fs = flash && getComputedStyle(flash);
  return {
    line_value: line && line.value,
    flash_text: flash && flash.innerText.replace(/\\s+/g, ' ').trim(),
    flash_in_view: !!fr && fr.width > 0 && fr.top >= 0 && fr.bottom <= innerHeight && fr.left >= 0 && fr.right <= innerWidth,
    flash_visible: !!fs && fs.visibility !== 'hidden' && fs.display !== 'none',
    generic_flash: document.body.innerText.includes('so the page shows the latest.') && !document.body.innerText.includes('Not saved'),
    thinking: !!document.getElementById('creation-thinking'),
    turns: [...document.querySelectorAll('[data-turn="player"]')].map(n => n.innerText.replace(/\\s+/g, ' ').trim()),
  };
}
"""

def unsaved(p, browser, device, name):
    # Item 1 of slice 7: another window saved first and keeps saving, so the
    # player's line cannot be written. The words stay in the box, the page says
    # plainly that nothing was saved, the GM is not asked.
    if os.path.exists(RIVAL):
        os.remove(RIVAL)
    ctx, page = start(p, browser, device)
    wait_gm(page, say(page, "Hello there."))
    wait_gm(page, say(page, "I am Kit Vale, a human thief, once a miner."))
    other = browser.new_context(**device)
    other.add_cookies([{"name": "_ex_tales_forge_key", "value": cookie, "url": base}])
    win = other.new_page()
    win.goto(page.url)
    win.wait_for_selector("[data-phx-main].phx-connected")
    win.click("#part-name-edit")
    win.fill("#part-name-form input[name=text]", "Brin")
    win.keyboard.press("Enter")
    win.wait_for_function("document.getElementById('part-name-value').innerText.includes('Brin')", timeout=5000)
    gm_before = page.evaluate(GM_COUNT)
    open(RIVAL, "w").close()
    page.fill("#creation-line", TYPED)
    page.click("#creation-write")
    try:
        page.wait_for_function("document.body.innerText.includes('Not saved')", timeout=8000)
    except Exception:
        pass
    time.sleep(0.5)
    r = page.evaluate(UNSAVED)
    r["gm_lines"] = page.evaluate(GM_COUNT) - gm_before
    report[name] = r
    shot(page, name)
    check(f"{name} words stay in the box", r["line_value"] == TYPED, r["line_value"])
    check(f"{name} says plainly not saved", bool(r["flash_text"]) and "Your words are back in the box" in r["flash_text"], r["flash_text"])
    check(f"{name} message visible", r["flash_visible"] and r["flash_in_view"], [r["flash_visible"], r["flash_in_view"]])
    check(f"{name} no generic flash", not r["generic_flash"], r)
    check(f"{name} GM not asked", not r["thinking"] and r["gm_lines"] == 0, [r["thinking"], r["gm_lines"]])
    check(f"{name} line not in the talk", not any(TYPED in t for t in r["turns"]), r["turns"])
    check(f"{name} page shows the other window's name", page.evaluate("document.getElementById('part-name-value').innerText.includes('Brin')"), "name")
    os.remove(RIVAL)
    other.close()
    # The rival is gone: the same words send again and land.
    wait_gm(page, (lambda b: (page.click("#creation-write"), b)[1])(page.evaluate(GM_COUNT)))
    r = page.evaluate(UNSAVED)
    check(f"{name} sends once the other window stops", TYPED in " ".join(r["turns"]) and r["line_value"] == "", r)
    ctx.close()

PICKS = """
() => {
  const q = (s) => [...document.querySelectorAll(s)];
  const shown = (n) => n.offsetParent !== null;
  const heights = q('.ms-word, .ms-row').filter(shown).map(b => Math.round(b.getBoundingClientRect().height));
  const struck = q('.ms-part-struck').map(n => ({id: n.id, text: n.innerText.trim(),
    line: getComputedStyle(n.querySelector('s')).textDecorationLine}));
  const checked = (k) => { const n = document.querySelector(`#part-${k} [role=radio][aria-checked=true] .ms-word-text, #part-${k} [role=radio][aria-checked=true] .ms-row-name`); return n && n.innerText.trim(); };
  const fold = document.getElementById('part-origin-fold');
  return {
    people: q('#part-people [role=radio]').length, class: q('#part-class [role=radio]').filter(shown).length,
    origin: q('#part-origin [role=radio]').filter(shown).length, min_height: heights.length ? Math.min(...heights) : null,
    chips: q('.ms-chip').length, struck, people_value: checked('people'), class_value: checked('class'),
    origin_value: checked('origin'), origin_folded: !!fold && !fold.hidden,
    focus: document.activeElement && document.activeElement.id,
    page_w: document.documentElement.scrollWidth,
  };
}
"""

def tap(page, sel):
    # Into the middle of the page, clear of the sticky dock.
    page.evaluate(f"document.querySelector('{sel}').scrollIntoView({{block: 'center'}})")
    time.sleep(0.2)
    page.click(sel)

def pickers(p, browser, device, name):
    # Reskin PR 1: sex and people are words, calling and past ruled rows that
    # fold to the chosen row; no pill chips. The arrow keys move between the
    # radios; a pick made with the keyboard folds the list and keeps the focus
    # on the folded row. A changed pick is struck through until the GM's next line.
    ctx, page = start(p, browser, device)
    wait_gm(page, say(page, "Hello there."))
    page.evaluate("document.getElementById('part-people').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    r = page.evaluate(PICKS); report[f"{name}-picks"] = r; shot(page, f"{name}-picks")
    check(f"{name} pickers", [r["people"], r["class"], r["origin"], r["chips"]] == [5, 7, 15, 0], r)
    check(f"{name} 44px pickers", (r["min_height"] or 0) >= 44, r["min_height"])
    check(f"{name} pickers no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])
    page.focus("#part-people-pick-human")
    page.keyboard.press("ArrowRight")
    r = page.evaluate(PICKS)
    check(f"{name} ArrowRight moves to the next word", r["focus"] == "part-people-pick-dwarf", r["focus"])
    page.keyboard.press("Enter")
    page.wait_for_function("document.querySelector('#part-people-pick-dwarf').getAttribute('aria-checked') === 'true'", timeout=5000)
    tap(page, "#part-class-pick-none")
    page.wait_for_selector("#part-class-fold:not([hidden])", timeout=5000)
    page.focus("#part-origin-pick-barkeep")
    page.keyboard.press("End")
    page.keyboard.press("Enter")
    page.wait_for_selector("#part-origin-fold:not([hidden])", timeout=5000)
    time.sleep(0.3)
    r = page.evaluate(PICKS); report[f"{name}-picked"] = r
    check(f"{name} picks set", [r["people_value"], r["class_value"]] == ["Dwarf", "No calling"] and r["origin_folded"], r)
    check(f"{name} focus kept on the folded row", r["focus"] == "part-origin-fold", r["focus"])
    page.evaluate("document.getElementById('part-people').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    shot(page, f"{name}-picked")
    tap(page, "#part-origin-fold")
    page.wait_for_selector("#part-origin-group:not([hidden])", timeout=5000)
    tap(page, "#part-origin-pick-miner")
    page.wait_for_selector("#part-origin-struck", timeout=5000)
    page.evaluate("document.getElementById('part-class').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    r = page.evaluate(PICKS); report[f"{name}-struck"] = r; shot(page, f"{name}-struck")
    check(f"{name} changed past", r["origin_value"] == "Miner" and r["origin_folded"], r)
    # The text holds a screen-reader "Was:" before the value.
    check(f"{name} struck through", [(x["id"], x["line"]) for x in r["struck"]] == [("part-origin-struck", "line-through")], r["struck"])
    wait_gm(page, say(page, "I hum while I work."))
    r = page.evaluate(PICKS); report[f"{name}-after-gm"] = r
    check(f"{name} struck until the GM's next line", r["struck"] == [], r["struck"])
    ctx.close()

FILLFAIL = cookie_file + ".fillfail"

FILL = """
() => {
  const q = (id) => document.getElementById(id);
  const begin = q('creation-begin'), note = q('creation-begin-note');
  const part = (id) => { const n = q(id); return n ? n.innerText.replace(/\\s+/g, ' ').trim() : null; };
  const r = begin.getBoundingClientRect();
  const t = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
  return {
    busy: begin.getAttribute('aria-busy'), disabled: begin.disabled, label: begin.innerText.trim(),
    note: note && note.innerText.replace(/\\s+/g, ' ').trim(),
    hit: t && (t === begin || begin.contains(t)) ? 'ok' : 'covered',
    height: Math.round(r.height), page_w: document.documentElement.scrollWidth,
    look: part('part-look'), carry: part('part-carry'),
    look_value: (q('part-look-value') || {}).innerText, url: location.pathname,
  };
}
"""

SEX = """
() => {
  const q = (s) => document.querySelector(s);
  const box = (n) => { const r = n.getBoundingClientRect(); return {text: n.innerText.trim(), h: Math.round(r.height), w: Math.round(r.width)}; };
  const begin = q('#creation-begin');
  return {
    words: [...document.querySelectorAll('#part-sex [role=radio]')].map(n => ({...box(n), text: n.querySelector('.ms-word-text').innerText.trim()})),
    note: (q('#creation-begin-note') || {}).innerText, needed: (q('#creation-needed') || {}).innerText,
    begin: !!begin, disabled: begin && begin.disabled,
    value: (q('#part-sex [aria-checked=true] .ms-word-text') || {}).innerText, heading: (q('#part-carry .ms-part-label') || {}).innerText,
    page_w: document.documentElement.scrollWidth,
  };
}
"""

def ready(p, browser, device, name=None):
    # A page whose tale can begin: a name (the GM), a people, calling and past
    # (the line), and a sex (a word: this line says none). With a `name`, the
    # sex words and the checklist are checked and shot before the tap.
    ctx, page = start(p, browser, device)
    wait_gm(page, say(page, "Hello there."))
    wait_gm(page, say(page, "I am Kit Vale, a human thief, once a miner."))
    page.wait_for_selector('#creation-needed a[href="#part-sex"]', timeout=5000)
    page.evaluate("document.getElementById('part-sex').scrollIntoView({block: 'center'})")
    time.sleep(0.4)
    if name:
        r = page.evaluate(SEX); report[f"{name}-sex-needed"] = r; shot(page, f"{name}-sex-needed")
        check(f"{name} sex words are Male and Female", [c["text"] for c in r["words"]] == ["Male", "Female"], r["words"])
        check(f"{name} sex words 44px", all(c["h"] >= 44 for c in r["words"]), r["words"])
        check(f"{name} no Begin yet; the checklist names the sex", not r["begin"] and "a sex" in (r["needed"] or ""), r)
        check(f"{name} sex heading is Bearing while unset", r["heading"] == "Bearing", r["heading"])
        page.evaluate("document.getElementById('creation-checklist').scrollIntoView({block: 'center'})")
        time.sleep(0.3)
        shot(page, f"{name}-checklist")
        page.evaluate("document.getElementById('part-sex').scrollIntoView({block: 'center'})")
        time.sleep(0.3)
    tap(page, "#part-sex-pick-male")
    page.wait_for_selector("#creation-begin:not([disabled])", timeout=5000)
    time.sleep(0.4)
    if name:
        r = page.evaluate(SEX); report[f"{name}-sex-set"] = r; shot(page, f"{name}-sex-set")
        check(f"{name} sex is Male, heading uses the name", r["value"] == "Male" and len(r["words"]) == 2 and r["heading"] == "How Kit Vale carries himself", r)
        check(f"{name} sex no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])
        check(f"{name} Begin appears once the sex is set", r["begin"] and not r["disabled"] and "Nothing more is needed" in (r["note"] or ""), r["note"])
        if name == "phone":
            # The 390x508 keyboard probe, now with Begin in the dock.
            page.focus("#creation-line")
            page.set_viewport_size({"width": 390, "height": 844 - 336})
            page.evaluate("window.__openKeyboard(336)")
            page.locator("#creation-line").scroll_into_view_if_needed()
            time.sleep(0.3)
            k = page.evaluate(PROBE); report["phone-keyboard-ready"] = k; shot(page, "phone-keyboard-ready")
            check("keyboard ready write", k["write"] == "ok", k["write"])
            check("keyboard ready input", k["input"] == "ok", k["input"])
            check("keyboard ready begin", k["begin"] == "ok", k["begin"])
            check("keyboard ready overlaps", not k["overlaps"], k["overlaps"])
            check("keyboard ready dock at viewport bottom", k["foot_bottom"] is not None and abs(k["foot_bottom"] - k["viewport_h"]) <= 2, [k["foot_bottom"], k["viewport_h"]])
            page.evaluate("window.__openKeyboard(0)")
            page.set_viewport_size({"width": 390, "height": 844})
            time.sleep(0.3)
    return ctx, page

EDIT = """
(id) => {
  const part = document.getElementById(id);
  const form = part.querySelector('form');
  const f = form && form.querySelector('[data-edit-field]');
  const x = form && form.querySelector('.ms-edit-cancel');
  const open = part.querySelector('.ms-part-edit');
  const pencil = open && open.querySelector('.ms-pencil');
  const by = part.querySelector('.ms-part-by');
  const accent = document.querySelector('.ms-word[aria-checked=true] .ms-word-text');
  const box = (n) => { const r = n.getBoundingClientRect(); return {w: Math.round(r.width), h: Math.round(r.height), top: Math.round(r.top), bottom: Math.round(r.bottom)}; };
  const foot = document.getElementById('creation-foot');
  return {
    form: !!form, field_focused: !!f && document.activeElement === f,
    field: f && {...box(f), font: parseFloat(getComputedStyle(f).fontSize)}, cross: x && box(x),
    buttons: form ? [...form.querySelectorAll('button')].map(b => b.getAttribute('aria-label') || b.innerText.trim()) : [],
    row_words: /\b(Save|Cancel|Change)\b/.test(part.innerText),
    value: part.querySelector('.ms-part-value').innerText.trim(),
    open_hidden: open && open.hidden, open_h: open && !open.hidden ? box(open).h : null,
    pencil_w: pencil && Math.round(pencil.getBoundingClientRect().width),
    by: by && by.innerText.replace(/\s+/g, ' ').trim(), by_px: by && parseFloat(getComputedStyle(by).fontSize),
    by_italic: by && getComputedStyle(by).fontStyle, by_muted: by && accent && getComputedStyle(by).color !== getComputedStyle(accent).color,
    described: open && open.getAttribute('aria-describedby'), data_by: part.dataset.by,
    focus: document.activeElement && document.activeElement.id, foot_top: foot && Math.round(foot.getBoundingClientRect().top),
    foot_bottom: foot && Math.round(foot.getBoundingClientRect().bottom), viewport_h: innerHeight,
    page_w: document.documentElement.scrollWidth,
    quote: (document.getElementById('part-first-line') || {innerText: null}).innerText,
    stamps: document.querySelectorAll('.ms-part-by').length,
    player_stamps: [...document.querySelectorAll('.ms-part-by')].filter(n => /your (words|change)/.test(n.innerText)).length,
  };
}
"""

def inline_edit(p, browser, device, name):
    # Sheet PR 2: the value is the control. Enter or a blur saves; Escape or
    # the 44px cross cancels; there is no button row. Only the GM's values have
    # a mark, a quiet one; the first line is a quote with no label.
    ctx, page = ready(p, browser, device)
    touch = bool(device.get("has_touch"))
    press = page.tap if touch else page.click
    def at(sel):
        page.evaluate(f"document.querySelector('{sel}').scrollIntoView({{block: 'center'}})")
        time.sleep(0.2)
    def gone(pid):
        page.wait_for_function(f"!document.querySelector('#{pid} form')", timeout=5000)
        time.sleep(0.2)

    r = page.evaluate(EDIT, "part-name"); report[f"{name}-edit-quote"] = r
    check(f"{name} quote has no label", bool(r["quote"]) and "In your words" not in r["quote"] and "Kit Vale" in r["quote"], r["quote"])
    check(f"{name} no stamp on the player's values", r["player_stamps"] == 0, r["player_stamps"])
    check(f"{name} the value row is a 44px control with a pencil", r["open_h"] and r["open_h"] >= 44 and r["pencil_w"] and r["pencil_w"] > 0, [r["open_h"], r["pencil_w"]])

    # The first Begin click fills the blanks: the look is the GM's, with the quiet mark.
    page.click("#creation-begin")
    page.wait_for_selector("#creation-begin[aria-busy=true]", timeout=5000)
    page.wait_for_function("document.getElementById('creation-begin').getAttribute('aria-busy') === 'false'", timeout=10000)
    at("#part-look")
    r = page.evaluate(EDIT, "part-look"); report[f"{name}-edit-gm-look"] = r; shot(page, f"{name}-edit-gm-look")
    check(f"{name} GM look is marked", r["by"] and r["by"].endswith("GM's suggestion") and r["data_by"] == "gm", r["by"])
    check(f"{name} mark is quiet: small, italic, muted", r["by_px"] is not None and r["by_px"] <= 13.6 and r["by_italic"] == "italic" and r["by_muted"], [r["by_px"], r["by_italic"], r["by_muted"]])
    check(f"{name} mark is the control's description", r["described"] == "part-look-by", r["described"])
    check(f"{name} GM look has no stamp of the player's", r["player_stamps"] == 0, r["player_stamps"])

    # A blur with no change cancels: the GM's value stays the GM's.
    press("#part-look-edit")
    page.wait_for_selector("#part-look-form textarea", timeout=5000)
    r = page.evaluate(EDIT, "part-look"); report[f"{name}-edit-look-open"] = r; shot(page, f"{name}-edit-look-open")
    check(f"{name} look field is focused", r["field_focused"], r["focus"])
    check(f"{name} look field is 16px or more and 44px tall", r["field"]["font"] >= 16 and r["field"]["h"] >= 44, r["field"])
    check(f"{name} look has a 44px cross and no button row", r["cross"]["w"] >= 44 and r["cross"]["h"] >= 44 and len(r["buttons"]) == 1 and not r["row_words"], [r["cross"], r["buttons"], r["row_words"]])
    page.evaluate("document.activeElement.blur()")
    gone("part-look")
    r = page.evaluate(EDIT, "part-look")
    check(f"{name} blur with no change keeps the GM's value", r["data_by"] == "gm" and bool(r["by"]), [r["data_by"], r["by"]])
    check(f"{name} focus returns to the value", r["focus"] == "part-look-edit", r["focus"])

    # The name, in edit: the field, the cross, no button row.
    at("#part-name")
    press("#part-name-edit")
    page.wait_for_selector("#part-name-form input", timeout=5000)
    page.fill("#part-name-form input[name=text]", "Brin Vale")
    time.sleep(0.3)
    r = page.evaluate(EDIT, "part-name"); report[f"{name}-edit-name-open"] = r; shot(page, f"{name}-edit-name-open")
    check(f"{name} name field is focused, 16px or more, 44px tall", r["field_focused"] and r["field"]["font"] >= 16 and r["field"]["h"] >= 44, [r["field_focused"], r["field"]])
    check(f"{name} name has a 44px cross and no button row", r["cross"]["w"] >= 44 and r["cross"]["h"] >= 44 and len(r["buttons"]) == 1 and not r["row_words"], [r["cross"], r["buttons"], r["row_words"]])
    check(f"{name} the value row is hidden while editing", r["open_hidden"] is True, r["open_hidden"])
    check(f"{name} edit no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])

    # Escape cancels and restores the saved value.
    page.keyboard.press("Escape")
    gone("part-name")
    r = page.evaluate(EDIT, "part-name")
    check(f"{name} Escape restores the value", r["value"] == "Kit Vale" and r["data_by"] != "player", [r["value"], r["data_by"]])
    check(f"{name} focus returns after Escape", r["focus"] == "part-name-edit", r["focus"])

    # The cross cancels, and the blur it causes does not save.
    press("#part-name-edit")
    page.wait_for_selector("#part-name-form input", timeout=5000)
    page.fill("#part-name-form input[name=text]", "Not Saved")
    press("#part-name-cancel")
    gone("part-name")
    r = page.evaluate(EDIT, "part-name")
    check(f"{name} the cross cancels and restores", r["value"] == "Kit Vale", r["value"])

    # Enter saves: the value is the player's, with no stamp, and the old one is struck.
    press("#part-name-edit")
    page.wait_for_selector("#part-name-form input", timeout=5000)
    page.fill("#part-name-form input[name=text]", "Brin Vale")
    page.keyboard.press("Enter")
    gone("part-name")
    page.wait_for_function("document.getElementById('part-name-value').innerText.includes('Brin Vale')", timeout=5000)
    r = page.evaluate(EDIT, "part-name"); report[f"{name}-edit-name-saved"] = r; shot(page, f"{name}-edit-name-saved")
    check(f"{name} Enter saves, with no stamp", r["value"] == "Brin Vale" and r["by"] is None and r["data_by"] == "player", [r["value"], r["by"], r["data_by"]])
    check(f"{name} focus returns after Enter", r["focus"] == "part-name-edit", r["focus"])

    # A blur with a change saves.
    at("#part-look")
    press("#part-look-edit")
    page.wait_for_selector("#part-look-form textarea", timeout=5000)
    page.fill("#part-look-form textarea", "A scar over the left brow.")
    page.evaluate("document.activeElement.blur()")
    gone("part-look")
    page.wait_for_function("document.getElementById('part-look-value').innerText.includes('A scar')", timeout=5000)
    r = page.evaluate(EDIT, "part-look"); report[f"{name}-edit-look-saved"] = r; shot(page, f"{name}-edit-look-saved")
    check(f"{name} blur saves, and the value becomes the player's with no mark", r["by"] is None and r["data_by"] == "player", [r["by"], r["data_by"]])

    if name == "phone":
        # The 390x508 keyboard probe with a field open: the dock stays at the
        # viewport bottom and the field is not under it.
        at("#part-story")
        press("#part-story-edit")
        page.wait_for_selector("#part-story-form textarea", timeout=5000)
        page.set_viewport_size({"width": 390, "height": 844 - 336})
        page.evaluate("window.__openKeyboard(336)")
        page.locator("#part-story-form textarea").scroll_into_view_if_needed()
        time.sleep(0.4)
        r = page.evaluate(EDIT, "part-story"); k = page.evaluate(PROBE)
        report["phone-edit-keyboard"] = {**r, "probe": k}; shot(page, "phone-edit-keyboard")
        check("edit keyboard dock at viewport bottom", abs(r["foot_bottom"] - r["viewport_h"]) <= 2, [r["foot_bottom"], r["viewport_h"]])
        check("edit keyboard field not under the dock", r["field"]["top"] >= 0 and r["field"]["bottom"] <= r["foot_top"] + 1, [r["field"], r["foot_top"]])
        page.keyboard.press("Escape")
        page.evaluate("window.__openKeyboard(0)")
        page.set_viewport_size({"width": 390, "height": 844})
    ctx.close()

def fill(p, browser, device, name):
    # Slice 7c: the first click of Begin fills the blank text parts; the button
    # is busy meanwhile; the parts show as the GM's; a failed call keeps the
    # defaults and says so; the next click begins.
    if os.path.exists(FILLFAIL):
        os.remove(FILLFAIL)
    ctx, page = ready(p, browser, device, name)
    page.click("#creation-begin")
    page.wait_for_selector("#creation-begin[aria-busy=true]", timeout=5000)
    r = page.evaluate(FILL); report[f"{name}-fill-busy"] = r; shot(page, f"{name}-fill-busy")
    check(f"{name} busy button is disabled", r["disabled"] and r["busy"] == "true", r)
    check(f"{name} busy label", r["label"] == "Writing the rest…", r["label"])
    check(f"{name} busy note", "The GM is writing the rest" in (r["note"] or ""), r["note"])
    check(f"{name} busy button 44px, not covered", r["height"] >= 44 and r["hit"] == "ok", [r["height"], r["hit"]])
    page.wait_for_function("document.getElementById('creation-begin').getAttribute('aria-busy') === 'false'", timeout=10000)
    page.evaluate("document.getElementById('part-look').scrollIntoView({block: 'center'})")
    time.sleep(0.4)
    r = page.evaluate(FILL); report[f"{name}-fill-parts"] = r; shot(page, f"{name}-fill-parts")
    check(f"{name} look is the GM's", "GM's suggestion" in (r["look"] or "") and "coat patched" in (r["look"] or ""), r["look"])
    check(f"{name} carry is the GM's", "GM's suggestion" in (r["carry"] or ""), r["carry"])
    check(f"{name} fill note", "The GM filled in the look and how they carry themselves" in (r["note"] or ""), r["note"])
    check(f"{name} button free again", not r["disabled"] and r["label"] == "Begin the tale", r)
    check(f"{name} fill no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])
    ctx.close()

    # The call fails: the defaults stay, the blanks stay blank, the next click begins.
    open(FILLFAIL, "w").close()
    ctx, page = ready(p, browser, device)
    page.click("#creation-begin")
    page.wait_for_function("document.getElementById('creation-begin-note').innerText.includes('could not fill')", timeout=10000)
    page.evaluate("document.getElementById('part-look').scrollIntoView({block: 'center'})")
    time.sleep(0.4)
    r = page.evaluate(FILL); report[f"{name}-fill-failed"] = r; shot(page, f"{name}-fill-failed")
    check(f"{name} failure note", "could not fill in the blanks, so the page shows the defaults" in (r["note"] or ""), r["note"])
    check(f"{name} blanks stay blank", "Not yet set" in (r["look_value"] or ""), r["look_value"])
    check(f"{name} sheet still shown", page.locator("#part-sheet").count() == 1, "sheet")
    check(f"{name} button free after failure", not r["disabled"], r)
    page.click("#creation-begin")
    try:
        page.wait_for_url("**/play/**", timeout=10000)
    except Exception:
        pass
    report[f"{name}-fill-failed-begin"] = page.url
    check(f"{name} the next click begins", "/play/" in page.url, page.url)
    os.remove(FILLFAIL)
    ctx.close()

with sync_playwright() as p:
    browser = p.webkit.launch()

    # Phone: iPhone 13 (touch, mobile WebKit) at 390x844.
    phone = {**p.devices["iPhone 13"], "viewport": {"width": 390, "height": 844}}
    ctx, page = start(p, browser, phone)
    wait_gm(page, say(page, "Hello there."))
    time.sleep(0.4)
    r = page.evaluate(PROBE); report["phone_idle"] = r; shot(page, "phone-idle")
    check("phone_idle write", r["write"] == "ok", r["write"])
    check("phone_idle no Begin until ready", r["begin"] == "missing", r["begin"])
    check("phone_idle dark room", r["room_bg"] == "rgb(12, 15, 20)", r["room_bg"])
    check("phone_idle input at least 16px", (r["line_font_px"] or 0) >= 16, r["line_font_px"])
    check("phone_idle gm once", r["gm_line_shown"] == 1, r["gm_line_shown"])
    check("phone_idle overlaps", not r["overlaps"], r["overlaps"])
    check("phone_idle one scroller", len(r["scrollers"]) <= 1, r["scrollers"])

    # Keyboard open: the layout viewport shrinks (resizes-content) and the fake
    # visualViewport reports the keyboard height.
    page.focus("#creation-line")
    page.set_viewport_size({"width": 390, "height": 844 - 336})
    page.evaluate("window.__openKeyboard(336)")
    page.locator("#creation-line").scroll_into_view_if_needed()
    time.sleep(0.3)
    r = page.evaluate(PROBE); report["phone_keyboard"] = r; shot(page, "phone-keyboard")
    check("keyboard write", r["write"] == "ok", r["write"])
    check("keyboard input", r["input"] == "ok", r["input"])
    check("keyboard overlaps", not r["overlaps"], r["overlaps"])
    check("keyboard dock at viewport bottom", r["foot_bottom"] is not None and abs(r["foot_bottom"] - r["viewport_h"]) <= 2, [r["foot_bottom"], r["viewport_h"]])
    page.evaluate("window.__openKeyboard(0)")
    page.set_viewport_size({"width": 390, "height": 844})

    # A line while the GM is thinking is queued, shown, then processed.
    say(page, "I am Kit Vale, a human thief, once a miner.")
    time.sleep(0.3)
    queued = False
    try:
        page.fill("#creation-line", "And I carry a lamp.", timeout=1000)
        page.click("#creation-write", timeout=1000)
        queued = True
    except Exception as e:
        report["queue_error"] = str(e)[:200]
    time.sleep(0.3)
    r = page.evaluate(PROBE); report["phone_queued"] = r; shot(page, "phone-queued")
    check("queue accepted", queued, report.get("queue_error"))
    try:
        page.wait_for_function("[...document.querySelectorAll('[data-turn=\"gm\"]')].some(n => n.innerText.includes('Noted, line 3'))", timeout=12000)
        report["queue_processed"] = True
    except Exception:
        report["queue_processed"] = False
    check("queue processed", report["queue_processed"], "no GM answer to the queued line")
    shot(page, "phone-after-queue")
    sliders(page, "phone")

    # Slice 6: a tweak while the GM thinks is live and kept; a later leaning
    # parks the steps that no longer fit, named with a Discard button.
    str_before = stat(page, "STR")
    before = say(page, "A lamp, and a rope.")
    time.sleep(0.2)
    thinking = page.locator("#creation-thinking").count() > 0
    swap(page, "CHA", "STR")
    r = page.evaluate(PROBE); report["phone_tweak_thinking"] = r; shot(page, "phone-tweak-thinking")
    check("tweak while thinking", thinking and stat(page, "STR") == str_before + 1, [thinking, str_before, stat(page, "STR")])
    wait_gm(page, before)
    check("tweak kept after answer", stat(page, "STR") == str_before + 1, stat(page, "STR"))
    max_str(page)
    wait_gm(page, say(page, "I am very strong."))
    parked(page, "phone-parked")
    page.focus("#creation-line")
    page.set_viewport_size({"width": 390, "height": 844 - 336})
    page.evaluate("window.__openKeyboard(336)")
    parked(page, "phone-parked-keyboard", keyboard=True)
    page.evaluate("window.__openKeyboard(0)")
    page.set_viewport_size({"width": 390, "height": 844})

    # Disconnect: typed text kept, Reconnecting… shown, foot disabled; then back.
    page.fill("#creation-line", "Half a thought")
    page.evaluate("window.liveSocket.disconnect()")
    time.sleep(0.5)
    r = page.evaluate(PROBE); report["phone_disconnected"] = r; shot(page, "phone-disconnected")
    check("disconnected text kept", r["line_value"] == "Half a thought", r["line_value"])
    check("disconnected says Reconnecting", "Reconnecting" in (r["status"] or ""), r["status"])
    check("disconnected foot disabled", r["write_disabled"] is True, r["write_disabled"])
    page.evaluate("window.liveSocket.connect()")
    page.wait_for_selector("[data-phx-main].phx-connected")
    time.sleep(0.8)
    r = page.evaluate(PROBE); report["phone_reconnected"] = r; shot(page, "phone-reconnected")
    check("reconnected text kept", r["line_value"] == "Half a thought", r["line_value"])
    check("reconnected enabled", r["write_disabled"] is False, r["write_disabled"])
    ctx.close()

    # Disconnect while a line is pending: the line survives the reconnect and is answered.
    ctx, page = start(p, browser, phone)
    wait_gm(page, say(page, "Hello there."))
    say(page, "I am Kit Vale, a human thief, once a miner.")
    time.sleep(0.2)
    try:
        page.fill("#creation-line", "Pending line.", timeout=1000)
        page.click("#creation-write", timeout=1000)
    except Exception as e:
        report["pending_error"] = str(e)[:200]
    page.evaluate("window.liveSocket.disconnect()")
    time.sleep(0.5)
    page.evaluate("window.liveSocket.connect()")
    page.wait_for_selector("[data-phx-main].phx-connected")
    try:
        page.wait_for_function("[...document.querySelectorAll('[data-turn=\"player\"]')].some(n => n.innerText.includes('Pending line.')) && !document.getElementById('creation-thinking') && document.querySelector('[data-turn]:last-of-type').dataset.turn === 'gm'", timeout=15000)
        report["pending_survived"] = True
    except Exception:
        report["pending_survived"] = False
    r = page.evaluate(PROBE); report["phone_pending_reconnect"] = r; shot(page, "phone-pending-reconnect")
    check("pending survives disconnect and is answered", report["pending_survived"], r["turns"][-3:])
    ctx.close()

    unsaved(p, browser, phone, "phone-unsaved")
    pickers(p, browser, phone, "phone")
    fill(p, browser, phone, "phone")
    inline_edit(p, browser, phone, "phone")

    # Laptop, 1280x800.
    ctx, page = start(p, browser, {"viewport": {"width": 1280, "height": 800}})
    wait_gm(page, say(page, "Hello there."))
    time.sleep(0.4)
    r = page.evaluate(PROBE); report["laptop"] = r; shot(page, "laptop")
    check("laptop write", r["write"] == "ok", r["write"])
    check("laptop no Begin until ready", r["begin"] == "missing", r["begin"])
    check("laptop gm once", r["gm_line_shown"] == 1, r["gm_line_shown"])
    check("laptop overlaps", not r["overlaps"], r["overlaps"])
    wait_gm(page, say(page, "I am Kit Vale, a human thief, once a miner."))
    sliders(page, "laptop")
    max_str(page)
    wait_gm(page, say(page, "I am very strong."))
    parked(page, "laptop-parked")
    ctx.close()
    unsaved(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop-unsaved")
    pickers(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop")
    fill(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop")
    inline_edit(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop")
    browser.close()

report["failures"] = failures
print(json.dumps(report, indent=1))
sys.exit(1 if strict and failures else 0)
