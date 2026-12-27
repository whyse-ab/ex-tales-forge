defmodule TalesForge.AI.Prompt.PlainPlaces do
  @moduledoc "The plain name of a target place in the GM prompt (#1312)."

  @spec plain_places(term(), map()) :: term()
  def plain_places(value, data) when is_map(value) and not is_struct(value) do
    Map.new(value, fn
      {"target", target} when is_binary(target) -> {"target", plain_place(target, data)}
      {key, nested} -> {key, plain_places(nested, data)}
    end)
  end

  @spec plain_places(term(), map()) :: term()
  def plain_places(value, data) when is_list(value),
    do: Enum.map(value, &plain_places(&1, data))

  @spec plain_places(term(), map()) :: term()
  def plain_places(value, _data), do: value

  defp plain_place(target, data) do
    case get_in(data, ["places", target, "name"]) do
      name when is_binary(name) -> name
      _none -> target
    end
  end
end
