defmodule TalesForgeWeb.CreationLive.Tweaks do
  @moduledoc """
  The player's tweaks on the creation page (`TalesForgeWeb.CreationSheet`), for
  `TalesForgeWeb.CreationLive`: two taps move one stat point (`stat_pick`),
  a tap nudges an OCEAN marker one step (`ocean_nudge`), and a parked tweak
  can be discarded (`tweak_discard`). The draft keeps the net tweaks
  (`TalesForge.CharacterCreation.Adjustments`), saved with it
  (`TalesForgeWeb.CreationLive.Keep.store/2`), so a reload and Begin keep them.

  A tap that would not hold now (a stat out of range, a marker past an end, or
  nothing derived yet) does nothing. Tweaks work while the GM is thinking:
  its answer keeps them (`TalesForgeWeb.CreationLive.Queue.merge/3`).
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.{Tap, Tweaked}
  alias TalesForgeWeb.CreationLive.Keep

  @dirs %{"up" => :up, "down" => :down}

  @doc "Handles `stat_pick`, `ocean_nudge` and `tweak_discard`. Any other event leaves the socket as it is."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle("stat_pick", %{"stat" => stat}, socket), do: pick_stat(socket, stat)
  def handle("ocean_nudge", %{"trait" => t, "dir" => d}, socket), do: nudge(socket, t, d)
  def handle("tweak_discard", params, socket), do: discard(socket, Tap.from_params(params))
  def handle(_event, _params, socket), do: socket

  @doc "The starting assigns for `draft`: its live numbers, parked tweaks, the stat range, nothing picked."
  @spec init(Socket.t(), map()) :: Socket.t()
  def init(socket, draft) do
    {_draft, sheet, parked} = Tweaked.settle(draft)

    socket
    |> assign(:sheet, sheet)
    |> assign(:parked, parked)
    |> assign(:stat_range, Tweaked.stat_range(draft.adventure_id))
    |> assign(:stat_from, nil)
  end

  @doc """
  A tap on a stat: the first picks the stat that gives (if it can), the same
  one again cancels, another one takes the point.
  """
  @spec pick_stat(Socket.t(), String.t()) :: Socket.t()
  def pick_stat(%{assigns: %{sheet: %{"stats" => stats}}} = socket, stat)
      when is_map_key(stats, stat) do
    {lo, _hi} = socket.assigns.stat_range

    case socket.assigns.stat_from do
      nil when :erlang.map_get(stat, stats) > lo -> assign(socket, :stat_from, stat)
      nil -> socket
      ^stat -> assign(socket, :stat_from, nil)
      from -> socket |> assign(:stat_from, nil) |> add({:swap, from, stat})
    end
  end

  def pick_stat(socket, _stat), do: socket

  @doc "A tap beside an OCEAN scale: one step toward that pole."
  @spec nudge(Socket.t(), String.t(), String.t()) :: Socket.t()
  def nudge(%{assigns: %{sheet: %{}}} = socket, trait, dir) when is_map_key(@dirs, dir),
    do: add(socket, {:nudge, trait, Map.fetch!(@dirs, dir)})

  def nudge(socket, _trait, _dir), do: socket

  # The tap is kept only when it holds now; a stale save makes it again on the fresh row.
  defp add(socket, tweak), do: Keep.change(socket, &Tap.add(&1, tweak))

  defp discard(socket, tweak),
    do: Keep.change(socket, &Tap.discard(&1, socket.assigns.parked, tweak))
end
