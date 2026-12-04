defmodule TalesForgeWeb.CreationPage.Picks do
  @moduledoc """
  The people, calling and past of the creation page (`TalesForgeWeb.CreationPage`),
  each with its canon entries: the label shown, the canon chips
  (`TalesForge.CharacterCreation.Declined.options/3`) and the label of the
  value struck through (`TalesForgeWeb.CreationLive.Struck`).
  """
  alias TalesForge.CharacterCreation.Declined

  @picks [
    {"people", "People", :peoples},
    {"class", "Calling", :classes},
    {"origin", "Past", :origins}
  ]

  @typedoc "`{key, label, part, shown, entries, chips, struck}`."
  @type t ::
          {String.t(), String.t(), map() | nil, String.t() | nil, [map()], [map()],
           String.t() | nil}

  @doc "The three picks for the page's `parts`, `canon`, `declined` and `struck`."
  @spec list(map()) :: [t()]
  def list(%{parts: parts, canon: canon, struck: struck} = assigns) do
    for {key, label, kind} <- @picks do
      entries = Map.fetch!(canon, kind)
      part = parts[key]

      {key, label, part, label(entries, part && part.value), entries,
       Declined.options(assigns, key, entries), label(entries, struck[key])}
    end
  end

  defp label(_entries, nil), do: nil
  defp label(entries, id), do: Enum.find_value(entries, id, &(&1.id == id && &1.label))
end
