defmodule TalesForgeWeb.UnauthenticatedAIEventsTest do
  @moduledoc """
  No unauthenticated LiveView event may start an AI call. Every LiveView under
  `lib/ex_tales_forge_web/live` is mounted signed out, through its route or with
  `live_isolated/3` when it has none. A LiveView a visitor can mount gets each of
  its `handle_event` events. The test fails when an event adds a row to
  `oban_jobs`, `game_sessions` or `ai_calls`, or crashes the LiveView.

  A LiveView that refuses the signed-out mount takes no events.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @fix "Require a signed-in viewer: add `on_mount {TalesForgeWeb.AdminLive.Hooks, :require_player}` " <>
         "(or `use TalesForgeWeb, :live_view`), or return early when `socket.assigns.viewer` is nil."

  test "no LiveView event a signed-out visitor can send starts an AI call" do
    mounted = for mod <- live_views(), {:ok, view} <- [signed_out_view(mod)], do: {mod, view}
    assert Enum.any?(mounted, fn {mod, _} -> mod == TalesForgeWeb.HomeLive end)

    for {mod, view} <- mounted do
      before = counts()
      for event <- events(mod), do: send_event(mod, view, event)

      assert counts() == before,
             "#{inspect(mod)} wrote rows for a signed-out visitor (oban_jobs, game_sessions, ai_calls). #{@fix}"
    end
  end

  defp send_event(mod, view, event) do
    render_hook(view, event, %{})
  catch
    :exit, reason ->
      flunk("#{inspect(mod)} event #{event} crashed: #{inspect(reason)}. #{@fix}")
  end

  defp live_views do
    for file <- Path.wildcard("lib/ex_tales_forge_web/live/**/*.ex"),
        [_, name] <- Regex.scan(~r/^defmodule ([\w.]+) do/m, File.read!(file)),
        mod = Module.concat([name]),
        Code.ensure_loaded?(mod),
        function_exported?(mod, :__live__, 0),
        uniq: true,
        do: mod
  end

  # `{:ok, view}` when a signed-out visitor can mount the LiveView, else `:refused`.
  defp signed_out_view(mod) do
    result =
      case route_for(mod) do
        nil -> live_isolated(build_conn(), mod, session: %{})
        path -> live(build_conn(), path)
      end

    case result do
      {:ok, view, _html} -> {:ok, view}
      _refused -> :refused
    end
  rescue
    _ -> :refused
  catch
    _, _ -> :refused
  end

  defp route_for(mod) do
    Enum.find_value(TalesForgeWeb.Router.__routes__(), fn route ->
      with true <- route.plug == Phoenix.LiveView.Plug,
           {^mod, _, _, _} <- route.metadata[:phoenix_live_view],
           false <- String.contains?(route.path, ":") do
        route.path
      else
        _ -> nil
      end
    end)
  end

  defp events(mod) do
    source = mod.module_info(:compile)[:source] |> File.read!()
    for [_, name] <- Regex.scan(~r/def handle_event\(\s*"([^"]+)"/, source), uniq: true, do: name
  end

  defp counts do
    {Repo.aggregate(Oban.Job, :count), Repo.aggregate(GameSession, :count),
     Repo.aggregate(AICall, :count)}
  end
end
