defmodule TalesForgeWeb.InnChannel do
  @moduledoc """
  Connects the 3D Valley Inn to the keeper of the adventure's start place.
  """
  use TalesForgeWeb, :channel

  alias TalesForge.Game
  alias TalesForgeWeb.InnChannel.Dispatch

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
  def handle_in("say", payload, socket) do
    case Dispatch.say(socket.assigns, payload) do
      {:ok, reply, push_cmd} ->
        if push_cmd, do: push(socket, "command", push_cmd)
        {:reply, {:ok, reply}, socket}

      error ->
        {:reply, error, socket}
    end
  end

  def handle_in("command", payload, socket) do
    {:reply, Dispatch.command(socket.assigns, payload), socket}
  end
end
