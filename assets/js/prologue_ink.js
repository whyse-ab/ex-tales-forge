// PrologueInk shows the narrator prologue one beat (paragraph) at a time.
// Each sentence fades in at a steady reading pace (CSS animation). A first
// tap finishes the ink of the current beat. The next tap, or "Next", shows
// the next beat. On the last beat, the button reads "Turn the page" and its
// phx-click="turn_page" goes to the server. "Skip" also sends turn_page.
// When the player prefers reduced motion, each beat shows at once and taps
// still step through the beats. When chapter plates are present, each plate
// holds across beats until the next anchor beat arrives.
// The server renders the page with phx-update="ignore", so a patch does not
// reset the beat. The beat is also kept in sessionStorage for this path, so a
// remount (a reconnect) opens on the same beat, for example 10 / 10.
// The beat is cleared only when the server confirms turn_page with the
// "prologue_done" event, so a reconnect while turn_page waits keeps the beat.
const REDUCED = "(prefers-reduced-motion: reduce)"
const KEY = "ms-prologue-beat:"

if (typeof window !== "undefined") {
  window.addEventListener("phx:prologue_done", () =>
    window.sessionStorage.removeItem(KEY + window.location.pathname),
  )
}

export const PrologueInk = {
  mounted() {
    this.reduced = window.matchMedia(REDUCED).matches
    this.beats = Array.from(this.el.querySelectorAll(".ms-prologue-beat"))
    this.plates = Array.from(this.el.querySelectorAll(".ms-prologue-plate-img"))
    this.key = KEY + window.location.pathname
    this.show(this.stored())

    this.onEnd = (event) => {
      if (event.animationName === "ms-prologue-ink") this.maybeFinish(event.target)
    }
    this.el.addEventListener("animationend", this.onEnd)

    this.onClick = (event) => {
      const button = event.target.closest("button")
      if (button && button.classList.contains("ms-prologue-skip")) return
      if (button && button.classList.contains("ms-prologue-turn")) {
        if (this.isLast()) return
        event.preventDefault()
        event.stopImmediatePropagation()
        this.next()
        return
      }
      if (button) return
      if (!this.done) {
        this.finish()
        return
      }
      this.next()
    }
    this.el.addEventListener("click", this.onClick, true)
  },
  destroyed() {
    this.el.removeEventListener("animationend", this.onEnd)
    this.el.removeEventListener("click", this.onClick, true)
  },
  stored() {
    const beat = Number(window.sessionStorage.getItem(this.key))
    return Number.isInteger(beat) && beat > 0 ? Math.min(beat, this.beats.length - 1) : 0
  },
  isLast() {
    return this.index >= this.beats.length - 1
  },
  next() {
    if (this.isLast()) {
      const button = this.el.querySelector(".ms-prologue-turn")
      if (button) button.click()
      return
    }
    this.show(this.index + 1)
  },
  show(index) {
    this.index = index
    window.sessionStorage.setItem(this.key, String(index))
    this.beats.forEach((beat, i) => {
      beat.hidden = i !== index
    })
    this.showPlate(index + 1)
    const now = this.el.querySelector(".ms-prologue-count-now")
    if (now) now.textContent = String(index + 1)
    const button = this.el.querySelector(".ms-prologue-turn")
    if (button && this.isLast()) button.textContent = button.dataset.msLastLabel || "Turn the page"
    this.done = this.reduced
    this.el.dataset.msInk = this.done ? "done" : "pending"
  },
  showPlate(beatNumber) {
    if (!this.plates.length) return
    let active = null
    for (const img of this.plates) {
      if (Number(img.dataset.msPlateBeat) <= beatNumber) active = img
    }
    for (const img of this.plates) {
      img.dataset.msPlateActive = img === active ? "true" : "false"
    }
  },
  maybeFinish(span) {
    const beat = this.beats[this.index]
    if (!beat) return
    const spans = beat.querySelectorAll(".ms-prologue-ink")
    if (span === spans[spans.length - 1]) this.finish()
  },
  finish() {
    this.done = true
    this.el.dataset.msInk = "done"
  },
}
