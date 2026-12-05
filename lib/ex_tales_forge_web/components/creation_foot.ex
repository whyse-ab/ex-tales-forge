defmodule TalesForgeWeb.CreationFoot do
  @moduledoc """
  The foot of the creation page (`TalesForgeWeb.CreationLive`): the latest
  GM line, the quill and "Begin the tale".

  On a phone the foot is pinned at the bottom, and the latest GM line is shown
  there only (`TalesForgeWeb.CreationMargin` hides it in the margin). It has
  a box of fixed height, and "The GM is listening…" and "Reconnecting…" take
  the same box, so nothing moves when the line arrives. On a laptop the foot
  is under the margin and shows only those notes (the line is already in the
  margin).

  The quill stays open while the GM thinks: a line then waits for the answer
  (`TalesForgeWeb.CreationLive.Queue`). While the socket is down the foot is
  inert and says "Reconnecting…"; what the player typed stays in the box
  (LiveView's form recovery sends it back as `line` after a rejoin).

  "Begin the tale" is always there. It is disabled, and the note under it
  says what is missing, until the parts hold a name, a sex, a people, a calling and a
  past (`TalesForge.CharacterCreation.Parts.ready?/1`). Pressed while the GM
  thinks, it begins after the answer. While the GM fills the blank parts
  (`TalesForgeWeb.CreationLive.FillOnBegin`) it is busy and disabled; the note
  under it then says what the fill did (`TalesForgeWeb.CreationFoot.Note`).
  """
  use TalesForgeWeb, :html

  alias TalesForge.CharacterCreation.Parts
  alias TalesForgeWeb.CreationFoot.Note

  attr :turns, :list, required: true
  attr :parts, :map, required: true
  attr :thinking, :boolean, required: true
  attr :asked, :integer, default: 0
  attr :line, :string, default: ""
  attr :beginning, :boolean, required: true
  attr :begin_after, :boolean, default: false
  attr :fill, :map, default: nil, doc: "the fill in flight, or nil"

  attr :fill_note, :any,
    default: nil,
    doc: "what the fill did: nil, :none, :failed or {:filled, keys}"

  def foot(assigns) do
    ~H"""
    <div
      id="creation-foot"
      class="ms-creation-foot"
      phx-disconnected={
        JS.set_attribute({"data-offline", "true"})
        |> JS.set_attribute({"inert", ""}, to: "#creation-form, #creation-begin")
      }
      phx-connected={
        JS.remove_attribute("data-offline")
        |> JS.remove_attribute("inert", to: "#creation-form, #creation-begin")
      }
    >
      <div id="creation-latest" class="ms-creation-latest">
        <p id="creation-offline" class="ms-creation-note ms-creation-offline" role="status">
          Reconnecting…
        </p>
        <p :if={@thinking} id="creation-thinking" class="ms-creation-note" role="status">
          The GM is listening…{if length(@turns) > @asked, do: " Your next words wait their turn."}
        </p>
        <p :if={not @thinking} class="ms-creation-latest-line">{latest(@turns)}</p>
      </div>

      <.form
        for={%{}}
        id="creation-form"
        phx-submit="say"
        phx-change="line"
        phx-auto-recover="line"
        class="ms-creation-quill"
      >
        <input
          type="text"
          name="line"
          id="creation-line"
          autocomplete="off"
          maxlength="500"
          aria-label="Tell the GM"
          placeholder="Say more, or ask for anything…"
          value={@line}
          phx-debounce="blur"
        />
        <button type="submit" id="creation-write">Write</button>
      </.form>

      <button
        type="button"
        id="creation-begin"
        class="ms-creation-begin"
        phx-click="begin"
        disabled={not Parts.ready?(@parts) or @beginning or @begin_after or @fill != nil}
        aria-busy={to_string(@fill != nil)}
      >
        {Note.label(@begin_after, @fill)}
      </button>
      <p id="creation-begin-note" class="ms-creation-begin-note" role="status">
        {Note.text(@parts, @fill, @fill_note)}
      </p>
    </div>
    """
  end

  defp latest(turns), do: Enum.find_value(Enum.reverse(turns), fn {who, t} -> who == :gm && t end)
end
