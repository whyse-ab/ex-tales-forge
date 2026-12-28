defmodule TalesForge.AI.Calls do
  @moduledoc """
  Records the cost of every LLM call and sums it per session or since a point in time.

  Costs are integer micro-USD. The provider-billed cost (`usage.cost_in_usd_ticks`,
  1 USD = 10^10 ticks) wins when present; otherwise it is computed from the
  `:llm_prices` table in config. Recording never raises: gameplay must not depend on it.

  Spending caps (`:ai_spend_caps`, set from `AI_CAP_SESSION_USD` / `AI_CAP_DAY_USD`)
  are checked before each request. The $1 session cap applies to X players and
  reviewers; team members (GitHub team sessions, including a nil owner) are
  exempt. The $10 day pool
  still applies to everyone, team included. The day starts at midnight
  Europe/Stockholm.
  The creation GM has no session: its rows carry a character draft's id and
  `TalesForge.AI.Calls.Draft` caps them per draft.

  Every row has a `call_type` (`llm`, `jev` or `function`, see docs/call-types.md)
  and the session's world/module and game-system tags (`TalesForge.AI.Calls.Tags`).
  Function rows (timed Elixir turn steps, `TalesForge.AI.Calls.Steps`) cost 0 and
  are left out of call counts; cost sums are unaffected by them.
  """

  require Logger

  import Ecto.Query

  alias TalesForge.AI.Calls.Tags
  alias TalesForge.AI.Calls.TeamSession
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @ticks_per_micro_usd 10_000
  @day_zone "Europe/Stockholm"
  # Playtest bot calls: outside the session cap and the game's cost figures.
  @bot_purposes ~w(persona scorer persona_interview conversation conversation_judge)
  @default_persona_run_micro_usd 500_000

  @doc """
  Inserts one ai_calls row. Always returns :ok; failures are logged.

  Without an explicit `call_type` it follows the model: `jev-*` is `"jev"`,
  `"elixir"` is `"function"`, anything else `"llm"`. Without explicit
  `adventure_id` / `game_system`, the tags are read from the row's session.
  """
  def record(attrs) do
    usage = Map.get(attrs, :usage, %{})
    attrs = attrs |> Map.put_new(:call_type, call_type(attrs[:model])) |> put_tags()

    {cost, source} =
      if attrs.call_type == "function", do: {0, "free"}, else: cost(attrs.model, usage)

    attrs
    |> Map.merge(
      Map.take(usage, [:input_tokens, :output_tokens, :cached_tokens, :reasoning_tokens])
    )
    |> Map.merge(%{cost_micro_usd: cost, cost_source: source})
    |> then(&AICall.changeset(%AICall{}, &1))
    |> Repo.insert_isolated()
    |> log_insert_error(attrs)
  rescue
    e ->
      Logger.error(
        "ai_call not recorded model=#{inspect(attrs[:model])} error=#{Exception.message(e)}"
      )
  end

  defp log_insert_error({:ok, _row}, _attrs), do: :ok

  defp log_insert_error({:error, changeset}, attrs) do
    Logger.warning(
      "ai_call not recorded model=#{attrs.model} errors=#{inspect(changeset.errors)}"
    )
  end

  @doc "Call type implied by a model name (see `record/1`)."
  def call_type("jev-" <> _version), do: "jev"
  def call_type("elixir"), do: "function"
  def call_type(_model), do: "llm"

  defp put_tags(%{adventure_id: _, game_system: _} = attrs), do: attrs

  defp put_tags(attrs),
    do: Map.merge(Tags.for_session(attrs[:game_session_id]), attrs)

  @doc "Token usage from an OpenAI-compatible (xAI) chat completion body."
  def usage(%{"usage" => %{} = usage}) do
    %{
      input_tokens: usage["prompt_tokens"],
      output_tokens: usage["completion_tokens"],
      cached_tokens: get_in(usage, ["prompt_tokens_details", "cached_tokens"]),
      reasoning_tokens: get_in(usage, ["completion_tokens_details", "reasoning_tokens"]),
      cost_ticks: usage["cost_in_usd_ticks"]
    }
  end

  def usage(_body), do: %{}

  def cost(_model, %{cost_ticks: ticks}) when is_integer(ticks) do
    {div(ticks + div(@ticks_per_micro_usd, 2), @ticks_per_micro_usd), "provider"}
  end

  def cost(model, usage) do
    case price_table_cost(model, usage) do
      nil -> {nil, nil}
      cost -> {cost, "price_table"}
    end
  end

  @doc """
  Micro-USD from the config price table (USD per 1M tokens == micro-USD per token).
  Cached tokens are part of input tokens; reasoning tokens are billed as output on
  top of completion tokens. Unknown model or no usage => nil.
  """
  def price_table_cost(model, %{input_tokens: input} = usage) when is_integer(input) do
    case prices(model) do
      nil ->
        Logger.warning("no LLM price for model=#{model}; cost not recorded")
        nil

      prices ->
        cached = Map.get(usage, :cached_tokens) || 0
        output = (Map.get(usage, :output_tokens) || 0) + (Map.get(usage, :reasoning_tokens) || 0)
        rates = rates_for(prices, input)

        round(
          (input - cached) * rates.input + cached * rates.cached_input + output * rates.output
        )
    end
  end

  def price_table_cost(_model, _usage), do: nil

  def bot_purposes, do: @bot_purposes

  @doc """
  Spend buckets, in display order: "game" (gm, intent, scene and any other game
  call) and one bucket per playtest bot purpose ("persona", "scorer", "persona_interview").
  """
  def buckets, do: ["game" | @bot_purposes]

  @doc "The spend bucket of a call purpose: a bot purpose is its own bucket, the rest is \"game\"."
  def bucket(purpose) when purpose in @bot_purposes, do: purpose
  def bucket(_game_purpose), do: "game"

  @doc """
  Calls, micro-USD cost and capped/error counts per bucket for calls inserted in
  `[from, to]` (UTC). Every bucket is present, zeroed when it had no calls.
  Calls with unknown cost count as 0. Function rows (free Elixir steps) are not calls.
  """
  def spend_by_bucket(%DateTime{} = from, %DateTime{} = to) do
    {from, to} = {DateTime.truncate(from, :second), DateTime.truncate(to, :second)}

    rows =
      AICall
      |> where([c], c.inserted_at >= ^from and c.inserted_at <= ^to)
      |> where([c], c.call_type != "function")
      |> group_by([c], c.purpose)
      |> select([c], %{
        purpose: c.purpose,
        calls: count(c.id),
        cost_micro_usd: type(coalesce(sum(c.cost_micro_usd), 0), :integer),
        capped: filter(count(c.id), c.status == "capped"),
        errors: filter(count(c.id), c.status == "error")
      })
      |> Repo.all()

    empty = Map.new(buckets(), &{&1, %{calls: 0, cost_micro_usd: 0, capped: 0, errors: 0}})

    Enum.reduce(rows, empty, fn row, acc ->
      Map.update!(acc, bucket(row.purpose), fn totals ->
        %{
          calls: totals.calls + row.calls,
          cost_micro_usd: totals.cost_micro_usd + row.cost_micro_usd,
          capped: totals.capped + row.capped,
          errors: totals.errors + row.errors
        }
      end)
    end)
  end

  @doc "Number of game sessions with at least one game-bucket call in `[from, to]` (UTC)."
  def game_session_count(%DateTime{} = from, %DateTime{} = to) do
    {from, to} = {DateTime.truncate(from, :second), DateTime.truncate(to, :second)}

    AICall
    |> where([c], c.inserted_at >= ^from and c.inserted_at <= ^to)
    |> where([c], c.purpose not in ^@bot_purposes and not is_nil(c.game_session_id))
    |> where([c], c.call_type != "function")
    |> select([c], count(c.game_session_id, :distinct))
    |> Repo.one()
  end

  @doc """
  Micro-USD the game spent in a session (gm, intent, scene). Playtest bot calls
  (persona, scorer) are left out. Calls with unknown cost count as 0.
  """
  def total_cost_for_session(session_id) do
    AICall
    |> where([c], c.game_session_id == ^session_id and c.purpose not in ^@bot_purposes)
    |> sum_cost()
  end

  @doc "Micro-USD spent across all sessions since `since` (UTC), bot calls included."
  def total_cost_since(%DateTime{} = since) do
    AICall
    |> where([c], c.inserted_at >= ^since)
    |> sum_cost()
  end

  @doc "Totals of a session's persona bot calls: count, latency, tokens and cost."
  def persona_totals(session_id) do
    AICall
    |> where([c], c.game_session_id == ^session_id and c.purpose == "persona")
    |> select([c], %{
      calls: count(c.id),
      latency_ms: type(coalesce(sum(c.latency_ms), 0), :integer),
      input_tokens: type(coalesce(sum(c.input_tokens), 0), :integer),
      output_tokens: type(coalesce(sum(c.output_tokens), 0), :integer),
      cost_micro_usd: type(coalesce(sum(c.cost_micro_usd), 0), :integer)
    })
    |> Repo.one()
  end

  @doc """
  `:ok`, or `{:error, {:session | :persona_run | :day, limit, spent}}` (micro-USD)
  when spend has reached a cap for a call with this `purpose`:

  - session: game calls only, against the game's spend in that session,
    except for team (GitHub) sessions, which skip this cap;
  - persona_run: persona calls, against that session's persona spend (one
    playtest run per session), default #{@default_persona_run_micro_usd} when unset;
  - day: every call, bot calls included.

  Calls without a session only face the day cap.
  """
  def check_spend_caps(session_id, purpose \\ "gm", now \\ DateTime.utc_now()) do
    caps = Application.get_env(:ex_tales_forge, :ai_spend_caps, [])
    session_cap = TeamSession.session_limit(session_id, purpose, caps)

    persona_cap =
      if purpose == "persona",
        do: caps[:persona_run_micro_usd] || @default_persona_run_micro_usd

    with :ok <- check_cap(%{kind: :session, limit: session_cap}, session_id, now),
         :ok <- check_cap(%{kind: :persona_run, limit: persona_cap}, session_id, now) do
      check_cap(%{kind: :day, limit: caps[:day_micro_usd]}, session_id, now)
    end
  end

  @doc "UTC instant of the latest midnight in Europe/Stockholm at `now`."
  def day_start(%DateTime{} = now), do: local_midnight(local_date(now))

  @doc "Start of the Europe/Stockholm calendar month containing `now`, as UTC."
  def month_start(%DateTime{} = now), do: local_midnight(Date.beginning_of_month(local_date(now)))

  @doc "The Europe/Stockholm calendar date of `now` (the day used by the day cap)."
  def local_date(%DateTime{} = now) do
    now |> DateTime.shift_zone!(@day_zone, TimeZoneInfo.TimeZoneDatabase) |> DateTime.to_date()
  end

  defp local_midnight(%Date{} = date) do
    db = TimeZoneInfo.TimeZoneDatabase
    {:ok, midnight} = DateTime.new(date, ~T[00:00:00], @day_zone, db)
    DateTime.shift_zone!(midnight, "Etc/UTC")
  end

  # `cap` is `%{kind: kind, limit: limit_micro_usd}`.
  defp check_cap(%{limit: nil}, _session_id, _now), do: :ok
  defp check_cap(%{kind: kind}, nil, _now) when kind != :day, do: :ok

  defp check_cap(cap, session_id, now) do
    spent =
      case cap.kind do
        :session -> total_cost_for_session(session_id)
        :persona_run -> persona_totals(session_id).cost_micro_usd
        :day -> total_cost_since(day_start(now))
      end

    if spent >= cap.limit, do: {:error, {cap.kind, cap.limit, spent}}, else: :ok
  end

  defp sum_cost(query) do
    query
    |> select([c], type(coalesce(sum(c.cost_micro_usd), 0), :integer))
    |> Repo.one()
  end

  defp prices(model) do
    name = model |> String.split("/") |> List.last()
    Map.get(Application.get_env(:ex_tales_forge, :llm_prices, %{}), name)
  end

  defp rates_for(%{long_context: %{threshold: threshold} = long}, input) when input >= threshold,
    do: long

  defp rates_for(prices, _input), do: prices
