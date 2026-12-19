defmodule TalesForgeWeb.AdminLive.RemovedPagesTest do
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias TalesForgeWeb.AdminSections

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  test "the playtest runs and code heat pages answer 404", %{conn: conn} do
    for path <- ["/admin/play/runs", "/admin/play/runs/1", "/admin/operate/code-heat"] do
      assert conn |> get(path) |> response(404)
    end
  end

  test "the admin nav has no entries for the removed pages", %{conn: conn} do
    paths = for section <- AdminSections.sections(), item <- section.items, do: item.path
    refute "/admin/play/runs" in paths
    refute "/admin/operate/code-heat" in paths

    {:ok, _view, html} = live(conn, ~p"/admin")
    refute html =~ "/admin/play/runs"
    refute html =~ "/admin/operate/code-heat"
  end

  test "the costs page still renders", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/admin/operate/costs")
    assert has_element?(view, "div.admin-shell")
  end
end
