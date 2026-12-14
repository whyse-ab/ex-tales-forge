defmodule TalesForge.Ops.Eval.JevOpts do
  @moduledoc """
  Eval-only switches for the Jev reader (`mix intent.eval` / `Eval.run/1`).

  They live in `opts[:jev][:switches]`. Request-switch defaults reproduce
  today's Jev request. `clarify_v2` and `runner_up` select the clarify
  band set used when scoring; the live path reads `JEV_CLARIFY_V2` from
  `TalesForge.Ops.Config`, not this struct.
  """

  @player_chars 600

  defstruct skill_split: false,
            player_chars: @player_chars,
            window: nil,
            window_tokens: nil,
            window_pad: [],
            clarify_v2: false,
            runner_up: nil

  @typedoc "Eval Jev request and band switches."
  @type t :: %__MODULE__{
          skill_split: boolean(),
          player_chars: pos_integer(),
          window: non_neg_integer() | nil,
          window_tokens: pos_integer() | nil,
          window_pad: [TalesForge.AI.Jev.exchange()],
          clarify_v2: boolean(),
          runner_up: float() | nil
        }

  @doc """
  Builds the switches from `mix intent.eval` flags, falling back to env vars.

  Flags win when set. Otherwise `SKILL_SPLIT`, `JEV_PLAYER_CHARS` and
  `JEV_CLARIFY_V2` are read. Booleans follow `TalesForge.Ops.Config`: `on`,
  `true` and `1` are true. Missing values are today's defaults (split and
  clarify v2 off, 600 chars, no runner-up override, the window of
  `TalesForge.Ops.Config`). `window` and `window_tokens` set the exchanges and
  the token budget of the window; `window_pad` is a JSON file of exchanges
  that fill a short window up to `window` (for cost and latency runs).

  `getenv` defaults to `System.get_env/1`; tests pass their own.
  """
  @spec from_flags(keyword(), (String.t() -> String.t() | nil)) :: t()
  def from_flags(opts, getenv \\ &System.get_env/1) do
    %__MODULE__{
      skill_split: bool(opts[:skill_split], getenv.("SKILL_SPLIT")),
      player_chars: int(opts[:player_chars], getenv.("JEV_PLAYER_CHARS"), @player_chars),
      window: opts[:window],
      window_tokens: opts[:window_tokens],
      window_pad: pad(opts[:window_pad]),
      clarify_v2: bool(opts[:clarify_v2], getenv.("JEV_CLARIFY_V2")),
      runner_up: number(opts[:runner_up])
    }
  end

  @doc "The clarify band set selected by `opts` (`:v2` when `clarify_v2` is on)."
  @spec band_version(keyword() | t()) :: :v1 | :v2
  def band_version(%__MODULE__{clarify_v2: true}), do: :v2
  def band_version(%__MODULE__{}), do: :v1

  def band_version(opts) when is_list(opts) do
    switches = Keyword.get(Keyword.get(opts, :jev, []), :switches)

    if opts[:clarify_v2] == true or match?(%__MODULE__{clarify_v2: true}, switches),
      do: :v2,
      else: :v1
  end

  defp bool(flag, _env) when is_boolean(flag), do: flag

  defp bool(nil, env), do: env in ~w(on true 1)

  defp int(n, _env, _default) when is_integer(n) and n > 0, do: n
  defp int(nil, env, default) when env in [nil, ""], do: default

  defp int(nil, env, _default) when is_binary(env) do
    case Integer.parse(String.trim(env)) do
      {n, ""} when n > 0 ->
        n

      _ ->
        raise ArgumentError, "expected a positive integer, got: #{inspect(env)}"
    end
  end

  defp pad(nil), do: []
  defp pad(path), do: path |> File.read!() |> Jason.decode!()

  defp number(n) when is_number(n) and n >= 0, do: n / 1
  defp number(nil), do: nil
end

