defmodule TalesForge.Ops.Admin.ProductApi do
  @moduledoc """
  The data that the product app gives to Workflow (board card "Workflow
  split 4/5: Product app API"). Workflow gets only this data:

  1. Costs: the AI spend for each Stockholm day of the last 7 days, and the
     Jev intent latency of the last 7 days (`costs/1`).
  2. Online players: the founders online on the product app (`online/0`).
  3. Running commit: the commit of this app (`current`) and the commit that
     each app runs (`running_commits/0`).
  4. Persona scores: the Jev score of each persona over the playtest runs
     on this app (`persona_scores/0`).

  Each function returns a map with string keys, the same as the JSON of
  `GET /internal/product/*` (`TalesForgeWeb.ProductApiController`). The
  Workflow client (`Workflow.ProductApp`) reads the same shape from the
  local adapter and from the HTTP adapter.
  """

  alias TalesForge.Accounts.BearerToken
  alias TalesForge.Ops
  alias TalesForge.Ops.Admin.Online
  alias TalesForge.Ops.Admin.ProductApi.{Costs, PersonaScores, RunningCommits}

  @doc """
  The bearer token of `GET /internal/product/*` (the secret
  `PRODUCT_APP_API_TOKEN`, config `:product_api`), or nil when unset or blank.
  """
  @spec token() :: String.t() | nil
  def token, do: BearerToken.configured(:product_api)

  @doc "The costs of the last 7 days at `now` (`TalesForge.Ops.Admin.ProductApi.Costs`)."
  @spec costs(DateTime.t()) :: map()
  def costs(now \\ DateTime.utc_now()) do
    %{"spend" => Costs.spend(now), "intent_latency" => Costs.intent_latency(now)}
  end

  @doc "The founders online."
  @spec online() :: map()
  def online, do: %{"people" => Enum.map(Online.people(), &person/1)}

  @doc "The commit that each app runs (`TalesForge.Ops.Admin.ProductApi.RunningCommits`)."
  @spec running_commits() :: map()
  def running_commits do
    running = RunningCommits.running()

    %{
      "current" => Ops.git_sha(),
      "production" => running.production,
      "playtest" => running.playtest
    }
  end

  @doc "The persona scores (`TalesForge.Ops.Admin.ProductApi.PersonaScores`); `scores` is nil without data."
  @spec persona_scores() :: map()
  def persona_scores, do: %{"scores" => PersonaScores.scores()}

  defp person(p) do
    %{
      "key" => p.key,
      "email" => p.email,
      "login" => p.login,
      "locations" => p.locations,
      "since" => iso(p.since)
    }
  end

  defp iso(%DateTime{} = at), do: DateTime.to_iso8601(at)
  defp iso(_), do: nil
end

defmodule TalesForge.Ops.Admin.ProductApi.PersonaScores do
  @moduledoc """
  The persona scores that the product app gives to Workflow
  (`TalesForge.Ops.Admin.ProductApi`). The scores are the Jev turn scores
  (`playtest_scores` kind `"turn_affect"`) of the playtest runs that started
  on this app since 2026-10-07. Each persona gets the confidence-weighted
  score (`TalesForge.Ops.Playtest.jev_headline/1`), the low-confidence share and the
  number of scored turns.

  `scores/0` returns nil when there is no scored turn or the database does
  not answer.
  """

  import Ecto.Query

  alias TalesForge.Ops.Playtest
  alias TalesForge.Repo
  alias TalesForge.Schemas.{PlaytestRun, PlaytestScore}

  @since ~D[2026-10-07]

  @doc "The first day of the window (2026-10-07, the start of the persona playtests)."
  @spec since() :: Date.t()
  def since, do: @since

  @doc """
  The scores: `%{"since", "runs", "by_persona" => %{persona => %{"score",
  "low_confidence_pct", "turns"}}}`, or nil when there is no scored turn.
  """
  @spec scores() :: map() | nil
  def scores do
    from = DateTime.new!(@since, ~T[00:00:00], "Etc/UTC")

    rows =
      PlaytestScore
      |> join(:inner, [s], r in PlaytestRun, on: r.id == s.playtest_run_id)
      |> where([s, r], s.kind == "turn_affect" and r.started_at >= ^from)
      |> order_by([s], asc: s.turn_number, desc: s.inserted_at, desc: s.id)
      |> select([s, r], %{
        run: r.id,
        persona: r.persona,
        turn: s.turn_number,
        overall: s.overall,
        confidence: s.confidence
      })
      |> Repo.all()
      |> Enum.uniq_by(&{&1.run, &1.turn})
      |> Enum.reject(&is_nil(&1.overall))

    if rows == [], do: nil, else: summary(rows)
  rescue
    _db_error -> nil
  end

  defp summary(rows) do
    by_persona =
      rows
      |> Enum.group_by(& &1.persona)
      |> Map.new(fn {persona, turns} ->
        h =
          Playtest.jev_headline(
            Enum.map(turns, &%{overall: &1.overall, confidence: &1.confidence || 0.0})
          )

        {persona,
         %{"score" => h.score, "low_confidence_pct" => pct(h.unsure_share), "turns" => h.turns}}
      end)

    %{
      "since" => Date.to_iso8601(@since),
      "runs" => rows |> Enum.map(& &1.run) |> Enum.uniq() |> length(),
      "by_persona" => by_persona
    }
  end

  defp pct(nil), do: nil
  defp pct(share), do: round(share * 100)
