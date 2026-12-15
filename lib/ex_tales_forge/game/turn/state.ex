defmodule TalesForge.Game.Turn.State do
  @moduledoc """
  One turn as one conn: a `%Turn.State{}` struct that each step gets, changes
  and gives on (decision 0033, ex-tales-forge `docs/architecture.md`). Like
  `Plug.Conn` and Kalevala's `Conn`, each step reads and writes only the
  fields it cares about. `TalesForge.Game.Turn.run/3` runs two lists of steps:

      decide:   PremiseCheck.Step.check, Game.Rolls.apply, Game.Reactions.react,
                Game.Place.settle, Game.Notice.select
      describe: Game.Prompt.build, Game.Gm.narrate, Chronicle.NpcOffer.follow,
                Chronicle.NpcLead.follow, Game.Outcome.persist

  and then `result/1`.

  The intent step (`Jev.classify`, `TalesForge.AI.Jev.Intent.Read`) runs before
  the turn job, and its result is the `intent` field.

  Each stage writes its own field: `premise`, `outcome`, `npcs`, `notice`, `prompt`,
  `narration` and `result`. When the narration guard replaced the GM text,
  `gm_text` keeps the GM's own text, and `gm_streamed` tells whether the GM
  streamed (`TalesForge.Game.Checks.NarrationGuard.Step`). The feature flags and the role are read one time,
  in `new/3`. IO goes through `adapters` (`TalesForge.Game.Effects`).

  A step can halt the conn (`halt/2`). `halted` is nil, `{:refused, reason}`
  or `{:failed, reason}`. The runner skips the decide steps of a halted conn.
  A refused conn still runs the describe steps: the GM narrates the refusal
  in character, and the turn changes nothing. A failed conn (a failed GM
  call) skips them too, and `result/1` gives its error.

  `cast` is the session's GM characters as the turn loaded them
  (`TalesForge.Characters.Cast`, from their rows); the board carries them on
  through the turn (`board.cast`: a wound, a new minor foe, a gut reaction)
  to the store.

  `chronicle` is the session's chronicle rows, loaded one time when the turn
  starts. `facts` are the chronicle rows this turn books (`book/2`). The steps
  book facts on the conn and write no chronicle row; the persist step writes
  `facts` once, with the turn row (#930).
  """

  alias TalesForge.Characters
  alias TalesForge.Characters.Cast
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Checks.HistoryStrip
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Effects
  alias TalesForge.Game.Intention
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Turn.State.Facts
  alias TalesForge.Ops.Config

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
    :halted,
    gm_streamed: false,
    cast: %{},
    opts: [],
    flags: %{},
    injected: false,
    adapters: %Effects{},
    premise: %{findings: []},
    npcs: %{reactions: []},
    chronicle: [],
    facts: [],
    chronicle_seq: nil
  ]

  @typedoc "Why a conn halted: the engine refused the action, or a step failed."
  @type halt :: {:refused, term()} | {:failed, term()}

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
          halted: halt() | nil,
          gm_streamed: boolean(),
          cast: Cast.t(),
          opts: keyword(),
          flags: %{atom() => boolean()},
          injected: boolean(),
          adapters: Effects.t(),
          premise: %{findings: [map()]},
          npcs: %{reactions: [map()]},
          chronicle: [Chronicle.row()],
          facts: [Chronicle.row()],
          chronicle_seq: integer() | nil
        }

  @doc """
  A new turn. Reads the feature flags and the role one time. `opts` are the
  intent options of `TalesForge.Game.Turn.run/3` plus `:adapters`,
  `:flags` and `:cast` (for tests; else `TalesForge.Characters.cast/1`).
  The session's `world_state["character"]`
  is the acting character, from its `characters` row
  (`TalesForge.Characters.put_sheets/1`, when the session is loaded); the
  turn plays its Intention (`intention`, `by: :human`).
  """
  @spec new({GameSession.t(), integer()}, {String.t(), PlayerAction.t()}, keyword()) :: t()
  def new({%GameSession{} = session, number}, {raw_action, %PlayerAction{} = intent}, opts \\ []) do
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
    |> Facts.load()
  end

  @doc "The chronicle as the turn sees it now (`TalesForge.Game.Turn.State.Facts.rows/1`)."
  defdelegate rows(turn), to: Facts

  @doc "Books one chronicle request on the conn (`TalesForge.Game.Turn.State.Facts.book/2`)."
  defdelegate book(turn, request), to: Facts

  # What the options give, else the defaults: the session's cast, the role
  # and the adapters.
  defp from_opts(opts, session_id) do
    [
      cast: Keyword.get_lazy(opts, :cast, fn -> Characters.cast(session_id) end),
      role: Keyword.get_lazy(opts, :role, &TalesForge.Ops.Admin.AppRole.role/0),
      adapters: Keyword.get(opts, :adapters, %Effects{})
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
      jev_self_check: Config.jev_self_check?()
    })
  end

  @doc "True when `flag` is on."
  @spec flag?(t() | map(), atom()) :: boolean()
  def flag?(%__MODULE__{flags: flags}, flag), do: flag?(flags, flag)
  def flag?(flags, flag) when is_map(flags), do: Map.get(flags, flag, false) == true

  @doc "The world state before the turn (`%{}` when the session has none)."
  @spec world_before(t()) :: map()
  def world_before(%__MODULE__{session: session}), do: session.world_state || %{}

  @doc """
  Halts the conn with `reason`. The first reason stays: a halted conn does
  not halt again.
  """
  @spec halt(t(), halt()) :: t()
  def halt(%__MODULE__{halted: nil} = turn, reason), do: %{turn | halted: reason}
  def halt(%__MODULE__{} = turn, _reason), do: turn

  @doc "True when a step halted the conn."
  @spec halted?(t()) :: boolean()
  def halted?(%__MODULE__{halted: halted}), do: halted != nil

  @doc "The result of the turn: `{:ok, payload}`, or the error of a failed conn."
  @spec result(t()) :: {:ok, map()} | {:error, term()}
  def result(%__MODULE__{halted: {:failed, reason}}), do: {:error, reason}
  def result(%__MODULE__{result: result}), do: result

  # The acting character's slug; a world the rules cannot read fails inside
  # the recorded rules step, not here.
  defp actor_id(%{"character" => %{"id" => id}}), do: id
  defp actor_id(_world), do: nil
end
