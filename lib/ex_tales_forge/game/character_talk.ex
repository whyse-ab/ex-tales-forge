defmodule TalesForge.Game.CharacterTalk do
  @moduledoc """
  The game side of the character talk harness (#1218,
  `TalesForge.Ops.CharacterTalk`). It starts a temporary session of an
  adventure, sets up a scene on its chronicle, and plays one line of the
  player to one character through the real turn: the chronicle `/say`, the
  turn steps and the character voice call (`TalesForge.Game.CharacterVoice`).
  The public doors are on `TalesForge.Game`.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Actions.GMReply
  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Actions.SingleAction
  alias TalesForge.Game.CharacterTalk.Scene
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk
  alias TalesForge.Game.Effects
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

  @typedoc "One played line: the character's reply and the messages of its call."
  @type exchange :: %{
          reply: String.t() | nil,
          messages: [%{role: String.t(), content: String.t()}]
        }

  @typedoc "Gets the messages of the character voice call and returns the reply."
  @type caller :: ([map()] -> {:ok, String.t()} | {:error, term()}) | nil

  @doc "Starts a temporary session of `adventure_id`, or says that the adventure is unknown."
  @spec open(String.t()) :: {:ok, Ecto.UUID.t()} | {:error, String.t()}
  def open(adventure_id) do
    packs = Path.join(:code.priv_dir(:ex_tales_forge), "adventures")

    if is_binary(adventure_id) and Regex.match?(~r/^[a-z0-9_-]+$/, adventure_id) and
         File.dir?(Path.join(packs, adventure_id)) do
      {:ok, session} = Sessions.create_session(%{adventure_id: adventure_id})
      {:ok, session.id}
    else
      {:error, "unknown adventure #{inspect(adventure_id)}"}
    end
  end

  @doc "Sets up `scene` for the character `slug` in the session, or says what is unknown."
  @spec setup(Ecto.UUID.t(), String.t(), scene()) :: :ok | {:error, String.t()}
  defdelegate setup(session_id, slug, scene), to: Scene

  @doc "The people of the session, by slug."
  @spec people(Ecto.UUID.t()) :: [%{slug: String.t(), name: String.t(), gm?: boolean()}]
  def people(session_id) do
    Repo.all(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id,
        order_by: [asc: c.slug],
        select: %{slug: c.slug, name: c.name, gm?: c.controller == "gm"}
    )
  end

  @doc """
  Plays the player's `words` to the character `slug` as one real turn.

  `caller` gets the messages of the character voice call and returns
  `{:ok, reply}` or `{:error, reason}`, or is nil for the configured LLM
  adapter. With `dry_run: true` the turn builds
  the prompt and calls nothing; the reply is nil. The turn is stored, so the
  next turn's prompt has this talk in its recent talk.
  """
  @spec say(%{session_id: Ecto.UUID.t(), slug: String.t(), words: String.t()}, keyword()) ::
          {:ok, exchange()} | {:error, String.t()}
  def say(%{session_id: session_id, slug: slug, words: words}, opts \\ []) do
    caller = opts[:caller]
    line = "/say #{words} to #{name(session_id, slug)}"
    player = Cast.player(session_id)

    case Talk.player(session_id, player, line) do
      %{outcome: {:said, _text}} -> turn(%{id: session_id, caller: caller, opts: opts}, line)
      %{outcome: {:refused, reason}} -> {:error, "#{slug} does not hear you: #{reason}"}
      other -> {:error, "#{slug} does not hear you: #{inspect(Map.get(other, :outcome))}"}
    end
  end

  defp turn(%{id: session_id, caller: caller, opts: opts}, line) do
    me = self()
    dry_run? = opts[:dry_run] == true

    gm = fn gm_turn ->
      send(me, {:character_talk_messages, gm_turn.messages})

      cond do
        dry_run? -> {:ok, %GMReply{narrative: ""}}
        is_nil(caller) -> configured(gm_turn)
        true -> call(caller, gm_turn.messages)
      end
    end

    adapters = %Effects{gm: gm, stream: fn _id, _chunk -> :ok end}

    action =
      PlayerAction.encode(%PlayerAction{
        overall_intent: line,
        action: %SingleAction{action_type: :talk}
      })

    case Turn.run(session_id, {line, action}, said: true, adapters: adapters) do
      {:ok, _payload} ->
        reply = if dry_run?, do: nil, else: narrative(session_id)
        {:ok, %{reply: reply, messages: last_messages([])}}

      {:error, reason} ->
        {:error, "the turn failed: #{inspect(reason)}"}
    end
  end

  # The configured LLM adapter, as a live turn calls it (lean reply).
  defp configured(gm_turn) do
    %Effects{}.gm.(gm_turn)
  end

  defp call(caller, messages) do
    case caller.(messages) do
      {:ok, text} when is_binary(text) -> {:ok, %GMReply{narrative: text}}
      {:error, reason} -> {:error, reason}
      other -> {:error, {:bad_reply, other}}
    end
  end

  # The messages of the last call of this turn.
  defp last_messages(acc) do
    receive do
      {:character_talk_messages, messages} -> last_messages(messages)
    after
      0 -> acc
    end
  end

  defp narrative(session_id) do
    Repo.one(
      from t in TurnRow,
        where: t.game_session_id == ^session_id,
        order_by: [desc: t.turn_number],
        limit: 1,
        select: t.narrative
    )
  end

  @doc "Deletes the temporary session and its records, and the AI call rows of the session."
  @spec close(Ecto.UUID.t()) :: :ok
  def close(session_id) do
    Repo.delete_all(from a in AICall, where: a.game_session_id == ^session_id)
    Repo.delete_all(from s in GameSession, where: s.id == ^session_id)
    :ok
  end

  defp name(session_id, slug) do
    rows = TalesForge.Game.Chronicle.load(session_id)
    Facts.name(rows, TalesForge.Game.Chronicle.Session.id(session_id, slug) || slug)
  end
end