end

defmodule TalesForge.Ops.Admin.ProductApi.RunningCommits do
  @moduledoc """
  The commit each app runs (product app; `TalesForge.Ops.Admin.ProductApi`). Workflow
  shows it as "on playtest" / "on prod" in the live PR feed.

  - This app: its own `GIT_SHA` (baked into the image by the deploy workflows,
    `TalesForge.Ops.git_sha/0`).
  - The other app (both apps when local): its `GET /internal/version`
    (`TalesForgeWeb.VersionPeerController`), at the base URL from
    `TalesForge.Ops.Admin.AppRole.base_url/1`, with the shared `COSTS_PEER_TOKEN` as the
    bearer token (`TalesForge.Ops.Admin.AppRole.peer_token/0`). Unset token,
    a slow or failing peer, or a bad answer: nil, and that app's deploy status
    reads as unknown. 2 s timeout, no retries, no redirects.
  """

  alias TalesForge.Ops
  alias TalesForge.Ops.Admin.AppRole

  @path "/internal/version"
  @timeout_ms 2_000

  @typedoc "The commit each app runs; nil when unknown."
  @type running :: %{production: String.t() | nil, playtest: String.t() | nil}

  @doc "The commit each app runs (see the moduledoc)."
  @spec running() :: running()
  def running do
    role = AppRole.role()
    %{production: sha(:production, role), playtest: sha(:playtest, role)}
  end

  defp sha(app, app), do: Ops.git_sha()
  defp sha(app, _role), do: fetch(app)

  @doc "The commit `app` reports at its `#{@path}`, or nil."
  @spec fetch(:production | :playtest) :: String.t() | nil
  def fetch(app) do
    case AppRole.peer_token() do
      nil -> nil
      token -> request(String.trim_trailing(AppRole.base_url(app), "/") <> @path, token)
    end
  end

  defp request(url, token) do
    case Req.get(
           [
             url: url,
             auth: {:bearer, token},
             receive_timeout: @timeout_ms,
             connect_options: [timeout: @timeout_ms],
             retry: false,
             redirect: false
           ] ++ Application.get_env(:ex_tales_forge, :version_peer_req_options, [])
         ) do
      {:ok, %Req.Response{status: 200, body: %{"git_sha" => sha}}} -> valid_sha(sha)
      _other -> nil
    end
  rescue
    _ -> nil
  end

  @doc """
  `sha` when it looks like a git commit sha (7 to 40 hex characters), else nil.

      iex> TalesForge.Ops.Admin.ProductApi.RunningCommits.valid_sha("702CF6F")
      "702cf6f"
      iex> TalesForge.Ops.Admin.ProductApi.RunningCommits.valid_sha("unknown")
      nil
  """
  @spec valid_sha(term()) :: String.t() | nil
  def valid_sha(sha) when is_binary(sha) do
    sha = sha |> String.trim() |> String.downcase()
    if Regex.match?(~r/\A[0-9a-f]{7,40}\z/, sha), do: sha
  end

  def valid_sha(_sha), do: nil
end

