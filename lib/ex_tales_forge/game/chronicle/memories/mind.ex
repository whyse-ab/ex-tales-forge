defmodule TalesForge.Game.Chronicle.Memories.Mind do
  @moduledoc """
  Earned dossier memory rows for sharp character trust shifts (#1238,
  decision 0116, #1240). Keyed by `"mind:<character id>:<turn number>"`.
  The title names what changed and the character (for example
  `"Aldo of Brennick went cold"`), so `PlayCharacterView.about/2` shows
  the row under "What you know". A shift whose text is already booked for
  the player, or whose turn is already booked, books no second row. Pure.
  """

  alias TalesForge.Game.Chronicle.Facts

  @fact "chronicle.fact"
  @tail ~r/(?: when pressed(?: in front of others)?| sharply at your words| as you talked)?\.$/

  @doc "Builds idempotent `memory` rows for each player character, or `[]`."
  @spec build([Facts.row()], map()) :: [Facts.row()]
  def build(rows, %{character_id: id, name: name, turn_number: turn_number, text: text})
      when is_binary(id) and is_binary(name) and is_integer(turn_number) and is_binary(text) do
    memories = Facts.facts(rows, "memory")
    key = "mind:#{id}:#{turn_number}"

    for %{"who" => who} <- Facts.facts(rows, "player"),
        not Enum.any?(
          memories,
          &(match?(%{"who" => ^who, "key" => ^key}, &1) or
              match?(%{"who" => ^who, "text" => ^text}, &1))
        ),
        uniq: true do
      %{
        kind: @fact,
        tick: Facts.tick(rows),
        actor: nil,
        payload: %{
          "fact" => "memory",
          "who" => who,
          "key" => key,
          "title" => title(text),
          "text" => text
        }
      }
    end
  end

  def build(_rows, _other), do: []

  @doc "The title of a mind shift: its text without the closing words (#1240)."
  @spec title(String.t()) :: String.t()
  def title(text), do: Regex.replace(@tail, text, "")
end
