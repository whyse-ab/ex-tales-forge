defmodule TalesForgeWeb.CreationPrologue do
  @moduledoc """
  The illuminated narrator prologue shown before the first conversation of
  character creation (docs/ui-suggestions/2026-12-03-character-creation).

  Sits inside `Layouts.play/1` (the `.ui-manuscript` room). Each paragraph of
  the body is one beat. The page shows one beat at a time, with a "1 / N"
  mark. The `PrologueInk` hook steps through the beats in the browser. A first
  tap finishes the ink of the current beat. The next tap, or the "Next"
  button, shows the next beat. On the last beat the button reads "Turn the
  page" and sends `phx-click="turn_page"` to the parent. "Skip" sends
  `turn_page` at once. `prefers-reduced-motion` shows each beat at once.

  The page has `phx-update="ignore"`: the beat belongs to the browser, so a
  LiveView patch does not move it back to beat 1. The hook keeps the beat in
  `sessionStorage`, so a reconnect opens on the same beat (#1168). The
  inner block (for example "Continue where you left off") sits in the header.

  When `prologue.plates` is non-empty, a fixed top 16:9 chapter plate slot
  renders inside the page and holds each plate across subsequent beats until
  the next anchor beat arrives (decision 0094).

  The ink keeps a steady reading pace: about 190 words a minute, from
  0.9 to 2.5 seconds for each sentence. Inline `**bold**` and `*italic*`
  become `<strong>` and `<em>`. All other text is HTML-escaped.
  """
  use TalesForgeWeb, :html

  alias TalesForge.World.Adventures.Prologue
  alias TalesForgeWeb.CreationPrologue.Plates
  alias TalesForgeWeb.CreationPrologue.Text

  attr :prologue, Prologue, required: true
  attr :id, :string, default: "creation-prologue"
  slot :inner_block

  def page(assigns) do
    beats = Text.beats(assigns.prologue.body)
    plates = assigns.prologue.plates

    assigns =
      assign(assigns,
        initial: Text.initial(assigns.prologue.body),
        beats: beats,
        plates: plates,
        initial_plate_beat: Plates.initial_beat(plates),
        count: length(beats),
        fade: Text.fade()
      )

    ~H"""
    <div
      id={@id}
      class="ms-prologue"
      phx-hook="PrologueInk"
      phx-update="ignore"
      data-ms-ink="pending"
      data-ms-beats={@count}
      style={"--ms-ink-fade: #{@fade}s"}
    >
      <header class="ms-prologue-header">
        <p class="play-label ms-prologue-kicker">{@prologue.title}</p>
        <p class="play-label ms-prologue-kicker ms-prologue-kicker-muted">The prologue</p>
        {render_slot(@inner_block)}
      </header>
      <div class="ms-prologue-stage">
        <article class="play-panel ms-prologue-page">
          <div :if={@plates != []} class="ms-prologue-plate" aria-hidden="true">
            <img
              :for={plate <- @plates}
              src={plate.url}
              alt=""
              class="ms-prologue-plate-img"
              data-ms-plate-beat={plate.beat}
              data-ms-plate-active={if plate.beat == @initial_plate_beat, do: "true", else: "false"}
              decoding="async"
            />
          </div>
          <h1 class="play-label ms-prologue-title">{@prologue.title}</h1>
          <section
            :for={{sentences, b} <- Enum.with_index(@beats)}
            class="ms-prologue-beat"
            data-ms-beat={b}
            hidden={b > 0}
          >
            <p :if={b == 0 and @initial != ""} class="ms-prologue-cap" aria-hidden="true">
              {@initial}
            </p>
            <p class="ms-prologue-copy">
              <span
                :for={{sentence, delay} <- sentences}
                class="ms-prologue-ink"
                style={"--ms-ink-delay: #{delay}s"}
              >
                {sentence}
              </span>
            </p>
          </section>
          <p class="ms-prologue-fleuron" aria-hidden="true"></p>
          <p :if={@count > 1} class="play-label ms-prologue-count" aria-live="polite">
            <span class="ms-prologue-count-now">1</span> / {@count}
          </p>
          <button
            type="button"
            class="ms-prologue-turn play-label"
            phx-click="turn_page"
            data-ms-last-label="Turn the page"
          >
            {if @count > 1, do: "Next", else: "Turn the page"}
          </button>
          <button
            type="button"
            class="ms-prologue-skip play-label"
            phx-click="turn_page"
          >
            Skip
          </button>
        </article>
      </div>
    </div>
    """
  end
end
