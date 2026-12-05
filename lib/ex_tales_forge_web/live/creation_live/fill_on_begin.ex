defmodule TalesForgeWeb.CreationLive.FillOnBegin do
  @moduledoc """
  The first click of "Begin the tale" on `TalesForgeWeb.CreationLive`: it fills
  the text parts that are still blank, once, before
  `TalesForgeWeb.CreationLive.BeginTale` claims the draft.

  **The first click fills.** When the tale can begin and a text part is blank
  (`TalesForge.CharacterCreation.Fill`), the GM is asked once, in a task
  (`start_async/3`, name `:fill`, stopped after 10 seconds,
  `TalesForge.CharacterCreation.Fill.timeout_ms/0`), for the blanks only. The
  button shows a busy state and ignores clicks until the answer comes. A
  usable answer is written as the GM's parts and saved over the stamp the page
  had when the fill began (`TalesForgeWeb.CreationLive.Save`,
  compare-and-set): the page then shows them once, as the GM's suggestions,
  with a note. If the save finds a newer row (the player typed or changed a
  part meanwhile, or another window saved), the fill is dropped, nothing is
  written and the page shows the latest row. If the call fails, times out or
  hits a spend cap, nothing is written, the page keeps the Elixir defaults and
  its blanks, and a note says so. An answer that fills nothing begins at once.

  **The next click begins**, through `TalesForgeWeb.CreationLive.BeginTale`,
  over the stamp the page last saw. The fill is shown once: it does not run
  again on this page. When nothing is blank the first click already begins.

  The fill never loses the player's text: it writes only blank parts, and on
  any failure it writes nothing. It logs `status`, `error_type` and the draft
  id, never a body, a header or the key.
  """
  require Logger

  import Phoenix.Component, only: [assign: 2, assign: 3]
  import Phoenix.LiveView, only: [put_flash: 3, start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.Fill
  alias TalesForge.CharacterCreation.Fill.LLMAdapter
  alias TalesForgeWeb.CreationLive.{BeginTale, Keep}

  @dropped "The page changed while the GM was filling it in, so nothing was added. The page shows the latest; begin again when it is right."

  @doc """
  The starting assigns: `:begin_after` (a Begin that waits for the GM's
  answer), `:fill` (the fill in flight: its draft and stamp) and `:fill_note`
  (what the fill did: `{:filled, keys}`, `:failed` or `:none`).
  """
  @spec init(Socket.t()) :: Socket.t()
  def init(socket),
    do: assign(socket, begin_after: false, fill: nil, fill_note: nil)

  @doc "The first click fills the blanks (when there are any); the next one begins."
  @spec run(Socket.t()) :: Socket.t()
  def run(%{assigns: %{fill: %{}}} = socket) do
    Logger.info("creation begin ignored reason=filling draft=#{socket.assigns.draft_id}")
    socket
  end

  def run(%{assigns: %{fill_note: nil, draft_id: id, draft: draft}} = socket) when id != nil do
    if Fill.needed?(draft), do: start(socket), else: BeginTale.run(socket)
  end

  def run(socket), do: BeginTale.run(socket)

  defp start(%{assigns: %{draft: draft, draft_id: id, saved_at: stamp}} = socket) do
    request = Fill.request(draft)
    adapter = Application.get_env(:ex_tales_forge, :creation_fill_adapter, LLMAdapter)

    socket
    |> assign(:begin_after, false)
    |> assign(:fill, %{draft: draft, stamp: stamp})
    |> start_async(:fill, fn -> call(adapter, request, draft_id: id) end)
  end

  # The call, in a task of its own that is stopped when it takes too long.
  defp call(adapter, request, opts) do
    task =
      Task.async(fn ->
        try do
          adapter.fill(request, opts)
        rescue
          _error -> {:error, :crashed}
        catch
          _kind, _reason -> {:error, :crashed}
        end
      end)

    case Task.yield(task, timeout()) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _none -> {:error, :timeout}
    end
  end

  defp timeout,
    do: Application.get_env(:ex_tales_forge, :creation_fill_timeout_ms, Fill.timeout_ms() + 1_000)

  @doc """
  The fill's result arrived (`{:ok, reply}` or `{:error, reason}`; a crash of
  the task is `{:error, :crashed}`): write it over the stamp the fill began
  with, or keep the defaults.
  """
  @spec filled(Socket.t(), {:ok, map()} | {:error, term()}) :: Socket.t()
  def filled(%{assigns: %{fill: %{draft: began, stamp: stamp}}} = socket, result) do
    socket = assign(socket, :fill, nil)

    case result do
      {:ok, reply} -> written(socket, Fill.write(began, reply), stamp)
      {:error, reason} -> failed(socket, reason)
    end
  end

  def filled(socket, _result), do: socket

  defp written(socket, {_draft, []}, _stamp) do
    Logger.info(
      "creation fill status=ok error_type=none filled=0 draft=#{socket.assigns.draft_id}"
    )

    socket |> assign(:fill_note, :none) |> proceed()
  end

  defp written(socket, {filled, keys}, stamp) do
    Logger.info(
      "creation fill status=ok error_type=none filled=#{length(keys)} draft=#{socket.assigns.draft_id}"
    )

    case Keep.try_store(assign(socket, :saved_at, stamp), filled) do
      {:saved, socket} -> assign(socket, :fill_note, {:filled, keys})
      {_stale, socket} -> put_flash(socket, :info, @dropped)
    end
  end

  defp failed(socket, reason) do
    {type, status} = Fill.failure(reason)

    Logger.warning(
      "creation fill status=error error_type=#{type} http_status=#{status || "none"} draft=#{socket.assigns.draft_id}"
    )

    assign(socket, :fill_note, :failed)
  end

  # Nothing was filled: the tale begins now, or after the GM's answer when a line is pending.
  defp proceed(%{assigns: %{thinking: true}} = socket), do: assign(socket, :begin_after, true)
  defp proceed(socket), do: BeginTale.run(socket)
end
