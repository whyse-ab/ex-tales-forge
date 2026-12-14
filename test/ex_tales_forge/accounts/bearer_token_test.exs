defmodule TalesForge.Accounts.BearerTokenTest do
  use ExUnit.Case, async: false

  alias TalesForge.Accounts.BearerToken

  setup do
    on_exit(fn -> Application.delete_env(:ex_tales_forge, :bearer_token_test) end)
  end

  test "the trimmed token, or nil when the config is unset, blank or not text" do
    assert BearerToken.configured(:bearer_token_test) == nil

    for value <- [nil, "", "   ", 42] do
      Application.put_env(:ex_tales_forge, :bearer_token_test, token: value)
      assert BearerToken.configured(:bearer_token_test) == nil
    end

    Application.put_env(:ex_tales_forge, :bearer_token_test, token: " secret \n")
    assert BearerToken.configured(:bearer_token_test) == "secret"
  end
end
