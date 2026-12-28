defmodule TalesForge.Ops.Conversations.Adventures do
  @moduledoc false

  alias TalesForge.World

  @spec list() :: [%{id: String.t(), title: String.t()}]
  def list do
    World.worlds()
    |> Enum.flat_map(&World.world_adventures(&1.id))
    |> Enum.uniq_by(& &1.id)
    |> Enum.map(&%{id: &1.id, title: &1.title})
    |> Enum.sort_by(& &1.title)
  end

  @spec known?(term()) :: boolean()
  def known?(id), do: Enum.any?(list(), &(&1.id == id))

  @spec characters(String.t()) :: [%{id: String.t(), name: String.t(), data: map()}]
  def characters(id) do
    pack = load(id)

    (pack.npcs ++ [pack.player_character])
    |> Enum.filter(&(is_map(&1) and is_binary(&1["id"])))
    |> Enum.map(fn data ->
      char_id = data["id"]
      %{id: char_id, name: data["name"] || char_id, data: data}
    end)
    |> Enum.uniq_by(& &1.id)
    |> Enum.sort_by(& &1.name)
  end

  @spec start_place(String.t()) :: map()
  def start_place(id) do
    pack = load(id)
    place_id = pack.starting_location_id
    place = Map.get(pack.locations, place_id, %{})

    %{
      "id" => place_id,
      "name" => place["name"] || place_id,
      "blurb" => place["appearance"] || place["blurb"]
    }
  end

  @spec first_concern(map()) :: String.t() | nil
  def first_concern(%{"concerns" => [%{"text" => text} | _]}), do: text
  def first_concern(_data), do: nil

  @spec default_goal(map()) :: String.t()
  def default_goal(character), do: first_concern(character.data) || ""

  @spec scenario(String.t()) :: map()
  def scenario(adventure_id) do
    place = start_place(adventure_id)

    %{
      "id" => "meet_and_talk",
      "place" => place,
      "text" => "The two characters meet in #{place["name"]} and talk."
    }
  end

  defp load(id), do: World.pack(id, World.new_session_features())
end
