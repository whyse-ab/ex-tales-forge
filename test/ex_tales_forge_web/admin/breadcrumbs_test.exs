defmodule TalesForgeWeb.AdminBreadcrumbsTest do
  @moduledoc """
  Every admin page shows the breadcrumbs, Admin > Section > Page
  (`TalesForgeWeb.Layouts.admin_breadcrumbs/1`), drawn from the regroup's
  section map (`TalesForgeWeb.AdminSections.breadcrumbs/2`).
  """
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  alias TalesForge.Characters.People

  alias TalesForgeWeb.AdminSections

  # The admin LiveView routes without path params; the ones with params are
  # covered by `@with_params` below, each with the record it needs.
  defp admin_live_paths do
    TalesForgeWeb.Router
    |> Phoenix.Router.routes()
    |> Enum.filter(&(&1.plug == Phoenix.LiveView.Plug and String.starts_with?(&1.path, "/admin")))
    |> Enum.map(& &1.path)
    # The login page has no admin shell; LiveDashboard (telemetry) is a
    # third-party page with its own header.
    |> Enum.reject(&(&1 == "/admin/login" or String.starts_with?(&1, "/admin/operate/telemetry")))
  end

  defp assert_crumbs(conn, path) do
    {:ok, view, _html} = live(conn, path)
    assert has_element?(view, "#admin-breadcrumbs ol li"), path
    assert has_element?(view, "#admin-breadcrumbs [aria-current=page]"), path
  end

  test "every admin LiveView without params renders the breadcrumbs", %{conn: conn} do
    conn = log_in_admin(conn)
    paths = admin_live_paths() |> Enum.reject(&String.contains?(&1, ":"))
    paths = Enum.reject(paths, &String.contains?(&1, "*"))
    assert "/admin" in paths
    assert length(paths) >= 4

    for path <- paths do
      assert_crumbs(conn, path)
    end
  end

  test "every admin LiveView with params renders the breadcrumbs", %{conn: conn} do
    conn = log_in_admin(conn)
    {:ok, session} = TalesForge.Game.Sessions.create_session(%{name: "Crumbs"})
    [npc | _] = People.list(session.id)

    paths = %{
      "/admin/play/conversations/:id" =>
        "/admin/play/conversations/#{conversation(hd(TalesForge.AdventureIds.character_ids()), Enum.at(TalesForge.AdventureIds.character_ids(), 1))}",
      "/admin/play/conversations/rounds/:id" =>
        "/admin/play/conversations/rounds/#{round(hd(TalesForge.AdventureIds.character_ids()), Enum.at(TalesForge.AdventureIds.character_ids(), 1))}",
      "/admin/play/sessions/:id" => "/admin/play/sessions/#{session.id}",
      "/admin/play/sessions/:id/characters" => "/admin/play/sessions/#{session.id}/characters",
      "/admin/play/sessions/:id/characters/:character_id" =>
        "/admin/play/sessions/#{session.id}/characters/#{npc.npc_id}",
      "/admin/play/sessions/:id/turns" => "/admin/play/sessions/#{session.id}/turns",
      "/admin/play/sessions/:id/turns/:n" => "/admin/play/sessions/#{session.id}/turns/1"
    }

    with_params = Enum.filter(admin_live_paths(), &String.contains?(&1, [":", "*"]))

    for route <- with_params do
      path = Map.get(paths, route) || flunk("add an example path for #{route} to this test")
      assert_crumbs(conn, path)
    end
  end

  test "the admin home has its breadcrumb back", %{conn: conn} do
    {:ok, view, _html} = live(log_in_admin(conn), ~p"/admin")
    assert has_element?(view, "#admin-breadcrumbs [aria-current=page]", "Admin")
  end

  test "a section page: Admin > Section > Page, with links up", %{conn: conn} do
    {:ok, view, _html} = live(log_in_admin(conn), ~p"/admin/operate/costs")
    assert has_element?(view, ~s(#admin-breadcrumbs a[href="/admin"]), "Admin")

    assert has_element?(
             view,
             ~s(#admin-breadcrumbs a[href="/admin#section-operate"]),
             "Operate"
           )

    assert has_element?(view, "#admin-breadcrumbs [aria-current=page]", "Costs")
  end

  test "every nav key has a section and a label for its crumb" do
    for section <- AdminSections.sections(), item <- section.items, key = item[:key] do
      assert [{"Admin", "/admin"}, {_, "/admin#section-" <> _}, {label, nil}] =
               AdminSections.breadcrumbs(key)

      assert String.starts_with?(item.label, label)
    end
  end

  defp conversation(a, b) do
    {:ok, c} =
      TalesForge.Ops.Conversations.start(%{
        "adventure_id" => "tin_valley",
        "character_a" => a,
        "character_b" => b
      })

    c.id
  end

  defp round(a, b) do
    {:ok, r} =
      TalesForge.Ops.Conversations.start_round(%{
        "adventure_id" => TalesForge.AdventureIds.adventure_id(),
        "character_a" => a,
        "character_b" => b,
        "version_a" => "authored",
        "version_b" => "new",
        "version_b_name" => "Crumbs variant"
      })

    r.id
  end
end
