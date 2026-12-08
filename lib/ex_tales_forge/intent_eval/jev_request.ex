defmodule TalesForge.IntentEval.JevRequest do
  @moduledoc """
  Builds the Jev request the eval reader posts: candidates, state and
  questions, honouring `t:TalesForge.IntentEval.JevOpts.t/0`.

  With default switches this is the same request as `JevIntent.state/2`,
  `JevIntent.questions/1` and `JevSelfCheck.ask/1`. The live path does not
  call this module.
  """

  alias TalesForge.Game.{JevIntent, JevSelfCheck, JevWindow}
  alias TalesForge.IntentEval.JevOpts

  @player_chars 600

  @doc """
  The Jev request for an eval item: candidates, state and questions.
  """
  @spec request(map(), String.t(), JevOpts.t() | keyword()) :: %{
          candidates: [JevIntent.candidate()],
          state: map(),
          questions: keyword()
        }
  def request(context, text, switches \\ %JevOpts{})

  def request(context, text, jev_opts) when is_list(jev_opts) do
    request(context, text, switches(jev_opts))
  end

  def request(context, text, %JevOpts{} = switches) do
    candidates = JevIntent.candidates(context)

    questions =
      candidates
      |> JevIntent.questions(JevIntent.catalogue(), switches.skill_split)
      |> JevSelfCheck.ask()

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
    with {:ok, reply} <- Jev.HTTP.post(state, questions, post_opts), do: {:ok, reply, false}
  end

  def cached_post(%{state: state, questions: questions}, post_opts, dir) do
    path = Path.join(dir, request_key(state, questions, post_opts[:model]) <> ".etf")

    case File.read(path) do
      {:ok, binary} ->
        {:ok, :erlang.binary_to_term(binary), true}

      {:error, _} ->
        with {:ok, reply} <- Jev.HTTP.post(state, questions, post_opts) do
          File.mkdir_p!(dir)
          File.write!(path, :erlang.term_to_binary(reply))
          {:ok, reply, false}
        end
    end
  end

  @doc """
  `cached_post/3` with what the eval reports of a call: `{:ok, reply, meta}`,
  `meta` holding `cached`, `latency_ms` (the wait for the reply or the cache
  read) and `input_tokens`; or `{:error, reason}`.
  """
  @spec timed_post(%{state: map(), questions: keyword()}, keyword(), String.t() | nil) ::
          {:ok, map(), map()} | {:error, term()}
  def timed_post(request, post_opts, dir) do
    case :timer.tc(fn -> cached_post(request, post_opts, dir) end, :millisecond) do
      {ms, {:ok, reply, cached?}} ->
        {:ok, reply,
         %{cached: cached?, latency_ms: ms, input_tokens: get_in(reply, [:usage, :input_tokens])}}

      {_ms, error} ->
        error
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
    window = context |> padded(switches) |> Map.get("exchanges") |> JevWindow.window(opts)

    context
    |> JevIntent.state(text)
    |> JevIntent.put_exchanges(window)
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
