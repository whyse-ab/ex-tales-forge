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
    assert html =~ "Twelve rival baronies beneath a crown too heavy for the boy who wears it."
    assert html =~ "Across Merovingia, twelve baronies circle a weak throne."

    refute has_element?(view, ".ms-world-pills")
    assert html =~ "Old Aurelian aqueducts and flooded temples"

    assert has_element?(view, ".ms-world-how", "How it plays")

    assert has_element?(
             view,
             ".ms-world-how",
             "Speak and act in your own words. Every person in Merovingia keeps their own plans, and they remember what you did."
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
             "A small mining village on the border of Vallombre is running out of time, money, and men. Someone has to get the ore over the pass before the snow comes."
           )

    assert has_element?(view, ~s(#begin-tin_valley[href="/new/tin_valley"]), "Begin the tale")
    assert has_element?(view, "#more-tales-placeholder", "More tales in Merovingia")

    assert has_element?(
             view,
             "#more-tales-placeholder",
             "More tales across the twelve baronies are being written."
           )
  end

  test "coming_soon world redirects to / with a flash notice", %{conn: conn} do
    assert {:error,
            {:live_redirect, %{to: "/", flash: %{"info" => "London, 1888 is coming soon."}}}} =
             conn |> log_in_admin() |> live(~p"/worlds/london_1888")
  end

  test "unknown or invalid world redirects to / with a flash error", %{conn: conn} do
    for bad <- ["nope", "crossroads_ledger"] do
      assert {:error,
              {:live_redirect, %{to: "/", flash: %{"error" => "That road isn't on the map yet."}}}} =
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
