defmodule TalesForge.Game do
  @moduledoc """
  Owns: The turn engine: intent, rules (mechanics, combat, movement), trade, checks, sessions, turn records and the turn runner.

  Does not belong here: Prose or Jev calls and their cost log (use AI). Places and perception (use World). Character data (use Characters). Playtest and eval tooling (use Ops).

  The public module of the Game area (decision 0012). Other areas call this
  module, not the Game internals. Each function delegates at run time to the
  internal module that does the work. The functions are grouped by what
  callers need: sessions, the play page, rules, records and the intent read
  for the eval.

  Files inside `lib/ex_tales_forge/game/`
  call their siblings, never this module. A call from inside the area to
  this module closes a cycle in the file graph.

  The turn engine calls AI, Characters and World, so a file in those areas
  that calls this module also closes a cycle. These files still call Game
  internals directly until the area edges change (see the issues of the
  Turn area, #881 to #885).

  Types: the data that callers get back or pattern-match on.

    * `TalesForge.Game.Schemas.GameSession`, `TalesForge.Game.Schemas.Turn`,
      `TalesForge.Game.Schemas.TurnRecord` and
      `TalesForge.Game.Schemas.SessionEvent`: the Ecto schemas of a session,
      its turns, its turn records and its events.
    * `TalesForge.Game.Actions.SingleAction`,
      `TalesForge.Game.Actions.PlayerAction`,
      `TalesForge.Game.Actions.IntentExtraction`,
      `TalesForge.Game.Actions.ActionResult` and
      `TalesForge.Game.Actions.GMReply`: the typed shapes of the
      intent read, the action and the GM reply.
    * `TalesForge.Game.Intent.Clarify.Input`: the input of the clarify step.
    * `TalesForge.Game.Intent.Calibration.t()`: the confidence map of
      `calibrate/2`.
    * `TalesForge.Game.Checks.SelfCheck.ask()`: one ask of the self-check.

  """

  alias TalesForge.Game.Actions.IntentExtraction
  alias TalesForge.Game.Checks.NarrationGuard
  alias TalesForge.Game.Checks.SelfCheck
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Allowed
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Instance
  alias TalesForge.Game.Intent
  alias TalesForge.Game.Intent.Bands
  alias TalesForge.Game.Intent.Calibration
  alias TalesForge.Game.Intent.Clarify
  alias TalesForge.Game.Labels
  alias TalesForge.Game.OutcomeRecord
  alias TalesForge.Game.PlayPanel
  alias TalesForge.Game.Processor.Scene
  alias TalesForge.Game.Records
  alias TalesForge.Game.Rules.Mechanics
  alias TalesForge.Game.Rules.RollLine
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.TurnRecord
  alias TalesForge.Game.Sessions

  # Sessions

  @doc "Creates a session with its world and player character (`TalesForge.Game.Sessions.create_session/1`)."
  @spec create_session(map()) :: {:ok, GameSession.t()} | {:error, term()}
  defdelegate create_session(attrs \\ %{}), to: Sessions

  @doc "The session with its player character (`TalesForge.Game.Sessions.get_session!/1`)."
  @spec get_session!(Ecto.UUID.t()) :: GameSession.t()
  defdelegate get_session!(id), to: Sessions

  @doc "Sends the player's words to the next turn (`TalesForge.Game.Sessions.submit_message/3`)."
  @spec submit_message(String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  defdelegate submit_message(session_id, text, opts \\ []), to: Sessions

  @doc "Stores a play page submit as a job and returns at once (#1053) (`TalesForge.Workers.ProcessSubmit.start/3`)."
  @spec start_submit(String.t(), String.t(), keyword()) ::
          {:ok, {:started, pid()}} | {:error, term()}
  defdelegate start_submit(session_id, text, opts),
    to: TalesForge.Workers.ProcessSubmit,
    as: :start

  @doc "The player action the session still works on, or nil (#1053) (`TalesForge.Workers.ProcessSubmit.pending/1`)."
  @spec pending_submit(String.t()) :: {:running, String.t()} | {:interrupted, String.t()} | nil
  defdelegate pending_submit(session_id), to: TalesForge.Workers.ProcessSubmit, as: :pending

  @doc "True when the session has a turn job that is not finished yet (#676)."
  @spec turn_unfinished?(String.t()) :: boolean()
  defdelegate turn_unfinished?(session_id), to: Sessions

  @doc "The story so far of a session (`TalesForge.Game.Sessions.transcript/1`)."
  @spec transcript(GameSession.t()) :: [map()]
  defdelegate transcript(session), to: Sessions

  @doc "The story entry of a turn's GM narrative (`TalesForge.Game.Sessions.gm_entry/1`)."
  @spec gm_entry(TalesForge.Game.Schemas.Turn.t()) :: map()
  defdelegate gm_entry(turn), to: Sessions

  @doc "The clarification question that waits for an answer (`TalesForge.Game.Sessions.pending_clarification/1`)."
  @spec pending_clarification(map() | nil) :: map() | nil
  defdelegate pending_clarification(world_state), to: Sessions

  @doc "Starts the scene job when the place has no scene yet (`TalesForge.Game.Sessions.ensure_scene/1`)."
  @spec ensure_scene(GameSession.t() | String.t()) :: {:ok, term()} | {:error, term()}
  defdelegate ensure_scene(session), to: Sessions

  @doc "The scene state of a session (`TalesForge.Game.Sessions.scene_status/1`)."
  @spec scene_status(String.t()) :: map()
  defdelegate scene_status(session_id), to: Sessions

  @doc "True when the place of the world needs a scene (`TalesForge.Game.Processor.Scene.needs_scene?/1`)."
  @spec needs_scene?(map() | nil) :: boolean()
  defdelegate needs_scene?(world_state), to: Scene

  @doc "The story entry of a scene (`TalesForge.Game.Processor.Scene.build_entry/1`)."
  @spec scene_entry(struct()) :: map()
  defdelegate scene_entry(scene), to: Scene, as: :build_entry

  @doc "Subscribes the caller to the session's events (`TalesForge.Game.Sessions.PubSub.subscribe/1`)."
  @spec subscribe(String.t()) :: :ok | {:error, term()}
  defdelegate subscribe(session_id), to: Sessions.PubSub

  @doc "`session` with its player's inventory and coins from the chronicle (`TalesForge.Game.Chronicle.Cast.put_goods/1`)."
  @spec put_goods(GameSession.t()) :: GameSession.t()
  defdelegate put_goods(session), to: Chronicle.Cast

  @doc "Every character's goods on the chronicle, by character id (`TalesForge.Game.Chronicle.Cast.goods/1`)."
  @spec goods(Ecto.UUID.t()) :: %{String.t() => map()}
  defdelegate goods(session_id), to: Chronicle.Cast

  @doc "The active memories of the game's player character (`TalesForge.Game.Memories.of_game/1`, #1173)."
  @spec memories(Ecto.UUID.t()) :: [map()]
  defdelegate memories(game_id), to: TalesForge.Game.Memories, as: :of_game

  # The play page

  @doc "The people of the Present panel (`TalesForge.Game.PlayPanel.present_npcs/3`)."
  @spec present_npcs(map(), map(), map()) :: [map()]
  defdelegate present_npcs(world_state, cast, strangers), to: PlayPanel

  @doc "The people the player character does not know by name, by slug (`TalesForge.Game.Chronicle.Strangers.of/1`)."
  @spec strangers(Ecto.UUID.t()) :: %{String.t() => map()}
  defdelegate strangers(session_id), to: Chronicle.Strangers, as: :of

  @doc "The wounds, vitality and coins line (`TalesForge.Game.PlayPanel.quick_stats/1`)."
  @spec quick_stats(map()) :: String.t()
  defdelegate quick_stats(character), to: PlayPanel

  @doc "The coins as gold, silver and copper (`TalesForge.Game.PlayPanel.format_coins/1`)."
  @spec format_coins(term()) :: String.t()
  defdelegate format_coins(coins), to: PlayPanel

  @doc "Turns an internal snake_case key into a plain-English label (`TalesForge.Game.Labels.humanize/1`)."
  @spec humanize(String.t() | atom() | nil) :: String.t() | nil
  defdelegate humanize(value), to: Labels

  # Rules

  @doc "The skill rows of a character: label, trained and effective level (`TalesForge.Game.Chronicle.SkillRows.of/1`)."
  @spec skill_rows(map()) :: [map()]
  defdelegate skill_rows(character), to: Chronicle.SkillRows, as: :of

  @doc "The stat of each skill (`TalesForge.Game.Rules.Mechanics.skill_stat_map/0`)."
  @spec skill_stat_map() :: %{String.t() => String.t()}
  defdelegate skill_stat_map, to: Mechanics

  @doc "The roll line of a turn (`TalesForge.Game.Rules.RollLine.text/1`)."
  @spec roll_line(map() | nil) :: String.t() | nil
  defdelegate roll_line(mechanical), to: RollLine, as: :text

  # Records

  @doc "The changeset of a session (`TalesForge.Game.Schemas.GameSession.changeset/2`)."
  @spec session_changeset(GameSession.t(), map()) :: Ecto.Changeset.t()
  defdelegate session_changeset(session, attrs), to: GameSession, as: :changeset

  @doc "The record of one turn (`TalesForge.Game.Records.get/2`)."
  @spec turn_record(Ecto.UUID.t(), pos_integer()) :: TurnRecord.t() | nil
  defdelegate turn_record(session_id, turn_number), to: Records, as: :get

  @doc "The outcome lines of a turn record (`TalesForge.Game.OutcomeRecord.prompt_lines/1`)."
  @spec outcome_lines(OutcomeRecord.t()) :: [String.t()]
  defdelegate outcome_lines(record), to: OutcomeRecord, as: :prompt_lines

  # The intent read, for the eval

  @doc "The rule-based intent read (`TalesForge.Game.Intent.heuristic_intent/2`)."
  @spec heuristic_intent(String.t(), map()) :: IntentExtraction.t()
  defdelegate heuristic_intent(raw_action, context), to: Intent

  @doc "The clarify band options (`TalesForge.Game.Intent.Bands.opts/2`)."
  @spec band_opts(:v1 | :v2, keyword()) :: keyword(float())
  defdelegate band_opts(version, overrides), to: Bands, as: :opts

  @doc "The clarify band of a read (`TalesForge.Game.Intent.Clarify.band/2`)."
  @spec band(map(), keyword()) :: Clarify.decision()
  defdelegate band(reading, opts), to: Clarify

  @doc "The action class of an action (`TalesForge.Game.Intent.Clarify.class/1`)."
  @spec action_class(atom()) :: atom()
  defdelegate action_class(action), to: Clarify, as: :class

  @doc "The calibrated confidence of a raw score (`TalesForge.Game.Intent.Calibration.apply/2`)."
  @spec calibrate(number() | nil, Calibration.t()) :: float() | nil
  defdelegate calibrate(raw, map), to: Calibration, as: :apply

  @doc "What the player asks to see in the self-check (`TalesForge.Game.Checks.SelfCheck.asks/1`)."
  @spec self_check_asks(String.t() | nil) :: [SelfCheck.ask()]
  defdelegate self_check_asks(text), to: SelfCheck, as: :asks

  @doc "The label of the self-check asks (`TalesForge.Game.Checks.SelfCheck.label/1`)."
  @spec self_check_label([SelfCheck.ask()]) :: String.t()
  defdelegate self_check_label(asks), to: SelfCheck, as: :label

  # Slash commands (#916, #920, decision 0025)

  @doc """
  The slash commands that `actor` can use now in the session, each with its
  valid targets (`TalesForge.Game.Chronicle.Allowed.allowed/2`).
  """
  @spec slash_commands(Ecto.UUID.t(), String.t()) :: [%{verb: String.t(), targets: [String.t()]}]
  def slash_commands(session_id, actor), do: Instance.chronicle(session_id, {:allowed, actor})

  @doc """
  Plays one slash command of `actor` on the session's chronicle and
  narrates the resolved facts (`TalesForge.Game.Chronicle.Talk.player/3`).
  """
  @spec slash_command(Ecto.UUID.t(), String.t(), String.t()) :: Talk.said()
  defdelegate slash_command(session_id, actor, input), to: Talk, as: :player

  # The chronicle read for the eval (#974): pure, no session and no Jev call

  @doc "The chronicle rows of a scene with no session (`TalesForge.Game.Chronicle.Offline.rows/3`)."
  @spec chronicle_scene(map(), [map()], [map()]) :: [Chronicle.row()]
  defdelegate chronicle_scene(world, characters, facts), to: Chronicle.Offline, as: :rows

  @doc "Jev's menu for `actor` on `rows` (`TalesForge.Game.Chronicle.Allowed.commands/3`)."
  @spec chronicle_commands([Chronicle.row()], String.t()) :: Allowed.menu()
  defdelegate chronicle_commands(rows, actor), to: Allowed, as: :commands

  @doc "The command line of a slash input (`TalesForge.Game.Chronicle.Offline.line/3`)."
  @spec chronicle_line([Chronicle.row()], String.t(), String.t()) :: String.t()
  defdelegate chronicle_line(rows, actor, input), to: Chronicle.Offline, as: :line

  @doc """
  The Jev request of the live free-text pick, with no session
  (`TalesForge.Game.Chronicle.Offline.pick_request/2`).
  """
  @spec chronicle_pick_request(String.t(), Allowed.menu()) :: {:ok, map()} | :none
  defdelegate chronicle_pick_request(text, menu), to: Chronicle.Offline, as: :pick_request

  @doc """
  The command line built from the slot answers of Jev
  (`TalesForge.Game.Chronicle.Offline.assemble/3`).
  """
  @spec chronicle_assemble({[Chronicle.row()], String.t()}, String.t(), map()) :: String.t()
  defdelegate chronicle_assemble(who, text, answers),
    to: Chronicle.Offline,
    as: :assemble

  @doc """
  The command that Elixir reads before Jev for the free text of `actor` on
  `rows`, or nil (`TalesForge.Game.Chronicle.Offline.answer/3`).
  """
  @spec chronicle_answer([Chronicle.row()], String.t(), String.t()) :: String.t() | nil
  defdelegate chronicle_answer(rows, actor, text), to: Chronicle.Offline, as: :answer

  @doc """
  The viewer's most recent resumable tale (`TalesForge.Game.Tales.latest_active/1`).
  """
  @spec latest_active_tale(TalesForge.Game.Tales.Viewer.t()) ::
          TalesForge.Game.Tales.Tale.t() | nil
  defdelegate latest_active_tale(viewer), to: TalesForge.Game.Tales, as: :latest_active

  @spec introduced_name?(String.t(), String.t() | nil) :: boolean()
  defdelegate introduced_name?(words, name), to: Chronicle.Commands.Introduced, as: :names?

  @spec guard_prices(String.t(), String.t(), [map()]) :: String.t()
  defdelegate guard_prices(line, speaker, offers), to: NarrationGuard

  @spec open_inn(String.t()) :: {:ok, map()} | {:error, term()}
  defdelegate open_inn(owner), to: TalesForge.Game.Inn, as: :open

  @spec recent_turns(String.t()) :: non_neg_integer()
  defdelegate recent_turns(owner), to: TalesForge.Game.Inn

  @spec say_to_character(
          %{game_id: Ecto.UUID.t(), slug: String.t(), words: String.t()},
          keyword()
        ) ::
          {:ok, TalesForge.Game.CharacterTalk.turn()} | {:error, String.t()}
  defdelegate say_to_character(input, opts \\ []), to: TalesForge.Game.CharacterTalk, as: :say

  @spec inn_slash(
          %{game_id: Ecto.UUID.t(), slug: String.t(), words: String.t()},
          keyword()
        ) ::
          {:ok, TalesForge.Game.CharacterTalk.turn() | %{chronicle: true, reply: String.t()}}
          | {:error, String.t()}
  defdelegate inn_slash(input, opts \\ []), to: TalesForge.Game.CharacterTalk.Slash, as: :run

  @spec inn_command(TalesForge.Game.Inn.Command.input()) ::
          {:ok, TalesForge.Game.Inn.Command.result()} | {:error, String.t()}
  defdelegate inn_command(input), to: TalesForge.Game.Inn, as: :command
end
