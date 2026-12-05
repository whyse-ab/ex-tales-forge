defmodule TalesForgeWeb.PageMetaTest do
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias TalesForgeWeb.PageMeta

  test "og:image is an absolute https URL of the card" do
    url = PageMeta.image_url()

    assert String.starts_with?(url, "https://")
    assert String.ends_with?(url, "/images/og-card.png")
    refute url =~ "localhost:4002"
  end

  test "the Open Graph card is a 1200×630 PNG" do
    path = Path.expand("../../priv/static/images/og-card.png", __DIR__)
    assert File.exists?(path)

    assert decode_png_size(File.read!(path)) == {:ok, {1200, 630}}
  end

  test "the document title is the site name alone, or Page · Tales Forge" do
    assert PageMeta.title(nil) == "Tales Forge"
    assert PageMeta.title("") == "Tales Forge"
    assert PageMeta.title("Tales Forge") == "Tales Forge"
    assert PageMeta.title("Sign in") == "Sign in · Tales Forge"
  end

  test "the front door tab title is exactly Tales Forge" do
    html = build_conn() |> get(~p"/") |> html_response(200)
    assert title_text(html) == "Tales Forge"

    {:ok, view, html} = live(build_conn(), ~p"/")
    assert title_text(html) == "Tales Forge"
    assert page_title(view) == "Tales Forge"
  end

  test "an inner page tab title is exactly Sign in · Tales Forge" do
    html = build_conn() |> get(~p"/sign-in") |> html_response(200)
    assert title_text(html) == "Sign in · Tales Forge"

    {:ok, view, html} = live(build_conn(), ~p"/sign-in")
    assert title_text(html) == "Sign in · Tales Forge"
    assert page_title(view) == "Sign in · Tales Forge"
  end

  test "a LiveView title update does not double the site name" do
    {:ok, view, _html} = live(build_conn(), ~p"/privacy")
    assert page_title(view) == "Privacy · Tales Forge"

    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, page_title: "Privacy"}}
    socket = TalesForgeWeb.AssignPageTitle.compose(socket)
    assert socket.assigns.page_title == "Privacy · Tales Forge"
    socket = TalesForgeWeb.AssignPageTitle.compose(socket)
    assert socket.assigns.page_title == "Privacy · Tales Forge"
  end

  test "a public page carries the tags, with an absolute https og:image" do
    html = build_conn() |> get(~p"/admin/login") |> html_response(200)

    assert html =~ ~s(property="og:title")
    assert html =~ ~s(property="og:description")
    assert html =~ "A fantasy world that keeps moving while you decide."
    assert html =~ ~s(property="og:type" content="website")
    assert html =~ ~s(name="twitter:card" content="summary_large_image")
    assert html =~ ~s(name="theme-color" content="#141920")

    [_, image] = Regex.run(~r/property="og:image" content="([^"]+)"/, html)
    assert String.starts_with?(image, "https://")
    assert String.ends_with?(image, "/images/og-card.png")

    [_, url] = Regex.run(~r/property="og:url" content="([^"]+)"/, html)
    assert String.starts_with?(url, "https://")
    assert url =~ "/admin/login"
  end

  test "robots.txt allows the public paths and disallows admin, play and new" do
    text = build_conn() |> get("/robots.txt") |> response(200)

    assert text =~ "Allow: /\n"
    assert text =~ "Allow: /sample\n"
    assert text =~ "Allow: /sign-in\n"
    assert text =~ "Disallow: /admin\n"
    assert text =~ "Disallow: /play\n"
    assert text =~ "Disallow: /new\n"
  end

  defp title_text(html) do
    [_, title] = Regex.run(~r/<title[^>]*>([^<]*)<\/title>/, html)
    title
  end

  # The IHDR width and height, so the test does not need an image library.
  defp decode_png_size(
         <<"\x89PNG\r\n\x1a\n", _length::32, "IHDR", width::32, height::32, _::binary>>
       ),
       do: {:ok, {width, height}}

  defp decode_png_size(_), do: :error
end
