defmodule TalesForgeWeb.CreationLive.Sliding do
  @moduledoc """
  The steps of a creation-page slider (`TalesForgeWeb.CreationSlider`), for
  `TalesForgeWeb.CreationLive.Tweaks`: a tap on a stat's − or + (`stat_step`)
  lowers or raises its point-buy base by one, a tap on an OCEAN scale's − or +
  (`ocean_nudge`) moves its marker one step. The keys of a slider
  (`slider_key`: arrows one step, Home and End to the end it can reach) and a
  drag (`slider_to`: to the value let go on) make the same steps.

  A step that would not hold now (a stat out of range, no point left to
  raise with, a marker past an end, or nothing derived yet) does nothing. The
  steps are kept through `TalesForgeWeb.CreationLive.Change`: a stale save
  makes them again on the fresh row.
  """
  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.Tap.Many
  alias TalesForgeWeb.CreationLive.Change

  @dirs %{"up" => :up, "down" => :down}
  @far 20

  @doc "Handles the slider events. Any other event leaves the socket as it is."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle("stat_step", %{"stat" => stat, "dir" => d}, socket),
    do: step(socket, {:stat, stat}, d)

  def handle("ocean_nudge", %{"trait" => t, "dir" => d}, socket), do: step(socket, {:ocean, t}, d)

  def handle("slider_key", %{"kind" => kind, "id" => id, "key" => key}, socket),
    do: key(socket, target(kind, id), key)

  def handle("slider_to", %{"kind" => kind, "id" => id, "value" => value}, socket)
      when is_integer(value),
      do: to_value(socket, target(kind, id), value)

  def handle(_event, _params, socket), do: socket

  # A slider is a stat's final number or an OCEAN trait's; `nil` for anything else.
  defp target("stat", stat), do: {:stat, stat}
  defp target("ocean", trait), do: {:ocean, trait}
  defp target(_kind, _id), do: nil

  defp key(socket, target, key) when target != nil do
    case key do
      k when k in ~w(ArrowRight ArrowUp) -> step(socket, target, "up")
      k when k in ~w(ArrowLeft ArrowDown) -> step(socket, target, "down")
      "End" -> move(socket, target, {:up, @far})
      "Home" -> move(socket, target, {:down, @far})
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
      value > now -> move(socket, target, {:up, value - now})
      value < now -> move(socket, target, {:down, now - value})
      true -> socket
    end
  end

  defp to_value(socket, _target, _value), do: socket

  defp step(socket, target, dir) when is_map_key(@dirs, dir),
    do: move(socket, target, {Map.fetch!(@dirs, dir), 1})

  defp step(socket, _target, _dir), do: socket

  defp move(%{assigns: %{sheet: %{}}} = socket, {kind, id}, {dir, n})
       when kind in [:stat, :ocean],
       do: Change.make(socket, &Many.add(&1, tweak(kind, id, dir), n))

  defp move(socket, _target, _steps), do: socket

  defp tweak(:stat, stat, :up), do: {:raise, stat}
  defp tweak(:stat, stat, :down), do: {:lower, stat}
  defp tweak(:ocean, trait, dir), do: {:nudge, trait, dir}
end
