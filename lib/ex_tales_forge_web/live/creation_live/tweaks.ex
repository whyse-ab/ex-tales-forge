defmodule TalesForgeWeb.CreationLive.Tweaks do
  @moduledoc """
  The player's tweaks on the creation page (`TalesForgeWeb.CreationSheet`), for
  `TalesForgeWeb.CreationLive`: the slider steps (`TalesForgeWeb.CreationLive.Sliding`:
  a − or + on a stat or an OCEAN scale, a key, a drag) and `tweak_discard`, which
  lets a parked tweak go. The draft keeps the net tweaks
  (`TalesForge.Characters.Creation.Adjustments`), saved with it
  (`TalesForgeWeb.CreationLive.Keep.store/3`), so a reload and Begin keep them.

  Tweaks work while the GM is thinking: its answer keeps them
  (`TalesForgeWeb.CreationLive.Queue.merge/3`).
  """
  import Phoenix.Component, only: [assign: 3]

  alias Phoenix.LiveView.Socket
  alias TalesForge.Characters.Creation.{Draft, Points, Tap, Tweaked}
  alias TalesForgeWeb.CreationLive.{Change, Sliding}

  @doc "Handles `tweak_discard` and the slider events. Any other event leaves the socket as it is."
  @spec handle(String.t(), map(), Socket.t()) :: Socket.t()
  def handle("tweak_discard", params, socket),
    do: Change.make(socket, &Tap.discard(&1, Tap.from_params(params)))

  def handle(event, params, socket), do: Sliding.handle(event, params, socket)

  @doc "The starting assigns for `draft`: its live numbers, parked tweaks, the budget and the stat range."
  @spec init(Socket.t(), Draft.t()) :: Socket.t()
  def init(socket, draft) do
    {_draft, sheet, parked} = Tweaked.settle(draft)

    socket
    |> assign(:sheet, sheet)
    |> assign(:parked, parked)
    |> assign(:budget, Points.of(draft))
    |> assign(:stat_range, Tweaked.stat_range(draft.adventure_id))
  end
end
