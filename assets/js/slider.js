// Slider: the keys and the drag of a creation-page slider (the track has
// role="slider"). The server makes every step and sends the new page back
// (TalesForgeWeb.CreationLive.Tweaks), so this only reports what the player
// did: a key ("slider_key") or the value the thumb was let go on
// ("slider_to"). While the thumb is dragged it follows the finger; once the
// server has answered it shows the server's number again.
const KEYS = ["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "Home", "End"]

export const Slider = {
  mounted() {
    this.onKey = (e) => {
      if (!KEYS.includes(e.key) || e.altKey || e.ctrlKey || e.metaKey) return
      e.preventDefault()
      this.pushEvent("slider_key", {kind: this.el.dataset.kind, id: this.el.dataset.key, key: e.key})
    }
    this.el.addEventListener("keydown", this.onKey)

    this.thumb = this.el.querySelector(".ms-slider-thumb")
    this.dragging = false
    this.onDown = (e) => {
      if (this.el.getAttribute("aria-disabled") === "true") return
      this.dragging = true
      this.thumb.setPointerCapture(e.pointerId)
      this.el.focus({preventScroll: true})
      e.preventDefault()
    }
    this.onMove = (e) => {
      if (this.dragging) this.show(this.valueAt(e.clientX))
    }
    this.onUp = (e) => {
      if (!this.dragging) return
      this.dragging = false
      const value = this.valueAt(e.clientX)
      const back = () => this.restore()
      if (value === parseInt(this.el.dataset.value, 10)) return back()
      this.pushEvent("slider_to", {kind: this.el.dataset.kind, id: this.el.dataset.key, value}, back)
    }
    this.onCancel = () => {
      this.dragging = false
      this.restore()
    }
    this.thumb.addEventListener("pointerdown", this.onDown)
    this.thumb.addEventListener("pointermove", this.onMove)
    this.thumb.addEventListener("pointerup", this.onUp)
    this.thumb.addEventListener("pointercancel", this.onCancel)
  },
  // A step replaces the slider's number; the player at the keyboard stays on it.
  beforeUpdate() {
    this.hadFocus = document.activeElement === this.el
  },
  updated() {
    if (this.hadFocus && document.activeElement !== this.el) this.el.focus({preventScroll: true})
    if (!this.dragging) this.restore()
  },
  destroyed() {
    this.el.removeEventListener("keydown", this.onKey)
  },
  valueAt(clientX) {
    const min = parseInt(this.el.dataset.min, 10)
    const max = parseInt(this.el.dataset.max, 10)
    const rect = this.el.getBoundingClientRect()
    // The thumb's middle runs the whole track (the track keeps half a thumb either side).
    const ratio = Math.min(Math.max((clientX - rect.left) / Math.max(rect.width, 1), 0), 1)
    return min + Math.round(ratio * (max - min))
  },
  show(value) {
    const min = parseInt(this.el.dataset.min, 10)
    const max = parseInt(this.el.dataset.max, 10)
    this.thumb.style.left = `${((value - min) / (max - min)) * 100}%`
    this.thumb.textContent = String(value)
  },
  restore() {
    this.thumb.style.left = `${this.el.dataset.at}%`
    this.thumb.textContent = this.el.dataset.value
  },
}
