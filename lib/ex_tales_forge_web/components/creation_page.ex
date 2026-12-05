defmodule TalesForgeWeb.CreationPage do
  @moduledoc """
  The creation page of direction A, "the page that writes itself"
  (docs/ui-suggestions/2026-12-03-character-creation-v2): one parchment page
  with nine parts in a fixed order, Name, Sex, People, Calling, Past, The
  sheet, Bearing (or How <name> carries himself / herself), Look and Story
  (`TalesForge.CharacterCreation.Parts`).

  Each part says whose it is: "✒ your words" (with the player's words when
  they differ from what is shown) or "❧ GM's suggestion". A part that the
  last turn wrote has a gold wash (`data-fresh`). Every part can be changed in
  place (`phx-click="edit_part"`, then a form that sends `save_part`, which
  the parent writes with `TalesForge.CharacterCreation.Edit`). The sex has
  two chips, Male and Female, until the player sets it (the Begin button waits
  for it, `TalesForge.CharacterCreation.Sex`), and the people, calling and past have canon chips until the
  player sets them: every entry but the one shown and those the player
  declined (`TalesForgeWeb.CreationPage.Picks`). A blank save
  clears a part. A value the player just changed or cleared stays struck
  through until the GM's next line (`TalesForgeWeb.CreationLive.Struck`). The sheet and the scales are `TalesForgeWeb.CreationSheetStats`
  and `TalesForgeWeb.CreationSheet`, with the player's tweaks. Every control
  is at least 44px, and all of them are disabled while `locked` (the tale is
  beginning); they stay live while the GM thinks.
  """
  use TalesForgeWeb, :html

  alias TalesForge.CharacterCreation.{Parts, Sex}
  alias TalesForgeWeb.CreationPage.Picks
  alias TalesForgeWeb.{CreationSheet, CreationSheetStats}

  attr :parts, :map, required: true
  attr :declined, :map, default: %{}, doc: "`TalesForge.CharacterCreation.Declined`"
  attr :struck, :map, default: %{}, doc: "part key to the value struck through"
  attr :canon, :map, required: true, doc: "the adventure's `TalesForge.Game.WorldCanon`"
  attr :talk, :map, required: true, doc: "the `TalesForge.CharacterCreation.Conversation`"
  attr :editing, :string, default: nil, doc: "the part being edited in place, or nil"

  attr :edit_text, :string,
    default: nil,
    doc: "the player's words for that part when they could not be saved, or nil"

  attr :locked, :boolean, default: false, doc: "the tale is beginning"
  attr :sheet, :map, default: nil
  attr :budget, :map, default: nil, doc: "`TalesForge.CharacterCreation.Derive.budget/2`"
  attr :parked, :list, default: [], doc: "the parked tweak steps (`Adjustments.parked()`)"
  attr :range, :any, default: {3, 18}

  def page(assigns) do
    assigns =
      assign(assigns,
        name: Parts.value(assigns.parts, "name"),
        picks: Picks.list(assigns),
        sex: Sex.label(Parts.value(assigns.parts, "sex")),
        first_line: first_line(assigns.talk.turns),
        turn: assigns.talk.player_turns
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
            In your words: <q>{@first_line}</q>
          </p>
        </div>
      </header>

      <.part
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
          <input type="text" name="text" maxlength="40" value={@edit_text || @name} aria-label="Name" />
        </:edit>
      </.part>

      <.part
        id="part-sex"
        key="sex"
        label="Sex"
        part={@parts["sex"]}
        shown={@sex}
        struck={@struck["sex"] && Sex.label(@struck["sex"])}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      >
        <:chips :if={by(@parts["sex"]) != :player}>
          <button
            :for={sex <- Sex.all()}
            type="button"
            class="ms-chip"
            phx-click="save_part"
            phx-value-key="sex"
            phx-value-text={sex}
            disabled={@locked}
          >
            {Sex.label(sex)}
          </button>
        </:chips>
        <:edit>
          <select name="text" aria-label="Sex">
            <option value="">Not set</option>
            <option :for={sex <- Sex.all()} value={sex} selected={@sex == Sex.label(sex)}>
              {Sex.label(sex)}
            </option>
          </select>
        </:edit>
      </.part>

      <.part
        :for={{key, label, part, shown, entries, chips, struck} <- @picks}
        id={"part-#{key}"}
        key={key}
        label={label}
        part={part}
        shown={shown}
        struck={struck}
        editing={@editing}
        locked={@locked}
        turn={@turn}
      >
        <:chips :if={chips != []}>
          <button
            :for={e <- chips}
            type="button"
            id={"part-#{key}-chip-#{e.id}"}
            class="ms-chip"
            phx-click="save_part"
            phx-value-key={key}
            phx-value-text={e.id}
            disabled={@locked}
          >
            {e.label}
          </button>
        </:chips>
        <:edit>
          <select name="text" aria-label={label}>
            <option value="" selected={is_nil(@edit_text || (part && part.value))}>Not set</option>
            <option
              :for={e <- entries}
              value={e.id}
              selected={(@edit_text || (part && part.value)) == e.id}
            >
              {e.label}
            </option>
          </select>
        </:edit>
      </.part>

      <section id="part-sheet" class="ms-part" aria-label="The sheet">
        <div class="ms-sheet-head">
          <p class="play-label ms-part-label">The sheet</p>
          <CreationSheetStats.points sheet={@sheet} budget={@budget} />
        </div>
        <div class="ms-part-body">
          <CreationSheetStats.stats
            sheet={@sheet}
            thinking={@locked}
            budget={@budget}
            parked={@parked}
            range={@range}
          />
        </div>
      </section>

      <.part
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
            aria-label={Sex.Heading.text(Parts.value(@parts, "sex"), @name)}
          >{@edit_text || Parts.value(@parts, "carry")}</textarea>
        </:edit>
        <:extra>
          <CreationSheet.carriage
            sheet={@sheet}
            thinking={@locked}
            heading={Sex.Heading.text(Parts.value(@parts, "sex"), @name)}
          />
        </:extra>
      </.part>

      <.part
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
          <textarea name="text" maxlength="300" rows="3" aria-label="Look">{@edit_text || Parts.value(@parts, "look")}</textarea>
        </:edit>
      </.part>

      <.part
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
          <textarea name="text" maxlength="1200" rows="5" aria-label="Story">{@edit_text || Parts.value(@parts, "paragraph")}</textarea>
        </:edit>
      </.part>
    </article>
    """
  end

  attr :id, :string, required: true
  attr :key, :string, required: true
  attr :label, :string, required: true
  attr :part, :any, default: nil
  attr :shown, :string, default: nil
  attr :struck, :string, default: nil, doc: "the value before the player's change, struck through"
  attr :editing, :string, default: nil
  attr :locked, :boolean, default: false
  attr :turn, :integer, default: 0
  slot :edit, required: true
  slot :chips
  slot :extra

  defp part(assigns) do
    ~H"""
    <section id={@id} class="ms-part" data-fresh={to_string(fresh?(@part, @turn))} data-by={by(@part)}>
      <p class="play-label ms-part-label">{@label}</p>
      <div class="ms-part-body">
        <p :if={@struck && @struck != @shown} id={"#{@id}-struck"} class="ms-part-struck">
          <s><span class="sr-only">Was: </span>{@struck}</s>
        </p>
        <p id={"#{@id}-value"} class="ms-part-value" data-empty={to_string(is_nil(@shown))}>
          {@shown || "Not yet set"}
        </p>
        <p :if={@part} id={"#{@id}-by"} class="ms-part-by">{provenance(@part, @shown)}</p>
        <div :if={@chips != []} class="ms-chips">{render_slot(@chips)}</div>
        <.form
          :if={@editing == @key}
          for={%{}}
          id={"#{@id}-form"}
          class="ms-part-form"
          phx-submit="save_part"
        >
          <input type="hidden" name="key" value={@key} />
          {render_slot(@edit)}
          <div class="ms-part-actions">
            <button type="submit" class="ms-part-button" disabled={@locked}>Save</button>
            <button type="button" class="ms-part-button" phx-click="cancel_edit">Cancel</button>
          </div>
        </.form>
        <button
          :if={@editing != @key}
          type="button"
          id={"#{@id}-change"}
          class="ms-part-button"
          phx-click="edit_part"
          phx-value-key={@key}
          disabled={@locked}
        >
          Change
        </button>
        {render_slot(@extra)}
      </div>
    </section>
    """
  end

  defp first_line(turns), do: Enum.find_value(turns, fn {who, text} -> who == :player && text end)

  defp by(nil), do: nil
  defp by(%{set_by: by}), do: by

  defp fresh?(nil, _turn), do: false
  defp fresh?(%{turn: turn}, now), do: now > 0 and turn == now

  defp provenance(%{set_by: :gm}, _shown), do: "❧ GM's suggestion"
  defp provenance(%{set_by: :tweak}, _shown), do: "✒ your change"

  defp provenance(%{words: words}, shown) when is_binary(words) and is_binary(shown) do
    if String.downcase(words) == String.downcase(shown),
      do: "✒ your words",
      else: "✒ your words · “#{words}”"
  end

  defp provenance(_part, _shown), do: "✒ your words"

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
