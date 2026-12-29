defmodule TalesForgeWeb.InnChannel do
  @moduledoc """
  Connects the 3D Valley Inn to the keeper of the adventure's start place.
  """
  use TalesForgeWeb, :channel

  alias TalesForge.Game

  @impl true
  def join("inn:valley", _payload, socket) do
    case Game.open_inn(socket.assigns.owner) do
      {:ok, %{game_id: game_id, slug: slug}} ->
        {:ok, assign(socket, game_id: game_id, slug: slug)}

      {:error, _reason} ->
        {:error, %{reason: "unavailable"}}
    end
  end

  @impl true
  def handle_in("say", %{"words" => words}, socket) when is_binary(words) do
    words = String.trim(words)

    cond do
      words == "" or String.length(words) > 500 ->
        answer(socket, {:error, %{reason: "invalid_words"}})

      not socket.assigns.team? and Game.recent_turns(socket.assigns.owner) >= 30 ->
        answer(socket, {:error, %{reason: "rate_limited"}})

      true ->
        say(socket, words)
    end
  end

  def handle_in("say", _payload, socket),
    do: answer(socket, {:error, %{reason: "invalid_words"}})

  defp say(socket, words) do
    input = %{game_id: socket.assigns.game_id, slug: socket.assigns.slug, words: words}

    case Game.say_to_character(input) do
      {:ok, %{reply: text, mind_step: mind_step}} when is_binary(text) ->
        answer(socket, {:ok, %{reply: text, mood: mood(mind_step)}})

      _ ->
        answer(socket, {:error, %{reason: "unavailable"}})
    end
  end

  defp mood(%{deltas: deltas}), do: Map.get(deltas, :mood)
  defp mood(_), do: nil

  defp answer(socket, result), do: {:reply, result, socket}
end
