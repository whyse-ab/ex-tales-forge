defmodule TalesForgeWeb.CreationLive.Queue do
  @moduledoc """
  No line is lost (`TalesForgeWeb.CreationLive.Flow`).

  * A line said while the GM is thinking is stored at once, like any line,
    and waits: it is in the talk, and the foot says it waits. When the answer
    arrives, `merge/3` puts the waiting lines, and the parts they set, after
    the answer, and the GM is asked again, once, for all of them.
  * A page that mounts on a draft whose last turn is the player's has lost the
    answer (the socket went away while the GM was thinking). `lost_answer?/1`
    is true once per player turn: the draft keeps that turn in `reasked`, so a
    GM that keeps failing cannot loop on reconnects. That GM call is an
    ordinary one, tagged with the draft and counted against its cap.
  * A line that is not stored (`TalesForge.CharacterCreation.Turn.said/2`
    refused it) is logged and the player is told; it stays in the box.

  Every line is logged with its length, never its words.
  """
  require Logger

  import Phoenix.LiveView, only: [put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.{Conversation, Draft}

  @doc """
  The GM's `answered` draft with what changed on the page while it was
  thinking: the turns that `current` has after the first `from` (the lines
  said meanwhile) put after the answer, the parts the player set (by a line,
  an edit or a tweak; a GM fill never replaces them, guarantee 7) and the
  player's tweaks. Also the number of those lines.
  """
  @spec merge(Draft.t(), Draft.t(), non_neg_integer()) :: {Draft.t(), non_neg_integer()}
  def merge(answered, current, from) do
    extra = Enum.drop(current.conversation.turns, from)
    lines = players(extra)
    %{turns: turns, player_turns: said} = answered.conversation
    talk = %{answered.conversation | turns: turns ++ extra, player_turns: said + lines}
    owned = Map.filter(current.parts, fn {_key, part} -> part.set_by in [:player, :tweak] end)

    {%{
       answered
       | conversation: talk,
         parts: Map.merge(answered.parts, owned),
         adjustments: current.adjustments
     }, lines}
  end

  @doc "The talk as it was when the GM was asked: its first `from` turns."
  @spec asked(Conversation.t(), non_neg_integer()) :: Conversation.t()
  def asked(talk, from) do
    lines = players(Enum.drop(talk.turns, from))
    %{talk | turns: Enum.take(talk.turns, from), player_turns: talk.player_turns - lines}
  end

  @doc "Whether the draft's last line has no answer and was not asked again yet."
  @spec lost_answer?(Draft.t()) :: boolean()
  def lost_answer?(%Draft{conversation: %Conversation{turns: [_ | _] = turns} = talk} = draft),
    do: match?({:player, _}, List.last(turns)) and draft.reasked != talk.player_turns

  def lost_answer?(_draft), do: false

  @doc "Logs a line the player sent (its length only)."
  @spec said(Socket.t(), String.t()) :: :ok
  def said(socket, text) do
    %{draft_id: id, thinking: thinking} = socket.assigns

    Logger.info(
      "creation say draft=#{id || "new"} len=#{String.length(text)} thinking=#{thinking}"
    )
  end

  @doc "A line that was not stored: logged, and the player is told."
  @spec dropped(Socket.t(), atom(), String.t()) :: Socket.t()
  def dropped(socket, reason, text) do
    Logger.warning(
      "creation say dropped draft=#{socket.assigns.draft_id || "new"} reason=#{reason} len=#{String.length(text)}"
    )

    put_flash(socket, :error, note(reason))
  end

  @doc "Logs a step of the queue (`waiting`, `asked_again`, `begin_waits`)."
  @spec log(Socket.t(), String.t()) :: :ok
  def log(socket, step),
    do: Logger.info("creation queue #{step} draft=#{socket.assigns.draft_id || "new"}")

  defp note(:empty), do: "Write a few words first."
  defp note(_reason), do: "That line was not written. Please send it again."

  defp players(turns), do: Enum.count(turns, &match?({:player, _}, &1))
end
