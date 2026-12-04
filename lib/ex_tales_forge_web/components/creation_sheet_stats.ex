defmodule TalesForgeWeb.CreationSheetStats do
  @moduledoc """
  "The sheet" on the creation page (`TalesForgeWeb.CreationPage`): the six
  stats, live, in a three-column grid, "—" before the people, class and origin are set.
  Each stat is a 44px button: two taps move one point
  (`TalesForge.CharacterCreation.Adjustments`), the first stat gives and the
  second takes; the first again cancels. A stat at the floor cannot give and
  one at the ceiling cannot take. Disabled while the GM is thinking. The
  parent handles `stat_pick`.
  """
  use TalesForgeWeb, :html

  alias TalesForgeWeb.CreationSheet

  @stats ~w(STR DEX CON INT WIS CHA)

  attr :sheet, :map, default: nil
  attr :thinking, :boolean, default: false
  attr :from, :string, default: nil, doc: "the stat picked to give a point, or nil"
  attr :note, :string, default: nil, doc: "why a tweak was dropped, or nil"
  attr :range, :any, default: {3, 18}, doc: "the range of a final stat, `{lo, hi}`"

  def stats(assigns) do
    {lo, hi} = assigns.range

    stats =
      for stat <- @stats do
        value = stat(assigns.sheet, stat)
        {stat, value, pickable?(value, stat, {assigns.from, {lo, hi}})}
      end

    assigns = assign(assigns, :stats, stats)

    ~H"""
    <section id="sheet-stats" class="ms-sheet-block" aria-label="The sheet">
      <div class="ms-sheet-stats">
        <div :for={{stat, value, pickable} <- @stats} id={"sheet-stat-#{stat}"} class="ms-sheet-stat">
          <button
            type="button"
            phx-click="stat_pick"
            phx-value-stat={stat}
            data-picked={to_string(@from == stat)}
            aria-pressed={to_string(@from == stat)}
            disabled={@thinking or not pickable}
          >
            <span class="play-label">{stat}</span>
            <span class="ms-sheet-stat-value" data-empty={to_string(is_nil(value))}>
              {value || "—"}
            </span>
          </button>
        </div>
      </div>
      <p :if={@sheet} id="sheet-stat-hint" class="ms-sheet-hint">{hint(@from)}</p>
      <p :if={@note} id="sheet-stat-note" class="ms-sheet-hint ms-sheet-note" role="status">
        {@note}
      </p>
    </section>
    """
  end

  # A stat can give a point while it is above the floor, and take one below the ceiling.
  defp pickable?(nil, _stat, _pick), do: false
  defp pickable?(_value, stat, {stat, _range}), do: true
  defp pickable?(value, _stat, {nil, {lo, _hi}}), do: value > lo
  defp pickable?(value, _stat, {_from, {_lo, hi}}), do: value < hi

  defp hint(nil), do: "Tap a stat to take a point from it, then the stat to give it to."
  defp hint(from), do: "Now tap the stat to give the point to, or #{from} again to keep it."

  @doc "The calm line for the player's tweaks that a later answer dropped, or nil."
  @spec dropped_note([TalesForge.CharacterCreation.Adjustments.t()]) :: String.t() | nil
  def dropped_note([]), do: nil

  def dropped_note([one]), do: "Your #{move(one)} no longer fits, so it was dropped."

  def dropped_note(dropped) do
    {last, rest} = List.pop_at(Enum.map(dropped, &move/1), -1)
    "Your #{Enum.join(rest, ", your ")} and your #{last} no longer fit, so they were dropped."
  end

  defp move({:swap, from, to}), do: "move from #{from} to #{to}"

  defp move({:nudge, trait, dir}) do
    {low, high} = CreationSheet.poles(trait)
    "nudge toward #{if dir == :up, do: high, else: low}"
  end

  defp stat(nil, _stat), do: nil
  defp stat(sheet, stat), do: sheet["stats"][stat]
end
