defmodule TalesForgeWeb.CreationSheet do
  @moduledoc """
  The numbers on the creation slip (`TalesForgeWeb.CreationSlip`), live as the
  talk goes on: "How they carry themselves", the five OCEAN traits as word-pole
  scales with no numbers (a marker on the scale, the stronger pole word in the
  rubric; docs/ui-suggestions/2026-12-03-character-creation, the sealed page),
  and "The sheet", the six stats. Before the GM has agreed anything there is
  no baseline, and each shows "—".

  `sheet` is the derived character (`TalesForge.CharacterCreation.LiveSheet`)
  or `nil`.
  """
  use TalesForgeWeb, :html

  alias TalesForge.CharacterCreation.Derive.Leaned

  @stats ~w(STR DEX CON INT WIS CHA)
  @scales [
    {"openness", "set in their ways", "curious"},
    {"conscientiousness", "careless", "careful"},
    {"extraversion", "private", "outgoing"},
    {"agreeableness", "guarded", "trusting"},
    {"neuroticism", "unshaken", "easily rattled"}
  ]
  # A pole is the stronger one when the marker is this far from the middle, or more.
  @strong 2.5

  attr :sheet, :map, default: nil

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
        <span
          :if={s.at}
          class="ms-scale-track"
          role="img"
          aria-label={"#{s.low} to #{s.high}: #{s.words}"}
        >
          <span class="ms-scale-marker" style={"left: #{s.at}%"}></span>
        </span>
      </div>
    </section>
    """
  end

  attr :sheet, :map, default: nil

  def stats(assigns) do
    assigns = assign(assigns, :stats, Enum.map(@stats, &{&1, stat(assigns.sheet, &1)}))

    ~H"""
    <section id="slip-stats" class="ms-slip-block" aria-label="The sheet">
      <p class="play-label ms-slip-block-title">The sheet</p>
      <dl class="ms-slip-stats">
        <div :for={{stat, value} <- @stats} id={"slip-stat-#{stat}"} class="ms-slip-stat">
          <dt class="play-label">{stat}</dt>
          <dd data-empty={to_string(is_nil(value))}>{value || "—"}</dd>
        </div>
      </dl>
    </section>
    """
  end

  defp stat(nil, _stat), do: nil
  defp stat(sheet, stat), do: sheet["stats"][stat]

  defp scales(sheet) do
    {lo, hi} = Leaned.range()

    for {trait, low, high} <- @scales do
      value = sheet && sheet["ocean"][trait]
      lean = value && lean(value, lo, hi)
      at = value && Float.round((value - lo) / (hi - lo) * 100, 1)
      %{trait: trait, low: low, high: high, at: at, lean: lean, words: words(lean, low, high)}
    end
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
