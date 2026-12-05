// RadioGroup: the keys of a creation-page picker (role="radiogroup" of
// role="radio" buttons with a roving tabindex, TalesForgeWeb.CreationPickers).
// The arrow keys, Home and End move the focus between the radios; Enter or
// Space presses the focused one, which sends save_part. When a pick folds
// the list (the focused row is hidden), the focus goes to the folded row, so
// it is never lost to the page.
const NEXT = {ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1}

const visible = (el) => el.offsetParent !== null

export const RadioGroup = {
  mounted() {
    this.onKey = (e) => {
      if (e.altKey || e.ctrlKey || e.metaKey) return
      const radios = [...this.el.querySelectorAll('[role="radio"]')].filter(
        (r) => visible(r) && !r.disabled
      )
      const at = radios.indexOf(document.activeElement)
      if (at < 0) return
      let to
      if (e.key in NEXT) to = (at + NEXT[e.key] + radios.length) % radios.length
      else if (e.key === "Home") to = 0
      else if (e.key === "End") to = radios.length - 1
      else return
      e.preventDefault()
      radios.forEach((r, i) => r.setAttribute("tabindex", i === to ? "0" : "-1"))
      radios[to].focus()
    }
    this.el.addEventListener("keydown", this.onKey)
  },
  beforeUpdate() {
    this.hadFocus = this.el.contains(document.activeElement)
  },
  updated() {
    if (!this.hadFocus) return
    const now = document.activeElement
    if (this.el.contains(now) && visible(now)) return
    const to =
      this.el.querySelector("[data-fold]:not([hidden])") ||
      this.el.querySelector('[role="radio"][aria-checked="true"]')
    if (to && visible(to)) to.focus()
  },
  destroyed() {
    this.el.removeEventListener("keydown", this.onKey)
  },
}
