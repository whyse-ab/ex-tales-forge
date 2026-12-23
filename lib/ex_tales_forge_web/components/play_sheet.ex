defmodule TalesForgeWeb.PlaySheet do
  @moduledoc """
  The Living Manuscript right page of the open book (laptop) and bottom
  sheet (phone). Each `:tab` slot is one leather tab on the page edge;
  only the open tab's content shows.
  """
  use TalesForgeWeb, :html

  slot :tab, required: true do
    attr :id, :string, required: true
    attr :label, :string, required: true
  end

  @doc """
  The Living Manuscript right page of the open book (laptop) and bottom
  sheet (phone). Each `:tab` slot is one leather tab: Scene, Character,
  Bookmarks and Map. The first tab is selected, and only its content shows. A colocated
  hook (`.SheetTabs`) does APG keyboard: arrows, Home/End, roving tabindex.
  """
  def play_sheet(assigns) do
    assigns = assign(assigns, :default_id, default_sheet_tab(assigns.tab))

    ~H"""
    <div id="play-sheet" phx-hook=".SheetTabs">
      <div
        id="play-sheet-tabs"
        role="tablist"
        aria-label="Scene, character, bookmarks and map"
        aria-orientation="horizontal"
      >
        <button
          :for={tab <- @tab}
          type="button"
          role="tab"
          id={"play-sheet-tab-#{tab.id}"}
          aria-controls={"play-sheet-panel-#{tab.id}"}
          aria-selected={to_string(tab.id == @default_id)}
          tabindex={if(tab.id == @default_id, do: "0", else: "-1")}
          data-tab={tab.id}
        >
          {tab.label}
        </button>
      </div>
      <div
        :for={tab <- @tab}
        role="tabpanel"
        id={"play-sheet-panel-#{tab.id}"}
        aria-labelledby={"play-sheet-tab-#{tab.id}"}
        hidden={tab.id != @default_id}
        data-tab-panel={tab.id}
      >
        {render_slot(tab)}
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".SheetTabs">
      // APG tabs (docs/ui-suggestions/2026-12-02-direction-c-build, slice 4).
      // The hook owns selection so a LiveView patch does not reset it.
      export default {
        mounted() {
          this.current = this.selectedId()
          this.open = false
          this.onClick = (e) => {
            const tab = e.target.closest("[role=tab]")
            if (!tab || !this.el.contains(tab)) return
            // On a phone the open tab closes the sheet; on a laptop the
            // page always shows one tab, so the open tab stays open.
            if (tab.dataset.tab === this.current) this.open = this.phone() ? !this.open : true
            else { this.current = tab.dataset.tab; this.open = true }
            this.apply()
            tab.focus()
          }
          this.onKey = (e) => {
            const tabs = this.tabs()
            const i = tabs.indexOf(document.activeElement)
            if (i < 0) return
            let next = -1
            if (e.key === "ArrowRight" || e.key === "ArrowDown") next = (i + 1) % tabs.length
            else if (e.key === "ArrowLeft" || e.key === "ArrowUp") next = (i - 1 + tabs.length) % tabs.length
            else if (e.key === "Home") next = 0
            else if (e.key === "End") next = tabs.length - 1
            else if (e.key === "Enter" || e.key === " ") {
              e.preventDefault()
              this.onClick({ target: tabs[i] })
              return
            } else return
            e.preventDefault()
            this.current = tabs[next].dataset.tab
            this.open = true
            this.apply()
            tabs[next].focus()
          }
          this.onClose = () => { this.open = false; this.apply() }
          // The server opens a tab, for example the Character view (#1184).
          this.handleEvent("ms:open-tab", ({ tab }) => { this.current = tab; this.open = true; this.apply() })
          this.el.addEventListener("ms:close-sheet", this.onClose)
          this.el.addEventListener("click", this.onClick)
          this.el.addEventListener("keydown", this.onKey)
        },
        updated() { this.apply() },
        destroyed() {
          this.el.removeEventListener("ms:close-sheet", this.onClose)
          this.el.removeEventListener("click", this.onClick)
          this.el.removeEventListener("keydown", this.onKey)
        },
        phone() { return window.matchMedia("(width < 64rem)").matches },
        tabs() { return [...this.el.querySelectorAll("[role=tab]")] },
        selectedId() {
          const on = this.tabs().find((t) => t.getAttribute("aria-selected") === "true")
          return (on && on.dataset.tab) || (this.tabs()[0] && this.tabs()[0].dataset.tab)
        },
        apply() {
          // is-open lives on the hook element so a LiveView patch, which
          // re-renders #play-sheet without the class, is followed by
          // updated() and this restores it from this.open.
          this.el.classList.toggle("is-open", this.open)
          // The ribbon takes the colour of the open tab.
          if (this.current) this.el.dataset.openTab = this.current
          this.tabs().forEach((tab) => {
            const on = tab.dataset.tab === this.current
            tab.setAttribute("aria-selected", on ? "true" : "false")
            tab.tabIndex = on ? 0 : -1
            const panel = document.getElementById(tab.getAttribute("aria-controls"))
            if (panel) panel.hidden = !on
          })
        }
      }
    </script>
    """
  end

  defp default_sheet_tab([first | _]), do: first.id
  defp default_sheet_tab([]), do: nil
end
