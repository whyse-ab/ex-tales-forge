defmodule TalesForgeWeb.CreationChecklist do
  @moduledoc """
  The end of the creation page (`TalesForgeWeb.CreationPage`): what Begin
  still needs, as links to those parts (`TalesForgeWeb.CreationFoot.Note.needed/1`),
  and a note: that the look, bearing and story can stay blank, or that nothing
  more is needed. "Begin the tale" itself is in
  the dock (`TalesForgeWeb.CreationFoot`), only once nothing is needed.

  The status region is always in the page, so a change is announced and
  nothing is inserted above a focused control. Every link is at least 44px.
  """
  use TalesForgeWeb, :html

  alias TalesForgeWeb.CreationFoot.Note

  attr :parts, :map, required: true

  def checklist(assigns) do
    assigns = assign(assigns, :needed, Note.needed(assigns.parts))

    ~H"""
    <footer id="creation-checklist" class="ms-page-end">
      <div role="status">
        <p :if={@needed != []} id="creation-needed" class="ms-needed">
          <span class="ms-lbl">Still needed</span>
          <span class="ms-needed-list">
            <a :for={{id, words} <- @needed} href={"##{id}"}>{words}</a>
          </span>
        </p>
        <p id="creation-begin-note" class="ms-note">{Note.text(@parts)}</p>
      </div>
    </footer>
    """
  end
end
