defmodule TalesForge.Game.Chronicle.Memories.Mind do
  @moduledoc """
  Earned dossier memory rows for sharp character trust shifts (#1238,
  decision 0116). Keyed by `"mind:<character id>:<turn number>"` with the
  character's full name as title so `PlayCharacterView.about/2` shows them
  under "What you know". Pure.
  """

  alias TalesForge.Game.Chronicle.Facts

  @fact "chronicle.fact"

  @doc "Builds idempotent `memory` rows for each player character, or `[]`."
  @spec build([Facts.row()], map()) :: [Facts.row()]
  def build(rows, %{character_id: id, name: name, turn_number: turn_number, text: text})
      when is_binary(id) and is_binary(name) and is_integer(turn_number) and is_binary(text) do
    seen = MapSet.new(Facts.facts(rows, "memory"), &{&1["who"], &1["key"]})
    key = "mind:#{id}:#{turn_number}"
    tick = Facts.tick(rows)

    for %{"who" => who} <- Facts.facts(rows, "player"),
        not MapSet.member?(seen, {who, key}),
        uniq: true do
      %{
        kind: @fact,
        tick: tick,
        actor: nil,
        payload: %{
          "fact" => "memory",
          "who" => who,
          "key" => key,
          "title" => name,
          "text" => text
        }
      }
    end
  end

  def build(_rows, _other), do: []
end
