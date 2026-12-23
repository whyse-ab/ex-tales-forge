defmodule TalesForgeWeb.PlayPeople do
  @moduledoc """
  The people of the Visuals panel ("Present"): one card each with an avatar,
  name, role and wounds. The mood tag "troubled" shows only when the people
  present differ in it: when all of them are troubled, or none, no one gets
  it (#1016). A stranger gets a "?" seal, the short cue of the appearance with the full
  appearance as the title, and no role line (#1029, #1104). A known
  person without a portrait gets an initials seal, and a portrait is shown
  only when its URL is from our own content (an absolute https URL or a
  /-relative path); anything else gets the seal. A card opens the Character
  view (`TalesForgeWeb.PlayCharacterView`, #1184).
  """
  use TalesForgeWeb, :html

  alias TalesForge.Game

  attr :people, :list, required: true

  @doc "The grid of people present (`TalesForge.Game.present_npcs/3`)."
  def present_people(assigns) do
    ~H"""
    <ul class="grid grid-cols-2 gap-2">
      <li :for={character <- @people}>
        <.character_button
          character={character}
          class="flex w-full items-center gap-2 rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] p-2 text-left"
        >
          <.npc_avatar npc={character} />
          <div class="min-w-0">
            <p class="truncate text-sm font-medium text-[var(--paper-ink)]" title={character[:title]}>
              {character.name}
            </p>
            <p :if={character.role} class="truncate text-xs text-[var(--paper-muted)]">
              {Game.humanize(character.role)}<span :if={
                troubled?(character) and not Enum.all?(@people, &troubled?/1)
              }> · troubled</span>
            </p>
            <p
              :if={character.wounds_label}
              class="truncate text-xs text-[var(--paper-accent)]"
              data-npc-wounds={character.id}
            >
              {character.wounds_label}
            </p>
          </div>
        </.character_button>
      </li>
    </ul>
    """
  end

  attr :character, :map, required: true
  attr :class, :string, default: nil
  slot :inner_block, required: true

  @doc "A button that opens the Character view of `character`."
  @spec character_button(map()) :: Phoenix.LiveView.Rendered.t()
  def character_button(assigns) do
    ~H"""
    <button
      type="button"
      phx-click="open_character"
      phx-value-id={@character.id}
      data-character={@character.id}
      class={@class}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  attr :npc, :map, required: true

  defp npc_avatar(assigns) do
    assigns = assign(assigns, :src, portrait_src(assigns.npc.portrait_url))

    ~H"""
    <div
      class="flex h-10 w-10 shrink-0 items-center justify-center overflow-hidden rounded-full border border-[var(--paper-rule)] bg-[var(--paper-margin)]"
      data-ms-avatar
    >
      <img
        :if={@src}
        src={@src}
        alt={@npc.name}
        width="40"
        height="40"
        loading="lazy"
        decoding="async"
        class="h-full w-full object-cover"
      />
      <span
        :if={!@src}
        class="text-xs font-semibold uppercase text-[var(--paper-muted)]"
        aria-hidden="true"
      >
        {seal(@npc)}
      </span>
    </div>
    """
  end

  # Only our own content: an absolute https URL or a /-relative path.
  @doc "The portrait URL when it is our own content, else nil."
  @spec portrait_src(term()) :: String.t() | nil
  def portrait_src(url), do: if(own_content?(url), do: url)

  @own_url ~r{\A(https://[^\s/\\@?#]+([/?#][^\s\\]*)?|/[^\s/\\][^\s\\]*|/)\z}

  defp own_content?(url) when is_binary(url), do: Regex.match?(@own_url, url)
  defp own_content?(_url), do: false

  # A stranger gets "?": initials of the appearance tell nothing (#1029).
  defp seal(%{known?: false}), do: "?"
  defp seal(npc), do: npc_initials(npc.name)

  @doc "Up to two initials of a name; \"?\" without one."
  def npc_initials(name) when is_binary(name) do
    name
    |> String.split()
    |> Enum.take(2)
    |> Enum.map_join("", &String.first/1)
    |> String.upcase()
  end

  def npc_initials(_), do: "?"

  defp troubled?(%{concern_priority: priority}) when is_integer(priority) and priority >= 8,
    do: true

  defp troubled?(_npc), do: false
end
