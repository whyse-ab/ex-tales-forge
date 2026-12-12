defmodule TalesForgeWeb.CreationLive.FillOnBegin.Remember do
  @moduledoc """
  The fill's result and its "shown once" stamp (`Draft.filled_at`): saved
  with the same compare-and-set as the fill itself
  (`TalesForgeWeb.CreationLive.Keep`). A reload then does not fill again.
  A failed or empty fill that could not be saved (the page was behind)
  does not persist `filled_at`, so a reload may fill again: that is rare
  and cheap. On this page the next click still begins (`fill_note`).
  """
  require Logger

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Fill
  alias TalesForgeWeb.CreationLive.{BeginTale, Keep}

  @dropped "The page changed while the GM was filling it in, so nothing was added. The page shows the latest; begin again when it is right."

  @doc "`:shown` when this draft has already had its fill shown, otherwise `nil`."
  @spec note(Socket.t()) :: :shown | nil
  def note(socket) do
    shown = socket.assigns[:draft] && socket.assigns.draft.filled_at
    shown && :shown
  end

  @doc """
  Writes a usable reply, or records a failure, and persists `filled_at`.
  A stale compare-and-set of a written fill drops it and writes nothing.
  A failed or empty fill that was stale is noted on this page so the next
  click can begin, but is not stamped, so a reload may fill again. An
  empty fill that was saved begins the tale at once.
  """
  @spec finish(Socket.t(), map(), {:ok, map()} | {:error, term()}) :: Socket.t()
  def finish(socket, %{draft: began, stamp: stamp}, {:ok, reply}) do
    {filled, keys} = Fill.write(began, reply)

    Logger.info(
      "creation fill status=ok error_type=none filled=#{length(keys)} draft=#{socket.assigns.draft_id}"
    )

    note = if keys == [], do: :none, else: {:filled, keys}

    case put(socket, filled, {stamp, note}) do
      {:saved, socket} -> if note == :none, do: proceed(socket), else: socket
      {:missed, socket} -> missed(socket, note)
    end
  end

  def finish(socket, %{draft: began, stamp: stamp}, {:error, reason}) do
    {type, status} = Fill.failure(reason)

    Logger.warning(
      "creation fill status=error error_type=#{type} http_status=#{status || "none"} draft=#{socket.assigns.draft_id}"
    )

    case put(socket, began, {stamp, :failed}) do
      {:saved, socket} -> socket
      {:missed, socket} -> missed(socket, :failed)
    end
  end

  defp put(socket, draft, {stamp, note}) do
    draft = %{draft | filled_at: stamp || DateTime.utc_now()}

    case Keep.try_store(assign(socket, :saved_at, stamp), draft) do
      {:saved, socket} -> {:saved, assign(socket, :fill_note, note)}
      {_kind, socket} -> {:missed, socket}
    end
  end

  # A written fill is dropped when the page moved. An empty fill is not
  # begun, but is marked shown on this page so the next click can claim.
  defp missed(socket, {:filled, _keys}), do: put_flash(socket, :info, @dropped)
  defp missed(socket, note), do: assign(socket, :fill_note, note)

  defp proceed(%{assigns: %{thinking: true}} = socket), do: assign(socket, :begin_after, true)
  defp proceed(socket), do: BeginTale.run(socket)
end
