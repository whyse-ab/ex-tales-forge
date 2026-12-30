defmodule TalesForge.Game.CharacterTalk do
  @moduledoc """
  The game side of the character talk harness (#1218,
  `TalesForge.Ops.CharacterTalk`). It starts a temporary game of an
  adventure, sets up a scene on its chronicle, and plays one line of the
  player to one character through the real turn: the chronicle `/say`, the
  turn steps and the character voice call (`TalesForge.Game.CharacterVoice`).
  The public doors are on `TalesForge.Game`.
  """

  import Ecto.Query

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk.Capture
  alias TalesForge.Game.CharacterTalk.Scene
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Schemas.Turn, as: TurnRow
  alias TalesForge.Game.Sessions
  alias TalesForge.Game.Turn
  alias TalesForge.Repo
  alias TalesForge.Schemas.AICall

  @typedoc """
  A scene to set up: `:place`, `:trust`, `:items`, `:witnesses`, `:known`,
  `:player_name` and `:player_sex`. A nil value keeps the start of the game.
  """
  @type scene :: %{optional(atom()) => term()}

  @typedoc "One played line: the character's reply, the messages of its call and its mind step."
  @type turn :: %{
          reply: String.t() | nil,
          messages: [%{role: String.t(), content: String.t()}],
          mind_step: map() | nil
        }

  @typedoc "Gets the messages of the character voice call and returns the reply."
  @type caller :: ([map()] -> {:ok, String.t()} | {:error, term()}) | nil

  @doc "Starts a temporary game of `adventure_id`, or says that the adventure is unknown."
  @spec open(String.t()) :: {:ok, Ecto.UUID.t()} | {:error, String.t()}
  def open(adventure_id) do
    adventures = Path.join(:code.priv_dir(:ex_tales_forge), "adventures")

    if is_binary(adventure_id) and Regex.match?(~r/^[a-z0-9_-]+$/, adventure_id) and
         File.dir?(Path.join(adventures, adventure_id)) do
      {:ok, game} = Sessions.create_session(%{adventure_id: adventure_id})
      {:ok, game.id}
    else
      {:error, "unknown adventure #{inspect(adventure_id)}"}
    end
  end

  @doc "Sets up `scene` for the character `slug` in the game, or says what is unknown."
  @spec setup(Ecto.UUID.t(), String.t(), scene()) :: :ok | {:error, String.t()}
  defdelegate setup(game_id, slug, scene), to: Scene

  @doc """
  Plays the player's `words` to the character `slug` as one real turn.

  `caller` gets the messages of the character voice call and returns
  `{:ok, reply}` or `{:error, reason}`, or is nil for the configured LLM
  adapter. With `dry_run: true` the turn builds
  the prompt and calls nothing; the reply is nil. The turn is stored, so the
  next turn's prompt has this talk in its recent talk.
  """
  @spec say(%{game_id: Ecto.UUID.t(), slug: String.t(), words: String.t()}, keyword()) ::
          {:ok, turn()} | {:error, String.t()}
  def say(%{game_id: game_id, slug: slug, words: words}, opts \\ []) do
    caller = opts[:caller]
    line = "/say #{words} to #{name(game_id, slug)}"
    player = Cast.player(game_id)

    case Talk.player(game_id, player, line) do
      %{outcome: {:said, _text}} -> turn(%{id: game_id, caller: caller, opts: opts}, line)
      %{outcome: {:refused, reason}} -> {:error, "#{slug} does not hear you: #{reason}"}
      other -> {:error, "#{slug} does not hear you: #{inspect(Map.get(other, :outcome))}"}
    end
  end

  @doc false
  @spec turn(%{id: Ecto.UUID.t(), caller: caller(), opts: keyword()}, String.t()) ::
          {:ok, turn()} | {:error, String.t()}
  def turn(%{id: game_id, caller: caller, opts: opts}, line) do
    dry_run? = opts[:dry_run] == true
    adapters = Capture.adapters(dry_run?, caller)

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{action_type: :talk}
      })

    extra = Keyword.take(opts, [:errand_decider, :ask])

    run_opts =
      if(opts[:ask], do: [adapters: adapters], else: [said: true, adapters: adapters]) ++ extra

    case Turn.run(game_id, {line, action}, run_opts) do
      {:ok, _payload} ->
        {messages, mind_step} = Capture.drain()
        reply = if dry_run?, do: nil, else: narrative(game_id)
        {:ok, %{reply: reply, messages: messages, mind_step: mind_step}}

      {:error, reason} ->
        {:error, "the turn failed: #{inspect(reason)}"}
    end
  end

  defp narrative(game_id) do
    Repo.one(
      from t in TurnRow,
        where: t.game_session_id == ^game_id,
        order_by: [desc: t.turn_number],
        limit: 1,
        select: t.narrative
    )
  end

  @doc "Deletes the temporary game and its records, and the AI call rows of the game."
  @spec close(Ecto.UUID.t()) :: :ok
  def close(game_id) do
    Repo.delete_all(from a in AICall, where: a.game_session_id == ^game_id)
    Repo.delete_all(from s in GameSession, where: s.id == ^game_id)
    :ok
  end

  defp name(game_id, slug) do
    rows = TalesForge.Game.Chronicle.load(game_id)
    Facts.name(rows, TalesForge.Game.Chronicle.Session.id(game_id, slug) || slug)
  end
end
