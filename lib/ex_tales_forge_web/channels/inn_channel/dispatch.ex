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

      slash?(words) ->
        slash(assigns, words)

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

  defp slash?(<<lead, _::binary>>) when lead in [?/, ?'], do: true
  defp slash?(_words), do: false

  defp speak(assigns, words) do
    %{game_id: assigns.game_id, slug: assigns.slug, words: words}
    |> Game.say_to_character()
    |> reply()
  end

  defp slash(assigns, words) do
    %{game_id: assigns.game_id, slug: assigns.slug, words: words}
    |> Game.inn_slash()
    |> reply()
  end

  defp reply({:ok, %{chronicle: true, reply: text}}) when is_binary(text),
    do: {:ok, %{reply: text, mood: nil}, nil}

  defp reply({:ok, %{reply: text, mind_step: step}}) when is_binary(text),
    do: {:ok, %{reply: text, mood: mood(step)}, errand_push(step)}

  defp reply(_other), do: {:error, %{reason: "unavailable"}}

  defp errand_push(%{errand: %{outcome: :agree, command: command, character: character}}),
    do: %{command: command, character: character}

  defp errand_push(_step), do: nil

  defp mood(%{deltas: deltas}), do: Map.get(deltas, :mood)
  defp mood(_step), do: nil
end
