defmodule TalesForgeWeb.CreationLive.Tweaks do
  @moduledoc """
  The player's tweaks on the creation page (`TalesForgeWeb.CreationSheet`), for
  `TalesForgeWeb.CreationLive`: two taps move one stat point (`stat_pick`),
  and a tap nudges an OCEAN marker one step (`ocean_nudge`). Each tweak is a
  `TalesForge.CharacterCreation.Adjustments` entry on the draft, saved with it
  (`TalesForgeWeb.CreationLive.Keep.store/2`), so a reload and Begin keep it.

  A tweak that would not hold (a stat out of range, a marker past an end, or
  nothing derived yet) does nothing, and so does any tweak while the GM is
  thinking or the tale is beginning.
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.{Adjustments, LiveSheet, Tweaked}
  alias TalesForgeWeb.CreationLive.Keep

  @dirs %{"up" => :up, "down" => :down}

  @doc """
  Handles `stat_pick` and `ocean_nudge`, only while the GM is not thinking and
  the tale is not beginning. Any other event leaves the socket as it is.
  """
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle(_event, _params, %{assigns: %{thinking: true}} = socket), do: socket
  def handle(_event, _params, %{assigns: %{beginning: true}} = socket), do: socket
  def handle("stat_pick", %{"stat" => stat}, socket), do: pick_stat(socket, stat)
  def handle("ocean_nudge", %{"trait" => t, "dir" => d}, socket), do: nudge(socket, t, d)
  def handle(_event, _params, socket), do: socket

  @doc "The starting assigns for `draft`: its live numbers, the stat range, nothing picked."
  @spec init(Socket.t(), map()) :: Socket.t()
  def init(socket, draft) do
    socket
    |> assign(:sheet, LiveSheet.sheet(draft))
    |> assign(:stat_range, Tweaked.stat_range(draft.adventure_id))
    |> reset()
  end

  @doc "Nothing picked and no note."
  @spec reset(Socket.t()) :: Socket.t()
  def reset(socket), do: socket |> assign(:stat_from, nil) |> assign(:tweak_note, nil)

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
      from -> socket |> assign(:stat_from, nil) |> tweak({:swap, from, stat})
    end
  end

  def pick_stat(socket, _stat), do: socket

  @doc "A tap beside an OCEAN scale: one step toward that pole."
  @spec nudge(Socket.t(), String.t(), String.t()) :: Socket.t()
  def nudge(%{assigns: %{sheet: %{}}} = socket, trait, dir) when is_map_key(@dirs, dir),
    do: tweak(socket, {:nudge, trait, Map.fetch!(@dirs, dir)})

  def nudge(socket, _trait, _dir), do: socket

  # The tweak is kept only when it holds now; then the draft is saved with it.
  defp tweak(socket, adjustment) do
    draft = socket.assigns.draft
    tweaked = %{draft | adjustments: (draft.adjustments || []) ++ [adjustment]}

    with true <- Adjustments.valid?(adjustment),
         {_draft, %{}, []} <- Tweaked.settle(tweaked) do
      Keep.store(socket, tweaked)
    else
      _ -> socket
    end
  end
end