end

defmodule TalesForge.AI.Calls.Tags do
  @moduledoc """
  World/module and game-system tags for `ai_calls` rows.

  - `adventure_id`: the adventure pack the session plays (`world_state["adventure_id"]`,
    e.g. `tin_valley`), the "module" layer.
  - `game_system`: the rules system. Every pack uses the built-in 1d20
    roll-under skill system today (`#{inspect("skill_d20")}`, see
    `TalesForge.Game.Rules.DiceSystem`); a session whose world_state carries
    `"game_system"` overrides it.

  Calls without a session (or with an unknown one) get nil tags.
  """

  import Ecto.Query

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @default_game_system TalesForge.Game.Rules.DiceSystem.default()

  @empty %{adventure_id: nil, game_system: nil}

  def default_game_system, do: @default_game_system

  @doc "Tags from a session's world_state map."
  def for_world(%{} = world) do
    case world["adventure_id"] do
      id when is_binary(id) and id != "" ->
        %{adventure_id: id, game_system: world["game_system"] || @default_game_system}

      _ ->
        @empty
    end
  end

  def for_world(_world), do: @empty

  @doc "Tags for a session id: one primary-key read of two world_state keys."
  def for_session(session_id) when is_binary(session_id) do
    with {:ok, id} <- Ecto.UUID.cast(session_id),
         {adventure_id, game_system} <-
           Repo.one(
             from s in GameSession,
               where: s.id == ^id,
               select:
                 {fragment("?->>'adventure_id'", s.world_state),
                  fragment("?->>'game_system'", s.world_state)}
           ) do
      for_world(%{"adventure_id" => adventure_id, "game_system" => game_system})
    else
      _ -> @empty
    end
  end

  def for_session(_session_id), do: @empty
