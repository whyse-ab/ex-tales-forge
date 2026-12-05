defmodule TalesForgeWeb.CreationSheetStats do
  @moduledoc """
  "The sheet" on the creation page (`TalesForgeWeb.CreationPage`): the six
  stats on the same slider as the OCEAN scales (`TalesForgeWeb.CreationSlider`),
  "—" before the people, class and origin are set. The slider shows the final
  number (the base plus the people's bonus). Each − lowers the stat's point-buy
  base and frees a point; each + raises it and spends one of the points left
  (`TalesForge.CharacterCreation.Adjustments`). A + is blocked at no points
  left or at the top of the range, a − at the bottom; the blocked one says so.

  A tweak step that does not hold now is parked: it is listed with its reason
  (the same step once, with a count) and a Discard button that lets one go, and
  comes back by itself when it fits. Disabled while the tale is beginning. The
  parent handles `stat_step` and `tweak_discard`.
  """
  use TalesForgeWeb, :html

  import TalesForgeWeb.CreationSlider, only: [slider: 1]

  alias TalesForgeWeb.CreationSheet

  # code, name, low pole, high pole
  @stats [
    {"STR", "Strength", "slight", "mighty"},
    {"DEX", "Dexterity", "clumsy", "nimble"},
    {"CON", "Constitution", "delicate", "hardy"},
    {"INT", "Intelligence", "simple", "brilliant"},
    {"WIS", "Wisdom", "rash", "wise"},
    {"CHA", "Charisma", "awkward", "charming"}
  ]

  attr :sheet, :map, default: nil
  attr :thinking, :boolean, default: false
  attr :parked, :list, default: [], doc: "the parked tweak steps, `[{tweak, reason}]`"
  attr :range, :any, default: {3, 18}, doc: "the range of a base and a final stat, `{lo, hi}`"

  attr :budget, :map,
    default: nil,
    doc:
      "`TalesForge.CharacterCreation.Derive.budget/2`: the points left and what each step may do"

  def stats(assigns) do
    {lo, hi} = assigns.range

    stats =
      for {stat, name, low, high} <- @stats do
        value = stat(assigns.sheet, stat)
        lean = lean(value)

        %{
          stat: stat,
          name: name,
          low: low,
          high: high,
          value: value,
          lean: lean,
          words: words(lean, low, high),
          up: up(value, hi, stat, assigns.budget),
          down: down(value, lo, stat, assigns.budget)
        }
      end

    assigns =
      assigns
      |> assign(:stats, stats)
      |> assign(:lo, lo)
      |> assign(:hi, hi)
      |> assign(:left, left(assigns))
      |> assign(:parked, assigns.parked |> Enum.frequencies() |> Enum.sort() |> Enum.with_index())

    ~H"""
    <section id="sheet-stats" class="ms-sheet-block" aria-label="The sheet">
      <%!-- Always there, hidden until no point is left: a node that comes and goes
            above the sliders would move them and drop the focus of a key press. --%>
      <p :if={@left} id="sheet-points-hint" class="ms-sheet-hint" hidden={@left != 0}>
        Lower a stat to free a point.
      </p>
      <.slider
        :for={s <- @stats}
        id={"sheet-stat-#{s.stat}"}
        kind="stat"
        key={s.stat}
        label={s.name}
        name={s.stat}
        low={s.low}
        high={s.high}
        value={s.value}
        min={@lo}
        max={@hi}
        lean={s.lean}
        words={s.words}
        up={s.up}
        down={s.down}
        locked={@thinking}
      />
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

  attr :sheet, :map, default: nil
  attr :budget, :map, default: nil

  @doc "The points left of the budget, in the heading row of \"The sheet\"; nothing before the core is set."
  def points(assigns) do
    assigns = assign(assigns, :left, left(assigns))

    ~H"""
    <p :if={@left} id="sheet-points-left" class="ms-sheet-points" data-left={@left}>
      Points left: <span>{signed(@left)}</span>
    </p>
    """
  end

  defp left(%{sheet: %{}, budget: %{left: left}}), do: left
  defp left(_assigns), do: nil

  # A stat leans low at 3 to 8, high at 13 to 18 and is even between, around the suggested 12.
  defp lean(nil), do: nil
  defp lean(value) when value <= 8, do: "low"
  defp lean(value) when value >= 13, do: "high"
  defp lean(_value), do: "even"

  defp words("low", low, _high), do: "rather #{low}"
  defp words("high", _low, high), do: "rather #{high}"
  defp words(_even, low, high), do: "between #{low} and #{high}"

  # What stops a + or a −, from the budget (`Derive.budget/2`): the end of the
  # range or of the base, or, for a +, no point left.
  defp up(nil, _hi, _stat, _budget), do: nil
  defp up(value, hi, _stat, _budget) when value >= hi, do: :end

  defp up(_value, _hi, stat, %{raise: raise}) do
    case raise[stat] do
      nil -> nil
      :budget -> :budget
      _range -> :end
    end
  end

  defp up(_value, _hi, _stat, _budget), do: nil

  defp down(nil, _lo, _stat, _budget), do: nil
  defp down(value, lo, _stat, _budget) when value <= lo, do: :end
  defp down(_value, _lo, stat, %{lower: lower}), do: lower[stat] && :end
  defp down(_value, _lo, _stat, _budget), do: nil

  defp signed(left) when left < 0, do: "−#{abs(left)}"
  defp signed(left), do: to_string(left)

  defp why({:raise, _stat}, :budget, _range), do: "no points left"

  defp why({:raise, stat}, :base_high, {_lo, hi}),
    do: "#{stat} would go above #{hi} before the people's bonus"

  defp why({:raise, stat}, :final_high, {_lo, hi}), do: "#{stat} would go above #{hi}"

  defp why({:lower, stat}, :base_low, {lo, _hi}),
    do: "#{stat} would go below #{lo} before the people's bonus"

  defp why({:lower, stat}, :final_low, {lo, _hi}), do: "#{stat} would go below #{lo}"
  defp why(_nudge, _reason, _range), do: "the scale ends there"

  defp times(1), do: ""
  defp times(n), do: " (×#{n})"

  defp discard_values({kind, stat}) when kind in [:raise, :lower],
    do: %{"phx-value-kind" => to_string(kind), "phx-value-a" => stat}

  defp discard_values({:nudge, trait, dir}),
    do: %{"phx-value-kind" => "nudge", "phx-value-a" => trait, "phx-value-b" => to_string(dir)}

  defp move({:raise, stat}), do: "raise of #{stat}"
  defp move({:lower, stat}), do: "lower of #{stat}"

  defp move({:nudge, trait, dir}) do
    {low, high} = CreationSheet.poles(trait)
    "nudge toward #{if dir == :up, do: high, else: low}"
  end

  defp stat(nil, _stat), do: nil
  defp stat(sheet, stat), do: sheet["stats"][stat]
end
