defmodule TalesForge.Game.Chronicle.Start.Rooms do
  @moduledoc """
  Issue #997 (decision 0056): the containers that the places of the world
  author in `priv/adventures/<id>/world/`, as starting facts. No place id is
  in this code.
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Chronicle.Start.Containers

  @doc """
  The facts of the containers that the places author: the `"containers"` key
  of a place in `priv/adventures/<id>/world/<place>.md` (decision 0056).
  One entry is `[hidden ][closed |locked ]<name>[: <item>, <item>]`, for
  example `closed chest: torch`. `locked` books `closed` and `locked` (#980).
  `hidden` books `hidden`: the container is out of sight until it is revealed
  (#1009). The container id is the name with `_` for each space. Each item
  is an item catalogue id, one of each. A container and an item carry their
  appearance when the place's `"appearances"` or the catalogue has one (#1022).
  """
  @spec facts([map()]) :: [map()]
  def facts(places) do
    catalogue = Map.new(Characters.item_catalogue(), &{&1["id"], &1})

    for %{"fact" => "place", "id" => place} = fact <- places,
        entry <- Map.get(fact, "containers", []),
        authored <- authored(entry, {place, fact["appearances"] || %{}}, catalogue),
        do: authored
  end

  defp authored(entry, {place, appearances}, catalogue) do
    [what | items] = String.split(entry, ~r/\s*[:,]\s*/, trim: true)
    {states, name} = states(String.trim(what))
    id = String.replace(name, " ", "_")
    [thing, at] = Containers.container(id, name, place)

    [Containers.put_appearance(thing, appearances[name]), at] ++
      Enum.map(states, &%{"fact" => &1, "thing" => id}) ++
      Enum.flat_map(items, &item(Map.fetch!(catalogue, &1), id))
  end

  defp states("hidden " <> what) do
    {states, name} = states(what)
    {["hidden" | states], name}
  end

  defp states("closed " <> name), do: {["closed"], name}
  defp states("locked " <> name), do: {["closed", "locked"], name}
  defp states(name), do: {[], name}

  defp item(item, container) do
    [
      Containers.put_appearance(
        %{
          "fact" => "thing",
          "id" => item["id"],
          "name" => item["name"],
          "kind" => "item",
          "copper_value" => item["copper_value"]
        },
        item["appearance"]
      ),
      %{"fact" => "at", "thing" => item["id"], "place" => container, "quantity" => 1}
    ]
  end
end
