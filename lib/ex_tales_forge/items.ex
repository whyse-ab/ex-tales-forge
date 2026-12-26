defmodule TalesForge.Items do
  @moduledoc """
  The item catalogue (`priv/characters/items.json`) and item id checks (#854).
  """

  @spec catalogue() :: [map()]
  def catalogue do
    Path.join(:code.priv_dir(:ex_tales_forge), "characters/items.json")
    |> File.read!()
    |> Jason.decode!()
    |> Map.fetch!("items")
  end

  @spec by_id() :: %{String.t() => map()}
  def by_id, do: Map.new(catalogue(), &{&1["id"], &1})

  @spec fetch!(%{String.t() => map()}, term(), term()) :: map()
  def fetch!(catalogue, id, who) do
    case Map.fetch(catalogue, id) do
      {:ok, entry} ->
        entry

      :error ->
        raise ArgumentError, "unknown item #{inspect(id)} for character #{inspect(who)}"
    end
  end

  @spec validate_character!(map(), term()) :: :ok
  def validate_character!(character, source) when is_map(character) do
    known = by_id()
    who = character["id"] || source

    for field <- ~w(inventory stock),
        item <- List.wrap(character[field]),
        id = is_map(item) && item["id"],
        not Map.has_key?(known, id) do
      raise ArgumentError, "#{source}: unknown item #{inspect(id)} for character #{inspect(who)}"
    end

    :ok
  end
end
