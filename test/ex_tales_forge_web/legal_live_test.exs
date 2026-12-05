defmodule TalesForgeWeb.LegalLiveTest do
  use TalesForgeWeb.ConnCase, async: true

  test "privacy uses the agreed 15:24 copy" do
    html = html_response(get(build_conn(), ~p"/privacy"), 200)
    assert html =~ "We send them no X id or email. They handle that text under their own terms."
    assert html =~ "Backups drop it as they expire."
  end

  test "terms keep the agreed cap wording and do not cap the team at $1" do
    html = html_response(get(build_conn(), ~p"/terms"), 200)
    assert html =~ "one US dollar per tale, and ten US dollars a day for everyone together."
    refute html =~ "team is capped"
    refute html =~ "including the team"
  end
end
