// Lost submit watchdog for the play input (#672).
//
// The page locks the input on submit and waits for the server. When the
// submit never reaches the server, nothing unlocks the input. The watchdog
// starts on each submit of #action-form and on each clarification pick.
// The server pushes "submit_received" when the submit arrives; that, or a
// later turn event, stops the watchdog. When no reply or progress comes
// within WAIT_MS, or the socket disconnects while the watchdog runs, the
// watchdog unlocks the input and shows "Not sent, try again".

const WAIT_MS = 35000
const FORM = "#action-form"
const NOTICE = "#submit-not-sent"
const LOCK_ATTRS = ["data-phx-disabled", "data-phx-readonly"]

let timer = null
const NOT_SENT_KEY = "tf:submit-not-sent"

// sessionStorage keeps the flag across the reload that LiveView does after a push timeout.
function notSentShown() {
  try {
    return sessionStorage.getItem(NOT_SENT_KEY) === location.pathname
  } catch (_e) {
    return false
  }
}

function setNotSentShown(shown) {
  try {
    if (shown) sessionStorage.setItem(NOT_SENT_KEY, location.pathname)
    else sessionStorage.removeItem(NOT_SENT_KEY)
  } catch (_e) {
    // Storage is off: the notice still shows until the next page load.
  }
}

function unlockControl(el) {
  for (const attr of LOCK_ATTRS) {
    const was = el.getAttribute(attr)
    if (was === null) continue
    if (attr === "data-phx-readonly") el.readOnly = was === "true"
    else el.disabled = was === "true"
    el.removeAttribute(attr)
  }
  const text = el.getAttribute("data-phx-disable-with-restore")
  if (text !== null) {
    el.textContent = text
    el.removeAttribute("data-phx-disable-with-restore")
  }
  el.classList.remove("phx-submit-loading")
}

function stop() {
  if (timer !== null) clearTimeout(timer)
  timer = null
}

function hideNotice() {
  setNotSentShown(false)
  const notice = document.querySelector(NOTICE)
  if (notice) notice.hidden = true
}

function notSent() {
  stop()
  const form = document.querySelector(FORM)
  if (!form) return
  unlockControl(form)
  form.classList.remove("phx-submit-loading")
  for (const el of form.elements) unlockControl(el)
  const notice = document.querySelector(NOTICE)
  if (notice) notice.hidden = false
  setNotSentShown(true)
}

function start() {
  stop()
  hideNotice()
  if (disconnected()) {
    // The socket is down already: LiveView does not send the submit.
    setTimeout(notSent, 0)
    return
  }
  timer = setTimeout(notSent, WAIT_MS)
}

// LiveView puts phx-error on the LiveView root ([data-phx-main]) when the socket drops.
function disconnected() {
  const root = document.querySelector("[data-phx-main]")
  if (root && root.classList.contains("phx-error")) return true
  return !window.liveSocket.isConnected()
}

export function watchSubmits() {
  document.addEventListener("submit", (e) => {
    if (e.target instanceof Element && e.target.matches(FORM)) start()
  }, true)

  document.addEventListener("click", (e) => {
    const pick = e.target instanceof Element && e.target.closest("[phx-click=pick_clarification]")
    if (pick && !pick.disabled) start()
  }, true)

  for (const name of ["submit_received", "gm_text"]) {
    window.addEventListener(`phx:${name}`, stop)
  }

  new MutationObserver(() => {
    if (timer !== null && disconnected()) notSent()
  }).observe(document.documentElement, {attributes: true, attributeFilter: ["class"], subtree: true})

  // A reconnect patches the page and hides the notice again. Show it until the next submit.
  const keepNotice = () => {
    const notice = document.querySelector(NOTICE)
    if (notSentShown() && notice && notice.hidden) notice.hidden = false
  }
  window.addEventListener("phx:update", keepNotice)
  keepNotice()
  new MutationObserver(keepNotice).observe(document.documentElement, {
    attributes: true, attributeFilter: ["hidden"], childList: true, subtree: true
  })
}
