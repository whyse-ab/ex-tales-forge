defmodule TalesForgeWeb.CreationSlider do
  @moduledoc """
  One slider of the creation page, for an OCEAN trait and for a stat alike
  (`TalesForgeWeb.CreationSheet`, `TalesForgeWeb.CreationSheetStats`): two
  pole words, a track with a 44px thumb that shows the number, and a 44px − and
  + either side.

  The track is `role="slider"` with its range, number and a text
  (`aria-valuetext`: the number and the wording of the poles, "15, rather
  nimble"). The arrow keys, Home and End and a drag of the thumb make the same
  steps as − and + (`TalesForgeWeb.CreationLive.Tweaks`; the `Slider` hook in
  `assets/js/slider.js` sends them). A − or + that cannot go on is
  `aria-disabled` and stays focusable, so its name can say why ("No points
  left"); while the tale is beginning every control is `disabled`. Before the
  people, class and origin are set (`value` is `nil`) it shows "—".
  """
  use TalesForgeWeb, :html

  attr :id, :string, required: true
  attr :kind, :string, required: true, values: ~w(stat ocean), doc: "which event the steps make"
  attr :key, :string, required: true, doc: "the stat (`STR`) or trait (`openness`)"
  attr :label, :string, required: true, doc: "the accessible name of the slider"
  attr :name, :string, default: nil, doc: "a short name shown above the poles, or nil"
  attr :low, :string, required: true
  attr :high, :string, required: true
  attr :value, :integer, default: nil
  attr :min, :integer, required: true
  attr :max, :integer, required: true
  attr :lean, :string, default: nil, values: [nil, "low", "even", "high"]
  attr :words, :string, default: nil, doc: "the wording of the value: 'rather nimble'"
  attr :up, :any, default: nil, doc: "nil when + holds, else `:end` or `:budget`"
  attr :down, :any, default: nil, doc: "nil when − holds, else `:end`"
  attr :locked, :boolean, default: false, doc: "the tale is beginning"

  def slider(assigns) do
    assigns =
      assigns
      |> assign(:at, at(assigns))
      |> assign(:event, if(assigns.kind == "stat", do: "stat_step", else: "ocean_nudge"))
      |> assign(:param, if(assigns.kind == "stat", do: "stat", else: "trait"))

    ~H"""
    <div id={@id} class="ms-scale ms-slider" data-lean={@lean} data-kind={@kind}>
      <span :if={@name} class="play-label ms-slider-name">{@name}</span>
      <span class="ms-scale-pole" data-strong={to_string(@lean == "low")}>{@low}</span>
      <span class="ms-scale-pole ms-scale-pole-high" data-strong={to_string(@lean == "high")}>
        {@high}
      </span>
      <span :if={is_nil(@value)} class="ms-scale-empty" data-empty="true">—</span>
      <.step :if={@value} dir="down" slider={assigns} />
      <span
        :if={@value}
        id={"#{@id}-track"}
        class="ms-slider-track"
        role="slider"
        tabindex="0"
        phx-hook="Slider"
        data-kind={@kind}
        data-key={@key}
        data-min={@min}
        data-max={@max}
        data-value={@value}
        data-at={@at}
        aria-label={@label}
        aria-valuemin={@min}
        aria-valuemax={@max}
        aria-valuenow={@value}
        aria-valuetext={valuetext(assigns)}
        aria-disabled={to_string(@locked)}
      >
        <span class="ms-slider-thumb" style={"left: #{@at}%"} aria-hidden="true">{@value}</span>
      </span>
      <.step :if={@value} dir="up" slider={assigns} />
    </div>
    """
  end

  attr :dir, :string, required: true
  attr :slider, :map, required: true

  defp step(assigns) do
    s = assigns.slider
    blocked = if assigns.dir == "up", do: s.up, else: s.down

    assigns =
      assign(assigns,
        values: %{"phx-value-#{s.param}" => s.key},
        blocked: blocked,
        text: if(assigns.dir == "up", do: "+", else: "−"),
        name: step_name(assigns.dir, s, blocked)
      )

    ~H"""
    <button
      type="button"
      class={"ms-scale-nudge ms-scale-nudge-#{@dir}"}
      phx-click={@slider.event}
      {@values}
      phx-value-dir={@dir}
      aria-label={@name}
      aria-disabled={to_string(@blocked != nil)}
      disabled={@slider.locked}
    >
      {@text}
    </button>
    """
  end

  defp step_name("up", s, nil), do: "Toward #{s.high}"
  defp step_name("down", s, nil), do: "Toward #{s.low}"
  defp step_name("up", s, :budget), do: "Toward #{s.high}. No points left"
  defp step_name("up", s, _end), do: "Toward #{s.high}. At the end"
  defp step_name("down", s, _end), do: "Toward #{s.low}. At the end"

  defp at(%{value: nil}), do: nil
  defp at(%{value: v, min: lo, max: hi}), do: Float.round((v - lo) / (hi - lo) * 100, 1)

  defp valuetext(%{value: value, words: words, low: low, high: high}),
    do: "#{value}, #{words || "between #{low} and #{high}"}"
end
