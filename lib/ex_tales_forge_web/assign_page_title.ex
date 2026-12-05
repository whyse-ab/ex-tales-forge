defmodule TalesForgeWeb.AssignPageTitle do
  @moduledoc """
  Builds the full document title on the server through `PageMeta.title/1`.
  Attached from every `live_session` so a `page_title` assign is already the
  tab title, and LiveView's `putTitle` does not need a suffix.
  """

  alias TalesForgeWeb.PageMeta

  @callback on_mount(term(), map(), map(), Phoenix.LiveView.Socket.t()) ::
              {:cont, Phoenix.LiveView.Socket.t()} | {:halt, Phoenix.LiveView.Socket.t()}

  @behaviour __MODULE__

  # handle_params hooks are only allowed on a root LiveView mounted at the router.
  @impl true
  def on_mount(:compose, _params, _session, %{router: nil} = socket), do: {:cont, socket}

  def on_mount(:compose, _params, _session, %{parent_pid: pid} = socket) when is_pid(pid),
    do: {:cont, socket}

  def on_mount(:compose, _params, _session, %{sticky?: true} = socket), do: {:cont, socket}

  def on_mount(:compose, _params, _session, socket) do
    {:cont,
     Phoenix.LiveView.attach_hook(socket, :compose_page_title, :handle_params, fn _params,
                                                                                  _uri,
                                                                                  socket ->
       {:cont, compose(socket)}
     end)}
  end

  @doc false
  def compose(socket) do
    page = socket.assigns[:page_title]
    title = full_title(page)
    if page == title, do: socket, else: Phoenix.Component.assign(socket, :page_title, title)
  end

  # PageMeta.title/1 is not idempotent, so a second compose (or an already
  # suffixed assign) must not add the site name again.
  defp full_title(page) when is_binary(page) and page != "" do
    title = PageMeta.title(page)
    suffix = " · " <> PageMeta.default_title()
    if String.ends_with?(page, suffix), do: page, else: title
  end

  defp full_title(_), do: PageMeta.default_title()
end
