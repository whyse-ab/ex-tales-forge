// Lost submit watchdog for the play input (#672, #1053).
//
// On submit of #action-form, or on a clarification pick, the page locks the
// input, the / button and the Write button, and waits for the server. The
// server pushes "submit_received" as soon as the submit arrives, before it
// does the slow work; that stops the watchdog, and the server keeps the
// input locked until the turn ends. A submit counts as lost only when the
// server never received it: the socket was down on submit, or no
// acknowledgement came within WAIT_MS. Then the watchdog unlocks the input
// and shows "Not sent, try again". A disconnect after the acknowledgement is
// not a lost submit: the reconnected page shows the turn state from the server.

const WAIT_MS = 35000
const FORM = "#action-form"
const NOTICE = "#submit-not-sent"

let timer = null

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

function start() {
  stop()
  hideNotice()
  lock()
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

  for (const name of ["submit_received", "gm_text"]) {
    window.addEventListener(`phx:${name}`, stop)
  }

}
