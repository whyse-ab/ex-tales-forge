defmodule TalesForge.Characters.Creation.Edit do
  @moduledoc """
  The player's in-place edit of one part on the creation page. It writes
  the draft through `TalesForge.Characters.Creation.Declined.put_all/3`, as
  the player, so a GM reply never replaces it later.

  * Text parts are put on one line (line breaks and control characters become
    one space, `Conversation.Prompt.Recent.flat/1`), trimmed and cut: the name
    at 40, the look and the carry at 300, the story at 1200
    characters. The text is the part and its words.
  * The sex takes `male` or `female` (`TalesForge.Characters.Creation.Sex`), any case.
  * The people, class and origin take a canon id from the adventure's lists
    (`TalesForge.World.Adventures.Canon`); the words are its label.
  * Blank text clears the part, so the GM may fill it again (`Parts.put/3`).
  * A GM value the player replaces or clears is declined
    (`TalesForge.Characters.Creation.Declined`).
  """

  alias TalesForge.Characters.Creation.Conversation.Prompt.Recent
  alias TalesForge.Characters.Creation.{Declined, Draft, Sex}
  alias TalesForge.World.Adventures.Canon

  @texts %{"name" => 40, "look" => 300, "carry" => 300, "paragraph" => 1200}
  @ids %{"people" => :peoples, "class" => :classes, "origin" => :origins}

  @doc "The keys the player can edit in place."
  @spec keys() :: [String.t()]
  def keys, do: ["sex" | Map.keys(@texts)] ++ Map.keys(@ids)

  @doc "`draft` with `key` set to `text` by the player, or why it was not."
  @spec put(Draft.t(), String.t(), String.t()) ::
          {:ok, Draft.t()} | {:error, :empty | :unknown_part | :unknown_id}
  def put(draft, key, text) when is_binary(text) do
    with {:ok, write} <- write(key, Recent.flat(text), draft.adventure_id) do
      turn = if draft.conversation, do: draft.conversation.player_turns, else: 0
      {:ok, Declined.put_all(draft, [write], {:player, turn})}
    end
  end

  def put(_draft, _key, _text), do: {:error, :empty}

  defp write(key, "", _adventure),
    do: if(key in keys(), do: {:ok, {key, :clear, nil}}, else: {:error, :unknown_part})

  defp write("sex", text, _adventure) do
    sex = String.downcase(text)
    if sex in Sex.all(), do: {:ok, {"sex", sex, sex}}, else: {:error, :unknown_id}
  end

  defp write(key, text, adventure) when is_map_key(@ids, key) do
    entries = Map.fetch!(Canon.load(adventure), Map.fetch!(@ids, key))

    case Enum.find(entries, &(&1.id == text)) do
      nil -> {:error, :unknown_id}
      entry -> {:ok, {key, entry.id, entry.label}}
    end
  end

  defp write(key, text, _adventure) when is_map_key(@texts, key) do
    words = text |> String.slice(0, Map.fetch!(@texts, key)) |> String.trim_trailing()
    {:ok, {key, words, words}}
  end

  defp write(_key, _text, _adventure), do: {:error, :unknown_part}
end
