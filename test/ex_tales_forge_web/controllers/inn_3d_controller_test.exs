defmodule TalesForgeWeb.Inn3DControllerTest do
  # async: false - changes the global :reviewer_access application env and the static 3D folder
  use TalesForgeWeb.ConnCase, async: false

  alias TalesForge.Accounts.{PlayerAuth, Players}
  alias TalesForge.Accounts.Players.Profile

  setup do
    saved = Application.get_env(:ex_tales_forge, :reviewer_access)
    on_exit(fn -> Application.put_env(:ex_tales_forge, :reviewer_access, saved) end)

    Application.put_env(:ex_tales_forge, :reviewer_access,
      codes: [{"interview1", "interview-reviewer-code-test"}],
      until: Date.to_iso8601(Date.add(Date.utc_today(), 1))
    )

    :ok
  end

  test "returns a null token and the sign-in URL when signed out", %{conn: conn} do
    assert conn |> get("/3d/token") |> json_response(200) == %{
             "token" => nil,
             "sign_in_url" => "/sign-in"
           }
  end

  test "returns a verifiable token for a signed-in player", %{conn: conn} do
    {:ok, player} = Players.sign_in(%Profile{x_user_id: "13490", x_username: "innplayer"})
    {:ok, player} = Players.approve(player.id, "t")

    body =
      conn
      |> init_test_session(%{PlayerAuth.player_key() => player.id})
      |> get("/3d/token")
      |> json_response(200)

    assert body["label"] == "@innplayer"

    assert {:ok, %{owner: owner, team?: false}} =
             Phoenix.Token.verify(TalesForgeWeb.Endpoint, "inn_socket", body["token"],
               max_age: 86_400
             )

    assert owner == player.id
  end

  test "returns a verifiable token for a signed-in reviewer", %{conn: conn} do
    body =
      conn
      |> init_test_session(%{"reviewer" => "reviewer:label:interview1"})
      |> get("/3d/token")
      |> json_response(200)

    assert body["label"] == "interview1"

    assert {:ok, %{owner: "reviewer:label:interview1", team?: false}} =
             Phoenix.Token.verify(TalesForgeWeb.Endpoint, "inn_socket", body["token"],
               max_age: 86_400
             )
  end

  test "redirects to the inn and serves its client when the bundle is present", %{conn: conn} do
    dir = Application.app_dir(:ex_tales_forge, "priv/static/3d")
    on_exit(fn -> File.rm_rf!(dir) end)

    assert conn |> get("/3d/inn") |> redirected_to() == "/3d/inn/"
    assert build_conn() |> get("/3d/inn/") |> response(503)

    File.mkdir_p!(Path.join(dir, "inn"))
    File.write!(Path.join(dir, "inn/index.html"), "<html><body>Inn</body></html>")

    assert build_conn() |> get("/3d/inn/") |> html_response(200) ==
             "<html><body>Inn</body></html>"
  end
end
