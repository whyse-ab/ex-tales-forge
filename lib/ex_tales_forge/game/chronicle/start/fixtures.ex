defmodule TalesForge.Game.Chronicle.Start.Fixtures do
  @moduledoc """
  Issue #1022 (decision 0064): the fixtures of a place as starting facts, and
  the appearances of its fixtures and containers.

  A fixture that is not one of the containers of the place is a `thing` of
  kind `fixture` at the place, with the id `<place>_<name>`. A fixture or
  container carries the appearance that the `appearances` lines of the place
  give it (`<name>: <appearance>`). With no line it has no appearance, and
  `/look` shows its name.
  """

  alias TalesForge.Game.Chronicle.Appearance

  @doc "The `booked` facts of the place fact `place`, with appearances, and the facts of its fixtures."
  @spec facts(map(), [map()]) :: [map()]
  def facts(place, booked) do
    containers = for %{"fact" => "thing", "kind" => "container", "name" => n} <- booked, do: n
    fixtures = Enum.reject(List.wrap(place["fixtures"]), &(&1 in containers))
    Enum.map(booked ++ Enum.flat_map(fixtures, &fixture(&1, place["id"])), &appear(&1, place))
  end

  defp fixture(name, place) do
    id = "#{place}_#{String.replace(name, " ", "_")}"

    [
      %{"fact" => "thing", "id" => id, "name" => name, "kind" => "fixture"},
      %{"fact" => "at", "thing" => id, "place" => place}
    ]
  end

  defp appear(%{"fact" => "thing", "kind" => kind} = fact, place)
       when kind in ~w(container fixture),
       do: Appearance.put(fact, Appearance.named(place["appearances"], fact["name"]))

  defp appear(fact, _place), do: fact
end
