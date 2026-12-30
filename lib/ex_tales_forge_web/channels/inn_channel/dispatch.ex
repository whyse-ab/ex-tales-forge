defmodule TalesForgeWeb.InnChannel.Dispatch do
  @moduledoc """
  Handles say and command events for TalesForgeWeb.InnChannel (#1356).
  """

  alias TalesForge.Game

  @spec say(map(), term()) :: {:ok, map(), map() | nil} | {:error, map()}
  def say(assigns, %{"words" => words}) when is_binary(words) do
    words = String.trim(words)

    cond do
      words == "" or String.length(words) > 500 ->
        {:error, %{reason: "invalid_words"}}

      not assigns.team? and Game.recent_turns(assigns.owner) >= 30 ->
        {:error, %{reason: "rate_limited"}}

      true ->
        speak(assigns, words)
    end
  end

  def say(_assigns, _payload), do: {:error, %{reason: "invalid_words"}}

  @spec command(map(), term()) :: {:ok, map()} | {:error, map()}
  def command(assigns, %{"command" => line} = payload) when is_binary(line) do
    input = %{game_id: assigns.game_id, command: line, character: Map.get(payload, "character")}

    case Game.inn_command(input) do
      {:ok, result} -> {:ok, result}
      {:error, reason} -> {:error, %{reason: reason}}
    end
  end

  def command(_assigns, _payload), do: {:error, %{reason: "invalid_command"}}

  defp speak(assigns, words) do
    input = %{game_id: assigns.game_id, slug: assigns.slug, words: words}

    case Game.say_to_character(input) do
      {:ok, %{reply: text, mind_step: step}} when is_binary(text) ->
        {:ok, %{reply: text, mood: mood(step)}, errand_push(step)}

      _other ->
        {:error, %{reason: "unavailable"}}
    end
  end

  defp errand_push(%{errand: %{outcome: :agree, command: command, character: character}}),
    do: %{command: command, character: character}

  defp errand_push(_step), do: nil

  defp mood(%{deltas: deltas}), do: Map.get(deltas, :mood)
  defp mood(_step), do: nil
end