defmodule TalesForge.Ops.Admin.ProductApi.Costs do
  @moduledoc """
  The costs that the product app gives to Workflow (`TalesForge.Ops.Admin.ProductApi`).
  Both read `ai_calls` of this app for the last 7 days.

  - `spend/1`: the AI spend for each Stockholm day, as on the costs page (no
    function rows). Today is partial.
  - `intent_latency/1`: the latency of the Jev intent call (purpose
    `"intent"`, status ok).

  Each function returns nil when there is no data or the database does not
  answer.
  """

  import Ecto.Query

  alias TalesForge.Game.Rules.Coerce
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @zone "Europe/Stockholm"

  @doc """
  The AI spend for each of the last 7 Stockholm days at `now`:
  `%{"days" => [%{"date", "usd"}], "total_usd" => usd}`. Each day is in the
  list, with 0 when nothing was spent. Nil when no priced call is in the window.
  """
  @spec spend(DateTime.t()) :: map() | nil
  def spend(now \\ DateTime.utc_now()) do
    days = last_days(now, 7)
    from = day_start(hd(days))

    rows =
      AICall
      |> where([c], c.inserted_at >= ^from and c.call_type != "function")
      |> where([c], not is_nil(c.cost_micro_usd))
      |> group_by(
        [c],
        fragment("(? AT TIME ZONE 'UTC' AT TIME ZONE ?)::date", c.inserted_at, @zone)
      )
      |> select(
        [c],
        {fragment("(? AT TIME ZONE 'UTC' AT TIME ZONE ?)::date", c.inserted_at, @zone),
         sum(c.cost_micro_usd)}
      )
      |> Repo.all()
      |> Map.new(fn {date, micro} -> {date, Coerce.to_int(micro, 0)} end)

    if rows == %{} do
      nil
    else
      %{
        "as_of" => Date.to_iso8601(local_date(now)),
        "days" => Enum.map(days, &%{"date" => Date.to_iso8601(&1), "usd" => usd(rows[&1] || 0)}),
        "total_usd" => usd(rows |> Map.values() |> Enum.sum())
      }
    end
  rescue
    _db_error -> nil
  end

  @doc """
  The Jev intent latency of the last 7 days at `now`: `%{"as_of", "reads",
  "p50_ms", "p95_ms", "max_ms"}`. Nil when there were no reads.
  """
  @spec intent_latency(DateTime.t()) :: map() | nil
  def intent_latency(now \\ DateTime.utc_now()) do
    from = DateTime.add(now, -7, :day)

    latencies =
      AICall
      |> where(
        [c],
        c.purpose == "intent" and c.status == "ok" and c.inserted_at >= ^from and
          not is_nil(c.latency_ms)
      )
      |> select([c], c.latency_ms)
      |> Repo.all()
      |> Enum.sort()

    case latencies do
      [] ->
        nil

      sorted ->
        %{
          "as_of" => Date.to_iso8601(local_date(now)),
          "reads" => length(sorted),
          "p50_ms" => percentile(sorted, 50),
          "p95_ms" => percentile(sorted, 95),
          "max_ms" => List.last(sorted)
        }
    end
  rescue
    _db_error -> nil
  end

  @doc """
  Nearest-rank percentile of a sorted list.

      iex> TalesForge.Ops.Admin.ProductApi.Costs.percentile([100, 200, 300, 400], 50)
      200
      iex> TalesForge.Ops.Admin.ProductApi.Costs.percentile([100, 200, 300, 400], 95)
      400
  """
  @spec percentile([number()], number()) :: number()
  def percentile(sorted, p) do
    rank = max(1, ceil(p / 100 * length(sorted)))
    Enum.at(sorted, rank - 1)
  end

  defp last_days(now, n) do
    today = local_date(now)
    for back <- (n - 1)..0//-1, do: Date.add(today, -back)
  end

  defp local_date(now),
    do: now |> DateTime.shift_zone!(@zone, TimeZoneInfo.TimeZoneDatabase) |> DateTime.to_date()

  defp day_start(date) do
    date
    |> DateTime.new!(~T[00:00:00], @zone, TimeZoneInfo.TimeZoneDatabase)
    |> DateTime.shift_zone!("Etc/UTC", TimeZoneInfo.TimeZoneDatabase)
  end

  defp usd(micro), do: Float.round(micro / 1_000_000 * 1.0, 2)
end
