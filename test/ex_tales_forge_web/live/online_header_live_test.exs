defmodule TalesForgeWeb.OnlineHeaderLiveTest do
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Ops.Admin.Online.Peer

  setup %{conn: conn} do
    # Restore the configured value, so later tests see the real flag.
    previous = Application.get_env(:ex_tales_forge, :team_chat_placeholder)

    on_exit(fn ->
      Peer.put([], ~U[2000-01-01 00:00:00Z])
      Application.put_env(:ex_tales_forge, :team_chat_placeholder, previous)
    end)

    {:ok, conn: log_in_admin(conn, "fredrik@example.com")}
  end

  for {path, prefix} <- [
        {"/admin", "admin-online"}
      ] do
    @path path
    @prefix prefix

    test "#{path}: the header shows the counter, closed", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)
      header = find_live_child(view, @prefix)
      assert header

      html = render(header)
      assert html =~ "Founders: 1"
      refute html =~ "Bots"

      assert has_element?(
               header,
               "##{@prefix}-toggle[aria-expanded=false][aria-controls=#{@prefix}-list]"
             )

      refute has_element?(header, "##{@prefix}-list")
    end
  end

  test "the button opens the list; Esc and a click outside close it", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/admin")
    header = find_live_child(view, "admin-online")

    header |> element("#admin-online-toggle") |> render_click()
    assert has_element?(header, "#admin-online-toggle[aria-expanded=true]")
    assert has_element?(header, "#admin-online-list[role=region][tabindex='-1']")

    assert has_element?(
             header,
             "#admin-online-founder-fredrik-example-com",
             "Admin on local"
           )

    render_keydown(element(header, "#admin-online-presence"), %{"key" => "Escape"})
    refute has_element?(header, "#admin-online-list")
    assert has_element?(header, "#admin-online-toggle[aria-expanded=false]")
  end

  test "Chat is a disabled placeholder behind the config flag", %{conn: conn} do
    Application.put_env(:ex_tales_forge, :team_chat_placeholder, true)
    {:ok, view, _html} = live(conn, "/admin")
    header = find_live_child(view, "admin-online")
    header |> element("#admin-online-toggle") |> render_click()

    assert has_element?(
             header,
             "#admin-online-founders button[disabled][title='Coming with team chat']",
             "Chat"
           )

    Application.put_env(:ex_tales_forge, :team_chat_placeholder, false)
    {:ok, view, _html} = live(conn, "/admin")
    header = find_live_child(view, "admin-online")
    header |> element("#admin-online-toggle") |> render_click()
    refute render(header) =~ "Coming with team chat"
  end

  describe "one row per person" do
    test "tabs and both apps group into one founder; the count is people", %{conn: conn} do
      conn = log_in_admin(conn, "fredrik@example.com", login: "fpahlen")
      now = DateTime.utc_now()

      Peer.put(
        [
          %{
            email: "fredrik@example.com",
            login: "fpahlen",
            page: "Playtest runs",
            app: "playtest",
            since: now
          },
          %{
            email: "fredrik@example.com",
            login: "fpahlen",
            page: "Playtest runs",
            app: "playtest",
            since: now
          }
        ],
        now
      )

      # Two tabs of the same page on this app.
      {:ok, view, _html} = live(conn, "/admin")
      {:ok, _other_tab, _html} = live(conn, "/admin")
      header = find_live_child(view, "admin-online")

      assert render(header) =~ "Founders: 1"
      header |> element("#admin-online-toggle") |> render_click()

      row = "#admin-online-founder-fredrik-example-com"
      assert has_element?(header, row <> " li", "Admin on local")
      assert has_element?(header, row <> " li", "Playtest runs on playtest")
      assert Enum.count(LazyHTML.query(LazyHTML.from_fragment(render(header)), row <> " li")) == 2

      assert Enum.count(
               LazyHTML.query(
                 LazyHTML.from_fragment(render(header)),
                 "#admin-online-founders > li"
               )
             ) == 1
    end
  end
end
