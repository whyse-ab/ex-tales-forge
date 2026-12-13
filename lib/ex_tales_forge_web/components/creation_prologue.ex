defmodule TalesForgeWeb.CreationPrologue do
  @moduledoc """
  The illuminated narrator prologue shown before the first conversation of
  character creation (docs/ui-suggestions/2026-12-03-character-creation).

  Sits inside `Layouts.play/1` (the `.ui-manuscript` room). This module does
  not add a route: the live `/new/:adventure` form stays as it is until a
  later slice wires the conversation. "Turn the page" is `phx-click="turn_page"`
  for that parent. The ink hook finishes the reveal on the first tap, and
  a second tap (or the button) moves on. `prefers-reduced-motion` shows the
  text at once.
  """
  use TalesForgeWeb, :html

  alias TalesForge.World.Adventures.Prologue

  attr :prologue, Prologue, required: true
  attr :id, :string, default: "creation-prologue"

  def page(assigns) do
    paragraphs = ink_paragraphs(assigns.prologue.body)

    assigns =
      assigns
      |> assign(:initial, initial(assigns.prologue.body))
      |> assign(:paragraphs, paragraphs)
      |> assign(:ink_step, ink_step(paragraphs))

    ~H"""
    <div
      id={@id}
      class="ms-prologue"
      phx-hook="PrologueInk"
      data-ms-ink="pending"
      style={"--ms-ink-step: #{@ink_step}s"}
    >
      <header class="ms-prologue-header">
        <p class="play-label ms-prologue-kicker">{@prologue.title}</p>
        <p class="play-label ms-prologue-kicker ms-prologue-kicker-muted">The prologue</p>
      </header>
      <div class="ms-prologue-stage">
        <article class="play-panel ms-prologue-page">
          <h1 class="play-label ms-prologue-title">{@prologue.title}</h1>
          <p :if={@initial != ""} class="ms-prologue-cap" aria-hidden="true">{@initial}</p>
          <p :for={sentences <- @paragraphs} class="ms-prologue-copy">
            <span
              :for={{sentence, i} <- sentences}
              class="ms-prologue-ink"
              style={"--ms-ink-i: #{i}"}
            >
              {sentence}
            </span>
          </p>
          <p class="ms-prologue-fleuron" aria-hidden="true"></p>
          <button type="button" class="ms-prologue-turn play-label" phx-click="turn_page">
            Turn the page
          </button>
        </article>
      </div>
    </div>
    """
  end

  # The boxed initial is decorative; the first paragraph keeps its first letter
  # so a screen reader hears the full sentence.
  defp initial(body) do
    case Regex.run(~r/^["'“]?(\p{L})/u, String.trim(body)) do
      [_, letter] -> String.upcase(letter)
      _ -> ""
    end
  end

  defp ink_paragraphs(body) do
    body
    |> String.trim()
    |> String.split(~r/\n{2,}/, trim: true)
    |> Enum.map_reduce(0, fn para, n ->
      sentences = split_sentences(para)
      {Enum.with_index(sentences, n), n + length(sentences)}
    end)
    |> elem(0)
  end

  defp split_sentences(paragraph) do
    paragraph |> String.split(~r/(?<=\.)\s+/, trim: true) |> Enum.reject(&(&1 == ""))
  end

  defp ink_step(paragraphs) do
    n = paragraphs |> Enum.map(&length/1) |> Enum.sum() |> max(1)
    Float.round(4.0 / n, 3)
  end
end
