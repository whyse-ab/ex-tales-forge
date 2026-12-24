defmodule TalesForge.AI.Jev do
  @moduledoc """
  Owns: Jev calls, the AI call log and its cost (`ai/calls`), the LLM client and the supplier adapters. The AI area has no public module of its own. Decision 0017: AI only dispatches a call to the right model.

  Does not belong here: Game meaning (use Game): prompt text, Jev input and output structs, and rules. Player accounts (use Accounts). Turn records (use Game).

  The one public module for Jev calls (decision 0012, code areas). Other
  areas call Jev only through this module.

  Each function delegates to the Jev runtime modules of today
  (`TalesForge.AI.Jev.Intent` and its submodules, `TalesForge.AI.Jev.Intent.Read`,
  `TalesForge.AI.Jev.SelfCheck`, `TalesForge.AI.Jev.Window` and
  `TalesForge.AI.Jev.Pick`). This module has no logic of its own. `post/3`
  is the only door to the supplier client `Jev.HTTP`.
  """

  alias TalesForge.AI.Jev.{Failure, Gate, Intent, Path, Pick, SelfCheck, Window}
  alias TalesForge.AI.Jev.Intent.Read

  @typedoc "One candidate of the intent read (`TalesForge.AI.Jev.Intent.Read`)."
  @type candidate :: Read.candidate()

  @typedoc "The decoded reading of one intent call (`TalesForge.AI.Jev.Intent.Read`)."
  @type reading :: Read.reading()

  @typedoc "One exchange of the history window (`TalesForge.AI.Jev.Window`)."
  @type exchange :: Window.exchange()

  @typedoc "The result of the intent read that drives a turn (`TalesForge.AI.Jev.Intent`)."
  @type outcome :: Intent.outcome()

  # --- the supplier client -----------------------------------------------------

  @doc """
  Posts one Jev call with the supplier client `Jev.HTTP.post/3`. The `opts`
  go through unchanged: the caller sets the model, endpoint, retries and
  timeout.
  """
  @spec post(
          Jev.entry(),
          keyword(Jev.shorthand()) | %{atom() => Jev.shorthand()},
          [Jev.HTTP.option()]
        ) :: {:ok, Jev.reply()} | {:error, Jev.Error.t() | JSONCodec.Error.t() | Exception.t()}
  defdelegate post(state, questions, opts \\ []), to: Jev.HTTP

  @doc """
  Answers the questions of a pick about a text in one call, or `:none`
  (`TalesForge.AI.Jev.Pick.pick/3`).
  """
  @spec pick(String.t(), keyword(Pick.Question.t()), keyword()) ::
          {:ok, %{atom() => String.t() | nil}} | :none
  defdelegate pick(text, questions, opts), to: Pick

  @doc """
  Same as `pick/3`, returning `{:error, reason}` when the call fails
  (`TalesForge.AI.Jev.Pick.Result.pick/3`).
  """
  @spec pick_result(String.t(), keyword(Pick.Question.t()), keyword()) ::
          {:ok, %{atom() => String.t() | nil}} | {:error, term()} | :none
  defdelegate pick_result(text, questions, opts), to: TalesForge.AI.Jev.Pick.Result, as: :pick

  @doc "The Jev request of a pick (`TalesForge.AI.Jev.Pick.Request.new/3`)."
  @spec pick_request(String.t(), keyword(Pick.Question.t()), keyword()) ::
          {:ok, Pick.Request.t()} | :none
  defdelegate pick_request(text, questions, opts), to: Pick.Request, as: :new

  @doc "The answers of a Jev reply to a pick request (`TalesForge.AI.Jev.Pick.Request.picked/2`)."
  @spec picked({:ok, map()} | {:error, term()}, %{atom() => %{atom() => String.t()}}) ::
          {:ok, %{atom() => String.t() | nil}} | :none
  defdelegate picked(reply, labels), to: Pick.Request

  # --- gate, failure and boot log ---------------------------------------------

  @doc "True when the `:intent` Jev endpoint has a TypeSafe key (`TalesForge.AI.Jev.Gate`)."
  @spec configured?() :: boolean()
  defdelegate configured?, to: Gate

  @doc "`:ok` when a call may be made; else the reported reason (`TalesForge.AI.Jev.Gate.check/1`)."
  @spec check(String.t()) :: :ok | {:error, :no_key | :circuit_open}
  defdelegate check(where), to: Gate

  @doc "Reports a failed Jev call and returns `{type, meta}` (`TalesForge.AI.Jev.Failure.report/2`)."
  @spec report(term(), String.t()) :: {Failure.type(), %{String.t() => String.t()}}
  defdelegate report(reason, where), to: Failure

  @doc "Writes the one boot log line of the Jev setup (`TalesForge.AI.Jev.Gate.log_setup/0`)."
  @spec log_setup() :: :ok
  defdelegate log_setup, to: Gate

  # --- the intent read that drives a turn -------------------------------------

  @doc "Reads the player's action and decides the turn (`TalesForge.AI.Jev.Intent.resolve/3`)."
  @spec resolve(map(), String.t(), keyword()) :: outcome()
  defdelegate resolve(context, raw_action, opts \\ []), to: Intent

  @doc "Resolves the option that the player picked (`TalesForge.AI.Jev.Intent.resolve_option/3`)."
  @spec resolve_option(map(), map(), map()) :: outcome()
  defdelegate resolve_option(pending, option, context), to: Intent

  @doc "The `path` and `reason` of the intent step (`TalesForge.AI.Jev.Path.meta/2`)."
  @spec path_meta(:jev | :alias | :fallback, atom() | String.t()) :: %{String.t() => String.t()}
  defdelegate path_meta(path, reason), to: Path, as: :meta

  # --- pure request and reply helpers -----------------------------------------

  @doc "The candidates of the intent read (`TalesForge.AI.Jev.Intent.Read.candidates/1`)."
  @spec intent_candidates(map()) :: [candidate()]
  defdelegate intent_candidates(context), to: Read, as: :candidates

  @doc "The intent questions (`TalesForge.AI.Jev.Intent.Read.questions/1`)."
  @spec intent_questions([candidate()]) :: keyword()
  defdelegate intent_questions(candidates), to: Read, as: :questions

  @doc "The questions with the self-check question added (`TalesForge.AI.Jev.SelfCheck.ask/1`)."
  @spec self_check(keyword()) :: keyword()
  defdelegate self_check(questions), to: SelfCheck, as: :ask

  @doc "The `state` of the intent read (`TalesForge.AI.Jev.Intent.Read.state/2`)."
  @spec intent_state(map(), String.t()) :: map()
  defdelegate intent_state(context, text), to: Read, as: :state

  @doc "The `state` with the window as its exchanges (`TalesForge.AI.Jev.Intent.Read.put_exchanges/2`)."
  @spec put_exchanges(map(), [exchange()]) :: map()
  defdelegate put_exchanges(state, window), to: Read

  @doc "The history window of `exchanges` (`TalesForge.AI.Jev.Window.window/2`)."
  @spec window([exchange()] | nil, keyword()) :: [exchange()]
  defdelegate window(exchanges, opts \\ []), to: Window

  @doc "Decodes the reply of an intent call (`TalesForge.AI.Jev.Intent.Read.decode/3`)."
  @spec decode_intent(map(), [candidate()], keyword()) :: reading()
  defdelegate decode_intent(reply, candidates, opts \\ []), to: Read, as: :decode
end
