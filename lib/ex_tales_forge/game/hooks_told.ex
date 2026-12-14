defmodule TalesForge.Game.HooksTold do
  @moduledoc """
  Hooks told once (issue 899, decision 0031). One row is the fact "this NPC
  told this player character about this hook". The game writes it after the
  GM call; the GM never writes it. The GM prompt lists only the hooks that
  the NPC has not told the player character yet.

  A hook is pack data on an NPC: `%{"id" => id, "names" => [key name],
  "text" => text}`. The NPC told a hook when the narration names one of its
  key names. A hook with no key names is never recorded. Neither is a
  plain-text hook of an NPC row seeded before issue 899.
  """
  use Ecto.Schema
  import Ecto.Query

  alias TalesForge.Characters
  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Game.Turn.State
  alias TalesForge.Repo

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "hooks_told" do
    field :npc_character_id, :binary_id
    field :player_character_id, :binary_id
    field :hook_id, :string

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc """
  The ids of the hooks that `text` names by a key name.

      iex> hooks = [%{"id" => "osric_job", "names" => ["Osric"], "text" => "Osric pays."}, "A plain hook."]
      iex> TalesForge.Game.HooksTold.named(hooks, "Go see Osric Vane.")
      ["osric_job"]
      iex> TalesForge.Game.HooksTold.named(hooks, "The fire is warm.")
      []
  """
  @spec named([map() | String.t()] | nil, String.t() | nil) :: [String.t()]
  def named(hooks, text) when is_binary(text) do
    for %{"id" => id, "names" => names} <- List.wrap(hooks),
        Enum.any?(names, &(text =~ ~r/\b#{Regex.escape(&1)}\b/u)),
        do: id
  end

  def named(_hooks, _text), do: []

  @doc """
  After a stored turn (`TalesForge.Game.Outcome`): records the hooks that the
  narration names, for the NPCs present in the turn's prompt.
  """
  @spec after_turn({:ok, term()} | term(), State.t()) :: :ok
  def after_turn({:ok, _}, %State{narration: {:ok, gm_result}} = turn),
    do:
      record(
        turn.session.id,
        turn.prompt.context.intent_context["present_npcs"] || [],
        gm_result.narrative
      )

  def after_turn(_result, _turn), do: :ok

  @doc """
  Records, for each present NPC, the hooks that `narrative` names as told to
  the player character of the session. A fact that exists stays as it is.
  """
  @spec record(Ecto.UUID.t(), [String.t()], String.t() | nil) :: :ok
  def record(session_id, present_npc_ids, narrative) do
    told =
      for %{npc_id: npc_id, row: %{id: npc}, personality: definition} <-
            Characters.list(session_id),
          npc_id in present_npc_ids,
          hook_id <- named(definition["hooks"], narrative),
          do: {npc, hook_id}

    insert(told, Relationships.player_id(session_id))
  end

  defp insert([_ | _] = told, "" <> player) do
    now = DateTime.utc_now(:second)

    rows =
      for {npc, hook_id} <- told,
          do: %{
            npc_character_id: npc,
            player_character_id: player,
            hook_id: hook_id,
            inserted_at: now
          }

    Repo.insert_all(__MODULE__, rows, on_conflict: :nothing)
    :ok
  end

  defp insert(_told, _player), do: :ok

  @doc """
  The hooks told to the player character of the session, as a set of
  `{npc_character_id, hook_id}`.
  """
  @spec told(Ecto.UUID.t()) :: MapSet.t({Ecto.UUID.t(), String.t()})
  def told(session_id) do
    case Relationships.player_id(session_id) do
      nil ->
        MapSet.new()

      player ->
        __MODULE__
        |> where([h], h.player_character_id == ^player)
        |> select([h], {h.npc_character_id, h.hook_id})
        |> Repo.all()
        |> MapSet.new()
    end
  end
end
