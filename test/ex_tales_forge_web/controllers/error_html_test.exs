defmodule TalesForgeWeb.ErrorHTMLTest do
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  test "renders 404.html" do
    html = render_to_string(TalesForgeWeb.ErrorHTML, "404", "html", [])

    assert html =~ "This road leads nowhere"
    assert html =~ "Back to the front door"
    assert html =~ "on the map"
    refute html =~ "Not Found"
    refute html =~ "A fantasy world that keeps moving"
    refute_banned(html)
  end

  test "renders 500.html" do
    html = render_to_string(TalesForgeWeb.ErrorHTML, "500", "html", [])

    assert html =~ "The road is blocked"
    assert html =~ "Back to the front door"
    refute html =~ "Internal Server Error"
    refute html =~ "A fantasy world that keeps moving"
    refute_banned(html)
  end

  test "a request to a missing page returns the branded 404" do
    conn = get(build_conn(), "/nope")
    html = html_response(conn, 404)

    assert html =~ "This road leads nowhere"
    assert html =~ ~s(href="/")
    assert html =~ "Back to the front door"
    assert html =~ "ui-manuscript"
  end

  test "the 500 page renders with no assigns" do
    html = render_to_string(TalesForgeWeb.ErrorHTML, "500", "html", [])
    assert html =~ "The road is blocked"
    assert html =~ "og:image"
  end

  test "unknown HTML status names stay plain text" do
    assert TalesForgeWeb.ErrorHTML.render("403.html", %{}) == "Forbidden"
  end

  defp refute_banned(html) do
    for banned <- ["BEAM", "LiveView", "LLM", "prompt", "d20", "AI-powered"] do
      refute html =~ banned
    end
  end
end
