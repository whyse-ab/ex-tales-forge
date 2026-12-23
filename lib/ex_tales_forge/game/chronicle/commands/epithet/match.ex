defmodule TalesForge.Game.Chronicle.Commands.Epithet.Match do
  @moduledoc """
  The epithet hits in words, from adventure data (#1205): each hit is
  `{index, target}`, where the target is `{:occupation, occupation}` for
  an address alias of an occupation, or `{:character, id}` for an alias of
  one character (on its `traits` fact, or in the adventure data by its id).
  """

  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Traits

  @doc "The epithet hits in `text` (downcased) for `characters`, from `data`."
  @spec hits(map(), {[Facts.row()], [String.t()]}, String.t()) ::
          [{non_neg_integer(), {:occupation, String.t()} | {:character, String.t()}}]
  def hits(%{} = data, {rows, characters}, text) do
    roles =
      Enum.flat_map(data.address, fn {name, occupation} ->
        for index <- at(text, name), do: {index, {:occupation, occupation}}
      end)

    own =
      for id <- characters,
          name <- names(data, rows, id),
          index <- at(text, String.downcase(name)),
          do: {index, {:character, id}}

    roles ++ own
  end

  defp names(data, rows, id),
    do: List.wrap(Traits.of(rows, id)["aliases"]) ++ Map.get(data.characters, id, [])

  defp at(text, name) do
    for [{index, _length}] <- Regex.scan(~r/\b#{Regex.escape(name)}\b/, text, return: :index),
        do: index
  end
end
