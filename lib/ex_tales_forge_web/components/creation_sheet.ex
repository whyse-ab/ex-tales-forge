defmodule TalesForgeWeb.CreationSheet do
  @moduledoc """
  The numbers on the creation slip (`TalesForgeWeb.CreationSlip`), live as the
  talk goes on: "How they carry themselves", the five OCEAN traits as word-pole
  scales with no numbers (a marker on the scale, the stronger pole word in the
  rubric; docs/ui-suggestions/2026-12-03-character-creation, the sealed page),
  and "The sheet", the six stats (`TalesForgeWeb.CreationSheetStats`). Before
  the people, class and origin are set there is no baseline, and each shows "—".

  The player can tweak both (`TalesForge.CharacterCreation.Adjustments`): a
  44px "‹" and "›" beside each scale nudge its marker one step toward a pole,
  and the stats are buttons, two taps to move one point (the first stat gives,
  the second takes; the first again cancels). A stat at the floor cannot give,
  one at the ceiling cannot take, and a marker at an end cannot go further.
  All of it is disabled while the GM is thinking. The parent handles
  `ocean_nudge` and `stat_pick`.

  `sheet` is the derived character (`TalesForge.CharacterCreation.LiveSheet`)
  or `nil`.
  """
  use TalesForgeWeb, :html

  alias TalesForge.CharacterCreation.Derive.Leaned

  @scales [
    {"openness", "set in their ways", "curious"},
    {"conscientiousness", "careless", "careful"},
    {"extraversion", "private", "outgoing"},
    {"agreeableness", "guarded", "trusting"},
    {"neuroticism", "unshaken", "easily rattled"}
  ]
  @doc "The low and high pole words of an OCEAN trait."
  @spec poles(String.t()) :: {String.t(), String.t()}
  def poles(trait) do
    {_trait, low, high} = List.keyfind(@scales, trait, 0)
    {low, high}
  end

  # A pole is the stronger one when the marker is this far from the middle, or more.
  @strong 2.5

  attr :sheet, :map, default: nil
  attr :thinking, :boolean, default: false

  def carriage(assigns) do
    assigns = assign(assigns, :scales, scales(assigns.sheet))

    ~H"""
    <section id="slip-carriage" class="ms-slip-block" aria-label="How they carry themselves">
      <p class="play-label ms-slip-block-title">How they carry themselves</p>
      <div :for={s <- @scales} id={"slip-ocean-#{s.trait}"} class="ms-scale" data-lean={s.lean}>
        <span class="ms-scale-pole" data-strong={to_string(s.lean == "low")}>{s.low}</span>
        <span class="ms-scale-pole ms-scale-pole-high" data-strong={to_string(s.lean == "high")}>
          {s.high}
        </span>
        <span :if={is_nil(s.at)} class="ms-scale-empty" data-empty="true">—</span>
        <button
          :if={s.at}
          type="button"
          class="ms-scale-nudge ms-scale-nudge-down"
          phx-click="ocean_nudge"
          phx-value-trait={s.trait}
          phx-value-dir="down"
          aria-label={"Toward #{s.low}"}
          disabled={@thinking or s.at_low}
        >
          ‹
        </button>
        <span
          :if={s.at}
          class="ms-scale-track"
          role="img"
          aria-label={"#{s.low} to #{s.high}: #{s.words}"}
        >
          <span class="ms-scale-marker" style={"left: #{s.at}%"}></span>
        </span>
        <button
          :if={s.at}
          type="button"
          class="ms-scale-nudge ms-scale-nudge-up"
          phx-click="ocean_nudge"
          phx-value-trait={s.trait}
          phx-value-dir="up"
          aria-label={"Toward #{s.high}"}
          disabled={@thinking or s.at_high}
        >
          ›
        </button>
      </div>
    </section>
    """
  end

  defp scales(sheet) do
    range = Leaned.range()

    for {trait, _low, _high} = poles <- @scales,
        do: scale(poles, sheet && sheet["ocean"][trait], range)
  end

  defp scale({trait, low, high}, nil, _range),
    do: %{
      trait: trait,
      low: low,
      high: high,
      at: nil,
      at_low: false,
      at_high: false,
      lean: nil,
      words: nil
    }

  defp scale({trait, low, high}, value, {lo, hi}) do
    lean = lean(value, lo, hi)

    %{
      trait: trait,
      low: low,
      high: high,
      at: Float.round((value - lo) / (hi - lo) * 100, 1),
      at_low: value == lo,
      at_high: value == hi,
      lean: lean,
      words: words(lean, low, high)
    }
  end

  defp lean(value, lo, hi) do
    middle = (lo + hi) / 2

    cond do
      value <= middle - @strong -> "low"
      value >= middle + @strong -> "high"
      true -> "even"
    end
  end

  defp words("low", low, _high), do: "rather #{low}"
  defp words("high", _low, high), do: "rather #{high}"
  defp words(_even, _low, _high), do: "between the two"
end
