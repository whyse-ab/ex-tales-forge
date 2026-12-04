defmodule TalesForgeWeb.CreationSheetStats do
  @moduledoc """
  "The sheet" on the creation page (`TalesForgeWeb.CreationPage`): the six
  stats, live, in a three-column grid, "—" before the people, class and origin are set.
  Each stat is a 44px button: two taps move one point
  (`TalesForge.CharacterCreation.Adjustments`), the first stat gives and the
  second takes; the first again cancels. A stat at the floor cannot give and
  one at the ceiling cannot take. A tweak step that does not hold now is
  parked: it is listed with its reason (the same step once, with a count)
  and a Discard button that lets one go, and comes back
  by itself when it fits. Disabled while the tale is beginning. The parent
  handles `stat_pick` and `tweak_discard`.
  """
  use TalesForgeWeb, :html

  alias TalesForgeWeb.CreationSheet

  @stats ~w(STR DEX CON INT WIS CHA)

  attr :sheet, :map, default: nil
  attr :thinking, :boolean, default: false
  attr :from, :string, default: nil, doc: "the stat picked to give a point, or nil"
  attr :parked, :list, default: [], doc: "the parked tweak steps, `[{tweak, reason}]`"
  attr :range, :any, default: {3, 18}, doc: "the range of a base and a final stat, `{lo, hi}`"

  def stats(assigns) do
    {lo, hi} = assigns.range

    stats =
      for stat <- @stats do
        value = stat(assigns.sheet, stat)
        {stat, value, pickable?(value, stat, {assigns.from, {lo, hi}})}
      end

    assigns =
      assigns
      |> assign(:stats, stats)
      |> assign(:parked, assigns.parked |> Enum.frequencies() |> Enum.sort() |> Enum.with_index())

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
      <div :if={@parked != []} id="sheet-parked" role="status">
        <p class="ms-sheet-hint ms-sheet-note">
          Kept for later: these come back by themselves when they fit.
        </p>
        <ul class="ms-sheet-parked">
          <li :for={{{{tweak, reason}, n}, i} <- @parked} id={"sheet-parked-#{i}"}>
            <span>Your {move(tweak)}{times(n)}: {why(tweak, reason, @range)}.</span>
            <button
              type="button"
              class="ms-part-button"
              phx-click="tweak_discard"
              {discard_values(tweak)}
              disabled={@thinking}
            >
              Discard
            </button>
          </li>
        </ul>
      </div>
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

  defp why({:swap, from, _to}, :base_low, {lo, _hi}),
    do: "#{from} would go below #{lo} before the people's bonus"

  defp why({:swap, _from, to}, :base_high, {_lo, hi}),
    do: "#{to} would go above #{hi} before the people's bonus"

  defp why({:swap, from, _to}, :final_low, {lo, _hi}), do: "#{from} would go below #{lo}"
  defp why({:swap, _from, to}, :final_high, {_lo, hi}), do: "#{to} would go above #{hi}"
  defp why(_nudge, _reason, _range), do: "the scale ends there"

  defp times(1), do: ""
  defp times(n), do: " (×#{n})"

  defp discard_values({:swap, from, to}),
    do: %{"phx-value-kind" => "swap", "phx-value-a" => from, "phx-value-b" => to}

  defp discard_values({:nudge, trait, dir}),
    do: %{"phx-value-kind" => "nudge", "phx-value-a" => trait, "phx-value-b" => to_string(dir)}

  defp move({:swap, from, to}), do: "move from #{from} to #{to}"

  defp move({:nudge, trait, dir}) do
    {low, high} = CreationSheet.poles(trait)
    "nudge toward #{if dir == :up, do: high, else: low}"
  end

  defp stat(nil, _stat), do: nil
  defp stat(sheet, stat), do: sheet["stats"][stat]
end