defmodule TalesForge.Ops.Eval.JevRequest do
  @moduledoc """
  Builds the Jev request the eval reader posts: candidates, state and
  questions, honouring `t:TalesForge.Ops.Eval.JevOpts.t/0`.

  With default switches this is the same request as `AIJev.intent_state/2`,
  `AIJev.intent_questions/3` and `AIJev.self_check/1`. The live path does not
  call this module.
  """

  alias TalesForge.AI.Jev, as: AIJev
  alias TalesForge.Ops.Eval.JevOpts

  @player_chars 600

  @doc """
  The Jev request for an eval item: candidates, state and questions.
  """
  @spec request(map(), String.t(), JevOpts.t() | keyword()) :: %{
          candidates: [AIJev.candidate()],
          state: map(),
          questions: keyword()
        }
  def request(context, text, switches \\ %JevOpts{})

  def request(context, text, jev_opts) when is_list(jev_opts) do
    request(context, text, switches(jev_opts))
  end

  def request(context, text, %JevOpts{} = switches) do
    candidates = AIJev.intent_candidates(context)

    questions =
      candidates
      |> AIJev.intent_questions(AIJev.intent_catalogue(), switches.skill_split)
      |> AIJev.self_check()

    %{candidates: candidates, state: state(context, text, switches), questions: questions}
  end

  @doc """
  The cache key of a Jev request: the hex SHA-256 of its content (`model`,
  `state`, `questions`) in a canonical form, with every map's keys sorted.
  """
  @spec request_key(map(), keyword(), String.t() | nil) :: String.t()
  def request_key(state, questions, model) do
    %{model: model, state: state, questions: Jev.questions(questions)}
    |> canonical()
    |> :erlang.term_to_binary()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  @spec cached_post(%{state: map(), questions: keyword()}, keyword(), String.t() | nil) ::
          {:ok, map(), boolean()} | {:error, term()}
  def cached_post(%{state: state, questions: questions}, post_opts, nil) do
    with {:ok, reply} <- AIJev.post(state, questions, post_opts), do: {:ok, reply, false}
  end

  def cached_post(%{state: state, questions: questions}, post_opts, dir) do
    path = Path.join(dir, request_key(state, questions, post_opts[:model]) <> ".etf")

    case File.read(path) do
      {:ok, binary} ->
        {:ok, :erlang.binary_to_term(binary), true}

      {:error, _} ->
        with {:ok, reply} <- AIJev.post(state, questions, post_opts) do
          File.mkdir_p!(dir)
          File.write!(path, :erlang.term_to_binary(reply))
          {:ok, reply, false}
        end
    end
  end

  def switches(jev_opts) do
    case Keyword.get(jev_opts, :switches) do
      %JevOpts{} = switches -> switches
      _other -> %JevOpts{}
    end
  end

  defp state(context, text, switches) do
    opts = [window: switches.window, window_tokens: switches.window_tokens]
    window = context |> padded(switches) |> Map.get("exchanges") |> AIJev.window(opts)

    context
    |> AIJev.intent_state(text)
    |> AIJev.put_exchanges(window)
    |> Map.put("player_text", player_text(text, switches.player_chars))
  end

  # Fills a short window with the `window_pad` exchanges, oldest first.
  defp padded(context, %JevOpts{window: n, window_pad: pad}) when is_integer(n) and pad != [] do
    have = List.wrap(context["exchanges"])
    Map.put(context, "exchanges", Enum.take(pad, max(n - length(have), 0)) ++ have)
  end

  defp padded(context, _switches), do: context

  defp player_text(text, chars) do
    text |> to_string() |> String.trim() |> String.slice(0, chars || @player_chars)
  end

  defp canonical(%_{} = struct), do: struct |> Map.from_struct() |> canonical()

  defp canonical(map) when is_map(map),
    do: map |> Enum.map(fn {k, v} -> {to_string(k), canonical(v)} end) |> Enum.sort()

  defp canonical(list) when is_list(list), do: Enum.map(list, &canonical/1)
  defp canonical(atom) when is_atom(atom) and atom not in [nil, true, false], do: to_string(atom)
  defp canonical(other), do: other
end

defmodule TalesForge.Ops.Eval.JevCall do
  @moduledoc """
  One Jev call of the eval reader: the post options from the eval options, the
  cache, and what the eval reports of the call.
  """

  alias TalesForge.Ops.Eval.JevRequest

  @jev_model "jev-1.13.0"
  @default_timeout_ms 4_000

  @doc """
  Posts `request` (or reads it from the cache dir in `jev_opts`). Returns
  `{:ok, reply, meta}`, `meta` holding `cached`, `latency_ms` (the wait for the
  reply or the cache read) and `input_tokens`; or `{:error, reason}`.
  """
  @spec post(%{state: map(), questions: keyword()}, keyword()) ::
          {:ok, map(), map()} | {:error, term()}
  def post(request, jev_opts) do
    cache_dir = Keyword.get(jev_opts, :cache_dir)

    case :timer.tc(
           fn -> JevRequest.cached_post(request, post_opts(jev_opts), cache_dir) end,
           :millisecond
         ) do
      {ms, {:ok, reply, cached?}} ->
        {:ok, reply,
         %{cached: cached?, latency_ms: ms, input_tokens: get_in(reply, [:usage, :input_tokens])}}

      {_ms, error} ->
        error
    end
  end

  defp post_opts(jev_opts) do
    [
      model: Keyword.get(jev_opts, :model, @jev_model),
      max_retries: Keyword.get(jev_opts, :max_retries, 0),
      receive_timeout: Keyword.get(jev_opts, :timeout_ms, @default_timeout_ms)
    ]
    |> maybe_key(Keyword.get(jev_opts, :api_key))
  end

  defp maybe_key(opts, key) when is_binary(key) and key != "",
    do: Keyword.put(opts, :api_key, key)

  defp maybe_key(opts, _key), do: opts
end
