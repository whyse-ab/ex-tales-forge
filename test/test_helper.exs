# Unit tests never call a live LLM. A developer shell with XAI_API_KEY
# would otherwise make every turn POST to api.x.ai (and retry on failure).
System.put_env("LLM_PROVIDER", "mock")

# Tests with the :pending tag wait for code that is not on main yet (for
# example the turn pipeline replay fixtures). Run them with
# `mix test --include pending`.
# capture_log: logs from a test show only when that test fails, so a clean run
# prints only the dots and the summary.
ExUnit.start(exclude: [:pending], capture_log: true)
Ecto.Adapters.SQL.Sandbox.mode(TalesForge.Repo, :manual)
