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
  const gm = [...document.querySelectorAll('[data-ms-role="gm"]')];
  const lastGm = gm.length ? gm[gm.length - 1].querySelector(':scope > div').textContent.trim() : null;
  let shown = 0;
  if (lastGm) {
    const probe = lastGm.slice(0, 40);
    for (const n of document.querySelectorAll('[data-ms-role="gm"] > div, .ms-creation-latest-line'))
      if (visible(n) && n.innerText.includes(probe)) shown++;
  }
  const cap = gm.length ? getComputedStyle(gm[gm.length - 1].querySelector(':scope > div'), '::first-letter').fontSize : null;
  const scrollers = [...document.querySelectorAll('*')].filter(n => {
    const s = getComputedStyle(n).overflowY; return (s === 'auto' || s === 'scroll') && n.scrollHeight > n.clientHeight + 1
      && !n.classList.contains('ms-creation-latest'); }).map(n => n.id || n.className.split(' ')[0]);
  const foot = el('creation-foot');
  const fr = foot ? foot.getBoundingClientRect() : null;
  const kids = foot ? [...foot.querySelectorAll('#creation-latest, #creation-line, #creation-write, #creation-begin, #creation-begin-note')] : [];
  const overlaps = [];
  for (let i = 0; i < kids.length; i++) for (let j = i + 1; j < kids.length; j++) {
    const a = kids[i].getBoundingClientRect(), b = kids[j].getBoundingClientRect();
    if (a.width && b.width && a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1)
      overlaps.push(kids[i].id + '/' + kids[j].id);
  }
  const line = el('creation-line');
  return {
    write: hit('creation-write'), begin: hit('creation-begin'), input: hit('creation-line'),
    gm_line_shown: shown, drop_cap: cap, scrollers, overlaps,
    foot_bottom: fr && Math.round(fr.bottom), viewport_h: innerHeight, vv_h: visualViewport.height,
    foot_bg: foot && getComputedStyle(foot).backgroundColor,
    line_value: line && line.value, line_disabled: line && line.disabled,
    write_disabled: !!el('creation-write') && (el('creation-write').disabled || !!el('creation-write').closest('[inert]')),
    begin_text: el('creation-begin') && el('creation-begin').innerText,
    status: (el('creation-latest') || {}).innerText,
    turns: [...document.querySelectorAll('[data-ms-role]')].map(n => n.dataset.msRole + ':' + n.innerText.replace(/\\s+/g, ' ').slice(0, 60)),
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

GM_COUNT = "document.querySelectorAll('[data-ms-role=\"gm\"]').length"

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
    turns: [...document.querySelectorAll('[data-ms-role="player"]')].map(n => n.innerText.replace(/\\s+/g, ' ').trim()),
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
    win.click("#part-name-change")
    win.fill("#part-name-form input[name=text]", "Brin")
    win.click("#part-name-form button[type=submit]")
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

CHIPS = """
() => {
  const q = (s) => [...document.querySelectorAll(s)];
  const heights = q('.ms-part .ms-chip').map(b => Math.round(b.getBoundingClientRect().height));
  const struck = q('.ms-part-struck').map(n => ({id: n.id, text: n.innerText.trim(),
    line: getComputedStyle(n.querySelector('s')).textDecorationLine}));
  return {
    people: q('#part-people .ms-chip').length, class: q('#part-class .ms-chip').length,
    origin: q('#part-origin .ms-chip').length, min_height: heights.length ? Math.min(...heights) : null,
    struck, origin_value: (document.getElementById('part-origin-value') || {}).innerText,
    page_w: document.documentElement.scrollWidth,
  };
}
"""

def tap(page, sel):
    # Into the middle of the page, clear of the pinned foot.
    page.evaluate(f"document.querySelector('{sel}').scrollIntoView({{block: 'center'}})")
    time.sleep(0.2)
    page.click(sel)

def chips(p, browser, device, name):
    # Slice 7 item 7: canon chips set the people, calling and past; item 6: a
    # blank save clears a part, and the old value is struck through until the
    # GM's next line.
    ctx, page = start(p, browser, device)
    wait_gm(page, say(page, "Hello there."))
    page.evaluate("document.getElementById('part-people').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    r = page.evaluate(CHIPS); report[f"{name}-chips"] = r; shot(page, f"{name}-chips")
    check(f"{name} chips", [r["people"], r["class"], r["origin"]] == [6, 7, 12], r)
    check(f"{name} 44px chips", (r["min_height"] or 0) >= 44, r["min_height"])
    check(f"{name} chips no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])
    tap(page, "#part-people-chip-dwarf")
    page.wait_for_function("document.getElementById('part-people-value').innerText.includes('Dwarf')", timeout=5000)
    tap(page, "#part-class-chip-none")
    page.wait_for_selector("#part-origin-chip-miner")
    tap(page, "#part-origin-chip-miner")
    page.wait_for_function("document.getElementById('part-origin-value').innerText.includes('Miner')", timeout=5000)
    tap(page, "#part-origin-change")
    page.select_option("#part-origin-form select", "")
    tap(page, "#part-origin-form button[type=submit]")
    page.wait_for_selector("#part-origin-struck", timeout=5000)
    page.evaluate("document.getElementById('part-people').scrollIntoView({block: 'start'})")
    time.sleep(0.3)
    r = page.evaluate(CHIPS); report[f"{name}-struck"] = r; shot(page, f"{name}-struck")
    check(f"{name} chips gone once set", [r["people"], r["class"]] == [0, 0], r)
    check(f"{name} cleared past", "Not yet set" in (r["origin_value"] or "") and r["origin"] == 12, r)
    # The text holds a screen-reader "Was:" before the value.
    check(f"{name} struck through", [(x["id"], x["text"].endswith("Miner"), x["line"]) for x in r["struck"]] == [("part-origin-struck", True, "line-through")], r["struck"])
    wait_gm(page, say(page, "I hum while I work."))
    r = page.evaluate(CHIPS); report[f"{name}-after-gm"] = r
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
    chips: [...document.querySelectorAll('#part-sex .ms-chip')].map(box),
    note: (q('#creation-begin-note') || {}).innerText, disabled: begin.disabled,
    value: (q('#part-sex-value') || {}).innerText, heading: (q('#part-carry .ms-part-label') || {}).innerText,
    page_w: document.documentElement.scrollWidth,
  };
}
"""

def ready(p, browser, device, name=None):
    # A page whose tale can begin: a name (the GM), a people, calling and past
    # (the line), and a sex (a chip: this line says none). With a `name`, the
    # sex chips and the Begin hint are checked and shot before the tap.
    ctx, page = start(p, browser, device)
    wait_gm(page, say(page, "Hello there."))
    wait_gm(page, say(page, "I am Kit Vale, a human thief, once a miner."))
    page.wait_for_function("document.getElementById('creation-begin-note').innerText.includes('Male or Female')", timeout=5000)
    page.evaluate("document.getElementById('part-sex').scrollIntoView({block: 'center'})")
    time.sleep(0.4)
    if name:
        r = page.evaluate(SEX); report[f"{name}-sex-needed"] = r; shot(page, f"{name}-sex-needed")
        check(f"{name} sex chips are Male and Female", [c["text"] for c in r["chips"]] == ["Male", "Female"], r["chips"])
        check(f"{name} sex chips 44px", all(c["h"] >= 44 for c in r["chips"]), r["chips"])
        check(f"{name} Begin is disabled and the hint points at the chips", r["disabled"] and "Choose Male or Female under Sex." in (r["note"] or "") and "a sex" in r["note"], r["note"])
        check(f"{name} sex heading is Bearing while unset", r["heading"] == "Bearing", r["heading"])
    tap(page, '#part-sex .ms-chip[phx-value-text="male"]')
    page.wait_for_function("!document.getElementById('creation-begin').disabled", timeout=5000)
    time.sleep(0.4)
    if name:
        r = page.evaluate(SEX); report[f"{name}-sex-set"] = r; shot(page, f"{name}-sex-set")
        check(f"{name} sex is Male, its chips gone, heading uses the name", r["value"] == "Male" and r["chips"] == [] and r["heading"] == "How Kit Vale carries himself", r)
        check(f"{name} sex no sideways scroll", r["page_w"] <= page.viewport_size["width"], r["page_w"])
        check(f"{name} Begin is enabled once the sex is set", not r["disabled"] and "Only this ends it" in (r["note"] or ""), r["note"])
    return ctx, page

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
    check(f"{name} busy label", r["label"] == "Filling in the blanks…", r["label"])
    check(f"{name} busy note", "filling in what is still blank" in (r["note"] or ""), r["note"])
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
    check("phone_idle begin", r["begin"] == "ok", r["begin"])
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
        page.wait_for_function("[...document.querySelectorAll('[data-ms-role=\"gm\"]')].some(n => n.innerText.includes('Noted, line 3'))", timeout=12000)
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
        page.wait_for_function("[...document.querySelectorAll('[data-ms-role=\"player\"]')].some(n => n.innerText.includes('Pending line.')) && !document.getElementById('creation-thinking') && document.querySelector('[data-ms-role]:last-of-type').dataset.msRole === 'gm'", timeout=15000)
        report["pending_survived"] = True
    except Exception:
        report["pending_survived"] = False
    r = page.evaluate(PROBE); report["phone_pending_reconnect"] = r; shot(page, "phone-pending-reconnect")
    check("pending survives disconnect and is answered", report["pending_survived"], r["turns"][-3:])
    ctx.close()

    unsaved(p, browser, phone, "phone-unsaved")
    chips(p, browser, phone, "phone")
    fill(p, browser, phone, "phone")

    # Laptop, 1280x800.
    ctx, page = start(p, browser, {"viewport": {"width": 1280, "height": 800}})
    wait_gm(page, say(page, "Hello there."))
    time.sleep(0.4)
    r = page.evaluate(PROBE); report["laptop"] = r; shot(page, "laptop")
    check("laptop write", r["write"] == "ok", r["write"])
    check("laptop begin", r["begin"] == "ok", r["begin"])
    check("laptop gm once", r["gm_line_shown"] == 1, r["gm_line_shown"])
    check("laptop overlaps", not r["overlaps"], r["overlaps"])
    wait_gm(page, say(page, "I am Kit Vale, a human thief, once a miner."))
    sliders(page, "laptop")
    max_str(page)
    wait_gm(page, say(page, "I am very strong."))
    parked(page, "laptop-parked")
    ctx.close()
    unsaved(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop-unsaved")
    chips(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop")
    fill(p, browser, {"viewport": {"width": 1280, "height": 800}}, "laptop")
    browser.close()

report["failures"] = failures
print(json.dumps(report, indent=1))
sys.exit(1 if strict and failures else 0)
