defmodule TalesForgeWeb.PlayCharacterView do
  @moduledoc """
  The Character view of the right page (#1184, decision 0106): a large
  portrait, or a sketch silhouette for a stranger, the name and role (or the
  appearance of a stranger), and "What you know": the memories of the player
  character about the character. It shows nothing from the psyche or GM
  notes.
  """
  use TalesForgeWeb, :html

  alias TalesForge.Game
  alias TalesForgeWeb.PlayPeople

  attr :character, :map, required: true
  attr :memories, :list, required: true

  @doc "The Character view of `character` with `memories` (the player character's), and \"← Back to scene\"."
  @spec character_view(map()) :: Phoenix.LiveView.Rendered.t()
  def character_view(assigns) do
    character = assigns.character

    assigns =
      assign(assigns,
        src: if(character.known?, do: PlayPeople.portrait_src(character.portrait_url)),
        seal: if(character.known?, do: PlayPeople.npc_initials(character.name), else: "?"),
        heading:
          if(character.known?, do: character.name, else: character[:title] || character.name),
        known: about(assigns.memories, character)
      )

    ~H"""
    <section
      id="character-view"
      class="play-panel flex min-h-0 flex-1 flex-col overflow-hidden rounded-lg lg:max-w-md"
    >
      <div class="border-b border-[var(--paper-rule)] px-4 py-2">
        <button id="back-to-scene" type="button" phx-click="back_to_scene" class="play-label">
          ← Back to scene
        </button>
      </div>
      <div class="min-h-0 flex-1 space-y-4 overflow-y-auto p-4">
        <img
          :if={@src}
          src={@src}
          alt={@character.name}
          class="mx-auto aspect-square w-40 rounded-lg border border-[var(--paper-rule)] object-cover"
        />
        <div
          :if={!@src}
          id="character-silhouette"
          class="mx-auto flex aspect-square w-40 items-center justify-center rounded-lg border border-dashed border-[var(--paper-rule)] bg-[var(--paper-margin)] text-4xl text-[var(--paper-muted)]"
          aria-hidden="true"
        >
          {@seal}
        </div>
        <div class="text-center">
          <h2 id="character-name" class="font-serif text-lg text-[var(--paper-ink)]">{@heading}</h2>
          <p :if={@character.role} id="character-role" class="text-sm text-[var(--paper-muted)]">
            {Game.humanize(@character.role)}
          </p>
        </div>
        <div id="character-known">
          <h3 class="play-label mb-2">What you know</h3>
          <dl :if={@known != []} class="space-y-2 text-sm">
            <div :for={memory <- @known}>
              <dt class="font-semibold">{memory["title"]}</dt>
              <dd class="text-[var(--paper-muted)]">{memory["text"]}</dd>
            </div>
          </dl>
          <p :if={@known == []} class="text-sm text-[var(--paper-muted)]">
            You know them by sight. Talk to them to learn more.
          </p>
        </div>
      </div>
    </section>
    """
  end

  @doc """
  The memories of the player character about `character`: the memories with a
  title that names a known character by the full name, as whole words.
  Only the full name matches, so "Old Rook" does not match "Old mine
  tunnel". A blank name gets none. The text is not read, because a memory about one character can name another
  character in passing (#1190). A stranger gets none, so no memory shows a
  name that the player has not learned.

      iex> memories = [%{"title" => "Old Rook", "text" => "A teamster."}, %{"title" => "Pay", "text" => "Coin later."}]
      iex> TalesForgeWeb.PlayCharacterView.about(memories, %{name: "Old Rook", known?: true})
      [%{"title" => "Old Rook", "text" => "A teamster."}]
      iex> TalesForgeWeb.PlayCharacterView.about(memories, %{name: "Old Rook", known?: false})
      []
  """
  @spec about([map()], map()) :: [map()]
  def about(memories, %{known?: true, name: name}) when is_binary(name) do
    case String.trim(name) do
      "" ->
        []

      trimmed ->
        pattern = ~r/\b#{Regex.escape(trimmed)}\b/u
        Enum.filter(memories, &Regex.match?(pattern, &1["title"] || ""))
    end
  end

  def about(_memories, _character), do: []
end
