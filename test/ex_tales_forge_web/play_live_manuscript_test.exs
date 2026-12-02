defmodule TalesForgeWeb.PlayLiveManuscriptTest do
  @moduledoc """
  The Living Manuscript skin is a per-player flag (`UI_MANUSCRIPT` for all,
  `UI_MANUSCRIPT_FOR` for listed GitHub logins). Off, the page frame is the one
  it was before; on, it only gains the `ui-manuscript` class. Not async: it
  sets environment variables.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias TalesForge.{GameSessions, UiManuscript}
  alias TalesForgeWeb.Layouts

  @shell "play-shell flex h-dvh flex-col overflow-y-auto lg:overflow-hidden"

  setup do
    saved = for name <- ~w(UI_MANUSCRIPT UI_MANUSCRIPT_FOR), do: {name, System.get_env(name)}
    Enum.each(saved, fn {name, _value} -> System.delete_env(name) end)

    on_exit(fn ->
      for {name, value} <- saved do
        if value, do: System.put_env(name, value), else: System.delete_env(name)
      end
    end)

    {:ok, session} =
      GameSessions.create_session(%{name: "Manuscript Valley", adventure_id: "tin_valley"})

    {:ok, session: session}
  end

  defp play_html(conn, session, login) do
    {:ok, view, html} =
      conn |> log_in_admin("#{login}@example.com", login: login) |> live(~p"/play/#{session.id}")

    {html, render(view)}
  end

  describe "skin off" do
    test "the shell class is exactly today's and the class appears nowhere", %{
      conn: conn,
      session: session
    } do
      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell}")
        refute page =~ "ui-manuscript"
      end
    end

    test "a login that is not on the list stays off while others are on", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "alva, fpahlen")

      {html, connected} = play_html(conn, session, "someone-else")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell}")
        refute page =~ "ui-manuscript"
      end
    end
  end

  describe "skin on" do
    test "a listed login gets the class on the shell and nothing else changes", %{
      conn: conn,
      session: session
    } do
      System.put_env("UI_MANUSCRIPT_FOR", "alva, FPahlen")

      {html, connected} = play_html(conn, session, "fpahlen")

      for page <- [html, connected] do
        assert page =~ ~s(class="#{@shell} ui-manuscript")
        assert length(Regex.scan(~r/ui-manuscript/, page)) == 1
      end
    end

    test "UI_MANUSCRIPT turns it on for every player", %{conn: conn, session: session} do
      System.put_env("UI_MANUSCRIPT", "on")

      {html, _connected} = play_html(conn, session, "someone-else")

      assert html =~ ~s(class="#{@shell} ui-manuscript")
    end
  end

  describe "Layouts.play/1" do
    test "the class is off by default and on with ui_manuscript" do
      assigns = %{}
      default = rendered_to_string(~H"<Layouts.play flash={%{}}>x</Layouts.play>")
      assert default =~ ~s(class="#{@shell}")
      refute default =~ "ui-manuscript"

      assigns = %{on: true}

      on =
        rendered_to_string(~H"<Layouts.play flash={%{}} ui_manuscript={@on}>x</Layouts.play>")

      assert on =~ ~s(class="#{@shell} ui-manuscript")
    end
  end

  describe "UiManuscript.enabled?/1" do
    test "no login, no list: off" do
      refute UiManuscript.enabled?(nil)
      refute UiManuscript.enabled?("fpahlen")
    end

    test "matches a login in the list, ignoring case and spaces" do
      System.put_env("UI_MANUSCRIPT_FOR", " Alva ,FPahlen,, ")

      assert UiManuscript.enabled?("fpahlen")
      assert UiManuscript.enabled?("ALVA")
      refute UiManuscript.enabled?("fpahlen2")
      refute UiManuscript.enabled?("")
      refute UiManuscript.enabled?(nil)
    end

    test "UI_MANUSCRIPT on, true or 1 is on for everyone, anything else is off" do
      for on <- ~w(on true 1) do
        System.put_env("UI_MANUSCRIPT", on)
        assert UiManuscript.enabled?(nil)
      end

      System.put_env("UI_MANUSCRIPT", "off")
      refute UiManuscript.enabled?("fpahlen")
    end
  end
end
