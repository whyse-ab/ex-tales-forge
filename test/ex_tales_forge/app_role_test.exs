defmodule TalesForge.AppRoleTest do
  use ExUnit.Case, async: true

  alias TalesForge.Ops.Admin.AppRole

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

  test "the config key follows the module name, so the configured app URLs are read" do
    config = Application.get_env(:ex_tales_forge, AppRole)

    assert Keyword.get(config, :production_url) == "https://tales-forge.fly.dev"
    assert Keyword.get(config, :playtest_url) == "https://tales-forge-playtest.fly.dev"
    assert AppRole.base_url(:production) == Keyword.get(config, :production_url)
    assert AppRole.base_url(:playtest) == Keyword.get(config, :playtest_url)
  end
end
