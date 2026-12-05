defmodule TalesForgeWeb.CreationLive.Tweaks do
  @moduledoc """
  The player's tweaks on the creation page (`TalesForgeWeb.CreationSheet`), for
  `TalesForgeWeb.CreationLive`: a tap on a stat's − or + (`stat_step`) lowers
  or raises its point-buy base by one, a tap on an OCEAN scale's ‹ or ›
  (`ocean_nudge`) moves its marker one step, and a parked tweak can be
  discarded (`tweak_discard`). The keys of a slider (`slider_key`: arrows
  one step, Home and End to the end it can reach) and a drag
  (`slider_to`: to the value let go on) make the same steps. The draft keeps the net
  tweaks (`TalesForge.CharacterCreation.Adjustments`), saved with it
  (`TalesForgeWeb.CreationLive.Keep.store/3`), so a reload and Begin keep them.

  A step that would not hold now (a stat out of range, no point left to
  raise with, a marker past an end, or nothing derived yet) does nothing.
  Tweaks work while the GM is thinking: its answer keeps them
  (`TalesForgeWeb.CreationLive.Queue.merge/3`).
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.CharacterCreation.{Draft, Tap, Tweaked}
  alias TalesForgeWeb.CreationLive.Change

  @dirs %{"up" => :up, "down" => :down}
  @far 20

  @doc "Handles the slider events and `tweak_discard`. Any other event leaves the socket as it is."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle("stat_step", %{"stat" => stat, "dir" => d}, socket),
    do: step(socket, {:stat, stat}, d)

  def handle("ocean_nudge", %{"trait" => t, "dir" => d}, socket), do: step(socket, {:ocean, t}, d)
  def handle("tweak_discard", params, socket), do: discard(socket, Tap.from_params(params))

  def handle("slider_key", %{"kind" => kind, "id" => id, "key" => key}, socket),
    do: key(socket, target(kind, id), key)

  def handle("slider_to", %{"kind" => kind, "id" => id, "value" => value}, socket)
      when is_integer(value),
      do: to_value(socket, target(kind, id), value)

  def handle(_event, _params, socket), do: socket

  @doc "The starting assigns for `draft`: its live numbers, parked tweaks, the budget and the stat range."
  @spec init(Socket.t(), Draft.t()) :: Socket.t()
  def init(socket, draft) do
    {_draft, sheet, parked} = Tweaked.settle(draft)

    socket
    |> assign(:sheet, sheet)
    |> assign(:parked, parked)
    |> assign(:budget, Tweaked.budget(draft))
    |> assign(:stat_range, Tweaked.stat_range(draft.adventure_id))
  end

  # A slider is a stat's final number or an OCEAN trait's; `nil` for anything else.
  defp target("stat", stat), do: {:stat, stat}
  defp target("ocean", trait), do: {:ocean, trait}
  defp target(_kind, _id), do: nil

  defp key(socket, target, key) when target != nil do
    case key do
      k when k in ~w(ArrowRight ArrowUp) -> step(socket, target, "up")
      k when k in ~w(ArrowLeft ArrowDown) -> step(socket, target, "down")
      "End" -> steps(socket, target, :up, @far)
      "Home" -> steps(socket, target, :down, @far)
      _other -> socket
    end
  end

  defp key(socket, _target, _key), do: socket

  # A drag: as many steps as lie between the value now and the one let go on.
  defp to_value(%{assigns: %{sheet: %{} = sheet}} = socket, {kind, id} = target, value)
       when kind in [:stat, :ocean] do
    now = sheet[if(kind == :stat, do: "stats", else: "ocean")][id]

    cond do
      not is_integer(now) -> socket
      value > now -> steps(socket, target, :up, value - now)
      value < now -> steps(socket, target, :down, now - value)
      true -> socket
    end
  end

  defp to_value(socket, _target, _value), do: socket

  defp step(socket, target, dir) when is_map_key(@dirs, dir),
    do: steps(socket, target, Map.fetch!(@dirs, dir), 1)

  defp step(socket, _target, _dir), do: socket

  defp steps(%{assigns: %{sheet: %{}}} = socket, {kind, id}, dir, n) when kind in [:stat, :ocean],
    do: add(socket, tweak(kind, id, dir), n)

  defp steps(socket, _target, _dir, _n), do: socket

  defp tweak(:stat, stat, :up), do: {:raise, stat}
  defp tweak(:stat, stat, :down), do: {:lower, stat}
  defp tweak(:ocean, trait, dir), do: {:nudge, trait, dir}

  # The steps are kept only while they hold now; a stale save makes them again on the fresh row.
  defp add(socket, tweak, n), do: Change.make(socket, &Tap.add(&1, tweak, n))

  defp discard(socket, tweak), do: Change.make(socket, &Tap.discard(&1, tweak))
end
