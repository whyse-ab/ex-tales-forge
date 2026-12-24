defmodule TalesForge.Game.Chronicle.Memories.MindNotes do
  @moduledoc """
  Earned dossier memory rows for sharp character trust shifts (#1238,
  decision 0116, #1240). Keyed by `"mind:<character id>:<turn number>"`.
  The title names what changed and the character (for example
  `"Aldo of Brennick went cold"`), so `PlayCharacterView.about/2` shows
  the row under "What you know". A shift whose text is already booked for
  the character books no second row. Pure.
  """

  alias TalesForge.Game.Chronicle.Facts

  @fact "chronicle.fact"

  # The words after the name in each observation line, and the short change for the title.
  @changes [
    {"pulled back", "pulled back"},
    {"stiffened", "stiffened"},
    {"went cold", "went cold"},
    {"spoke with open ease", "spoke with ease"},
    {"seemed to loosen up", "loosened up"}
  ]

  @doc "Builds idempotent `memory` rows for each player character, or `[]`."
  @spec build([Facts.row()], map()) :: [Facts.row()]
  def build(rows, %{character_id: id, name: name, turn_number: turn_number, text: text})
      when is_binary(id) and is_binary(name) and is_integer(turn_number) and is_binary(text) do
    memories = Facts.facts(rows, "memory")
    key = "mind:#{id}:#{turn_number}"
    tick = Facts.tick(rows)
    title = title(name, text)

    for %{"who" => who} <- Facts.facts(rows, "player"),
        not Enum.any?(memories, &booked?(&1, {who, id, key, text})),
        uniq: true do
      payload = %{
        "fact" => "memory",
        "who" => who,
        "key" => key,
        "title" => title,
        "text" => text
      }

      %{kind: @fact, tick: tick, actor: nil, payload: payload}
    end
  end

  def build(_rows, _other), do: []

  @doc """
  The memory list with each mind shift shown once per text, and a stored
  mind row whose title is only the character name shown with a title that
  names the change (#1240). Keeps the order.
  """
  @spec shown([map()]) :: [map()]
  def shown(memories) do
    mind = Enum.filter(memories, &mind_id/1)
    kept = Enum.uniq_by(mind, &{&1["who"], mind_id(&1), &1["text"]})
    drop = mind -- kept

    memories
    |> Enum.reject(&(&1 in drop))
    |> Enum.map(&if(mind_id(&1), do: retitle(&1), else: &1))
  end

  # The same turn, or the same shift text for the character, is already booked for `who`.
  defp booked?(memory, {who, id, key, text}) do
    memory["who"] == who and
      (memory["key"] == key or (mind_id(memory) == id and memory["text"] == text))
  end

  # The character id in a `"mind:<character id>:<turn number>"` key, or nil.
  defp mind_id(%{"key" => "mind:" <> rest}) do
    case String.split(rest, ":") do
      [id, _turn] -> id
      _other -> nil
    end
  end

  defp mind_id(_memory), do: nil

  # A row stored before #1240 has the bare name as title; give it the change.
  defp retitle(%{"title" => title, "text" => text} = memory) when is_binary(title) do
    if is_binary(text) and String.starts_with?(text, title <> " "),
      do: %{memory | "title" => title(title, text)},
      else: memory
  end

  defp retitle(memory), do: memory

  defp title(name, text) do
    rest = text |> String.replace_prefix(name, "") |> String.trim()

    case Enum.find(@changes, fn {words, _short} -> String.starts_with?(rest, words) end) do
      {_words, short} -> "#{name} #{short}"
      nil -> name
    end
  end
end
