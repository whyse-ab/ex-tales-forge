defmodule TalesForgeWeb.LegalLiveTest do
  use TalesForgeWeb.ConnCase, async: true

  @x_source_url "https://github.com/whyse-ab/ex-tales-forge/blob/main/lib/ex_tales_forge/accounts/player_auth/x.ex"
  @x_source_path "lib/ex_tales_forge/accounts/player_auth/x.ex"

  test "privacy uses the agreed 15:24 copy" do
    html = html_response(get(build_conn(), ~p"/privacy"), 200)
    assert html =~ "We send them no X id or email. They handle that text under their own terms."
    assert html =~ "Backups drop it as they expire."
    assert html =~ "we keep your X account id and current handle."
    refute html =~ "domain of the confirmed email"
    refute html =~ "email domain"

    assert html =~
             "We use X only to read your handle when you sign in, then hand the access back. We never read your posts or who you follow."
  end

  test "privacy links to the public X sign-in source on main" do
    html = html_response(get(build_conn(), ~p"/privacy"), 200)

    assert html =~
             "Anyone can check this. The code that talks to X is public: "

    assert html =~
             ~s(href="#{@x_source_url}" target="_blank" rel="noopener">see how sign-in with X works on GitHub)

    assert_github_main_sources_exist(html)
  end

  test "terms keep the agreed cap wording and do not cap the team at $1" do
    html = html_response(get(build_conn(), ~p"/terms"), 200)
    assert html =~ "one US dollar per tale, and ten US dollars a day for everyone together."
    refute html =~ "team is capped"
    refute html =~ "including the team"
  end

  defp assert_github_main_sources_exist(html) do
    paths =
      Regex.scan(
        ~r{href="https://github.com/whyse-ab/ex-tales-forge/blob/main/([^"]+)"},
        html,
        capture: :all_but_first
      )
      |> List.flatten()

    assert @x_source_path in paths
    refute html =~ ~r{ex-tales-forge/blob/(?!main/)[^"/]+/lib/}

    for path <- paths do
      assert File.exists?(path), "#{path} is missing"
    end
  end
end
