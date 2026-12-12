defmodule TalesForgeWeb.CreationSheetStats do
  @moduledoc """
  "The sheet" on the creation page (`TalesForgeWeb.CreationPage`): the six
  stats on the same slider as the OCEAN scales (`TalesForgeWeb.CreationSlider`),
  "—" before the people, class and origin are set. The slider shows the final
  number (the base plus the people's bonus). Each − lowers the stat's point-buy
  base and frees a point; each + raises it and spends one of the points left
  (`TalesForge.Characters.Creation.Adjustments`). A + is blocked at no points
  left or at the top of the range, a − at the bottom; the blocked one says so.
  What each shows is worked out in `TalesForgeWeb.CreationSheetRows`.

  A tweak step that does not hold now is parked: it is listed with its reason
  (the same step once, with a count) and a Discard button that lets one go, and
  comes back by itself when it fits. Disabled while the tale is beginning. The
  parent handles `stat_step` and `tweak_discard`.
  """
  use TalesForgeWeb, :html

  import TalesForgeWeb.CreationSlider, only: [slider: 1]

  alias TalesForgeWeb.CreationSheetRows, as: Rows

  attr :sheet, :map, default: nil
  attr :thinking, :boolean, default: false
  attr :parked, :list, default: [], doc: "the parked tweak steps, `[{tweak, reason}]`"
  attr :range, :any, default: {3, 18}, doc: "the range of a base and a final stat, `{lo, hi}`"

  attr :budget, :map,
    default: nil,
    doc:
      "`TalesForge.Characters.Creation.Derive.budget/2`: the points left and what each step may do"

  def stats(assigns) do
    ctx = Map.take(assigns, [:sheet, :budget, :range])

    assigns =
      assigns
      |> assign(:rows, Rows.rows(ctx))
      |> assign(:left, Rows.left(assigns.sheet, assigns.budget))
      |> assign(:lines, Rows.parked(assigns.parked, assigns.range))

    ~H"""
    <section id="sheet-stats" class="ms-sheet-block" aria-label="The sheet">
      <%!-- Always there, hidden until no point is left: a node that comes and goes
            above the sliders would move them and drop the focus of a key press. --%>
      <p :if={@left} id="sheet-points-hint" class="ms-sheet-hint" hidden={@left != 0}>
        Lower a stat to free a point.
      </p>
      <.slider
        :for={s <- @rows}
        id={"sheet-stat-#{s.stat}"}
        kind="stat"
        key={s.stat}
        label={s.name}
        name={s.stat}
        low={s.low}
        high={s.high}
        value={s.value}
        min={elem(@range, 0)}
        max={elem(@range, 1)}
        lean={s.lean}
        words={s.words}
        up={s.up}
        down={s.down}
        locked={@thinking}
      />
      <div :if={@lines != []} id="sheet-parked" role="status">
        <p class="ms-sheet-hint ms-sheet-note">
          Kept for later: these come back by themselves when they fit.
        </p>
        <ul class="ms-sheet-parked">
          <li :for={line <- @lines} id={line.id}>
            <span>{line.text}</span>
            <button
              type="button"
              class="ms-part-button"
              phx-click="tweak_discard"
              {line.values}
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
    assigns = assign(assigns, :left, Rows.left(assigns.sheet, assigns.budget))

    ~H"""
    <p :if={@left} id="sheet-points-left" class="ms-sheet-points" data-left={@left}>
      Points left: <span>{Rows.signed(@left)}</span>
    </p>
    """
  end
end
