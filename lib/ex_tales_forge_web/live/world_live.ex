defmodule TalesForgeWeb.WorldLive do
  @moduledoc """
  `/worlds/:world`: the frontispiece of a playable world, listing its offered
  adventures. Unknown or `coming_soon` world ids redirect to `/` with a
  flash notice.
  """

  use TalesForgeWeb, :public_live_view

  on_mount {TalesForgeWeb.AdminLive.Hooks, :require_player}

  import TalesForgeWeb.WorldComponents

  alias TalesForge.World

  @impl true
  def mount(%{"world" => world_id}, _session, socket) do
    case World.fetch_world(world_id) do
      {:ok, %{status: :playable} = world} ->
        {:ok,
         assign(socket,
           page_title: world.name,
           world: world,
           adventures: World.world_adventures(world.id)
         )}

      {:ok, %{status: :coming_soon} = world} ->
        {:ok,
         socket
         |> put_flash(:info, "#{world.name} is coming soon.")
         |> push_navigate(to: ~p"/")}

      :error ->
        {:ok,
         socket
         |> put_flash(:error, "That road isn't on the map yet.")
         |> push_navigate(to: ~p"/")}
    end
  end

  @impl true
  def render(assigns), do: ~H"<.world_page {assigns} />"
end
