defmodule TalesForge.RivalWriter do
  @moduledoc """
  A second window that changes a draft at the worst moment, for the tests and the
  WebKit check of the creation page (`TalesForge.Characters.Drafts.Guarded`).

  After each read of the `character_drafts` table (the page re-reads the row
  when a save was stale), `start/1` makes the row newer, so the page's next
  write is stale too. `enabled` is checked on every read: a function, so a
  WebKit run can switch it by a file. `limit` stops the rival after that many
  bumps (default: never).
  """

  @query [:tales_forge, :repo, :query]

  @doc "Starts the rival under `name`. Options: `:enabled` (a 0-arity function, default always) and `:limit`."
  @spec start(term(), keyword()) :: :counters.counters_ref()
  def start(name, opts \\ []) do
    bumps = :counters.new(1, [])

    config = %{
      enabled: Keyword.get(opts, :enabled, fn -> true end),
      limit: Keyword.get(opts, :limit, :infinity),
      bumps: bumps
    }

    :ok = :telemetry.attach({__MODULE__, name}, @query, &__MODULE__.handle/4, config)
    bumps
  end

  @doc "Stops the rival `name`."
  @spec stop(term()) :: :ok | {:error, :not_found}
  def stop(name), do: :telemetry.detach({__MODULE__, name})

  @doc "How many times the rival made the row newer (`bumps` is what `start/2` returned)."
  @spec bumps(:counters.counters_ref()) :: non_neg_integer()
  def bumps(bumps), do: :counters.get(bumps, 1)

  @doc false
  def handle(_event, _measurements, %{source: "character_drafts", query: "SELECT" <> _}, config) do
    if config.enabled.() and below_limit?(config), do: bump(config)
  end

  def handle(_event, _measurements, _meta, _config), do: :ok

  defp below_limit?(%{limit: :infinity}), do: true
  defp below_limit?(%{limit: limit, bumps: bumps}), do: :counters.get(bumps, 1) < limit

  defp bump(config) do
    :counters.add(config.bumps, 1, 1)

    TalesForge.Repo.query!(
      "UPDATE character_drafts SET updated_at = updated_at + interval '1 millisecond'"
    )

    :ok
  end
end
