defmodule TalesForgeWeb.PlayBookmarks do
  @moduledoc """
  The bookmarks of the Living Manuscript (slice 6): the mark on a GM
  passage and the Bookmarks tab of the sheet. The events are checked on the
  server for ownership (`TalesForgeWeb.PlayLive.BookmarkEvents`).
  """
  use TalesForgeWeb, :html

  attr :entry, :map, required: true

  @doc "The mark of a GM passage. Other entries (player, thought, scene) get nothing."
  def mark_button(assigns) do
    assigns = assign(assigns, :turn_id, passage_id(assigns.entry))

    ~H"""
    <button
      :if={@turn_id}
      type="button"
      data-ms-bookmark
      phx-click="toggle_bookmark"
      phx-value-turn_id={@turn_id}
      aria-pressed={to_string(Map.get(@entry, :marked, false))}
      aria-label="Bookmark this passage"
    >
      {if Map.get(@entry, :marked, false), do: "Bookmarked", else: "Bookmark"}
    </button>
    """
  end

  defp passage_id(%{role: "gm", id: id}),
    do: id |> TalesForge.Characters.passage() |> TalesForge.Characters.passage_id()

  defp passage_id(_entry), do: nil

  attr :bookmarks, :list, required: true
  attr :characters, :list, default: [], doc: "the known characters (#1184)"

  @doc """
  The Bookmarks panel: the known characters, each one opens its Character
  view (#1184), and the marked passages in story order, each one jumps to its place.
  """
  def bookmarks_panel(assigns) do
    ~H"""
    <section
      id="bookmarks-panel"
      phx-hook=".BookmarkJump"
      class="play-panel flex min-h-0 flex-1 flex-col overflow-hidden rounded-lg lg:max-w-md"
    >
      <div class="border-b border-[var(--paper-rule)] px-4 py-2">
        <h2 class="play-label">Bookmarks</h2>
      </div>
      <div class="min-h-0 flex-1 overflow-y-auto p-4">
        <div :if={@characters != []} id="bookmarks-characters" class="mb-4">
          <h3 class="play-label mb-2">Characters you know</h3>
          <ul class="flex flex-wrap gap-2">
            <li :for={character <- @characters}>
              <TalesForgeWeb.PlayPeople.character_button
                character={character}
                class="rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] px-2 py-1 text-sm text-[var(--paper-ink)]"
              >
                {character.name}
              </TalesForgeWeb.PlayPeople.character_button>
            </li>
          </ul>
        </div>
        <p :if={@bookmarks == []} id="bookmarks-empty" class="text-sm text-[var(--paper-muted)]">
          Passages you mark in the story will appear here.
        </p>
        <ul :if={@bookmarks != []} id="bookmarks-list" class="space-y-2">
          <li :for={mark <- @bookmarks}>
            <button
              type="button"
              data-ms-bookmark-jump
              phx-click="jump_bookmark"
              phx-value-turn_id={mark.turn_id}
              class="w-full rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] p-2 text-left"
            >
              <span class="play-label block">Turn {mark.turn_number}</span>
              <span class="block text-[var(--paper-ink)]">{mark.excerpt}</span>
            </button>
          </li>
        </ul>
      </div>
    </section>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".BookmarkJump">
      // The server puts the marked entry in the story stream, then sends
      // ms:jump. Close the phone sheet so the story shows, then scroll there.
      export default {
        mounted() {
          this.handleEvent("ms:jump", ({ id }) => {
            // Clear StoryScroll.follow first (ms:hold-follow on #story-scroll).
            // Closing the sheet resizes the story box; a still-true follow
            // would snap it back to the end (story_scroll.js onResize).
            const story = document.getElementById("story-scroll")
            if (story) story.dispatchEvent(new CustomEvent("ms:hold-follow"))
            const sheet = document.getElementById("play-sheet")
            if (sheet) sheet.dispatchEvent(new CustomEvent("ms:close-sheet"))
            requestAnimationFrame(() => {
              const entry = document.getElementById(id)
              if (!entry) return
              entry.scrollIntoView({ block: "start" })
              entry.setAttribute("data-ms-jumped", "")
              setTimeout(() => entry.removeAttribute("data-ms-jumped"), 2000)
            })
          })
        }
      }
    </script>
    """
  end
end
