defmodule TalesForge.Game.Sessions.Enqueue do
  @moduledoc """
  Enqueues Tier 2 Oban jobs (scene and turn) for a session and manages its
  pending clarification state.
  """

  alias TalesForge.Game.Actions.PlayerAction
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions.PubSub, as: SessionPubSub
  alias TalesForge.Repo
  alias TalesForge.Workers.{ProcessScene, ProcessTurn}

  @doc "Enqueues a scene job for `session_id` and broadcasts `:scene_processing`."
  @spec scene(Ecto.UUID.t()) :: {:ok, :processing} | {:error, term()}
  def scene(session_id) do
    %{session_id: session_id}
    |> ProcessScene.new()
    |> Oban.insert()
    |> case do
      {:ok, _job} ->
        SessionPubSub.broadcast(session_id, {:scene_processing, %{}})
        {:ok, :processing}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Clears any pending clarification on `req.session`, enqueues the turn job
  and broadcasts `:turn_processing`. `gm` (`INTENT_JEV=on` only) adds the
  GM's quote and an optional note to the job args.
  """
  @spec turn(map(), PlayerAction.t(), map() | nil) ::
          {:ok, %{status: :processing}} | {:error, term()}
  def turn(
        %{session: session, raw_action: raw_action, opts: opts},
        %PlayerAction{} = player_action,
        gm
      ) do
    session
    |> clear_clarification()
    |> case do
      {:ok, session} ->
        %{
          session_id: session.id,
          raw_action: raw_action,
          player_action: PlayerAction.encode(player_action)
        }
        |> put_gm_args(gm)
        |> put_founder(Keyword.get(opts, :founder))
        |> put_said(Keyword.get(opts, :said))
        |> put_ask(Keyword.get(opts, :ask))
        |> ProcessTurn.new()
        |> Oban.insert()
        |> turn_enqueued(session.id)
    end
  end

  @doc """
  Stores the pending clarification on `session.world_state`, keeping the
  player's own words (`"player_text"`) for when an option is picked.
  """
  @spec save_clarification(GameSession.t(), map(), String.t()) ::
          {:ok, GameSession.t()} | {:error, Ecto.Changeset.t()}
  def save_clarification(%GameSession{} = session, clarification, raw_action) do
    pending = Map.put(clarification, "player_text", raw_action)
    world_state = Map.put(session.world_state || %{}, "pending_clarification", pending)

    session
    |> GameSession.changeset(%{world_state: world_state})
    |> Repo.update()
  end

  # The unique check lost a race with another submit: that turn runs (#676).
  defp turn_enqueued({:ok, %Oban.Job{conflict?: true}}, _session_id),
    do: {:error, :turn_in_progress}

  defp turn_enqueued({:ok, _job}, session_id) do
    SessionPubSub.broadcast(session_id, {:turn_processing, %{}})
    {:ok, %{status: :processing}}
  end

  defp turn_enqueued({:error, reason}, _session_id), do: {:error, reason}

  defp put_founder(args, founder) when is_binary(founder), do: Map.put(args, :founder, founder)
  defp put_founder(args, _founder), do: args

  defp put_said(args, true), do: Map.put(args, :said, true)
  defp put_said(args, _said), do: args

  defp put_ask(args, %{"person" => person, "hook" => hook})
       when is_binary(person) and is_binary(hook),
       do: Map.put(args, :ask, %{"person" => person, "hook" => hook})

  defp put_ask(args, _ask), do: args

  defp put_gm_args(args, nil), do: args

  defp put_gm_args(args, %{gm_quote: quote} = gm) do
    args = Map.put(args, :gm_quote, quote)
    if note = gm[:gm_note], do: Map.put(args, :gm_note, note), else: args
  end

  defp clear_clarification(%GameSession{} = session) do
    world_state = Map.delete(session.world_state || %{}, "pending_clarification")

    session
    |> GameSession.changeset(%{world_state: world_state})
    |> Repo.update()
  end
end
