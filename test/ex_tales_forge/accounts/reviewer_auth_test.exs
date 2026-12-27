defmodule TalesForge.Accounts.ReviewerAuthTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias TalesForge.Accounts.ReviewerAuth
  alias TalesForge.Accounts.ReviewerAuth.Boot

  @until Date.to_iso8601(Date.add(Date.utc_today(), 1))
  @long String.duplicate("a", 20)
  @short String.duplicate("a", 19)

  setup do
    saved = Application.get_env(:ex_tales_forge, :reviewer_access)
    on_exit(fn -> Application.put_env(:ex_tales_forge, :reviewer_access, saved) end)
    :ok
  end

  test "a 20-character code is on" do
    Application.put_env(:ex_tales_forge, :reviewer_access, code: @long, until: @until)
    assert ReviewerAuth.enabled?()
    assert {:ok, "reviewer:" <> _} = ReviewerAuth.check_code(@long)
  end

  test "a shorter code stays off" do
    Application.put_env(:ex_tales_forge, :reviewer_access, code: @short, until: @until)
    refute ReviewerAuth.enabled?()
    assert ReviewerAuth.check_code(@short) == :error
  end

  test "log_setup warns for a short code and never logs the value" do
    secret = "short-secret-value!"
    assert String.length(secret) < 20

    log = capture_log(fn -> Boot.log_setup(secret) end)
    assert log =~ "shorter than 20"
    assert log =~ "reviewer login stays off"
    refute log =~ secret
  end

  test "log_setup is quiet for a valid or missing code" do
    refute capture_log(fn -> Boot.log_setup(@long) end) =~ "shorter than 20"
    refute capture_log(fn -> Boot.log_setup(nil) end) =~ "shorter than 20"
    refute capture_log(fn -> Boot.log_setup("") end) =~ "shorter than 20"
  end
end
