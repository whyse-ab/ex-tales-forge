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
}

function start() {
  stop()
  hideNotice()
  timer = setTimeout(notSent, WAIT_MS)
}

function disconnected() {
  const body = document.body
  return body.classList.contains("phx-client-error") || body.classList.contains("phx-server-error")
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

  // LiveView puts phx-client-error or phx-server-error on <body> when the socket drops.
  new MutationObserver(() => {
    if (timer !== null && disconnected()) notSent()
  }).observe(document.body, {attributes: true, attributeFilter: ["class"]})
}
