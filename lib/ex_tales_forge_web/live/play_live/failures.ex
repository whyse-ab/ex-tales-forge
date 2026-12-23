defmodule TalesForgeWeb.PlayLive.Failures do
  @moduledoc """
  The failure lines of the play page: a failed turn or scene, and the AI
  budget pauses, as player sentences, never the raw reason (#1093).
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3]

  alias TalesForgeWeb.PlayLive.Submit

  @doc "The socket after a failed turn: the input is on again and the flash `message` shows."
  @spec turn_failed(Phoenix.LiveView.Socket.t(), {atom(), String.t()}) ::
          Phoenix.LiveView.Socket.t()
  def turn_failed(socket, {kind, message}) do
    socket
    |> assign(:thinking, false)
    |> Submit.drop_pending_action()
    |> put_flash(kind, message)
  end

  @doc "The flash kind and the player sentence for the failed turn reason `reason`."
  @spec failed_message(term()) :: {atom(), String.t()}
  def failed_message({:spend_cap, kind}), do: {:info, spend_cap_message(kind)}

  def failed_message(:chronicle_moved),
    do: {:error, "The world moved on while you acted. Please try again."}

  def failed_message(_reason),
    do: {:error, "Something went wrong with that turn. Please try again."}

  @doc "The socket after a failed scene, with the flash `message`."
  @spec scene_failed(Phoenix.LiveView.Socket.t(), atom(), String.t()) ::
          Phoenix.LiveView.Socket.t()
  def scene_failed(socket, kind, message) do
    socket
    |> assign(:scene_loading, false)
    |> put_flash(kind, message)
  end

  @doc "The pause sentence when the AI budget of the session or the day is used up."
  @spec spend_cap_message(:session | :day) :: String.t()
  def spend_cap_message(:session),
    do:
      "The Game Master lays down the dice: this session has used its AI budget, so the story pauses here. Your progress is saved."

  def spend_cap_message(:day),
    do:
      "The Game Master is resting until tomorrow: today's AI budget is used up. Your progress is saved; come back after midnight (Swedish time)."
end
