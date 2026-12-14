defmodule TalesForgeWeb.AdminLive.CodeHeatLiveTest do
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Ops.Maintenance.CodeHeat
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall
  alias TalesForgeWeb.AdminLive.CodeHeatLive

  setup %{conn: conn} do
    on_exit(fn ->
      Application.delete_env(:ex_tales_forge, CodeHeat)
      Application.delete_env(:ex_tales_forge, :app_name)
    end)

    {:ok, conn: log_in_admin(conn)}
  end

  defp seed do
    now = DateTime.utc_now()

    {:ok, _} =
      CodeHeat.save(
        %{
          {TalesForge.AI.Jev.Intent, :read, 2} => {40, 2_500_000},
          {TalesForge.Ops.Admin.AppRole, :role, 1} => {90_000, 45_000},
          {TalesForge.Ops.Admin.AppRole, :playtest?, 1} => {1_200_000, 30_000}
        },
        %CodeHeat.Sample{started_at: DateTime.add(now, -1, :hour), ended_at: now, modules: 3}
      )
  end

  test "admin only" do
    for conn <- [build_conn(), log_in_non_member(build_conn())] do
      assert redirected_to(get(conn, ~p"/admin/operate/code-heat")) =~ "/admin/login"
    end
  end

  test "in the Operate nav; no sample yet; off on this app", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/admin/operate/code-heat")

    assert has_element?(
             view,
             ~s(#admin-nav a[href="/admin/operate/code-heat"][aria-current="page"])
           )

    assert has_element?(view, "#code-heat-empty")
    assert has_element?(view, "#code-heat-off", "not running")
    assert html =~ "0 AI calls in the last 24 hours"
    refute html =~ "$"
  end

  test "no sample in the last 24 hours: says so and disables the filters", %{conn: conn} do
    now = DateTime.utc_now()

    {:ok, _} =
      CodeHeat.save(%{}, %CodeHeat.Sample{
        started_at: DateTime.add(now, -26, :hour),
        ended_at: DateTime.add(now, -25, :hour),
        modules: 1
      })

    {:ok, view, html} = live(conn, ~p"/admin/operate/code-heat")

    assert has_element?(view, "#code-heat-empty", "There is no sample in the last 24 hours.")
    assert html =~ "A task writes one sample each hour. The map shows the last 24 hours."
    refute html =~ "first sample comes"
    assert has_element?(view, "#code-heat-filters fieldset[disabled]")
    refute has_element?(view, "#code-heat-legend")
  end

  test "is on when enabled, including on production", %{conn: conn} do
    Application.put_env(:ex_tales_forge, CodeHeat, enabled: true)
    Application.put_env(:ex_tales_forge, :app_name, "tales-forge")
    seed()
    {:ok, view, _html} = live(conn, ~p"/admin/operate/code-heat")
    refute has_element?(view, "#code-heat-off")
    assert has_element?(view, "#code-heat-map")
  end

  test "shows the heat map with filters, hot spots and AI calls without money", %{conn: conn} do
    Application.put_env(:ex_tales_forge, CodeHeat, enabled: true)
    seed()

    Repo.insert!(%AICall{
      model: "m",
      status: "ok",
      call_type: "jev",
      purpose: "intent",
      latency_ms: 1500,
      cost_micro_usd: 123_456
    })

    {:ok, view, html} = live(conn, ~p"/admin/operate/code-heat")
    refute has_element?(view, "#code-heat-off")
    assert has_element?(view, "#code-heat-sample", "1 sample from")
    assert has_element?(view, "#code-heat-sample", "3 modules, 3 functions")
    assert has_element?(view, "#tile-TalesForge-AI-Jev-Intent[data-hot=true]", "AI")
    assert has_element?(view, "#code-heat-hot", "TalesForge.AI.Jev.Intent")
    assert has_element?(view, "#ai-jev-intent", "1.5 s")
    assert has_element?(view, "#ai-card-jev-intent", "1.5 s")
    assert has_element?(view, "#code-heat-legend #legend-step-5", "Step 5")
    assert has_element?(view, "#tile-TalesForge-AI-Jev-Intent[data-step=\"5\"]", "2.5 s total")
    assert has_element?(view, "#tile-TalesForge-AI-Jev-Intent", "Hot")
    refute has_element?(view, "#code-heat-filters fieldset[disabled]")
    refute html =~ "$"
    refute html =~ "0.12"

    view
    |> form("#code-heat-filters", %{
      level: "function",
      metric: "calls",
      module: "approle",
      min: "100000"
    })
    |> render_change()

    assert_patch(view)
    assert has_element?(view, "#tile-TalesForge-Ops-Admin-AppRole-playtest-1", "1.2M calls")
    refute has_element?(view, "#tile-TalesForge-Ops-Admin-AppRole-role-1")
    refute has_element?(view, "#tile-TalesForge-AI-Jev-Intent-read-2")

    {:ok, view, _html} = live(conn, ~p"/admin/operate/code-heat?level=app&metric=avg&min=x")
    assert has_element?(view, "#tile-ex_tales_forge")
  end

  test "below sm only the AI cards show, and a long purpose breaks after an underscore",
       %{conn: conn} do
    Application.put_env(:ex_tales_forge, CodeHeat, enabled: true)
    seed()

    Repo.insert!(%AICall{
      model: "m",
      status: "ok",
      call_type: "llm",
      purpose: "npc_reaction",
      latency_ms: 900
    })

    {:ok, view, html} = live(conn, ~p"/admin/operate/code-heat")
    assert has_element?(view, "#code-heat-ai-cards.sm\\:hidden")
    assert has_element?(view, "#code-heat-ai-table-wrap.hidden.sm\\:block #code-heat-ai-table")
    assert html =~ ~r/npc_<wbr[^>]*>reaction/
    refute html =~ "break-all font-mono\">npc"
  end

  test "format_us/1" do
    assert CodeHeatLive.format_us(12) == "12 µs"
    assert CodeHeatLive.format_us(1.25) == "1.3 µs"
    assert CodeHeatLive.format_us(2500) == "2.5 ms"
    assert CodeHeatLive.format_us(2_500_000) == "2.5 s"
  end

  doctest CodeHeatLive, only: [tile_title: 1]

  test "the tooltip uses the tile format, not raw microseconds" do
    tile = %{label: "IntentJev.read/2", calls: 40, time_us: 6_570_000, heat: 0.8912}
    assert CodeHeatLive.tile_title(tile) == "IntentJev.read/2: 40 calls, 6.57 s total, heat 0.89"
  end
end
