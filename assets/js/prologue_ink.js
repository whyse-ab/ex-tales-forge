// PrologueInk shows the narrator prologue one beat (paragraph) at a time.
// Each beat fades in with a short crossfade (CSS, about 220 ms). A click on
// the page, Enter, Space or "Next" shows the next beat at once, also during
// the fade. On the last beat, the button reads "Turn the page" and its
// phx-click="turn_page" goes to the server. "Skip" also sends turn_page.
// When consecutive beats share a plate, the plate stays still (decision 0107).
// The server renders the page with phx-update="ignore", so a patch does not
// reset the beat. The beat is also kept in sessionStorage for this path, so a
// remount (a reconnect) opens on the same beat.
// The beat is cleared only when the server confirms turn_page with the
// "prologue_done" event, so a reconnect while turn_page waits keeps the beat.
const KEY = "ms-prologue-beat:"

if (typeof window !== "undefined") {
  window.addEventListener("phx:prologue_done", () =>
    window.sessionStorage.removeItem(KEY + window.location.pathname),
  )
}

export const PrologueInk = {
  mounted() {
    this.beats = Array.from(this.el.querySelectorAll(".ms-prologue-beat"))
    this.plates = Array.from(this.el.querySelectorAll(".ms-prologue-plate-img"))
    this.key = KEY + window.location.pathname
    this.show(this.stored())

    this.onClick = (event) => {
      const button = event.target.closest("button")
      if (button && button.classList.contains("ms-prologue-skip")) return
      if (button && !button.classList.contains("ms-prologue-turn")) return
      if (button && this.isLast()) return
      event.preventDefault()
      event.stopImmediatePropagation()
      this.next()
    }
    this.el.addEventListener("click", this.onClick, true)

    this.onKey = (event) => {
      if (event.key !== "Enter" && event.key !== " ") return
      if (event.target.closest("button, a, input, textarea, select")) return
      event.preventDefault()
      this.next()
    }
    window.addEventListener("keydown", this.onKey)
  },
  destroyed() {
    this.el.removeEventListener("click", this.onClick, true)
    window.removeEventListener("keydown", this.onKey)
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
  },
  // Only a change of plate touches the images, so a shared plate stays still.
  showPlate(beatNumber) {
    if (!this.plates.length) return
    let active = null
    for (const img of this.plates) {
      if (Number(img.dataset.msPlateBeat) <= beatNumber) active = img
    }
    if (active === this.activePlate) return
    this.activePlate = active
    for (const img of this.plates) {
      img.dataset.msPlateActive = img === active ? "true" : "false"
    }
  },
}
