defmodule TalesForgeWeb.CreationMargin do
  @moduledoc """
  The talk beside the creation page (`TalesForgeWeb.CreationLive`): the
  margin with the talk with the GM, and the foot with the latest GM line, the
  quill and "Begin the tale".

  On a phone the foot is pinned at the bottom. The latest GM line has a box of
  fixed height, and "The GM is listening…" takes the same box, so nothing
  moves when the line arrives. On a laptop the foot is under the margin and
  shows only "The GM is listening…" (the line is already in the margin).

  "Begin the tale" is always there. It is disabled, and the note under it
  says what is missing, until the parts hold a name, a people, a calling and a
  past (`TalesForge.CharacterCreation.Parts.ready?/1`).
  """
  use TalesForgeWeb, :html

  alias TalesForge.CharacterCreation.Parts

  attr :turns, :list, required: true

  def margin(assigns) do
    ~H"""
    <aside id="creation-margin" class="play-panel ms-margin" aria-label="Talk with the GM">
      <p class="play-label ms-margin-title">Talk with the GM</p>
      <div id="creation-story" class="ms-creation-story" phx-hook="StoryScroll">
        <div :for={{role, text} <- @turns} data-ms-role={role} class="space-y-1">
          <p class="play-label">{heading(role)}</p>
          <div><span class="play-narrative-body whitespace-pre-wrap">{text}</span></div>
        </div>
      </div>
    </aside>
    """
  end

  attr :turns, :list, required: true
  attr :parts, :map, required: true
  attr :thinking, :boolean, required: true
  attr :beginning, :boolean, required: true

  def foot(assigns) do
    ~H"""
    <div id="creation-foot" class="ms-creation-foot">
      <div id="creation-latest" class="ms-creation-latest">
        <p :if={@thinking} id="creation-thinking" class="ms-creation-note" role="status">
          The GM is listening…
        </p>
        <p :if={not @thinking} class="ms-creation-latest-line">{latest(@turns)}</p>
      </div>

      <.form for={%{}} id="creation-form" phx-submit="say" class="ms-creation-quill">
        <input
          type="text"
          name="line"
          id="creation-line"
          autocomplete="off"
          maxlength="500"
          aria-label="Tell the GM"
          placeholder="Say more, or ask for anything…"
          disabled={@thinking}
        />
        <button type="submit" id="creation-write" disabled={@thinking}>Write</button>
      </.form>

      <button
        type="button"
        id="creation-begin"
        class="ms-creation-begin"
        phx-click="begin"
        disabled={not Parts.ready?(@parts) or @beginning or @thinking}
      >
        Begin the tale
      </button>
      <p id="creation-begin-note" class="ms-creation-begin-note">{begin_note(@parts)}</p>
    </div>
    """
  end

  defp latest(turns), do: Enum.find_value(Enum.reverse(turns), fn {who, t} -> who == :gm && t end)

  @needed [
    {"name", "a name"},
    {"people", "a people"},
    {"class", "a calling"},
    {"origin", "a past"}
  ]

  defp begin_note(parts) do
    case for({key, words} <- @needed, Parts.value(parts, key) == nil, do: words) do
      [] -> "Only this ends it. You can keep talking for as long as you like."
      [one] -> "Still needed: #{one}."
      many -> "Still needed: #{Enum.join(Enum.drop(many, -1), ", ")} and #{List.last(many)}."
    end
  end

  defp heading(:gm), do: "Game Master"
  defp heading(:player), do: "You said"
end