end

defmodule TalesForge.AI.Calls.TeamSession do
  @moduledoc """
  The $1 session cap skips GitHub team sessions, including older sessions
  with no owner (every prod tale created before X sign-in). Playtest bot
  sessions still face the session cap. The day pool still applies to
  everyone, team included.
  """

  import Ecto.Query, only: [where: 3]

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo

  @bot_purposes ~w(persona scorer persona_interview conversation conversation_judge)

  @doc "The session cap for this call, or nil when it does not apply."
  @spec session_limit(Ecto.UUID.t() | nil, String.t(), keyword()) :: integer() | nil
  def session_limit(_session_id, purpose, _caps) when purpose in @bot_purposes, do: nil

  def session_limit(session_id, _purpose, caps) do
    case caps[:session_micro_usd] do
      nil -> nil
      limit -> if team?(session_id), do: nil, else: limit
    end
  end

  defp team?(nil), do: false

  defp team?(session_id) do
    case Repo.get(GameSession, session_id) do
      %GameSession{owner: owner} -> not bot_session?(session_id) and team_owner?(owner)
      _ -> false
    end
  end

  # Playtest runs create a bot-controlled character and no owner; they still
  # face the session cap. Human tales with no owner are pre-#776 team sessions.
  defp bot_session?(session_id) do
    GameCharacter
    |> where([c], c.game_session_id == ^session_id and c.controller == "bot")
    |> Repo.exists?()
  end

  defp team_owner?(nil), do: true
  defp team_owner?("reviewer:" <> _), do: false

  defp team_owner?(owner) do
    # Player ids are UUIDs. Team owners are GitHub logins (or email).
    match?(:error, Ecto.UUID.cast(owner))
  end
