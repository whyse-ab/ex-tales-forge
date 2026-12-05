defmodule TalesForgeWeb.CreationPickers do
  @moduledoc """
  The pickers of the creation page (`TalesForgeWeb.CreationPage`), from
  Slick's creation mock: sex and people are words in a manuscript line, with
  middots between them and the chosen word in the accent colour, underlined;
  the people keeps the chosen entry's blurb under the line. Calling and past
  are a ruled list of rows with an ink tick and the blurb under the chosen
  row only; once one is chosen the list folds to that row, with an italic
  "change" that opens it again (`edit_part`).

  Each group is a `radiogroup` of `radio` buttons with a roving tabindex: the
  `RadioGroup` hook (`assets/js/radio_group.js`) moves focus with the arrow
  keys, and Enter or Space picks. A pick sends `save_part` with the canon id
  (`TalesForgeWeb.CreationLive.Edits`). The folded row and the open list are
  both always in the page (one of them `hidden`), so nothing is inserted
  above a focused control. Every control is at least 44px and disabled
  while `locked`.
  """
  use TalesForgeWeb, :html

  alias TalesForgeWeb.CreationPage.Part

  attr :pick, :map, required: true, doc: "`TalesForgeWeb.CreationPage.Picks.t()`"
  attr :editing, :string, default: nil
  attr :locked, :boolean, default: false
  attr :turn, :integer, default: 0

  def pick(assigns) do
    value = assigns.pick.part && assigns.pick.part.value

    assigns =
      assign(assigns,
        id: "part-#{assigns.pick.key}",
        value: value,
        tab: if(Enum.any?(assigns.pick.entries, &(&1.id == value)), do: value)
      )

    ~H"""
    <section
      id={@id}
      class="ms-part"
      data-fresh={to_string(Part.fresh?(@pick.part, @turn))}
      data-by={@pick.part && @pick.part.set_by}
    >
      <h3 id={"#{@id}-label"} class="ms-lbl ms-part-label">{@pick.label}</h3>
      <div class="ms-part-body">
        <p :if={@pick.help} class="ms-help">{@pick.help}</p>
        <p
          :if={@pick.struck && @pick.struck != @pick.shown}
          id={"#{@id}-struck"}
          class="ms-part-struck"
        >
          <s><span class="sr-only">Was: </span>{@pick.struck}</s>
        </p>
        <.words :if={@pick.kind == :words} {assigns} />
        <.rows :if={@pick.kind == :rows} {assigns} />
        <p :if={Part.gm?(@pick.part)} id={"#{@id}-by"} class="ms-part-by">
          <span aria-hidden="true">✒</span> GM's suggestion
        </p>
      </div>
    </section>
    """
  end

  defp words(assigns) do
    ~H"""
    <div
      id={"#{@id}-group"}
      class="ms-words"
      role="radiogroup"
      aria-labelledby={"#{@id}-label"}
      phx-hook="RadioGroup"
    >
      <button
        :for={{e, i} <- Enum.with_index(@pick.entries)}
        type="button"
        id={"#{@id}-pick-#{e.id}"}
        class="ms-word"
        role="radio"
        aria-checked={to_string(e.id == @value)}
        tabindex={tabindex(e.id, @tab, i)}
        phx-click="save_part"
        phx-value-key={@pick.key}
        phx-value-text={e.id}
        disabled={@locked}
      >
        <span :if={i > 0} class="ms-word-dot" aria-hidden="true">·</span><span class="ms-word-text">{e.label}</span>
      </button>
    </div>
    <p :if={blurb(@pick.entries, @value)} id={"#{@id}-blurb"} class="ms-blurb">
      {blurb(@pick.entries, @value)}
    </p>
    """
  end

  defp rows(assigns) do
    assigns = assign(assigns, :open, assigns.value == nil or assigns.editing == assigns.pick.key)

    ~H"""
    <div id={"#{@id}-rows"} class="ms-rows-wrap" phx-hook="RadioGroup">
      <button
        type="button"
        id={"#{@id}-fold"}
        class="ms-row"
        data-fold
        aria-expanded="false"
        aria-controls={"#{@id}-group"}
        hidden={@open}
        phx-click="edit_part"
        phx-value-key={@pick.key}
        disabled={@locked}
      >
        <span class="ms-row-tick" data-on aria-hidden="true"></span>
        <span class="ms-row-name">{@pick.shown}</span>
        <span class="ms-row-hint">change<span class="sr-only">{String.downcase(@pick.label)}</span></span>
        <span :if={blurb(@pick.entries, @value)} class="ms-row-blurb">
          {blurb(@pick.entries, @value)}
        </span>
      </button>
      <div
        id={"#{@id}-group"}
        class="ms-rows"
        role="radiogroup"
        aria-labelledby={"#{@id}-label"}
        hidden={not @open}
      >
        <button
          :for={{e, i} <- Enum.with_index(@pick.entries)}
          type="button"
          id={"#{@id}-pick-#{e.id}"}
          class="ms-row"
          role="radio"
          aria-checked={to_string(e.id == @value)}
          tabindex={tabindex(e.id, @tab, i)}
          phx-click="save_part"
          phx-value-key={@pick.key}
          phx-value-text={e.id}
          disabled={@locked}
        >
          <span class="ms-row-tick" data-on={e.id == @value} aria-hidden="true"></span>
          <span class="ms-row-name">{e.label}</span>
          <span :if={e.id == @value && e.blurb} class="ms-row-blurb">{e.blurb}</span>
        </button>
      </div>
    </div>
    """
  end

  # Roving tabindex: the chosen entry, or the first when none of them is chosen.
  defp tabindex(id, value, i) do
    if id == value or (value == nil and i == 0), do: "0", else: "-1"
  end

  defp blurb(entries, value), do: Enum.find_value(entries, &(&1.id == value && &1.blurb))
end
