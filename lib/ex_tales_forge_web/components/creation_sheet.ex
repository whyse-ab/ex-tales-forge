defmodule TalesForgeWeb.CreationSheet do
  @moduledoc """
  The numbers on the creation page (`TalesForgeWeb.CreationPage`), live as the
  talk goes on: the five OCEAN traits under the carriage heading
  (`Sex.Heading`) as sliders (`TalesForgeWeb.CreationSlider`: pole words, a
  44px thumb with the number, − and +; the stronger pole word in the rubric),
  and "The sheet", the six stats on the same slider
  (`TalesForgeWeb.CreationSheetStats`). Before the people, class and origin
  are set there is no baseline, and each shows "—".

  The player can tweak both (`TalesForge.Characters.Creation.Adjustments`): −
  and + (or the keys, or a drag) move a marker one step toward a pole, and a
  marker at an end cannot go further. A short hint under the first scale
  says so; it is the same text every time. All of it is disabled while the
  tale is beginning (`thinking`). The parent handles `ocean_nudge`.

  `sheet` is the derived character (`TalesForge.Characters.Creation.LiveSheet`)
  or `nil`.
  """
  use TalesForgeWeb, :html

  import TalesForgeWeb.CreationSlider, only: [slider: 1]

  alias TalesForge.Characters.Creation.Derive.Leaned

  # Under the first scale, the same text whatever the player has done.
  @hint "Drag the marker, or tap − and +."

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
  attr :heading, :string, default: "Bearing"

  def carriage(assigns) do
    {min, max} = Leaned.range()

    assigns =
      assign(assigns, scales: scales(assigns.sheet), min: min, max: max, hint: @hint)

    ~H"""
    <section id="sheet-carriage" class="ms-sheet-block" aria-label={@heading}>
      <%= for {s, i} <- Enum.with_index(@scales) do %>
        <.slider
          id={"sheet-ocean-#{s.trait}"}
          kind="ocean"
          key={s.trait}
          label={String.capitalize(s.trait)}
          low={s.low}
          high={s.high}
          value={s.value}
          min={@min}
          max={@max}
          lean={s.lean}
          words={s.words}
          up={if s.at_high, do: :end}
          down={if s.at_low, do: :end}
          locked={@thinking}
        />
        <p :if={i == 0 and @sheet} id="sheet-slider-hint" class="ms-sheet-hint">{@hint}</p>
      <% end %>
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
      value: nil,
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
      value: value,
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
  defp words(_even, low, high), do: "between #{low} and #{high}"
end
