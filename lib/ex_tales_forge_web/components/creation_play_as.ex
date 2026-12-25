defmodule TalesForgeWeb.CreationPlayAs do
  @moduledoc "The Play as choice on the creation page, for an adventure with a pre-made player character (#1268)."
  use TalesForgeWeb, :live_component

  alias TalesForgeWeb.CreationLive.Premade

  @impl true
  def update(assigns, socket), do: {:ok, assign(socket, assigns)}

  @impl true
  def handle_event("play_as_premade", _params, %{assigns: %{beginning: true}} = socket),
    do: {:noreply, socket}

  def handle_event("play_as_premade", _params, socket),
    do: {:noreply, Premade.begin(socket, socket.assigns.owner)}

  @impl true
  def render(assigns) do
    ~H"""
    <span class="ms-creation-play-as">
      <button
        :if={@premade}
        type="button"
        id={@id <> "-button"}
        class="play-label ms-creation-continue"
        phx-click="play_as_premade"
        phx-target={@myself}
      >
        Play as {@premade["name"]}
      </button>
    </span>
    """
  end
end
