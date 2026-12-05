// InlineEdit: the in-place field of a text part on the creation page
// (TalesForgeWeb.CreationPage.Part). Enter or a blur saves the field
// (save_part); Escape or the cross cancels it (cancel_edit). A save with no
// change is a cancel, so a blur never turns a GM value into the player's.
// The cross is marked on pointerdown, before the field loses focus, so the
// blur it causes does not save. The focus goes into the field when it opens
// and back to the value when it closes. When the soft keyboard opens (the
// visual viewport shrinks) the open field is scrolled into view again, clear
// of the sticky dock (scroll-margin in creation_page.css).
const FIELD = "[data-edit-field]"

export const InlineEdit = {
  mounted() {
    this.done = false
    this.el.addEventListener("keydown", (e) => {
      if (!e.target.matches?.(FIELD) || e.isComposing) return
      if (e.key === "Escape") {
        e.preventDefault()
        this.finish(e.target, false)
      } else if (e.key === "Enter" && !e.shiftKey) {
        e.preventDefault()
        this.finish(e.target, true)
      }
    })
    this.el.addEventListener("focusout", (e) => {
      if (e.target.matches?.(FIELD)) this.finish(e.target, true)
    })
    this.el.addEventListener("pointerdown", (e) => {
      if (e.target.closest?.("[data-edit-cancel]")) this.done = true
    })
    this.onResize = () => {
      const field = this.el.querySelector(FIELD)
      if (field && document.activeElement === field) field.scrollIntoView({block: "nearest"})
    }
    window.visualViewport?.addEventListener("resize", this.onResize)
  },
  destroyed() {
    window.visualViewport?.removeEventListener("resize", this.onResize)
  },
  finish(field, save) {
    if (this.done) return
    this.done = true
    const form = field.form
    const changed = field.value.trim() !== (form.dataset.initial || "").trim()
    if (save && changed) form.requestSubmit()
    else this.pushEvent("cancel_edit", {})
  },
  beforeUpdate() {
    this.hadField = !!this.el.querySelector(FIELD)
    this.hadFocus = this.el.contains(document.activeElement)
  },
  updated() {
    const field = this.el.querySelector(FIELD)
    if (field && !this.hadField) {
      this.done = false
      field.focus()
      field.setSelectionRange(field.value.length, field.value.length)
    } else if (!field && this.hadField) {
      const open = this.el.querySelector(".ms-part-edit")
      if ((this.hadFocus || this.done) && open && !open.disabled) open.focus()
      this.done = false
    }
  },
}
