defmodule TalesForgeWeb.PlayLive.Said do
  @moduledoc """
  What the chronicle resolved for one line of the player (#920), shown in
  the story of the play page: a slash command, or words that Jev reads as a
  command (`TalesForge.Game.Sessions.submit_message/3`).
  """

  import Phoenix.Component, only: [update: 3]
  import Phoenix.LiveView, only: [stream_insert: 3]

  alias TalesForge.Game
  alias TalesForgeWeb.PlayLive.Moved

  @doc """
  Shows the player's `text` and what the chronicle resolved for it (`said`) in
  the story: the engine's reply first, then the narration when there is one
  (decision 0025, facts first). A `/look` with narration shows the narration
  only (#1031): the engine line stays the narrator input. The sheet takes its
  goods from the chronicle.
  A clarify outcome (#937) shows the player's words and the question in
  character, with no engine line. A refusal shows no engine line either
  (#1015): only the narration, in the world.
  """
  @spec show(Phoenix.LiveView.Socket.t(), String.t(), map()) :: Phoenix.LiveView.Socket.t()
  def show(socket, text, said) do
    id = "chronicle-#{System.unique_integer([:positive])}"

    socket
    |> stream_insert(:entries, %{id: id <> "-player", role: "player", text: text})
    |> engine(id, said)
    |> narrate(id, said[:prose])
    |> Moved.reload(said)
    |> update(:session, &Game.put_goods/1)
  end

  # A clarify outcome has no engine line: the question is the prose. A
  # refusal is never in the story (#1015): the narration tells it in the world.
  # A `/look` with prose shows the prose only (#1031).
  defp engine(socket, _id, %{outcome: {kind, _reason}}) when kind in [:clarify, :refused],
    do: socket

  defp engine(socket, _id, %{command: %{verb: :look}, prose: prose})
       when is_binary(prose) and prose != "",
       do: socket

  defp engine(socket, id, %{outcome: {_status, reply}}),
    do: stream_insert(socket, :entries, %{id: id <> "-engine", role: "engine", text: reply})

  defp narrate(socket, id, prose) when is_binary(prose) and prose != "",
    do: stream_insert(socket, :entries, %{id: id <> "-gm", role: "gm", text: prose})

  defp narrate(socket, _id, _prose), do: socket
end
