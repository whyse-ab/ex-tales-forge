defmodule TalesForge.Turn.Run do
  @moduledoc """
  One turn as one pipe over a `%Turn{}` struct (ex-tales-forge
  `docs/architecture.md`):

      {session, number}
      |> Turn.new({raw_action, intent}, opts)
      |> PremiseCheck.Step.check()
      |> Turn.Mechanics.apply()
      |> Turn.Reactions.react()
      |> Turn.Place.settle()
      |> Turn.Notice.select()
      |> Turn.Prompt.build()
      |> Turn.Gm.narrate()
      |> Turn.Outcome.persist()
      |> Turn.result()

  The intent step (`Jev.classify`, `TalesForge.AI.Jev.Reading`) runs before
  the turn job, and its result is the `intent` field.

  Each stage writes its own field: `premise`, `outcome`, `npcs`, `notice`, `prompt`,
  `narration` and `result`. When the narration guard replaced the GM text,
  `gm_text` keeps the GM's own text, and `gm_streamed` tells whether the GM
  streamed (`TalesForge.Turn.Checks.NarrationGuard.Step`). The feature flags and the role are read one time,
  in `new/3`. IO goes through `adapters` (`TalesForge.Turn.Adapters`).
  A rejected action is data (`outcome.handler` has `"rejected" => true`). A
  failed GM call is data too: `narration` is `{:error, reason}`, and the
  stages after it pass the turn through.

  `cast` is the session's GM characters as the turn loaded them
  (`TalesForge.Characters.Cast`, from their rows); the board carries them on
  through the turn (`board.cast`: a wound, a new minor foe, a gut reaction)
  to the store.
  """

  alias TalesForge.Characters
  alias TalesForge.Characters.Cast
  alias TalesForge.Ops.Config
  alias TalesForge.Turn.Adapters
  alias TalesForge.Turn.Checks.HistoryStrip
  alias TalesForge.Turn.Intention
  alias TalesForge.Turn.Schemas.GameSession
  alias TalesForge.Turn.Structs.PlayerAction
  alias TalesForge.Turn.Trade.Offer

  defstruct [
    :session,
    :number,
    :raw_action,
    :history_action,
    :intent,
    :intention,
    :role,
    :outcome,
    :notice,
    :prompt,
    :narration,
    :result,
    :gm_text,
    gm_streamed: false,
    cast: %{},
    opts: [],
    flags: %{},
    injected: false,
    adapters: %Adapters{},
    premise: %{first: nil, findings: []},
    npcs: %{reactions: []}
  ]

  @type t :: %__MODULE__{
          session: GameSession.t(),
          number: integer(),
          raw_action: String.t(),
          history_action: String.t(),
          intent: PlayerAction.t(),
          intention: Intention.t(),
          role: atom(),
          outcome: map() | nil,
          notice: %{level: atom(), details: [String.t()]} | nil,
          prompt: map() | nil,
          narration: {:ok, struct()} | {:error, term()} | nil,
          result: {:ok, map()} | {:error, term()} | nil,
          gm_text: String.t() | nil,
          gm_streamed: boolean(),
          cast: Cast.t(),
          opts: keyword(),
          flags: %{atom() => boolean()},
          injected: boolean(),
          adapters: Adapters.t(),
          premise: %{first: [map()] | nil, findings: [map()]},
          npcs: %{reactions: [map()]}
        }

  @doc """
  A new turn. Reads the feature flags and the role one time. `opts` are the
  intent options of `TalesForge.Turn.Processor.run/3` plus `:adapters`,
  `:flags` and `:cast` (for tests; else `TalesForge.Characters.cast/1`).
  The session's `world_state["character"]`
  is the acting character, from its `characters` row
  (`TalesForge.Characters.put_sheets/1`, when the session is loaded); the
  turn plays its Intention (`intention`, `by: :human`).
  """
  @spec new({GameSession.t(), integer()}, {String.t(), PlayerAction.t()}, keyword()) :: t()
  def new({%GameSession{} = session, number}, {raw_action, %PlayerAction{} = answer}, opts \\ []) do
    # An answer to the open trade offer is the purchase it accepts (TalesForge.Turn.Trade.Offer).
    intent = Offer.answered(answer, session.world_state)
    flags = Keyword.get_lazy(opts, :flags, &read_flags/0)
    injected = flag?(flags, :history_strip_injection) and HistoryStrip.injected?(raw_action)

    %__MODULE__{
      session: session,
      number: number,
      raw_action: raw_action,
      history_action: if(injected, do: HistoryStrip.placeholder(), else: raw_action),
      intent: intent,
      intention: Intention.human(actor_id(session.world_state), intent),
      opts: opts,
      flags: flags,
      injected: injected
    }
    |> struct!(from_opts(opts, session.id))
  end

  # What the options give, else the defaults: the session's cast, the role
  # and the adapters.
  defp from_opts(opts, session_id) do
    [
      cast: Keyword.get_lazy(opts, :cast, fn -> Characters.cast(session_id) end),
      role: Keyword.get_lazy(opts, :role, &TalesForge.Ops.Admin.AppRole.role/0),
      adapters: Keyword.get(opts, :adapters, %Adapters{})
    ]
  end

  @doc "The feature flags of a turn, read from `TalesForge.Ops.Config`."
  @spec read_flags() :: %{atom() => boolean()}
  def read_flags do
    Map.merge(TalesForge.AI.Prompt.Ctx.read_flags(), %{
      turn_state_from_mechanics: Config.turn_state_from_mechanics?(),
      turn_apply_outcomes: Config.turn_apply_outcomes?(),
      history_strip_injection: Config.history_strip_injection?(),
      jev_catalogue_v2: Config.jev_catalogue_v2?(),
      jev_self_check: Config.jev_self_check?(),
      narration_guard: Config.narration_guard?()
    })
  end

  @doc "True when `flag` is on."
  @spec flag?(t() | map(), atom()) :: boolean()
  def flag?(%__MODULE__{flags: flags}, flag), do: flag?(flags, flag)
  def flag?(flags, flag) when is_map(flags), do: Map.get(flags, flag, false) == true

  @doc "The world state before the turn (`%{}` when the session has none)."
  @spec world_before(t()) :: map()
  def world_before(%__MODULE__{session: session}), do: session.world_state || %{}

  @doc "The result of the turn: `{:ok, payload}` or `{:error, reason}`."
  @spec result(t()) :: {:ok, map()} | {:error, term()}
  def result(%__MODULE__{narration: {:ok, _}, result: result}), do: result
  def result(%__MODULE__{narration: error}), do: error

  # The acting character's slug; a world the rules cannot read fails inside
  # the recorded rules step, not here.
  defp actor_id(%{"character" => %{"id" => id}}), do: id
  defp actor_id(_world), do: nil
end
