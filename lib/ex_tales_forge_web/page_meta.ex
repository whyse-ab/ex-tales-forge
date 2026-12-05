defmodule TalesForgeWeb.PageMeta do
  @moduledoc """
  Titles, descriptions and absolute Open Graph URLs for every HTML page.

  `og:image` and `og:url` always use `https`, built from the endpoint host, so
  they follow `PHX_HOST` (fly.dev today, the public domain after that PR) and
  are never hard-coded.
  """
  use TalesForgeWeb, :html

  @default_title "Tales Forge"
  @default_description "A fantasy world that keeps moving while you decide."
  @theme_color "#141920"
  @image_path "/images/og-card.png"

  @doc "The site name, used when a page has no title of its own."
  @spec default_title() :: String.t()
  def default_title, do: @default_title

  @doc "The default one-sentence description (the pitch)."
  @spec default_description() :: String.t()
  def default_description, do: @default_description

  @doc "The browser chrome colour (the dark room)."
  @spec theme_color() :: String.t()
  def theme_color, do: @theme_color

  @doc "The document title: `Page · Tales Forge`, or just `Tales Forge`."
  @spec title(String.t() | nil) :: String.t()
  def title(page) when is_binary(page) and page != "" and page != @default_title,
    do: page <> " · " <> @default_title

  def title(_), do: @default_title

  @doc "The page description, or the pitch when none is set."
  @spec description(String.t() | nil) :: String.t()
  def description(text) when is_binary(text) and text != "", do: text
  def description(_), do: @default_description

  @doc "Absolute `https` URL of the Open Graph card."
  @spec image_url() :: String.t()
  def image_url, do: absolute(@image_path)

  @doc "Absolute `https` URL of `path` on this endpoint."
  @spec page_url(String.t()) :: String.t()
  def page_url(path \\ "/"), do: absolute(path)

  @doc "The request path from layout assigns, or `/` when there is no conn."
  @spec request_path(map()) :: String.t()
  def request_path(%{conn: %{request_path: path}}) when is_binary(path) and path != "",
    do: path

  def request_path(_), do: "/"

  attr :page_title, :string, default: nil
  attr :page_description, :string, default: nil
  attr :path, :string, default: "/"

  @doc "The description, Open Graph, Twitter and canonical tags for the root layout."
  def tags(assigns) do
    assigns =
      assign(assigns,
        title: assigns[:page_title] || @default_title,
        description: description(assigns[:page_description]),
        url: page_url(assigns[:path] || "/"),
        image: image_url(),
        theme: @theme_color
      )

    ~H"""
    <meta name="description" content={@description} />
    <meta property="og:title" content={@title} />
    <meta property="og:description" content={@description} />
    <meta property="og:type" content="website" />
    <meta property="og:url" content={@url} />
    <meta property="og:image" content={@image} />
    <meta name="twitter:card" content="summary_large_image" />
    <meta name="twitter:image" content={@image} />
    <meta name="theme-color" content={@theme} />
    <link rel="canonical" href={@url} />
    """
  end

  defp absolute(path) do
    path = if String.starts_with?(path, "/"), do: path, else: "/" <> path
    uri = URI.parse(TalesForgeWeb.Endpoint.url())

    %{uri | scheme: "https", port: 443, path: path, query: nil, fragment: nil}
    |> URI.to_string()
  end
end
