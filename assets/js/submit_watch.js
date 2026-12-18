// Lost submit watchdog for the play input (#672, #1053).
//
// On submit of #action-form, or on a clarification pick, the page locks the
// input, the / button and the Write button, and waits for the server. The
// server pushes "submit_received" as soon as the submit arrives, before it
// does the slow work; that stops the watchdog, and the server keeps the
// input locked while data-busy is "true". If data-busy stays "false" (for
// example an empty or refused submit), the controls unlock at once. A submit
// counts as lost only when the server never received it: the socket was down
// on submit, or no acknowledgement came within WAIT_MS. Then the watchdog
// unlocks the input and shows "Not sent, try again". A disconnect after the
// acknowledgement is not a lost submit: the reconnected page shows the turn
// state from the server.

const WAIT_MS = 35000
const FORM = "#action-form"
const NOTICE = "#submit-not-sent"

let timer = null
let lockSeq = 0

// The controls this script disabled, so it unlocks only those.
let locked = []

function controls() {
  const form = document.querySelector(FORM)
  if (!form) return []
  return [form.querySelector("input[name=message]"), form.querySelector("#slash-open"),
    form.querySelector("#act-button")].filter(Boolean)
}

function lock() {
  for (const el of controls()) {
    if (el.disabled) continue
    el.disabled = true
    locked.push(el)
  }
}

function unlock() {
  lockSeq += 1
  for (const el of locked) el.disabled = false
  locked = []
  const button = document.querySelector("#act-button")
  const text = button && button.getAttribute("data-phx-disable-with-restore")
  if (text !== null && text !== undefined) {
    button.textContent = text
    button.removeAttribute("data-phx-disable-with-restore")
  }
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
  unlock()
  const notice = document.querySelector(NOTICE)
  if (notice) notice.hidden = false
}

function isBusy() {
  const form = document.querySelector(FORM)
  return Boolean(form && form.dataset.busy === "true")
}

function start() {
  stop()
  hideNotice()
  const id = ++lockSeq
  if (disconnected()) {
    // The socket is down already: LiveView does not send the submit.
    setTimeout(notSent, 0)
    return
  }
  // Lock after the submit event finishes bubbling so LiveView reads
  // input[name=message] into FormData before it is disabled.
  setTimeout(() => {
    if (lockSeq === id) lock()
  }, 0)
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

  // The form carries data-busy while the server works on a submit. When it
  // goes back to false, the server ended the turn or refused the submit, and
  // the client lock ends too.
  let wasBusy = false
  new MutationObserver(() => {
    const form = document.querySelector(FORM)
    if (!form) return
    const busy = form.dataset.busy === "true"
    if (wasBusy && !busy) {
      stop()
      unlock()
    }
    wasBusy = busy
  }).observe(document.documentElement, {
    attributes: true, attributeFilter: ["data-busy"], childList: true, subtree: true
  })

  // LiveView applies the DOM patch (updating data-busy) before dispatching
  // push_event. If data-busy is still false (for example an empty or refused
  // submit), unlock the controls at once.
  window.addEventListener("phx:submit_received", () => {
    stop()
    if (!isBusy()) unlock()
  })

  window.addEventListener("phx:gm_text", stop)
}
