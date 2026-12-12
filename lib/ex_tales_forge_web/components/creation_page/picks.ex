defmodule TalesForgeWeb.CreationPage.Picks do
  @moduledoc """
  The sex, people, calling and past of the creation page
  (`TalesForgeWeb.CreationPage`), each with what its picker needs
  (`TalesForgeWeb.CreationPickers`): the entries, the value shown, the label
  of the value struck through (`TalesForgeWeb.CreationLive.Struck`) and the
  picker's kind. Sex and people are words in a line; calling and past are
  ruled rows with a help line.
  """
  alias TalesForge.Characters.Creation.Sex

  @picks [
    %{key: "sex", label: "Sex", from: :sexes, kind: :words, help: nil},
    %{key: "people", label: "People", from: :peoples, kind: :words, help: nil},
    %{key: "class", label: "Calling", from: :classes, kind: :rows, help: "What you are now."},
    %{
      key: "origin",
      label: "Past",
      from: :origins,
      kind: :rows,
      help: "What you did before the road."
    }
  ]

  @typedoc "One picker of the page."
  @type t :: %{
          key: String.t(),
          label: String.t(),
          kind: :words | :rows,
          help: String.t() | nil,
          part: map() | nil,
          entries: [map()],
          shown: String.t() | nil,
          struck: String.t() | nil
        }

  @doc "The four pickers for the page's `parts`, `canon` and `struck`, in page order."
  @spec list(map()) :: [t()]
  def list(%{parts: parts, canon: canon, struck: struck}) do
    canon =
      Map.put(canon, :sexes, for(s <- Sex.all(), do: %{id: s, label: Sex.label(s), blurb: nil}))

    for %{key: key, from: from} = pick <- @picks do
      entries = Map.fetch!(canon, from)
      part = parts[key]

      pick
      |> Map.delete(:from)
      |> Map.merge(%{
        part: part,
        entries: entries,
        shown: label(entries, part && part.value),
        struck: label(entries, struck[key])
      })
    end
  end

  defp label(_entries, nil), do: nil
  defp label(entries, id), do: Enum.find_value(entries, id, &(&1.id == id && &1.label))
end
