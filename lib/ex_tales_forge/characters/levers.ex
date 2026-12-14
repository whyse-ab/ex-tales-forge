defmodule TalesForge.Characters.Levers do
  @moduledoc """
  The behaviour levers every character carries: OCEAN (five traits, 0–10), a
  Maslow level and up to three concerns.

  `validate!/2` checks authored pack data and raises `ArgumentError` naming the
  file, so a bad pack fails at load time instead of mid-session.
  """

  @maslow_levels ~w(physiological safety belonging esteem self_actualisation)
  @ocean_traits ~w(openness conscientiousness extraversion agreeableness neuroticism)
  @max_concerns 3
  @lever_keys ~w(ocean maslow concerns)

  @doc "Maslow levels, lowest need first."
  def maslow_levels, do: @maslow_levels

  @doc "The five OCEAN trait names."
  def ocean_traits, do: @ocean_traits

  @doc "Most concerns a character carries at once."
  def max_concerns, do: @max_concerns

  @doc "Keys a pack character file holds next to the sheet (stripped from the sheet)."
  def lever_keys, do: @lever_keys

  @doc """
  Validates the levers of an authored character or NPC definition.

  Requires `maslow` (a level) and `concerns` (a list of at most three maps, each
  with a non-empty `text` and an optional integer `priority` 1–10). OCEAN comes
  from `ocean` or, for NPCs, `motivations.personality_traits`; when present each
  trait must be a known name with an integer 0–10.
  """
  def validate!(definition, source) when is_map(definition) do
    validate_maslow!(definition["maslow"], source)
    validate_concerns!(definition["concerns"], source)
    validate_ocean!(ocean_source(definition), source)
    :ok
  end

  @doc "The authored OCEAN map: `ocean`, else the NPC `motivations.personality_traits`."
  def ocean_source(definition) when is_map(definition) do
    definition["ocean"] || get_in(definition, ["motivations", "personality_traits"]) || %{}
  end

  defp validate_maslow!(level, _source) when level in @maslow_levels, do: :ok

  defp validate_maslow!(level, source) do
    fail!(
      source,
      "maslow must be one of #{Enum.join(@maslow_levels, ", ")}, got #{inspect(level)}"
    )
  end

  defp validate_concerns!(concerns, source) when is_list(concerns) do
    if length(concerns) > @max_concerns do
      fail!(source, "at most #{@max_concerns} concerns, got #{length(concerns)}")
    end

    Enum.each(concerns, &validate_concern!(&1, source))
  end

  defp validate_concerns!(other, source),
    do: fail!(source, "concerns must be a list, got #{inspect(other)}")

  defp validate_concern!(%{"text" => text} = concern, source)
       when is_binary(text) and text != "" do
    case Map.get(concern, "priority") do
      nil -> :ok
      p when is_integer(p) and p in 1..10 -> :ok
      p -> fail!(source, "concern priority must be an integer 1–10, got #{inspect(p)}")
    end
  end

  defp validate_concern!(concern, source),
    do: fail!(source, "each concern needs a non-empty text, got #{inspect(concern)}")

  defp validate_ocean!(ocean, source) when is_map(ocean) do
    Enum.each(ocean, fn
      {trait, value} when trait in @ocean_traits and is_integer(value) and value in 0..10 ->
        :ok

      {trait, value} ->
        fail!(
          source,
          "OCEAN #{inspect(trait)} must be a known trait with 0–10, got #{inspect(value)}"
        )
    end)
  end

  defp validate_ocean!(other, source),
    do: fail!(source, "ocean must be a map, got #{inspect(other)}")

  defp fail!(source, message), do: raise(ArgumentError, "#{source}: #{message}")
end

defmodule TalesForge.Characters.Attrs do
  @moduledoc """
  Column values of a `characters` row from game data: an inventory, a
  number map, concerns. A leaf of pure helpers, shared by
  `TalesForge.Characters.Store` and the NPC store (`TalesForge.Characters.Person`,
  `TalesForge.Characters.Seed`).
  """

  alias TalesForge.Characters.Levers

  @doc """
  The `inventory` column of `items`. Old sheets can hold items without an
  id, or a quantity as a string; an item without a name is left out.

      iex> TalesForge.Characters.Attrs.inventory([%{"name" => "Rope Coil", "quantity" => "2"}, %{"id" => "x"}])
      [%{"id" => "rope_coil", "name" => "Rope Coil", "quantity" => 2, "price_copper" => nil,
         "copper_value" => nil, "equipped" => nil}]
  """
  @spec inventory(term()) :: [map()]
  def inventory(items) do
    items
    |> List.wrap()
    |> Enum.flat_map(fn
      %{"name" => name} = item when is_binary(name) and name != "" -> [inventory_item(item, name)]
      _ -> []
    end)
  end

  defp inventory_item(item, name) do
    %{
      "id" => item["id"] || name |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "_"),
      "name" => name,
      "quantity" => int(item["quantity"], 1),
      "price_copper" => typed(item["price_copper"], &is_integer/1),
      "copper_value" => typed(item["copper_value"], &is_integer/1),
      "equipped" => typed(item["equipped"], &is_boolean/1)
    }
  end

  defp typed(value, type?), do: if(type?.(value), do: value)

  @doc "The concerns of `list` that have a text, at most the lever's maximum, each with a `since_tick`."
  @spec concerns(term(), integer()) :: [map()]
  def concerns(list, tick) do
    list
    |> List.wrap()
    |> Enum.filter(&(is_map(&1) and is_binary(&1["text"])))
    |> Enum.take(Levers.max_concerns())
    |> Enum.map(&Map.put_new(&1, "since_tick", tick))
  end

  @doc """
  The integer values of `map`, keys as strings (a float is truncated).

      iex> TalesForge.Characters.Attrs.int_map(%{brawling: 41.7, note: "x"})
      %{"brawling" => 41}
  """
  @spec int_map(term()) :: %{String.t() => integer()}
  def int_map(map) when is_map(map) do
    for {k, v} <- map, is_integer(v) or is_float(v), into: %{}, do: {to_string(k), trunc(v)}
  end

  def int_map(_), do: %{}

  @doc "`v` as an integer (a float truncated, a string parsed), else `default`."
  @spec int(term(), integer()) :: integer()
  def int(v, _default) when is_integer(v), do: v
  def int(v, _default) when is_float(v), do: trunc(v)

  def int(v, default) when is_binary(v) do
    case Integer.parse(v) do
      {n, _} -> n
      :error -> default
    end
  end

  def int(_, default), do: default
end
