defmodule TalesForge.Game.Chronicle.Commands.Named do
  @moduledoc """
  The present character that words to the place name by its own name (#1267):
  its full name or its first name, as a whole word. Pure. No model call.
  """

  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands.Responder
  alias TalesForge.Game.Chronicle.Facts

  @spec or_responder([Facts.row()], Command.t(), [String.t()]) :: String.t() | nil
  def or_responder(rows, %Command{actor: speaker, words: words}, characters),
    do: of(rows, characters, words) || Responder.of(rows, speaker, characters)

  @spec of([Facts.row()], [String.t()], String.t() | nil) :: String.t() | nil
  def of(_rows, _characters, nil), do: nil

  def of(rows, characters, words) do
    text = String.downcase(words)
    names = Enum.map(characters, &{&1, String.downcase(Facts.name(rows, &1))})

    case Enum.filter(names, fn {_id, name} -> whole?(text, name) end) do
      [{id, _name}] -> id
      [] -> first_name(names, text)
      _shared -> nil
    end
  end

  defp first_name(names, text) do
    hits =
      for {id, name} <- names,
          first = name |> String.split() |> List.first(),
          whole?(text, first),
          uniq: true,
          do: id

    case hits do
      [id] -> id
      _none_or_shared -> nil
    end
  end

  defp whole?(_text, nil), do: false
  defp whole?(_text, ""), do: false

  defp whole?(text, name),
    do: Regex.match?(~r/(?<![\p{L}\p{N}_])#{Regex.escape(name)}(?![\p{L}\p{N}_])/u, text)
end
