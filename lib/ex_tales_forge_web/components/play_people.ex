defmodule TalesForgeWeb.PlayPeople do
  @moduledoc """
  The people of the Visuals panel ("Present"): one card each with an avatar,
  name, role and wounds. Off, the avatar is what it always was. With the
  Living Manuscript skin on, a person without a portrait gets an initials
  seal, and a portrait is shown only when its URL is from our own content
  (an absolute https URL or a /-relative path); anything else gets the seal.
  """
  use TalesForgeWeb, :html

  attr :people, :list, required: true
  attr :ui_manuscript, :boolean, default: false

  @doc "The grid of people present (`TalesForge.Game.PlayPanel.present_npcs/2`)."
  def present_people(assigns) do
    ~H"""
    <ul class="grid grid-cols-2 gap-2">
      <li
        :for={npc <- @people}
        class="flex items-center gap-2 rounded-lg border border-[var(--paper-rule)] bg-[var(--paper-panel)] p-2"
      >
        <.npc_avatar npc={npc} ui_manuscript={@ui_manuscript} />
        <div class="min-w-0">
          <p class="truncate text-sm font-medium text-[var(--paper-ink)]">{npc.name}</p>
          <p class="truncate text-xs text-[var(--paper-muted)]">
            {npc_role_label(npc)}
          </p>
          <p
            :if={npc.wounds_label}
            class="truncate text-xs text-[var(--paper-accent)]"
            data-npc-wounds={npc.id}
          >
            {npc.wounds_label}
          </p>
        </div>
      </li>
    </ul>
    """
  end

  attr :npc, :map, required: true
  attr :ui_manuscript, :boolean, default: false

  defp npc_avatar(assigns) do
    assigns = assign(assigns, :src, portrait_src(assigns.npc.portrait_url, assigns.ui_manuscript))

    ~H"""
    <div
      class="flex h-10 w-10 shrink-0 items-center justify-center overflow-hidden rounded-full border border-[var(--paper-rule)] bg-[var(--paper-margin)]"
      data-ms-avatar={@ui_manuscript}
    >
      <img
        :if={@src}
        src={@src}
        alt={@npc.name}
        width={@ui_manuscript && 40}
        height={@ui_manuscript && 40}
        loading={@ui_manuscript && "lazy"}
        decoding={@ui_manuscript && "async"}
        class="h-full w-full object-cover"
      />
      <span
        :if={!@src}
        class="text-xs font-semibold uppercase text-[var(--paper-muted)]"
        aria-hidden={@ui_manuscript && "true"}
      >
        {npc_initials(@npc.name)}
      </span>
    </div>
    """
  end

  # Off: whatever the cast says, as before. On: only our own content.
  defp portrait_src(url, false), do: url
  defp portrait_src(url, true), do: if(own_content?(url), do: url)

  @own_url ~r{\A(https://[^\s/\\@?#]+([/?#][^\s\\]*)?|/[^\s/\\][^\s\\]*|/)\z}

  defp own_content?(url) when is_binary(url), do: Regex.match?(@own_url, url)
  defp own_content?(_url), do: false

  @doc "Up to two initials of a name; \"?\" without one."
  def npc_initials(name) when is_binary(name) do
    name
    |> String.split()
    |> Enum.take(2)
    |> Enum.map_join("", &String.first/1)
    |> String.upcase()
  end

  def npc_initials(_), do: "?"

  defp npc_role_label(%{concern_priority: priority, role: role})
       when is_integer(priority) and priority >= 8 do
    "#{role} · troubled"
  end

  defp npc_role_label(%{role: role}), do: role
end
