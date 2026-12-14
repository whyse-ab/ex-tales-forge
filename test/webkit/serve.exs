# The creation page for the WebKit check (test/webkit/README.md). Run with
# MIX_ENV=test and a throwaway MIX_TEST_PARTITION:
#
#     mix run --no-start test/webkit/serve.exs <port> <cookie-file>
#
# It starts the endpoint on 127.0.0.1:<port> with a normal pool (no sandbox),
# the scripted GM and no Jev key, and writes a signed-in session cookie for
# the test team member "tf-tester" to <cookie-file>.
#
# While the file <cookie-file>.rival exists, a rival window keeps saving the
# draft (TalesForge.RivalWriter): the creation page's saves are stale, so the
# check can show what the player sees when a change cannot be saved. While the
# file <cookie-file>.fillfail exists the fill on Begin fails (TalesForge.Webkit.ScriptedFill).
[port, cookie_file] = System.argv()
port = String.to_integer(port)

endpoint = Application.get_env(:ex_tales_forge, TalesForgeWeb.Endpoint)

Application.put_env(
  :ex_tales_forge,
  TalesForgeWeb.Endpoint,
  Keyword.merge(endpoint,
    server: true,
    http: [ip: {127, 0, 0, 1}, port: port],
    url: [host: "localhost", port: port],
    check_origin: false
  )
)

repo = Application.get_env(:ex_tales_forge, TalesForge.Repo)

Application.put_env(
  :ex_tales_forge,
  TalesForge.Repo,
  Keyword.put(repo, :pool, DBConnection.ConnectionPool)
)

Application.put_env(:ex_tales_forge, :creation_gm_adapter, TalesForge.Webkit.ScriptedGm)
Application.put_env(:ex_tales_forge, :creation_fill_adapter, TalesForge.Webkit.ScriptedFill)
Application.put_env(:ex_tales_forge, :webkit_fill_fail_file, cookie_file <> ".fillfail")

{:ok, _} = Application.ensure_all_started(:ex_tales_forge)

TalesForge.RivalWriter.start(:webkit, enabled: fn -> File.exists?(cookie_file <> ".rival") end)

login = "tf-tester"
{org, slug} = TalesForge.Accounts.AdminAuth.GitHub.team()
key = {String.downcase(org), String.downcase(slug), login}
TalesForge.Accounts.AdminAuth.MembershipCache.put(key, true, :timer.hours(4))

session = Plug.Session.init(store: :cookie, key: "_ex_tales_forge_key", signing_salt: "0TBCbxzZ")

conn =
  Plug.Test.conn(:get, "/")
  |> Map.put(:secret_key_base, TalesForgeWeb.Endpoint.config(:secret_key_base))
  |> Plug.Session.call(session)
  |> Plug.Conn.fetch_session()
  |> Plug.Conn.put_session(TalesForge.Accounts.AdminAuth.session_key(), "founder@example.com")
  |> Plug.Conn.put_session(TalesForge.Accounts.AdminAuth.github_login_key(), login)
  |> Plug.Conn.send_resp(200, "")

File.write!(cookie_file, conn.resp_cookies["_ex_tales_forge_key"].value)
IO.puts("webkit server ready on http://localhost:#{port}")
Process.sleep(:infinity)