end

defmodule TalesForge.AI.Calls.Draft do
  @moduledoc """
  The creation GM's calls (purpose `creation_gm`) have no game session: their
  `ai_calls` rows carry the id of the player's stored character draft
  (`character_drafts.id`, column `draft_id`), and this module caps the spend
  per draft. `TalesForge.AI.Calls.check_spend_caps/3` takes a session id only,
  so a draft id needs its own check; a session id is never faked for it.

  The draft cap uses the session limit (`AI_CAP_SESSION_USD`, config
  `:ai_spend_caps` `:session_micro_usd`), so a draft may spend what a session
  may. Both are off when the limit is unset. The day cap
  (`AI_CAP_DAY_USD`) applies to every call, as for any other.

  The draft row is deleted when the tale begins; its rows keep their tag
  (there is no foreign key), so the cost stays attributable.
  """

  import Ecto.Query

  alias TalesForge.AI.Calls
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @doc "Micro-USD spent by the creation GM on one draft (the rows tagged with `draft_id`)."
  @spec total_cost(Ecto.UUID.t()) :: non_neg_integer()
  def total_cost(draft_id) do
    AICall
    |> where([c], c.draft_id == ^draft_id)
    |> select([c], type(coalesce(sum(c.cost_micro_usd), 0), :integer))
    |> Repo.one()
  end

  @doc """
  `:ok`, or `{:error, {:draft | :day, limit, spent}}` (micro-USD) when the
  draft's spend has reached the session limit, or the day's spend the day
  limit. A call without a draft id only faces the day cap.
  """
  @spec check_spend_caps(Ecto.UUID.t() | nil, DateTime.t()) ::
          :ok | {:error, {:draft | :day, integer(), integer()}}
  def check_spend_caps(draft_id, now \\ DateTime.utc_now()) do
    caps = Application.get_env(:ex_tales_forge, :ai_spend_caps, [])

    with :ok <- check(:draft, caps[:session_micro_usd], draft_id && total_cost(draft_id)) do
      check(:day, caps[:day_micro_usd], Calls.total_cost_since(Calls.day_start(now)))
    end
  end

  defp check(kind, limit, spent) when is_integer(limit) and is_integer(spent) and spent >= limit,
    do: {:error, {kind, limit, spent}}

  defp check(_kind, _limit, _spent), do: :ok
end
