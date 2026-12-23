defmodule TalesForgeWeb.WorldLiveTest do
  use TalesForgeWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "signed-out visitor is sent to /sign-in", %{conn: conn} do
    assert conn |> get(~p"/worlds/merovingia") |> redirected_to() =~ "/sign-in"
  end

  test "renders the Merovingia frontispiece with tales and placeholder", %{conn: conn} do
    {:ok, view, html} = conn |> log_in_admin() |> live(~p"/worlds/merovingia")

    assert has_element?(view, ~s(#back-to-worlds[href="/"]), "All Worlds")
    assert has_element?(view, ~s(img[src="/images/prologue/tin_valley/the_narrows.webp"]))
    assert html =~ "WORLD · MEROVINGIA"
    assert has_element?(view, "h1", "Merovingia")
    assert html =~ "Iron, mud, and a fragile balance of power."
    assert html =~ "Power here rests on thin ice."

    for pill <- ["Rare, costly magic", "Human factions", "Hard choices"] do
      assert has_element?(view, ".ms-world-pills span", pill)
    end

    assert has_element?(view, ".ms-world-how", "How it plays")

    assert has_element?(
             view,
             ".ms-world-how",
             "No dialogue trees—write what you do, and the world pushes back."
           )

    assert html =~ "TALES IN MEROVINGIA"
    assert has_element?(view, "#adventure-tin_valley", "Swords of Tin Valley")

    assert has_element?(
             view,
             ~s(#adventure-tin_valley img[src="/images/prologue/tin_valley/valley_inn_doorway.webp"])
           )

    assert has_element?(
             view,
             "#adventure-tin_valley",
             "Escort a widows' mine through a winter squeeze before the Miners Guild takes it cheap."
           )

    assert has_element?(view, ~s(#begin-tin_valley[href="/new/tin_valley"]), "Begin tale")
    assert has_element?(view, "#more-tales-placeholder", "More tales in Merovingia")

    assert has_element?(
             view,
             "#more-tales-placeholder",
             "New adventures in the valleys and passes of Merovingia are in the forge."
           )
  end

  test "coming_soon world redirects to / with a flash notice", %{conn: conn} do
    assert {:error,
            {:live_redirect, %{to: "/", flash: %{"info" => "London, 1888 is coming soon."}}}} =
             conn |> log_in_admin() |> live(~p"/worlds/london_1888")
  end

  test "unknown or invalid world redirects to / with a flash error", %{conn: conn} do
    for bad <- ["nope", "crossroads_ledger"] do
      assert {:error, {:live_redirect, %{to: "/", flash: %{"error" => "Unknown world."}}}} =
               conn |> log_in_admin() |> live("/worlds/" <> bad)
    end
  end

  test "navigates from Choose a World to Merovingia frontispiece to character creation", %{
    conn: conn
  } do
    conn = log_in_admin(conn)
    {:ok, home, _html} = live(conn, ~p"/")

    {:ok, world, _html} =
      home
      |> element("#enter-merovingia")
      |> render_click()
      |> follow_redirect(conn, ~p"/worlds/merovingia")

    assert has_element?(world, "h1", "Merovingia")
    assert has_element?(world, ~s(#begin-tin_valley[href="/new/tin_valley"]))
  end
end
