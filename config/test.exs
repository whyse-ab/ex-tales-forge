import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :ex_tales_forge, TalesForge.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: String.to_integer(System.get_env("PGPORT", "5432")),
  database: "ex_tales_forge_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :ex_tales_forge, TalesForgeWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "ET2hr/KN5DSiR5bbxUGrLNXfzePQsiSsvuV5aOd4vYTc97eVauclD0IR1TdAJyY6",
  server: false

# In test we don't send emails
config :ex_tales_forge, TalesForge.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

config :ex_tales_forge, Oban, testing: :inline, peer: false

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Sign-in: GitHub team members only. Tests sign in with ConnCase.log_in_admin/2
# (session + cached team membership); the OAuth button is off unless a test turns
# it on, and GitHub HTTP goes to Req.Test stubs.
config :ex_tales_forge, :github_oauth, client_id: nil, client_secret: nil
config :ex_tales_forge, :admin_github_team, "whyse-ab/tales-forge"

config :ex_tales_forge, :github_req_options,
  plug: {Req.Test, TalesForge.Accounts.AdminAuth.GitHub}

config :ex_tales_forge, :x_oauth, client_id: nil, client_secret: nil
config :ex_tales_forge, :x_req_options, plug: {Req.Test, TalesForge.Accounts.PlayerAuth.X}
config :ex_tales_forge, :reviewer_access, code: nil, until: nil
config :ex_tales_forge, :reviewer_failure_delay_ms, 0

# LLM HTTP goes to Req.Test stubs (tests that switch LLM_PROVIDER away from mock).
config :ex_tales_forge, :llm_req_options, plug: {Req.Test, TalesForge.AI.LLM}

# Admin costs page peer HTTP goes to Req.Test stubs; the peer URL/token are
# unset unless a test puts them.
config :ex_tales_forge, :costs_peer_req_options, plug: {Req.Test, TalesForge.Ops.Admin.Costs.Peer}

config :ex_tales_forge, :version_peer_req_options,
  plug: {Req.Test, TalesForge.Ops.Admin.ProductApi.RunningCommits}

config :ex_tales_forge, :online_peer_req_options,
  plug: {Req.Test, TalesForge.Ops.Admin.Online.Peer}

# Jev HTTP goes to Req.Test stubs; no real TypeSafe calls in CI.
# Jev HTTP goes to Req.Test when a test sets :api_key; default nil so Scorer
# keeps using the LLM stub unless a Jev test opts in.
config :jev,
  api_key: nil,
  model: "jev-1.13.0",
  req_options: [plug: {Req.Test, Jev.HTTP}, retry_delay: 0]

# The code heat map (TalesForge.Ops.Maintenance.CodeHeat) does not sample in tests.
config :ex_tales_forge, TalesForge.Ops.Maintenance.CodeHeat, enabled: false

# Jev intent (TalesForge.AI.Jev.Intent): the named :intent endpoint without a key, so
# no test reaches TypeSafe; a test that needs it puts a key with
# Application.put_env/3 and stubs Jev.HTTP with Req.Test. INTENT_JEV is off
# unless a test sets :intent_jev (the global switch).
config :jev,
  endpoints: [intent: [base_url: "https://api.typesafe.ai", api_key: nil, model: "jev-1.13.0"]]

# The Jev breaker (TalesForge.AI.Jev.Breaker) is one VM-wide :persistent_term,
# so it is off here; its own test turns it on.
config :ex_tales_forge, :jev_breaker, false

# Session versus canon: tests stub the Jev labeller (TalesForge.World.Canon.Classifier).
config :ex_tales_forge, :canon_classifier, TalesForge.World.Canon.ClassifierStub

# Spike #915: tests stub Jev and the LLM of the ledger talk (TalesForge.Game.Ledger.Talk).
config :ex_tales_forge, :ledger_talk, TalesForge.Game.Ledger.TalkStub

# Spike #916: slash autocomplete in the play input is on in tests (off by default, so off on prod).
config :ex_tales_forge, :slash_commands, true

# The Workflow client (TalesForge.Ops.WorkflowClient.Http) calls Req.Test stubs.

config :ex_tales_forge, :workflow_client_req_options,
  plug: {Req.Test, TalesForge.Ops.WorkflowClient.Http}

# Character memory compression (TalesForge.Characters.Memory.Compression) runs inline.
config :ex_tales_forge, :character_memory_compress, :sync

# The creation GM in tests is the canned stub: no model call, whatever keys are set.
config :ex_tales_forge,
       :creation_gm_adapter,
       TalesForge.Characters.Creation.Conversation.StubAdapter

# The fill on Begin writes nothing in tests unless a test scripts it.
config :ex_tales_forge,
       :creation_fill_adapter,
       TalesForge.Characters.Creation.Fill.StubAdapter
