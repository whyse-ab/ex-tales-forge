defmodule TalesForgeWeb.CreationLive.BeginTale do
  @moduledoc """
  "Begin the tale" for `TalesForgeWeb.CreationLive`: the fill of the blank text
  parts, then the session and the game page, or a note.

  **The first click fills.** When the tale can begin and a text part is blank
  (`TalesForge.CharacterCreation.Fill`), Begin does not claim the draft yet. It
  asks the GM once, in a task (`start_async/3`, name `:fill`), for the blanks
  only, and the button shows a busy state and ignores clicks until the answer
  (or 10 seconds, `TalesForge.CharacterCreation.Fill.timeout_ms/0`) comes. A usable answer is written as the GM's
  parts and saved over the stamp the page had when the fill began
  (`TalesForgeWeb.CreationLive.Save`, compare-and-set): the page then shows
  them once, as the GM's suggestions, with a note. If the save finds a newer
  row (the player typed or changed a part meanwhile, or another window
  saved), the fill is dropped, nothing is written and the page shows the
  latest row. The call fails, times out or hits a spend cap: nothing is
  written, the page keeps the Elixir defaults and its blanks, and a note
  says so. An answer that fills nothing begins at once.

  **The next click begins.** It claims the draft over the stamp the page last
  saw (`TalesForge.CharacterCreation.Begin.run/3`): when another window saved
  meanwhile, no session is made, and the page shows that newer row and says so,
  so the player begins from what is there now. The fill is shown once: it does
  not run again on this page.

  The fill never loses the player's text: it writes only blank parts, and on
  any failure it writes nothing. A fill logs `status`, `error_type` and the
  draft id, never a body, a header or the key.
  """
  use TalesForgeWeb, :verified_routes

  require Logger

  import Phoenix.Component, only: [assign: 2, assign: 3]
  import Phoenix.LiveView, only: [push_navigate: 2, put_flash: 3, start_async: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.{Begin, Fill}
  alias TalesForge.CharacterCreation.Fill.LLMAdapter
  alias TalesForgeWeb.CreationLive.{Keep, Shown}

  @changed "This draft changed in another window, so the tale has not begun. The page shows the latest; begin again when it is right."
  @dropped "The page changed while the GM was filling it in, so nothing was added. The page shows the latest; begin again when it is right."

  @doc "The first click fills the blanks (when there are any); the next one begins."
  @spec run(Socket.t()) :: Socket.t()
  def run(%{assigns: %{fill: %{}}} = socket) do
    Logger.info("creation begin ignored reason=filling draft=#{socket.assigns.draft_id}")
    socket
  end

  def run(%{assigns: %{fill_note: nil, draft_id: id, draft: draft}} = socket) when id != nil do
    if Fill.needed?(draft), do: start_fill(socket), else: claim(socket)
  end

  def run(socket), do: claim(socket)

  defp start_fill(%{assigns: %{draft: draft, draft_id: id, saved_at: stamp}} = socket) do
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
  The fill's result arrived (`{:ok, reply}` or `{:error, reason}`, or a
  crash of the task as `{:error, :crashed}`): write it over the stamp the fill
  began with, or keep the defaults.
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
    log("ok", "none", socket, "filled=0")
    socket |> assign(:fill_note, :none) |> proceed()
  end

  defp written(socket, {filled, keys}, stamp) do
    log("ok", "none", socket, "filled=#{length(keys)}")

    case Keep.try_store(assign(socket, :saved_at, stamp), filled) do
      {:saved, socket} -> assign(socket, :fill_note, {:filled, keys})
      {_stale, socket} -> put_flash(socket, :info, @dropped)
    end
  end

  defp failed(socket, reason) do
    {type, status} = Fill.failure(reason)
    log("error", type, socket, "http_status=#{status || "none"}")
    assign(socket, :fill_note, :failed)
  end

  defp log(status, type, socket, extra) do
    Logger.log(
      if(status == "ok", do: :info, else: :warning),
      "creation fill status=#{status} error_type=#{type} #{extra} draft=#{socket.assigns.draft_id}"
    )
  end

  # Nothing was filled: the tale begins now, or after the GM's answer when a line is pending.
  defp proceed(%{assigns: %{thinking: true}} = socket), do: assign(socket, :begin_after, true)
  defp proceed(socket), do: claim(socket)

  defp claim(socket) do
    %{owner: owner, draft_id: id, saved_at: seen, draft: draft, adventure_name: title} =
      socket.assigns

    case Begin.run({owner, id, seen}, draft, title) do
      {:ok, session} ->
        socket |> assign(:beginning, true) |> push_navigate(to: ~p"/play/#{session.id}")

      {:error, :stale} ->
        socket |> assign(:begin_after, false) |> refresh()

      {:error, _reason} ->
        socket
        |> assign(:begin_after, false)
        |> put_flash(:error, "Could not begin the tale. Please try again.")
    end
  end

  # The page's row as it is now, with the note; a row that is gone leaves the page as it is.
  defp refresh(socket) do
    case Shown.latest(socket.assigns) do
      {:ok, shown} -> socket |> assign(shown) |> put_flash(:info, @changed)
      :error -> socket
    end
  end
end
