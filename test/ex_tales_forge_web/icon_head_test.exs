defmodule TalesForgeWeb.IconHeadTest do
  @moduledoc """
  Every favicon and Apple touch icon in the page head must exist under
  `priv/static` and sit on a path the endpoint is allowed to serve.
  """
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  @static_root Path.expand("../../priv/static", __DIR__)

  test "every head icon link on the front door and error pages is a real static file" do
    pages = [
      html_response(get(build_conn(), "/"), 200),
      html_response(get(build_conn(), "/nope"), 404),
      render_to_string(TalesForgeWeb.ErrorHTML, "500", "html", [])
    ]

    for html <- pages do
      hrefs = icon_hrefs(html)
      assert hrefs != [], "expected favicon and Apple touch icon links in the head"

      for href <- hrefs do
        assert String.starts_with?(href, "/"), href
        relative = String.trim_leading(href, "/")
        path = Path.join(@static_root, relative)
        assert File.exists?(path), "#{href} does not exist at #{path}"

        top = relative |> Path.split() |> hd()
        assert top in TalesForgeWeb.static_paths(), "#{href} is not under a static path"
      end
    end
  end

  test "the shipped icon files have the sizes the head and manifest ask for" do
    assert png_size("favicon-32.png") == {32, 32}
    assert png_size("app/apple-touch-icon.png") == {180, 180}
    assert png_size("app/icon-192.png") == {192, 192}
    assert png_size("app/icon-512.png") == {512, 512}
    assert File.exists?(Path.join(@static_root, "favicon.svg"))
    assert File.exists?(Path.join(@static_root, "favicon.ico"))
  end

  defp icon_hrefs(html) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("link[rel='icon'], link[rel='apple-touch-icon']")
    |> LazyHTML.attribute("href")
  end

  # The IHDR width and height, so the test does not need an image library.
  defp png_size(relative) do
    data = File.read!(Path.join(@static_root, relative))

    case data do
      <<"\x89PNG\r\n\x1a\n", _length::32, "IHDR", width::32, height::32, _::binary>> ->
        {width, height}

      _other ->
        flunk("#{relative} is not a PNG")
    end
  end
end
