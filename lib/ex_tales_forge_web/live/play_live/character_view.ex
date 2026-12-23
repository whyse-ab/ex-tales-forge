defmodule TalesForgeWeb.PlayLive.CharacterView do
  @moduledoc """
  The Character view state of the play page (#1184, decision 0106): the
  `:dossier` assign holds the slug of the open character, or nil for the
  scene. The known characters for the Bookmarks tab are the characters that
  the player character knows by name and met: here now, or named in a memory.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_event: 3]

  alias TalesForge.Game
  alias TalesForgeWeb.PlayCharacterView

  @doc "The socket after the event `event`: open the Character view (and the Scene tab), or go back to the scene."
  @spec event(Phoenix.LiveView.Socket.t(), String.t(), map()) :: Phoenix.LiveView.Socket.t()
  def event(socket, "open_character", %{"id" => id}),
    do: socket |> assign(:dossier, id) |> push_event("ms:open-tab", %{tab: "scene"})

  def event(socket, "back_to_scene", _params), do: assign(socket, :dossier, nil)

  @doc "The render assigns with `:known_characters` and `:dossier_character` (the open character, or nil)."
  @spec put(map(), map()) :: map()
  def put(assigns, world) do
    known = known(world, assigns)
    character = Enum.find(assigns.present_npcs ++ known, &(&1.id == assigns[:dossier]))
    assigns |> assign(:known_characters, known) |> assign(:dossier_character, character)
  end

  defp known(world, %{cast: cast, strangers: strangers} = assigns) do
    slugs = cast |> Map.keys() |> Enum.reject(&Map.has_key?(strangers, &1)) |> Enum.sort()
    here = MapSet.new(assigns.present_npcs, & &1.id)

    world
    |> Map.put("present_npcs", slugs)
    |> Game.present_npcs(cast, strangers)
    |> Enum.filter(fn character ->
      character.id in slugs and
        (MapSet.member?(here, character.id) or
           PlayCharacterView.about(assigns.memories, character) != [])
    end)
  end
end
