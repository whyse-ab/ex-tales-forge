defmodule TalesForgeWeb.ErrorPages do
  @moduledoc """
  The branded 404 and 500 pages, in the Living Manuscript skin: a parchment
  card in the room, one heading, one way out. They use no database and no
  required assigns, so the 500 page still renders when the app is broken.
  """
  use TalesForgeWeb, :html

  alias TalesForgeWeb.PageMeta

  def render("404.html", assigns), do: not_found(assigns)
  def render("500.html", assigns), do: blocked(assigns)

  def render(template, _assigns),
    do: Phoenix.Controller.status_message_from_template(template)

  def not_found(assigns) do
    page(Map.put(assigns, :kind, :not_found))
  end

  def blocked(assigns) do
    page(Map.put(assigns, :kind, :blocked))
  end

  defp page(assigns) do
    {heading, body, title} = copy(assigns.kind)
    path = PageMeta.request_path(assigns)

    assigns = %{
      heading: heading,
      body: body,
      title: PageMeta.title(title),
      description: PageMeta.description(body),
      image: PageMeta.image_url(),
      url: PageMeta.page_url(path),
      theme: PageMeta.theme_color(),
      __changed__: %{}
    }

    ~H"""
    <!DOCTYPE html>
    <html lang="en" data-theme="dark">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
        <title>{@title}</title>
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
        <link rel="icon" href="/favicon.ico" sizes="any" />
        <link rel="stylesheet" href="/assets/css/app.css" />
      </head>
      <body class="ui-manuscript ms-error">
        <main class="ms-error-card">
          <a class="ms-error-brand" href="/">Tales Forge</a>
          <h1>{@heading}</h1>
          <p>{@body}</p>
          <a class="ms-error-btn" href="/">Back to the front door</a>
        </main>
      </body>
    </html>
    """
  end

  defp copy(:not_found) do
    {"This road leads nowhere",
     "The page you were looking for isn't on the map. It may have moved, or it never existed.",
     "Lost the road"}
  end

  defp copy(:blocked) do
    {"The road is blocked",
     "We couldn't open this page. Go back to the front door, or try again in a moment.",
     "The road is blocked"}
  end
end
