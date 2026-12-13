defmodule TalesForgeWeb.CreationPage do
  @moduledoc """
  The creation page of direction A, "the page that writes itself"
  (docs/ui-suggestions/2026-12-03-character-creation-v2), in the skin of
  Slick's creation mock: one parchment page with nine parts in a fixed order,
  Name, Sex, People, Calling, Past, The sheet, Bearing (or How <name> carries
  himself / herself), Look and Story (`TalesForge.Characters.Creation.Parts`),
  then the checklist (`TalesForgeWeb.CreationChecklist`).

  Each part says whose it is: "✒ your words" (with the player's words when
  they differ from what is shown) or "❧ GM's suggestion". A part that the
  last turn wrote has a gold wash (`data-fresh`). The text parts can be
  changed in place (`TalesForgeWeb.CreationPage.Part`); sex, people, calling
  and past are pickers of canon words and rows (`TalesForgeWeb.CreationPickers`).
  A value the player just changed or cleared stays struck through until the
  GM's next line (`TalesForgeWeb.CreationLive.Struck`). Until a people, a
  calling and a past are set the sheet is one line; then it has the stats and
  the scales (`TalesForgeWeb.CreationSheetStats`, `TalesForgeWeb.CreationSheet`),
  with the player's tweaks. Small capitals are only for labels (`.ms-lbl`);
  everything else is EB Garamond in sentence case. Every control is at least
  44px, and all of them are disabled while `locked` (the tale is beginning);
  they stay live while the GM thinks.
  """
  use TalesForgeWeb, :html

  alias TalesForge.Characters.Creation.{Parts, Sex}
  alias TalesForgeWeb.CreationPage.{Part, Picks}

  alias TalesForgeWeb.{
    CreationChecklist,
    CreationPickers,
    CreationSheet,
    CreationSheetStats
  }

  attr :parts, :map, required: true
  attr :struck, :map, default: %{}, doc: "part key to the value struck through"
  attr :canon, :map, required: true, doc: "the adventure's `TalesForge.World.Adventures.Canon`"
  attr :talk, :map, required: true, doc: "the `TalesForge.Characters.Creation.Conversation`"
  attr :editing, :string, default: nil, doc: "the part being edited in place, or nil"

  attr :edit_text, :string,
    default: nil,
    doc: "the player's words for that part when they could not be saved, or nil"

  attr :locked, :boolean, default: false, doc: "the tale is beginning"
  attr :sheet, :map, default: nil
  attr :budget, :map, default: nil, doc: "`TalesForge.Characters.Creation.Derive.budget/2`"
  attr :parked, :list, default: [], doc: "the parked tweak steps (`Adjustments.parked()`)"
  attr :range, :any, default: {3, 18}
  attr :fill, :map, default: nil, doc: "the fill in flight, or nil"
  attr :fill_note, :any, default: nil, doc: "what the last fill did"

  def page(assigns) do
    assigns =
      assign(assigns,
        name: Parts.value(assigns.parts, "name"),
        picks: Picks.list(assigns),
        first_line: first_line(assigns.talk.turns),
        turn: assigns.talk.player_turns,
        numbers: assigns.sheet != nil and Parts.core?(assigns.parts)
      )

    ~H"""
    <article id="creation-parts" class="play-panel ms-parts" aria-label="Your character">
      <header class="ms-parts-head">
        <span class="ms-parts-seal" aria-hidden="true">{initials(@name)}</span>
        <div class="min-w-0">
          <h2 id="part-title" class="ms-parts-title" data-unnamed={to_string(is_nil(@name))}>
            {@name || "Not yet named"}
          </h2>
          <p :if={@first_line} id="part-first-line" class="ms-parts-quote">
            <q>{@first_line}</q>
          </p>
          <p :if={!@first_line} class="ms-parts-quote">A page that writes itself as you talk.</p>
        </div>
      </header>

      <Part.part
        id="part-name"
        key="name"
        label="Name"
        part={@parts["name"]}
        shown={@name}
        struck={@struck["name"]}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      >
        <:edit>
          <input
            type="text"
            name="text"
            maxlength="40"
            value={@edit_text || @name}
            aria-label="Name"
            enterkeyhint="done"
            data-edit-field
          />
        </:edit>
      </Part.part>

      <CreationPickers.pick
        :for={pick <- @picks}
        pick={pick}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      />

      <section id="part-sheet" class="ms-part" aria-labelledby="part-sheet-label">
        <h3 id="part-sheet-label" class="ms-lbl ms-part-label">The sheet</h3>
        <div class="ms-part-body">
          <p :if={!@numbers} id="part-sheet-empty" class="ms-help">
            The numbers appear once a people, a calling and a past are set.
          </p>
          <CreationSheetStats.points :if={@numbers} sheet={@sheet} budget={@budget} />
          <CreationSheetStats.stats
            :if={@numbers}
            sheet={@sheet}
            thinking={@locked}
            budget={@budget}
            parked={@parked}
            range={@range}
          />
        </div>
      </section>

      <Part.part
        id="part-carry"
        key="carry"
        label={Sex.Heading.text(Parts.value(@parts, "sex"), @name)}
        part={@parts["carry"]}
        shown={Parts.value(@parts, "carry")}
        struck={@struck["carry"]}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      >
        <:edit>
          <textarea
            name="text"
            maxlength="300"
            rows="3"
            enterkeyhint="done"
            data-edit-field
            aria-label={Sex.Heading.text(Parts.value(@parts, "sex"), @name)}
          >{@edit_text || Parts.value(@parts, "carry")}</textarea>
        </:edit>
        <:extra>
          <CreationSheet.carriage
            :if={@numbers}
            sheet={@sheet}
            thinking={@locked}
            heading={Sex.Heading.text(Parts.value(@parts, "sex"), @name)}
          />
        </:extra>
      </Part.part>

      <Part.part
        id="part-look"
        key="look"
        label="Look"
        part={@parts["look"]}
        shown={Parts.value(@parts, "look")}
        struck={@struck["look"]}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      >
        <:edit>
          <textarea
            name="text"
            maxlength="300"
            rows="3"
            aria-label="Look"
            enterkeyhint="done"
            data-edit-field
          >{@edit_text || Parts.value(@parts, "look")}</textarea>
        </:edit>
      </Part.part>

      <Part.part
        id="part-story"
        key="paragraph"
        label="Story"
        part={@parts["paragraph"]}
        shown={Parts.value(@parts, "paragraph")}
        struck={@struck["paragraph"]}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      >
        <:edit>
          <textarea
            name="text"
            maxlength="1200"
            rows="5"
            aria-label="Story"
            enterkeyhint="done"
            data-edit-field
          >{@edit_text || Parts.value(@parts, "paragraph")}</textarea>
        </:edit>
      </Part.part>

      <CreationChecklist.checklist parts={@parts} fill={@fill} fill_note={@fill_note} />
    </article>
    """
  end

  defp first_line(turns), do: Enum.find_value(turns, fn {who, text} -> who == :player && text end)

  @doc "The seal: the first letters of up to two words of `name`, or a question mark."
  @spec initials(String.t() | nil) :: String.t()
  def initials(nil), do: "?"

  def initials(name) do
    name
    |> String.split(~r/[^\p{L}]+/u, trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.upcase(String.first(&1)))
    |> case do
      "" -> "?"
      letters -> letters
    end
  end
end
