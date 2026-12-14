defmodule TalesForgeWeb.CreationFoot do
  @moduledoc """
  The dock of the creation page (`TalesForgeWeb.CreationLive`): the latest
  GM line, the line to the GM with its send button, and "Begin the tale".

  On a phone the dock is sticky at the bottom of the page flow (not fixed,
  so the keyboard pushes it up with the input), clear of the home bar, and
  the latest GM line (at most three lines) is shown there only
  (`TalesForgeWeb.CreationMargin` leaves it out of the talk). "The GM is
  writing…" and "Reconnecting…" take its place. On a laptop the dock sits
  under the talk in the GM column and shows only those notes.

  The input stays open while the GM thinks: a line then waits for the answer
  (`TalesForgeWeb.CreationLive.Queue`). While the socket is down the dock is
  inert and says "Reconnecting…"; what the player typed stays in the box
  (LiveView's form recovery sends it back as `line` after a rejoin).

  "Begin the tale" appears only once the parts hold a name, a sex, a people,
  a calling and a past (`TalesForge.Characters.Creation.Parts.ready?/1`); what
  is still needed is the checklist at the end of the page
  (`TalesForgeWeb.CreationChecklist`). The look, the bearing and the story
  may stay blank: the first press has the GM write them
  (`TalesForgeWeb.CreationLive.FillOnBegin`), and the button is busy and
  disabled meanwhile ("Writing the rest…"). Pressed while the GM thinks, it
  begins after the answer. Its wrapper is a status region that is always in
  the dock, so its arrival is announced.
  """
  use TalesForgeWeb, :html

  alias TalesForge.Characters.Creation.Parts
  alias TalesForgeWeb.CreationFoot.Note

  attr :turns, :list, required: true
  attr :parts, :map, required: true
  attr :thinking, :boolean, required: true
  attr :asked, :integer, default: 0
  attr :line, :string, default: ""
  attr :beginning, :boolean, required: true
  attr :begin_after, :boolean, default: false
  attr :fill, :map, default: nil, doc: "the fill in flight, or nil"

  def foot(assigns) do
    ~H"""
    <div
      id="creation-foot"
      class="ms-creation-foot"
      role="group"
      aria-label="Write to the Game Master"
      phx-disconnected={
        JS.set_attribute({"data-offline", "true"})
        |> JS.set_attribute({"inert", ""}, to: "#creation-form, #creation-begin-wrap")
      }
      phx-connected={
        JS.remove_attribute("data-offline")
        |> JS.remove_attribute("inert", to: "#creation-form, #creation-begin-wrap")
      }
    >
      <div id="creation-latest" class="ms-creation-latest">
        <p id="creation-offline" class="ms-creation-note ms-creation-offline" role="status">
          Reconnecting…
        </p>
        <p :if={@thinking} id="creation-thinking" class="ms-creation-note" role="status">
          The GM is writing…{if length(@turns) > @asked, do: " Your next words wait their turn."}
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
        <button type="submit" id="creation-write" class="ms-creation-send" aria-label="Write">
          <svg viewBox="0 0 20 20" width="18" height="18" aria-hidden="true">
            <path
              d="M10 16V4M5 9l5-5 5 5"
              fill="none"
              stroke="currentColor"
              stroke-width="1.6"
              stroke-linecap="round"
              stroke-linejoin="round"
            />
          </svg>
        </button>
      </.form>

      <div id="creation-begin-wrap" class="ms-creation-begin-wrap" role="status">
        <button
          :if={Parts.ready?(@parts)}
          type="button"
          id="creation-begin"
          class="ms-creation-begin"
          phx-click="begin"
          disabled={@beginning or @begin_after or @fill != nil}
          aria-busy={to_string(@fill != nil)}
        >
          {Note.label(@begin_after, @fill)}
        </button>
      </div>
    </div>
    """
  end

  defp latest(turns), do: Enum.find_value(Enum.reverse(turns), fn {who, t} -> who == :gm && t end)
end
