// PrologueInk reveals the narrator prologue sentence by sentence (CSS
// animation, about four seconds). A first tap anywhere on the page finishes
// the ink at once; a second tap, or "Turn the page", moves on. When the
// player prefers reduced motion, the text is already visible and the first
// tap turns the page.
const REDUCED = "(prefers-reduced-motion: reduce)"

export const PrologueInk = {
  mounted() {
    this.done = window.matchMedia(REDUCED).matches
    if (this.done) this.el.dataset.msInk = "done"

    this.onEnd = (event) => {
      if (event.animationName === "ms-prologue-ink") this.maybeFinish(event.target)
    }
    this.el.addEventListener("animationend", this.onEnd)

    this.onClick = (event) => {
      if (event.target.closest("button")) return
      if (!this.done) {
        this.finish()
        return
      }
      const button = this.el.querySelector(".ms-prologue-turn")
      if (button) button.click()
    }
    this.el.addEventListener("click", this.onClick)
  },
  destroyed() {
    this.el.removeEventListener("animationend", this.onEnd)
    this.el.removeEventListener("click", this.onClick)
  },
  maybeFinish(span) {
    const spans = this.el.querySelectorAll(".ms-prologue-ink")
    const last = spans[spans.length - 1]
    if (span === last) this.finish()
  },
  finish() {
    this.done = true
    this.el.dataset.msInk = "done"
  },
}
