defmodule TalesForge.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use TalesForge.DataCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias TalesForge.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import TalesForge.DataCase
    end
  end

  setup tags do
    TalesForge.DataCase.setup_sandbox(tags)
    :ok
  end

  @doc """
  Sets up the sandbox based on the test tags.
  """
  def setup_sandbox(tags) do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(TalesForge.Repo, shared: not tags[:async])

    test_pid = self()

    on_exit(fn ->
      stop_world_instances(if tags[:async], do: test_pid)
      Ecto.Adapters.SQL.Sandbox.stop_owner(pid)
    end)
  end

  @doc """
  The relationship score of the pack NPC `slug` toward the player character
  of the session, read from its fact.
  """
  def npc_score(session_id, slug) do
    npc = TalesForge.Characters.get(session_id, slug)

    TalesForge.Characters.Memory.Relationships.score(
      npc.row.id,
      TalesForge.Characters.Memory.Relationships.player_id(session_id)
    )
  end

  @doc """
  A helper that transforms changeset errors into a map of messages.

      assert {:error, changeset} = Accounts.create_user(%{password: "short"})
      assert "password is too short" in errors_on(changeset).password
      assert %{password: ["password is too short"]} = errors_on(changeset)

  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end

  @doc """
  Saves a session changeset with its characters, the way the turn does
  (`TalesForge.Characters.Store.save_session/1`), so a test can set up
  `world_state["character"]`: the column is stored without it.
  """
  def save_session!(%Ecto.Changeset{} = changeset) do
    {:ok, session} = TalesForge.Characters.Store.save_session(changeset)

    case Ecto.Changeset.get_change(changeset, :world_state) do
      %{"character" => %{} = sheet}
      when is_map_key(sheet, "inventory") or is_map_key(sheet, "coins") ->
        player = TalesForge.Game.Chronicle.Cast.player(session.id)

        if player,
          do: reset_chronicle!(session.id, %{player => Map.take(sheet, ~w(inventory coins))})

      _other ->
        :ok
    end

    session
  end

  @doc "Deletes the session's chronicle, so a test can seed a chronicle of its own (#920)."
  def clear_chronicle!(session_id) do
    import Ecto.Query

    TalesForge.Repo.delete_all(
      from e in TalesForge.Game.Schemas.SessionEvent,
        where:
          e.game_session_id == ^session_id and e.kind in ["chronicle.fact", "chronicle.refusal"]
    )
  end

  @doc """
  Writes the session's chronicle again from its characters (#920): the
  chronicle is the only store of goods, so a test that sets a sheet's
  `"inventory"` or `"coins"` (or a seller's `"stock"`) sets the starting
  facts (`Chronicle.Start.Goods`). `goods` is
  `%{character_id => %{"stock" => _, "inventory" => _, "coins" => _}}`; a
  character not in it keeps the goods of its row.
  """
  def reset_chronicle!(session_id, goods \\ %{}) do
    import Ecto.Query

    alias TalesForge.Characters.Schemas.GameCharacter
    alias TalesForge.Game.Chronicle

    clear_chronicle!(session_id)

    facts =
      from(c in GameCharacter, where: c.game_session_id == ^session_id, order_by: c.slug)
      |> TalesForge.Repo.all()
      |> Enum.flat_map(fn c ->
        own = Map.get(goods, c.id, %{})
        given = for {k, v} <- Map.take(own, ~w(stock inventory coins)), v, into: %{}, do: {k, v}
        definition = Map.merge(c.definition || %{}, given)

        Chronicle.Start.facts_of(%{
          id: c.id,
          name: c.name,
          location_id: c.location_id,
          definition: definition
        })
      end)

    hook_once = fn f -> if f["fact"] == "hook", do: {:hook, f["id"]}, else: make_ref() end
    Chronicle.seed(session_id, [], [%{"fact" => "started"} | Enum.uniq_by(facts, hook_once)])
  end

  @doc """
  Writes `value` under `key` straight into the session's `world_state`
  column, past `TalesForge.Game.Schemas.WorldState`: a session stored before
  step 10b-2, or a corrupt one.
  """
  def put_stored_world!(session_id, key, value) do
    TalesForge.Repo.query!(
      "UPDATE game_sessions SET world_state = jsonb_set(world_state, $1, $2) WHERE id = $3",
      [[key], value, Ecto.UUID.dump!(session_id)]
    )

    :ok
  end

  # The test's TalesForge.Game.Instance processes, before the sandbox owner
  # goes (they read the database when they start and after each turn). An
  # async test stops only the instances it started (`$callers` holds its
  # pid), so it does not stop the instances of other tests; a sync test
  # stops all.
  defp stop_world_instances(test_pid) do
    TalesForge.World.Registry
    |> Registry.select([{{{:instance, :_}, :"$1", :_}, [], [:"$1"]}])
    |> Enum.filter(&(test_pid == nil or test_pid in callers(&1)))
    |> Enum.each(&DynamicSupervisor.terminate_child(TalesForge.World.Supervisor, &1))
  end

  defp callers(pid) do
    case Process.info(pid, :dictionary) do
      {:dictionary, dict} -> Keyword.get(dict, :"$callers", [])
      nil -> []
    end
  end
end
