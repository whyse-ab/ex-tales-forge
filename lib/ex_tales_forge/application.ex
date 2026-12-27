defmodule TalesForge.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      TalesForgeWeb.Telemetry,
      TalesForge.Repo,
      # Before Oban, so they stop after it: a turn job still running in its
      # shutdown grace period keeps its Game.Instance and Task. The fact
      # extract and memory compression tasks use the same Task.Supervisor.
      {Registry, keys: :unique, name: TalesForge.World.Registry},
      {DynamicSupervisor, name: TalesForge.World.Supervisor, strategy: :one_for_one},
      {Task.Supervisor, name: TalesForge.TaskSupervisor},
      # PubSub starts before Oban, so it stops after Oban: a turn job in its
      # shutdown grace period can still broadcast its result (#675).
      {Phoenix.PubSub, name: TalesForge.PubSub},
      {Oban, Application.fetch_env!(:ex_tales_forge, Oban)},
      {DNSCluster, query: Application.get_env(:ex_tales_forge, :dns_cluster_query) || :ignore},
      TalesForge.Presence,
      TalesForge.Ops.Admin.Online.Peer,
      {Task.Supervisor, name: TalesForge.Ops.Playtest.Supervisor},
      {Task.Supervisor, name: TalesForge.Ops.Playtest.SeriesSupervisor},
      {Task.Supervisor, name: TalesForge.Ops.Conversations.Supervisor},
      {Task.Supervisor, name: TalesForge.AI.Jev.Supervisor},
      TalesForge.Accounts.AdminAuth.MembershipCache,
      TalesForgeWeb.Endpoint,
      # Playtest only: the hourly code heat map sample (TalesForge.Ops.Maintenance).
      TalesForge.Ops.Maintenance
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: TalesForge.Supervisor]
    TalesForge.AI.Jev.log_setup()
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    TalesForgeWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
