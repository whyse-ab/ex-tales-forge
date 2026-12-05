defmodule TalesForge.AppRoleTest do
  use ExUnit.Case, async: true

  alias TalesForge.AppRole

  doctest AppRole

  test "playtest runs live on playtest, and locally too" do
    assert AppRole.here?(:playtest_runs, :playtest)
    refute AppRole.here?(:playtest_runs, :production)
    assert AppRole.here?(:playtest_runs, :local)
  end

  test "redirect_url sends a path to the app that owns it, keeping the query" do
    assert AppRole.redirect_url("/admin/playtest/abc", nil, :production) ==
             "https://tales-forge-playtest.fly.dev/admin/playtest/abc"

    assert AppRole.redirect_url("/admin/playtest", nil, :playtest) == nil
    assert AppRole.redirect_url("/admin/sessions", nil, :playtest) == nil
  end

  test "link is the path here and the full URL on the other app" do
    assert AppRole.link(:playtest_runs, "/admin/playtest", :playtest) == "/admin/playtest"

    assert AppRole.link(:playtest_runs, "/admin/playtest", :production) ==
             "https://tales-forge-playtest.fly.dev/admin/playtest"
  end
end
